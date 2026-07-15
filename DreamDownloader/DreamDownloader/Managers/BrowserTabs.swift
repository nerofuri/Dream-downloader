import SwiftUI
import WebKit
import UIKit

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

/// Shared, injected JavaScript and the desktop user-agent string.
enum BrowserScripts {
    static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    static let password = """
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

    static let media = """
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

    /// Encodes a Swift string as a safe JS string literal (quoted).
    static func jsLiteral(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [value]),
              let json = String(data: data, encoding: .utf8) else { return "\"\"" }
        return String(json.dropFirst().dropLast())
    }
}

/// A single browser tab. Owns its own `WKWebView` so each tab keeps its own
/// page, history and scroll position — exactly like Chrome's tabs.
final class BrowserTab: NSObject, ObservableObject, Identifiable,
                        WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    let id = UUID()
    let isPrivate: Bool

    @Published var title: String = "New Tab"
    @Published var urlString: String = ""
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var isLoading = false
    @Published var progress: Double = 0
    @Published var detectedMedia: [DetectedMedia] = []
    @Published var pendingCredential: PendingCredential?
    @Published var snapshot: UIImage?

    let webView: WKWebView
    weak var tabs: BrowserTabsModel?
    private var observations: [NSKeyValueObservation] = []

    init(isPrivate: Bool, tabs: BrowserTabsModel?) {
        self.isPrivate = isPrivate
        self.tabs = tabs

        let settings = SettingsStore.shared
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = settings.javaScriptEnabled
        config.preferences.javaScriptCanOpenWindowsAutomatically = !settings.blockPopups
        config.websiteDataStore = isPrivate ? .nonPersistent() : .default()

        let controller = WKUserContentController()
        controller.addUserScript(WKUserScript(source: BrowserScripts.password, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        controller.addUserScript(WKUserScript(source: BrowserScripts.media, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        config.userContentController = controller

        webView = WKWebView(frame: .zero, configuration: config)

        super.init()

        // Configure the web view after super.init (can't touch self before it).
        webView.allowsBackForwardNavigationGestures = true
        if settings.desktopMode { webView.customUserAgent = BrowserScripts.desktopUserAgent }
        controller.add(self, name: "passwordSave")
        controller.add(self, name: "mediaFound")
        webView.navigationDelegate = self
        webView.uiDelegate = self

        if settings.adBlockEnabled {
            ContentBlocker.shared.ruleList { [weak self] list in
                if let list { self?.webView.configuration.userContentController.add(list) }
            }
        }
        observe()
    }

    // MARK: Navigation actions

    func load(_ url: URL) { webView.load(URLRequest(url: url)) }
    func goBack() { webView.goBack() }
    func goForward() { webView.goForward() }
    func reload() { webView.reload() }
    func stop() { webView.stopLoading() }

    func takeSnapshot() {
        let cfg = WKSnapshotConfiguration()
        cfg.afterScreenUpdates = false
        webView.takeSnapshot(with: cfg) { [weak self] image, _ in
            if let image { self?.snapshot = image }
        }
    }

    func close() {
        webView.stopLoading()
        let c = webView.configuration.userContentController
        c.removeScriptMessageHandler(forName: "passwordSave")
        c.removeScriptMessageHandler(forName: "mediaFound")
        c.removeAllUserScripts()
        observations.removeAll()
    }

    // MARK: KVO

    private func observe() {
        observations = [
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                let p = wv.estimatedProgress
                DispatchQueue.main.async {
                    guard let self else { return }
                    // Throttle: frequent progress updates re-render the toolbar
                    // and can swallow taps on the menu button. Only publish
                    // meaningful jumps.
                    if p >= 1.0 || p == 0 || abs(p - self.progress) >= 0.04 {
                        self.progress = p
                    }
                }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async { self?.isLoading = wv.isLoading }
            },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async { self?.canGoBack = wv.canGoBack }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async { self?.canGoForward = wv.canGoForward }
            },
            webView.observe(\.url, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async {
                    if let url = wv.url { self?.urlString = url.absoluteString }
                    self?.detectedMedia = []
                }
            },
            webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async {
                    let t = wv.title ?? ""
                    if !t.isEmpty { self?.title = t }
                }
            }
        ]
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if !isPrivate, let url = webView.url?.absoluteString {
            BrowserData.shared.recordVisit(title: webView.title ?? "", url: url)
        }
        if SettingsStore.shared.savePasswordsEnabled,
           let host = webView.url?.host,
           let cred = PasswordStore.shared.credential(forHost: host) {
            let u = BrowserScripts.jsLiteral(cred.username)
            let p = BrowserScripts.jsLiteral(cred.password)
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

    /// Keep every web link inside the in-app browser. Only non-web schemes
    /// (mailto:, tel:, maps:, custom app links) are handed to the system, so a
    /// tapped http/https link never opens an external browser like Chrome.
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.allow); return }
        let scheme = (url.scheme ?? "").lowercased()
        switch scheme {
        case "http", "https", "about", "file", "data", "blob", "":
            decisionHandler(.allow)
        default:
            decisionHandler(.cancel)
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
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
        // Chrome opens target=_blank / window.open links in a new tab. A JS
        // pop-up with no destination URL is simply dropped when pop-ups are
        // blocked.
        if let url = navigationAction.request.url {
            tabs?.newTab(isPrivate: isPrivate, load: url, activate: true)
        }
        return nil
    }

    /// Long-press a link to get Chrome-style options, including opening it in a
    /// new tab or a background tab.
    func webView(_ webView: WKWebView,
                 contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo,
                 completionHandler: @escaping (UIContextMenuConfiguration?) -> Void) {
        guard let url = elementInfo.linkURL else { completionHandler(nil); return }
        let config = UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let openHere = UIAction(title: "Open", image: UIImage(systemName: "arrow.up.forward.app")) { _ in
                webView.load(URLRequest(url: url))
            }
            let openNewTab = UIAction(title: "Open in New Tab", image: UIImage(systemName: "plus.square.on.square")) { _ in
                self?.tabs?.newTab(isPrivate: self?.isPrivate ?? false, load: url, activate: true)
            }
            let openBackground = UIAction(title: "Open in Background", image: UIImage(systemName: "square.on.square.dashed")) { _ in
                self?.tabs?.newTab(isPrivate: self?.isPrivate ?? false, load: url, activate: false)
            }
            let copy = UIAction(title: "Copy Link", image: UIImage(systemName: "doc.on.doc")) { _ in
                UIPasteboard.general.string = url.absoluteString
            }
            let download = UIAction(title: "Download Linked File", image: UIImage(systemName: "arrow.down.circle")) { _ in
                DownloadManager.shared.add(url: url)
            }
            let share = UIAction(title: "Share…", image: UIImage(systemName: "square.and.arrow.up")) { _ in
                let av = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                UIApplication.shared.topViewController?.present(av, animated: true)
            }
            return UIMenu(title: url.absoluteString, children: [openHere, openNewTab, openBackground, copy, download, share])
        }
        completionHandler(config)
    }

    // MARK: WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        switch message.name {
        case "mediaFound":
            guard let urls = message.body as? [String] else { return }
            DispatchQueue.main.async {
                var existing = Set(self.detectedMedia.map { $0.url })
                var merged = self.detectedMedia
                for u in urls where !existing.contains(u) {
                    existing.insert(u)
                    merged.append(DetectedMedia(url: u))
                }
                self.detectedMedia = merged
            }
        case "passwordSave":
            guard SettingsStore.shared.savePasswordsEnabled,
                  let dict = message.body as? [String: Any],
                  let host = dict["host"] as? String,
                  let password = dict["password"] as? String, !password.isEmpty else { return }
            let username = (dict["username"] as? String) ?? ""
            DispatchQueue.main.async {
                if PasswordStore.shared.exists(domain: host, username: username, password: password) { return }
                self.pendingCredential = PendingCredential(host: host, username: username, password: password)
            }
        default:
            break
        }
    }

    private func captureCookies(for url: URL, completion: @escaping (String?) -> Void) {
        guard let host = url.host else { completion(nil); return }
        webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
            let relevant = cookies.filter { host.hasSuffix($0.domain) || $0.domain.hasSuffix(host) }
            guard !relevant.isEmpty else { completion(nil); return }
            completion(relevant.map { "\($0.name)=\($0.value)" }.joined(separator: "; "))
        }
    }
}

/// Owns the set of open tabs and which one is active.
final class BrowserTabsModel: ObservableObject {
    @Published var tabs: [BrowserTab] = []
    @Published var activeID: UUID?

    var activeTab: BrowserTab? { tabs.first { $0.id == activeID } }
    var count: Int { tabs.count }

    init() {
        newTab(isPrivate: false, load: nil, activate: true)
    }

    @discardableResult
    func newTab(isPrivate: Bool, load url: URL?, activate: Bool) -> BrowserTab {
        let tab = BrowserTab(isPrivate: isPrivate, tabs: self)
        tabs.append(tab)
        if activate { activeID = tab.id }
        if let url { tab.load(url) }
        return tab
    }

    func switchTo(_ id: UUID) {
        activeTab?.takeSnapshot()
        activeID = id
    }

    func closeTab(_ tab: BrowserTab) {
        guard let idx = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        tab.close()
        tabs.remove(at: idx)
        if activeID == tab.id {
            let newIdx = min(idx, tabs.count - 1)
            activeID = tabs.indices.contains(newIdx) ? tabs[newIdx].id : nil
        }
        if tabs.isEmpty {
            newTab(isPrivate: false, load: nil, activate: true)
        }
    }

    func closeAll() {
        tabs.forEach { $0.close() }
        tabs.removeAll()
        newTab(isPrivate: false, load: nil, activate: true)
    }
}
