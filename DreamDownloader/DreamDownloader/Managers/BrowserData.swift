import Foundation
import Combine

struct Bookmark: Identifiable, Codable, Equatable {
    var id = UUID()
    let title: String
    let url: String
}

struct HistoryEntry: Identifiable, Codable, Equatable {
    var id = UUID()
    let title: String
    let url: String
    let visitedAt: Date
}

/// Persists bookmarks and browsing history to JSON in Application Support.
final class BrowserData: ObservableObject {
    static let shared = BrowserData()

    @Published private(set) var bookmarks: [Bookmark] = []
    @Published private(set) var history: [HistoryEntry] = []

    private let fm = FileManager.default
    private let maxHistory = 500

    init() {
        bookmarks = load("bookmarks.json") ?? []
        history = load("history.json") ?? []
    }

    // MARK: Bookmarks

    func isBookmarked(_ url: String) -> Bool {
        bookmarks.contains { $0.url == url }
    }

    func toggleBookmark(title: String, url: String) {
        if let idx = bookmarks.firstIndex(where: { $0.url == url }) {
            bookmarks.remove(at: idx)
        } else {
            bookmarks.insert(Bookmark(title: title.isEmpty ? url : title, url: url), at: 0)
        }
        save(bookmarks, to: "bookmarks.json")
    }

    func removeBookmark(_ bookmark: Bookmark) {
        bookmarks.removeAll { $0.id == bookmark.id }
        save(bookmarks, to: "bookmarks.json")
    }

    // MARK: History

    func recordVisit(title: String, url: String) {
        guard let u = URL(string: url), u.scheme?.hasPrefix("http") == true else { return }
        // Collapse consecutive duplicates.
        if history.first?.url == url {
            return
        }
        history.insert(HistoryEntry(title: title, url: url, visitedAt: Date()), at: 0)
        if history.count > maxHistory { history = Array(history.prefix(maxHistory)) }
        save(history, to: "history.json")
    }

    func clearHistory() {
        history = []
        save(history, to: "history.json")
    }

    // MARK: Storage

    private func fileURL(_ name: String) -> URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? fm.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent(name)
    }

    private func load<T: Decodable>(_ name: String) -> T? {
        guard let data = try? Data(contentsOf: fileURL(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func save<T: Encodable>(_ value: T, to name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: fileURL(name), options: .atomic)
    }
}
