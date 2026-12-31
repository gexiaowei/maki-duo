import AppKit
import MakiDuoCore
import SwiftUI

/// Manages Apple HIG Auxiliary Windows (`⇧⌘P`) dedicated to live dual-display synchronized preview
@MainActor
public final class AuxiliaryPreviewWindowManager: NSObject, NSWindowDelegate {
    public static let shared = AuxiliaryPreviewWindowManager()

    private var windowsBySessionID: [UUID: NSWindow] = [:]
    private var sessionsByWindowNumber: [Int: DocumentSession] = [:]

    public func toggleAuxiliaryPreview(for session: DocumentSession, onOpenNewMarkdown: ((URL) -> Void)? = nil) {
        if let existing = windowsBySessionID[session.id], existing.isVisible {
            existing.close()
            return
        }
        openAuxiliaryPreview(for: session, onOpenNewMarkdown: onOpenNewMarkdown)
    }

    public func openAuxiliaryPreview(for session: DocumentSession, onOpenNewMarkdown: ((URL) -> Void)? = nil) {
        if let existing = windowsBySessionID[session.id] {
            session.willOpenAuxiliaryPreview()
            existing.makeKeyAndOrderFront(nil)
            return
        }

        session.willOpenAuxiliaryPreview()

        let rootView = AuxiliaryPreviewRootView(
            session: session,
            settings: AppSettingsStore.shared,
            onDockBack: { [weak self, weak session] in
                guard let self, let session else { return }
                self.windowsBySessionID[session.id]?.close()
            },
            onOpenNewMarkdown: onOpenNewMarkdown
        )

        let hostingController = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = L10n.tr("aux.window_title", session.displayTitle)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = false
        window.toolbarStyle = .unifiedCompact
        window.tabbingMode = .disallowed // HIG: Auxiliary windows don't tab with primary document windows
        window.collectionBehavior = [.fullScreenPrimary, .managed]
        window.setContentSize(NSSize(width: 820, height: 860))

        // If an external display is connected, place the auxiliary preview on the secondary screen automatically!
        let screens = NSScreen.screens
        if screens.count > 1, let mainScreen = NSApp.keyWindow?.screen,
           let secondScreen = screens.first(where: { $0 != mainScreen }) {
            let visible = secondScreen.visibleFrame
            let frame = NSRect(
                x: visible.midX - 410,
                y: visible.midY - 430,
                width: min(920, visible.width * 0.85),
                height: min(920, visible.height * 0.88)
            )
            window.setFrame(frame, display: true)
        } else {
            window.center()
        }

        window.delegate = self
        windowsBySessionID[session.id] = window
        sessionsByWindowNumber[window.windowNumber] = session
        window.makeKeyAndOrderFront(nil)
    }

    public func refreshWindowTitles() {
        for (windowNumber, session) in sessionsByWindowNumber {
            if let window = windowsBySessionID[session.id], window.windowNumber == windowNumber {
                window.title = L10n.tr("aux.window_title", session.displayTitle)
            }
        }
    }

    public func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if let session = sessionsByWindowNumber.removeValue(forKey: window.windowNumber) {
            windowsBySessionID.removeValue(forKey: session.id)
            session.didCloseAuxiliaryPreview()
        }
    }
}

private struct AuxiliaryPreviewRootView: View {
    @Bindable var session: DocumentSession
    @Bindable var settings: AppSettingsStore
    var onDockBack: () -> Void
    var onOpenNewMarkdown: ((URL) -> Void)?

    var body: some View {
        let _ = settings.languageRevision
        MakiPreviewWebView(
            session: session,
            settings: settings,
            isAuxiliaryPreview: true,
            onOpenMarkdownInNewWindow: onOpenNewMarkdown
        )
        .frame(minWidth: 460, minHeight: 420)
        .navigationTitle(L10n.tr("aux.window_title", session.displayTitle))
        .environment(\.locale, settings.effectiveLocale)
        .toolbar {
            if #available(macOS 26.0, *) {
                ToolbarItem(placement: .primaryAction) {
                    auxiliaryToolbarCapsule
                }
                .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .primaryAction) {
                    auxiliaryToolbarCapsule
                }
            }
        }
    }

    private var auxiliaryToolbarCapsule: some View {
        MakiToolbarCapsule {
            MakiToolbarIconButton(
                icon: .tabLinks,
                help: L10n.tr("toolbar.sync_scroll"),
                isSelected: settings.syncScrollEnabled
            ) {
                settings.syncScrollEnabled.toggle()
            }
            MakiToolbarIconButton(
                icon: .actionAuxDock,
                help: L10n.tr("aux.dock_back")
            ) {
                onDockBack()
            }
        }
    }
}
