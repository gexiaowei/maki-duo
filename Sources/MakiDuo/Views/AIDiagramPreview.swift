import MakiDuoCore
import SwiftUI
import WebKit

/// Isolated preview with no document bridge, network access or local document directory.
struct AIDiagramPreview: NSViewRepresentable {
    let language: String
    let code: String
    let completion: (String?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        if let directory = MakiResourceLocator.previewAssetsDirectory() {
            view.loadFileURL(directory.appendingPathComponent("ai-diagram.html"), allowingReadAccessTo: directory)
        } else {
            DispatchQueue.main.async { completion("未找到图表渲染资源。") }
        }
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        let preview: AIDiagramPreview
        init(_ preview: AIDiagramPreview) { self.preview = preview }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.callAsyncJavaScript("return await renderCandidate(language, code)", arguments: ["code": preview.code, "language": preview.language], in: nil, in: .page) { [weak self] result in
                guard case .success(let message as String) = result else {
                    self?.preview.completion("图表校验失败，请重试。")
                    return
                }
                self?.preview.completion(message.isEmpty ? nil : message)
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            preview.completion("本地图表预览加载失败。")
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            preview.completion("本地图表预览加载失败。")
        }
    }
}
