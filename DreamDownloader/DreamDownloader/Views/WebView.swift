import SwiftUI
import WebKit

/// Displays a tab's persistent `WKWebView`. The web view is owned by the
/// `BrowserTab`, so switching tabs keeps each page's state intact.
struct WebViewHost: UIViewRepresentable {
    let tab: BrowserTab

    func makeUIView(context: Context) -> WKWebView { tab.webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

extension Notification.Name {
    static let didStartBrowserDownload = Notification.Name("didStartBrowserDownload")
}
