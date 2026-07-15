import Foundation
import WebKit

/// Compiles a native `WKContentRuleList` that blocks common ad/tracker network
/// requests and hides typical ad containers — a lightweight, built-in ad
/// blocker (like the content blockers Safari/Chrome use).
final class ContentBlocker {
    static let shared = ContentBlocker()

    private var cached: WKContentRuleList?

    /// Hosts whose requests are blocked outright.
    private static let blockedHosts = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "google-analytics.com", "googletagmanager.com", "googletagservices.com",
        "adservice.google.com", "adnxs.com", "adsrvr.org", "rubiconproject.com",
        "pubmatic.com", "openx.net", "criteo.com", "criteo.net", "taboola.com",
        "outbrain.com", "scorecardresearch.com", "quantserve.com", "moatads.com",
        "amazon-adsystem.com", "adcolony.com", "applovin.com", "unityads.unity3d.com",
        "chartboost.com", "inmobi.com", "mopub.com", "smartadserver.com",
        "zedo.com", "adform.net", "casalemedia.com", "bidswitch.net",
        "yieldmo.com", "sharethrough.com", "teads.tv", "3lift.com",
        "facebook.com/tr", "connect.facebook.net", "ads-twitter.com",
        "analytics.tiktok.com", "hotjar.com", "mixpanel.com", "segment.com",
        "branch.io", "appsflyer.com", "adjust.com", "kochava.com"
    ]

    /// CSS selectors hidden on every page.
    private static let hiddenSelectors = [
        ".adsbygoogle", "ins.adsbygoogle", "[id^=\"google_ads\"]", "[id*=\"-ad-\"]",
        "[class*=\"ad-banner\"]", "[class*=\"advertisement\"]", "[class^=\"ad-\"]",
        "[id^=\"ad-\"]", ".banner-ad", ".sponsored-ad", "div[aria-label=\"Advertisement\"]"
    ].joined(separator: ", ")

    /// Builds the JSON rule list understood by WebKit's content blocker.
    private static var rulesJSON: String {
        var rules: [[String: Any]] = blockedHosts.map { host in
            let pattern = "^https?://([^/]+\\.)?" + NSRegularExpression.escapedPattern(for: host)
            return [
                "trigger": ["url-filter": pattern],
                "action": ["type": "block"]
            ]
        }
        rules.append([
            "trigger": ["url-filter": ".*"],
            "action": ["type": "css-display-none", "selector": hiddenSelectors]
        ])
        guard let data = try? JSONSerialization.data(withJSONObject: rules),
              let json = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return json
    }

    /// Compiles (once) and returns the rule list. Result is cached.
    func ruleList(completion: @escaping (WKContentRuleList?) -> Void) {
        if let cached {
            completion(cached)
            return
        }
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "DreamAdBlockV1",
            encodedContentRuleList: Self.rulesJSON
        ) { [weak self] list, error in
            if let error {
                NSLog("DreamDownloader: ad-block compile failed — \(error)")
            }
            self?.cached = list
            DispatchQueue.main.async { completion(list) }
        }
    }
}
