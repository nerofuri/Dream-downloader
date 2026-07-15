import Foundation
import Combine

enum SearchEngine: String, CaseIterable, Identifiable {
    case google, bing, duckduckgo
    var id: String { rawValue }

    var title: String {
        switch self {
        case .google: return "Google"
        case .bing: return "Bing"
        case .duckduckgo: return "DuckDuckGo"
        }
    }

    /// Builds a search URL for a query.
    func searchURL(for query: String) -> String {
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        switch self {
        case .google: return "https://www.google.com/search?q=\(q)"
        case .bing: return "https://www.bing.com/search?q=\(q)"
        case .duckduckgo: return "https://duckduckgo.com/?q=\(q)"
        }
    }
}

/// User-tunable preferences, backed by `UserDefaults`.
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    private enum Key {
        static let maxConcurrent = "maxConcurrentDownloads"
        static let connections = "connectionsPerFile"
        static let thresholdMB = "segmentThresholdMB"
        static let homePage = "browserHomePage"
        static let adBlock = "adBlockEnabled"
        static let savePasswords = "savePasswordsEnabled"
        static let javaScript = "javaScriptEnabled"
        static let desktopMode = "desktopMode"
        static let blockPopups = "blockPopups"
        static let searchEngine = "searchEngine"
    }

    private let defaults = UserDefaults.standard

    init() {
        defaults.register(defaults: [
            Key.maxConcurrent: 4,
            Key.connections: 16,
            Key.thresholdMB: 1,
            Key.homePage: "https://www.google.com",
            Key.adBlock: true,
            Key.savePasswords: true,
            Key.javaScript: true,
            Key.desktopMode: false,
            Key.blockPopups: true,
            Key.searchEngine: SearchEngine.google.rawValue
        ])
    }

    // MARK: Downloads

    @Published var maxConcurrentDownloads: Int = UserDefaults.standard.object(forKey: Key.maxConcurrent) as? Int ?? 4 {
        didSet { defaults.set(maxConcurrentDownloads, forKey: Key.maxConcurrent) }
    }
    @Published var connectionsPerFile: Int = UserDefaults.standard.object(forKey: Key.connections) as? Int ?? 16 {
        didSet { defaults.set(connectionsPerFile, forKey: Key.connections) }
    }
    @Published var segmentThresholdMB: Int = UserDefaults.standard.object(forKey: Key.thresholdMB) as? Int ?? 1 {
        didSet { defaults.set(segmentThresholdMB, forKey: Key.thresholdMB) }
    }

    // MARK: Browser

    @Published var homePage: String = UserDefaults.standard.string(forKey: Key.homePage) ?? "https://www.google.com" {
        didSet { defaults.set(homePage, forKey: Key.homePage) }
    }
    @Published var adBlockEnabled: Bool = UserDefaults.standard.object(forKey: Key.adBlock) as? Bool ?? true {
        didSet { defaults.set(adBlockEnabled, forKey: Key.adBlock) }
    }
    @Published var savePasswordsEnabled: Bool = UserDefaults.standard.object(forKey: Key.savePasswords) as? Bool ?? true {
        didSet { defaults.set(savePasswordsEnabled, forKey: Key.savePasswords) }
    }
    @Published var javaScriptEnabled: Bool = UserDefaults.standard.object(forKey: Key.javaScript) as? Bool ?? true {
        didSet { defaults.set(javaScriptEnabled, forKey: Key.javaScript) }
    }
    @Published var desktopMode: Bool = UserDefaults.standard.object(forKey: Key.desktopMode) as? Bool ?? false {
        didSet { defaults.set(desktopMode, forKey: Key.desktopMode) }
    }
    @Published var blockPopups: Bool = UserDefaults.standard.object(forKey: Key.blockPopups) as? Bool ?? true {
        didSet { defaults.set(blockPopups, forKey: Key.blockPopups) }
    }
    @Published var searchEngineRaw: String = UserDefaults.standard.string(forKey: Key.searchEngine) ?? SearchEngine.google.rawValue {
        didSet { defaults.set(searchEngineRaw, forKey: Key.searchEngine) }
    }

    var searchEngine: SearchEngine {
        get { SearchEngine(rawValue: searchEngineRaw) ?? .google }
        set { searchEngineRaw = newValue.rawValue }
    }
}
