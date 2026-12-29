import Darwin
import Foundation

/// Monitors an open document file on disk for external writes, atomic rename-saves (`git`, `vim`, `Claude`),
/// or delayed delete-and-recreate replacements, falling back to a kernel vnode watch on the parent directory
/// whenever the target path is temporarily absent.
@MainActor
final class FileModificationWatcher {
    private var watchedURL: URL?
    private var fileDescriptor: Int32 = -1
    private var source: DispatchSourceFileSystemObject?
    private var parentDirURL: URL?
    private var parentDirDescriptor: Int32 = -1
    private var parentDirSource: DispatchSourceFileSystemObject?
    private var debounceTask: Task<Void, Never>?
    private var rearmTask: Task<Void, Never>?
    private let onExternalChangeCandidate: @MainActor () -> Void

    init(onExternalChangeCandidate: @escaping @MainActor () -> Void) {
        self.onExternalChangeCandidate = onExternalChangeCandidate
    }

    deinit {
        debounceTask?.cancel()
        rearmTask?.cancel()
        if let src = source {
            src.cancel()
        } else if fileDescriptor >= 0 {
            close(fileDescriptor)
        }
        if let dirSrc = parentDirSource {
            dirSrc.cancel()
        } else if parentDirDescriptor >= 0 {
            close(parentDirDescriptor)
        }
    }

    func watch(url: URL?) {
        let normalized = url?.standardizedFileURL
        if normalized == watchedURL, (source != nil || parentDirSource != nil) {
            return
        }
        stop()
        watchedURL = normalized
        guard let normalized else { return }
        armFileOrParentSource(for: normalized)
    }

    func stop() {
        debounceTask?.cancel()
        debounceTask = nil
        rearmTask?.cancel()
        rearmTask = nil
        watchedURL = nil
        cancelFileSource()
        cancelParentDirectorySource()
    }

    private func cancelFileSource() {
        if let src = source {
            source = nil
            fileDescriptor = -1
            src.cancel()
        } else if fileDescriptor >= 0 {
            close(fileDescriptor)
            fileDescriptor = -1
        }
    }

    private func cancelParentDirectorySource() {
        parentDirURL = nil
        if let dirSrc = parentDirSource {
            parentDirSource = nil
            parentDirDescriptor = -1
            dirSrc.cancel()
        } else if parentDirDescriptor >= 0 {
            close(parentDirDescriptor)
            parentDirDescriptor = -1
        }
    }

    private func armFileOrParentSource(for url: URL) {
        if armFileSource(for: url) {
            cancelParentDirectorySource()
        } else {
            armParentDirectoryWatch(for: url)
        }
    }

    @discardableResult
    private func armFileSource(for url: URL) -> Bool {
        cancelFileSource()
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return false }
        fileDescriptor = fd

        let mask: DispatchSource.FileSystemEvent = [.write, .extend, .attrib, .rename, .delete, .link]
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: mask, queue: .main)
        src.setEventHandler { [weak self, weak src] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let flags = src?.data ?? []
                if flags.contains(.rename) || flags.contains(.delete) {
                    self.scheduleRearmAndNotify()
                } else {
                    self.scheduleDebouncedNotify()
                }
            }
        }
        src.setCancelHandler {
            close(fd)
        }
        source = src
        src.resume()
        return true
    }

    /// Watches the closest existing ancestor folder via kqueue (`EVFILT_VNODE`) while `url` is absent on disk so delayed
    /// file or folder recreation (>220ms after a delete, rename, or branch switch) immediately re-arms and notifies the session.
    private func armParentDirectoryWatch(for url: URL) {
        var ancestor = url.deletingLastPathComponent().standardizedFileURL
        while !FileManager.default.fileExists(atPath: ancestor.path), ancestor.path != "/" {
            let next = ancestor.deletingLastPathComponent().standardizedFileURL
            if next.path == ancestor.path { break }
            ancestor = next
        }
        guard FileManager.default.fileExists(atPath: ancestor.path) else { return }
        if parentDirSource != nil, parentDirURL == ancestor {
            return
        }
        cancelParentDirectorySource()

        let fd = open(ancestor.path, O_EVTONLY)
        guard fd >= 0 else { return }
        parentDirURL = ancestor
        parentDirDescriptor = fd

        let mask: DispatchSource.FileSystemEvent = [.write, .extend, .rename, .delete, .link, .attrib]
        let dirSrc = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: mask, queue: .main)
        dirSrc.setEventHandler { [weak self, weak dirSrc] in
            MainActor.assumeIsolated {
                guard let self, let target = self.watchedURL else { return }
                if FileManager.default.fileExists(atPath: target.path), self.armFileSource(for: target) {
                    self.cancelParentDirectorySource()
                    self.scheduleDebouncedNotify()
                    return
                }
                let flags = dirSrc?.data ?? []
                if flags.contains(.delete) || flags.contains(.rename) {
                    self.cancelParentDirectorySource()
                }
                self.armParentDirectoryWatch(for: target)
            }
        }
        dirSrc.setCancelHandler {
            close(fd)
        }
        parentDirSource = dirSrc
        dirSrc.resume()

        // Close any TOCTOU window if the target file appeared right before the directory vnode source resumed.
        if FileManager.default.fileExists(atPath: url.path), armFileSource(for: url) {
            cancelParentDirectorySource()
            scheduleDebouncedNotify()
        }
    }

    private func scheduleDebouncedNotify() {
        debounceTask?.cancel()
        debounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled, let self else { return }
            self.onExternalChangeCandidate()
        }
    }

    private func scheduleRearmAndNotify() {
        guard let target = watchedURL else { return }
        cancelFileSource()
        rearmTask?.cancel()
        rearmTask = Task { @MainActor [weak self] in
            // Wait briefly for atomic temp-file rename replacement to settle on disk;
            // if the replacement arrives later, fall back to watching the parent directory.
            try? await Task.sleep(nanoseconds: 220_000_000)
            guard !Task.isCancelled, let self, self.watchedURL == target else { return }
            if self.armFileSource(for: target) {
                self.cancelParentDirectorySource()
                self.onExternalChangeCandidate()
            } else {
                self.armParentDirectoryWatch(for: target)
            }
        }
    }
}
