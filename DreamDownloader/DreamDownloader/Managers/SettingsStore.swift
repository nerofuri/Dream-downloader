import Foundation
import Combine

/// User-tunable preferences, backed by `UserDefaults`.
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    private enum Key {
        static let maxConcurrent = "maxConcurrentDownloads"
        static let connections = "connectionsPerFile"
        static let thresholdMB = "segmentThresholdMB"
        static let homePage = "browserHomePage"
    }

    private let defaults = UserDefaults.standard

    init() {
        defaults.register(defaults: [
            Key.maxConcurrent: 3,
            Key.connections: 8,
            Key.thresholdMB: 2,
            Key.homePage: "https://www.google.com"
        ])
    }

    /// How many files download at the same time.
    @Published var maxConcurrentDownloads: Int = SettingsStore.shared_maxConcurrent {
        didSet { defaults.set(maxConcurrentDownloads, forKey: Key.maxConcurrent) }
    }

    /// How many parallel connections (segments) each file is split into.
    @Published var connectionsPerFile: Int = SettingsStore.shared_connections {
        didSet { defaults.set(connectionsPerFile, forKey: Key.connections) }
    }

    /// Files smaller than this (in MB) are downloaded on a single connection.
    @Published var segmentThresholdMB: Int = SettingsStore.shared_threshold {
        didSet { defaults.set(segmentThresholdMB, forKey: Key.thresholdMB) }
    }

    @Published var homePage: String = SettingsStore.shared_homePage {
        didSet { defaults.set(homePage, forKey: Key.homePage) }
    }

    // Seed helpers so the stored value is read at init time.
    private static var shared_maxConcurrent: Int { UserDefaults.standard.object(forKey: Key.maxConcurrent) as? Int ?? 3 }
    private static var shared_connections: Int { UserDefaults.standard.object(forKey: Key.connections) as? Int ?? 8 }
    private static var shared_threshold: Int { UserDefaults.standard.object(forKey: Key.thresholdMB) as? Int ?? 2 }
    private static var shared_homePage: String { UserDefaults.standard.string(forKey: Key.homePage) ?? "https://www.google.com" }
}
