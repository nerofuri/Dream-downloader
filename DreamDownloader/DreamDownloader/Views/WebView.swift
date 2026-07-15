import SwiftUI
import WebKit

/// A video/audio source discovered on the current page.
struct DetectedMedia: Identifiable, Hashable {
    let url: String
    var id: String { url }
    var filename: String {
        let name = URL(string: url)?.lastPathComponent ?? "video"
        return name.isEmpty ? "video" : name
    }
    var isHLS: Bool { url.lowercased().contains(".m3u8") }
}

/// A login the page submitted that we may offer to save.
struct PendingCredential: Identifiable {
    let id = UUID()
    let host: String
    let username: String
    let password: String
}

/// Observable state shared between the SwiftUI browser chrome and the
/// underlying `WKWebView`.
final class BrowserModel: ObservableObject {
    @Published var urlString: String = ""
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var isLoading = false
    @Published var progress: Double = 0
    @Published var pageTitle: String = ""
    @Published var isPrivate = false

    @Published var detectedMedia: [DetectedMedia] = []
    @Published var pendingCredential: PendingCredential?

    enum Command { case goBack, goForward, reload, stop, load(URL) }
    var onCommand: ((Command) -> Void)?

    func go(_ command: Command) { onCommand?(command) }
}

/// UIKit `WKWebView` bridged into SwiftUI with ad-blocking, password autofill,
/// media detection, desktop mode and private browsing.
struct WebView: UIViewRepresentable {
    @ObservedObject var model: BrowserModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> WKWebView {
        let settings = SettingsStore.shared
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = settings.javaScriptEnabled
        config.websiteDataStore = model.isPrivate ? .nonPersistent() : .default()

        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "passwordSave")
        controller.add(context.coordinator, name: "mediaFound")
        controller.addUserScript(WKUserScript(source: Self.passwordScript,
                                               injectionTime: .atDocumentEnd,
                                               forMainFrameOnly: false))
        controller.addUserScript(WKUserScript(source: Self.mediaScript,
                                               injectionTime: .atDocumentEnd,
                                               forMainFrameOnly: false))
        config.userContentController = controller

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        if settings.desktopMode {
            webView.customUserAgent = Self.desktopUserAgent
        }
        context.coordinator.webView = webView
        context.coordinator.observe(webView)

        if settings.adBlockEnabled {
            ContentBlocker.shared.ruleList { list in
                if let list { webView.configuration.userContentController.add(list) }
            }
        }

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

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        let c = uiView.configuration.userContentController
        c.removeScriptMessageHandler(forName: "passwordSave")
        c.removeScriptMessageHandler(forName: "mediaFound")
    }

    // MARK: - Injected scripts

    private static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    private static let passwordScript = """
    (function(){
      function fields(){
        var pw = document.querySelector('input[type=password]');
        if(!pw) return null;
        var scope = pw.form || document;
        var user = scope.querySelector('input[type=email], input[type=text], input[name*=user], input[name*=email], input[id*=user], input[id*=email], input[autocomplete=username]');
        return {pw: pw, user: user};
      }
      document.addEventListener('submit', function(){
        try {
          var f = fields();
          if (f && f.pw && f.pw.value) {
            window.webkit.messageHandlers.passwordSave.postMessage({
              host: location.hostname,
              username: f.user ? f.user.value : '',
              password: f.pw.value
            });
          }
        } catch(e) {}
      }, true);
    })();
    """

    private static let mediaScript = """
    (function(){
      var seen = {};
      function push(list, u){ if(u && !u.startsWith('blob:') && !u.startsWith('data:') && !seen[u]){ seen[u]=1; list.push(u); } }
      function collect(){
        var list = [];
        document.querySelectorAll('video, audio').forEach(function(el){
          push(list, el.currentSrc); push(list, el.src);
          el.querySelectorAll('source').forEach(function(s){ push(list, s.src); });
        });
        document.querySelectorAll('a[href]').forEach(function(a){
          if(/\\.(mp4|m4v|mov|mkv|avi|flv|wmv|webm|mp3|m4a|m3u8)(\\?|$)/i.test(a.href)) push(list, a.href);
        });
        if(list.length){ window.webkit.messageHandlers.mediaFound.postMessage(list); }
      }
      collect();
      setInterval(collect, 2500);
      document.addEventListener('play', collect, true);
    })();
    """

    // MARK: - Coordinator

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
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
                        self?.model.detectedMedia = []
                    }
                },
                webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
                    DispatchQueue.main.async { self?.model.pageTitle = wv.title ?? "" }
                }
            ]
        }

        // MARK: Navigation

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // History (never in private mode).
            if !model.isPrivate, let url = webView.url?.absoluteString {
                BrowserData.shared.recordVisit(title: webView.title ?? "", url: url)
            }
            // Autofill saved credentials.
            if SettingsStore.shared.savePasswordsEnabled,
               let host = webView.url?.host,
               let cred = PasswordStore.shared.credential(forHost: host) {
                let u = Self.jsLiteral(cred.username)
                let p = Self.jsLiteral(cred.password)
                let js = """
                (function(u,p){
                  var pw=document.querySelector('input[type=password]');
                  if(pw){pw.value=p; pw.dispatchEvent(new Event('input',{bubbles:true}));}
                  var user=document.querySelector('input[type=email], input[type=text], input[name*=user], input[name*=email], input[id*=user], input[id*=email], input[autocomplete=username]');
                  if(user){user.value=u; user.dispatchEvent(new Event('input',{bubbles:true}));}
                })(\(u),\(p));
                """
                webView.evaluateJavaScript(js)
            }
        }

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
                    DownloadManager.shared.add(url: url, suggestedName: suggested, cookieHeader: cookieHeader)
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: .didStartBrowserDownload, object: suggested)
                    }
                }
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            // Popups: either suppress, or fold into the current tab.
            if !SettingsStore.shared.blockPopups, let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
            }
            return nil
        }

        // MARK: Script messages

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            switch message.name {
            case "mediaFound":
                guard let urls = message.body as? [String] else { return }
                DispatchQueue.main.async {
                    var existing = Set(self.model.detectedMedia.map { $0.url })
                    var merged = self.model.detectedMedia
                    for u in urls where !existing.contains(u) {
                        existing.insert(u)
                        merged.append(DetectedMedia(url: u))
                    }
                    self.model.detectedMedia = merged
                }
            case "passwordSave":
                guard SettingsStore.shared.savePasswordsEnabled,
                      let dict = message.body as? [String: Any],
                      let host = dict["host"] as? String,
                      let password = dict["password"] as? String, !password.isEmpty else { return }
                let username = (dict["username"] as? String) ?? ""
                DispatchQueue.main.async {
                    if PasswordStore.shared.exists(domain: host, username: username, password: password) { return }
                    self.model.pendingCredential = PendingCredential(host: host, username: username, password: password)
                }
            default:
                break
            }
        }

        // MARK: Helpers

        private func captureCookies(for url: URL, completion: @escaping (String?) -> Void) {
            guard let host = url.host, let store = webView?.configuration.websiteDataStore.httpCookieStore else {
                completion(nil); return
            }
            store.getAllCookies { cookies in
                let relevant = cookies.filter { host.hasSuffix($0.domain) || $0.domain.hasSuffix(host) }
                guard !relevant.isEmpty else { completion(nil); return }
                completion(relevant.map { "\($0.name)=\($0.value)" }.joined(separator: "; "))
            }
        }

        /// Encodes a Swift string as a safe JS string literal (quoted).
        static func jsLiteral(_ value: String) -> String {
            guard let data = try? JSONSerialization.data(withJSONObject: [value]),
                  let json = String(data: data, encoding: .utf8) else { return "\"\"" }
            // json is like ["abc"] — strip the surrounding brackets.
            return String(json.dropFirst().dropLast())
        }
    }
}

extension Notification.Name {
    static let didStartBrowserDownload = Notification.Name("didStartBrowserDownload")
}
