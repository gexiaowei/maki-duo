import AppKit
import Foundation
import WebKit

/// Headless, zero-flicker offline diagram syntax validator backed by Maki Duo's bundled PreviewAssets
/// (`Mermaid 10.9.1`, `Graphviz WASM`, `Nomnoml`, and `Markmap`).
@MainActor
public final class AIDiagramValidator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    public static let shared = AIDiagramValidator()

    private static let supportedEngines: Set<String> = [
        "mermaid", "dot", "graphviz", "nomnoml", "markmap"
    ]

    private var webView: WKWebView?
    private var schemeHandler: MakiURLSchemeHandler?
    private var isReady = false
    private var readyContinuations: [CheckedContinuation<Void, Never>] = []

    private override init() {
        super.init()
    }

    /// Returns `nil` when `code` renders cleanly without syntax errors, or a concise engine error string when invalid.
    public func validate(engine: String, code: String) async -> String? {
        let lower = engine.lowercased()
        guard Self.supportedEngines.contains(lower) else {
            return nil
        }
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return "Empty diagram source"
        }

        await ensureWebViewReady()
        guard let webView, isReady else { return nil }

        let script = "return await window.validateMakiDiagram(engine, code);"
        return await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            webView.callAsyncJavaScript(
                script,
                arguments: ["engine": lower, "code": trimmed],
                in: nil,
                in: .page
            ) { result in
                switch result {
                case .success(let val):
                    if let errText = val as? String,
                       !errText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        continuation.resume(returning: errText)
                    } else {
                        continuation.resume(returning: nil)
                    }
                case .failure:
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private func ensureWebViewReady() async {
        if isReady, webView != nil { return }

        if webView == nil {
            let config = WKWebViewConfiguration()
            let handler = MakiURLSchemeHandler()
            schemeHandler = handler
            config.setURLSchemeHandler(handler, forURLScheme: "maki")
            let contentController = WKUserContentController()
            contentController.add(WeakBridge(target: self), name: "makiBridge")
            config.userContentController = contentController

            let wv = WKWebView(frame: NSRect(x: 0, y: 0, width: 640, height: 480), configuration: config)
            wv.navigationDelegate = self
            self.webView = wv
            if let url = URL(string: "maki://bundle/preview.html") {
                wv.load(URLRequest(url: url))
            }
        }

        guard !isReady else { return }
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            readyContinuations.append(cont)
            // Safety timeout so validation never hangs if WebKit fails to initialize in headless tests
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                self?.resumeAllWaiters()
            }
        }
    }

    private func resumeAllWaiters() {
        let waiters = readyContinuations
        readyContinuations.removeAll()
        for w in waiters {
            w.resume()
        }
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              (body["type"] as? String) == "ready" else { return }
        isReady = true
        resumeAllWaiters()
    }

    private final class WeakBridge: NSObject, WKScriptMessageHandler {
        weak var target: WKScriptMessageHandler?
        init(target: WKScriptMessageHandler) { self.target = target }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            target?.userContentController(userContentController, didReceive: message)
        }
    }
}
