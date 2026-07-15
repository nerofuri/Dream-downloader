import SwiftUI
import WebKit

/// Observable state shared between the SwiftUI browser chrome and the
/// underlying `WKWebView`.
final class BrowserModel: ObservableObject {
    @Published var urlString: String = ""
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var isLoading = false
    @Published var progress: Double = 0
    @Published var pageTitle: String = ""

    /// Commands the SwiftUI layer sends down to the web view.
    enum Command { case goBack, goForward, reload, stop, load(URL) }
    var onCommand: ((Command) -> Void)?

    func go(_ command: Command) { onCommand?(command) }
}

/// UIKit `WKWebView` bridged into SwiftUI. Navigation responses that are not
/// displayable (or are marked as attachments) are handed to `DownloadManager`
/// instead of being rendered.
struct WebView: UIViewRepresentable {
    @ObservedObject var model: BrowserModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        context.coordinator.webView = webView

        context.coordinator.observe(webView)

        model.onCommand = { [weak webView] command in
            guard let webView else { return }
            switch command {
            case .goBack: webView.goBack()
            case .goForward: webView.goForward()
            case .reload: webView.reload()
            case .stop: webView.stopLoading()
            case .load(let url): webView.load(URLRequest(url: url))
            }
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    // MARK: - Coordinator

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let model: BrowserModel
        weak var webView: WKWebView?
        private var observations: [NSKeyValueObservation] = []

        init(model: BrowserModel) { self.model = model }

        func observe(_ webView: WKWebView) {
            observations = [
                webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                    DispatchQueue.main.async { self?.model.progress = wv.estimatedProgress }
                },
                webView.observe(\.isLoading, options: [.new]) { [weak self] wv, _ in
                    DispatchQueue.main.async { self?.model.isLoading = wv.isLoading }
                },
                webView.observe(\.canGoBack, options: [.new]) { [weak self] wv, _ in
                    DispatchQueue.main.async { self?.model.canGoBack = wv.canGoBack }
                },
                webView.observe(\.canGoForward, options: [.new]) { [weak self] wv, _ in
                    DispatchQueue.main.async { self?.model.canGoForward = wv.canGoForward }
                },
                webView.observe(\.url, options: [.new]) { [weak self] wv, _ in
                    DispatchQueue.main.async {
                        if let url = wv.url { self?.model.urlString = url.absoluteString }
                    }
                },
                webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
                    DispatchQueue.main.async { self?.model.pageTitle = wv.title ?? "" }
                }
            ]
        }

        // Route non-displayable responses / attachments to the downloader.
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            let response = navigationResponse.response
            let isAttachment: Bool = {
                guard let http = response as? HTTPURLResponse,
                      let disposition = http.value(forHTTPHeaderField: "Content-Disposition") else { return false }
                return disposition.lowercased().contains("attachment")
            }()

            if !navigationResponse.canShowMIMEType || isAttachment, let url = response.url {
                let suggested = response.suggestedFilename
                captureCookies(for: url) { cookieHeader in
                    DownloadManager.shared.add(url: url,
                                               suggestedName: suggested,
                                               cookieHeader: cookieHeader)
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: .didStartBrowserDownload, object: suggested)
                    }
                }
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        // Open target=_blank links in the same web view.
        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
            }
            return nil
        }

        /// Builds a `Cookie` header for the given URL from the web view's
        /// cookie store so authenticated downloads work.
        private func captureCookies(for url: URL, completion: @escaping (String?) -> Void) {
            guard let host = url.host, let store = webView?.configuration.websiteDataStore.httpCookieStore else {
                completion(nil); return
            }
            store.getAllCookies { cookies in
                let relevant = cookies.filter { host.hasSuffix($0.domain) || $0.domain.hasSuffix(host) }
                guard !relevant.isEmpty else { completion(nil); return }
                let header = relevant.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
                completion(header)
            }
        }
    }
}

extension Notification.Name {
    static let didStartBrowserDownload = Notification.Name("didStartBrowserDownload")
}
