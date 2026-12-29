import Darwin
import Foundation

/// Monitors an open document file on disk for external writes, atomic rename-saves (`git`, `vim`, `Claude`),
/// or attribute changes, debouncing rapid filesystem events before notifying `DocumentSession`.
@MainActor
final class FileModificationWatcher {
    private var watchedURL: URL?
    private var fileDescriptor: Int32 = -1
    private var source: DispatchSourceFileSystemObject?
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
    }

    func watch(url: URL?) {
        let normalized = url?.standardizedFileURL
        if normalized == watchedURL, source != nil {
            return
        }
        stop()
        watchedURL = normalized
        guard let normalized else { return }
        armSource(for: normalized)
    }

    func stop() {
        debounceTask?.cancel()
        debounceTask = nil
        rearmTask?.cancel()
        rearmTask = nil
        watchedURL = nil
        if let src = source {
            source = nil
            fileDescriptor = -1
            src.cancel()
        } else if fileDescriptor >= 0 {
            close(fileDescriptor)
            fileDescriptor = -1
        }
    }

    private func armSource(for url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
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
        if let src = source {
            source = nil
            fileDescriptor = -1
            src.cancel()
        }
        rearmTask?.cancel()
        rearmTask = Task { @MainActor [weak self] in
            // Wait briefly for atomic temp-file rename replacement to settle on disk
            try? await Task.sleep(nanoseconds: 220_000_000)
            guard !Task.isCancelled, let self, self.watchedURL == target else { return }
            self.armSource(for: target)
            self.onExternalChangeCandidate()
        }
    }
}
