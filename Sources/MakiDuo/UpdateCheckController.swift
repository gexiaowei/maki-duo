import AppKit
import Foundation
import MakiDuoCore
import Observation

@Observable
@MainActor
public final class UpdateCheckController {
    public static let shared = UpdateCheckController()

    public private(set) var isChecking: Bool = false
    private let autoCheckIntervalSeconds: TimeInterval = 12 * 3600

    public var currentAppVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    public func performLaunchCheckIfNeeded(settings: AppSettingsStore) {
        guard settings.autoCheckUpdatesOnLaunch else { return }
        let now = Date().timeIntervalSince1970
        guard (now - settings.lastAutoUpdateCheckTimestamp) >= autoCheckIntervalSeconds else { return }
        settings.lastAutoUpdateCheckTimestamp = now
        checkForUpdates(userInitiated: false, settings: settings)
    }

    public func checkForUpdates(userInitiated: Bool, settings: AppSettingsStore? = nil) {
        let activeSettings = settings ?? .shared
        guard !isChecking else { return }
        isChecking = true
        let currentVer = currentAppVersion

        Task { @MainActor [weak self] in
            defer { self?.isChecking = false }
            do {
                let result = try await ReleaseUpdateChecker.checkLatestRelease(currentVersionString: currentVer)
                self?.presentResult(result, userInitiated: userInitiated, settings: activeSettings)
            } catch {
                if userInitiated {
                    self?.presentErrorAlert(error)
                }
            }
        }
    }

    private func presentResult(_ result: ReleaseCheckResult, userInitiated: Bool, settings: AppSettingsStore) {
        switch result {
        case .updateAvailable(let info):
            if !userInitiated && settings.skippedUpdateVersion == info.version.description {
                return
            }
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = L10n.tr("update.available.title", info.version.description)
            let notesPreview: String = {
                let trimmed = info.releaseNotes
                guard !trimmed.isEmpty else {
                    return L10n.tr("update.available.subtitle", currentAppVersion, info.version.description)
                }
                let maxChars = 420
                let excerpt = trimmed.count > maxChars ? (String(trimmed.prefix(maxChars)) + "…") : trimmed
                return L10n.tr("update.available.subtitle", currentAppVersion, info.version.description) + "\n\n" + excerpt
            }()
            alert.informativeText = notesPreview
            alert.addButton(withTitle: L10n.tr("update.button.download"))
            alert.addButton(withTitle: L10n.tr("update.button.release_page"))
            if !userInitiated {
                alert.addButton(withTitle: L10n.tr("update.button.skip_version"))
            }
            alert.addButton(withTitle: L10n.tr("update.button.later"))

            let response = alert.runModal()
            if response == .alertFirstButtonReturn {
                NSWorkspace.shared.open(info.preferredDownloadURL())
            } else if response == .alertSecondButtonReturn {
                NSWorkspace.shared.open(info.releasePageURL)
            } else if !userInitiated && response == .alertThirdButtonReturn {
                settings.skippedUpdateVersion = info.version.description
            }

        case .upToDate(let current, _):
            guard userInitiated else { return }
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = L10n.tr("update.uptodate.title")
            alert.informativeText = L10n.tr("update.uptodate.message", current.description)
            alert.addButton(withTitle: L10n.tr("common.ok"))
            alert.runModal()
        }
    }

    private func presentErrorAlert(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.tr("update.error.title")
        alert.informativeText = L10n.tr("update.error.message", error.localizedDescription)
        alert.addButton(withTitle: L10n.tr("update.button.release_page"))
        alert.addButton(withTitle: L10n.tr("common.cancel"))
        if alert.runModal() == .alertFirstButtonReturn,
           let releasesURL = URL(string: "https://github.com/\(ReleaseUpdateChecker.defaultRepository)/releases") {
            NSWorkspace.shared.open(releasesURL)
        }
    }
}
