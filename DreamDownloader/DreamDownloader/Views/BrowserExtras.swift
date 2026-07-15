import SwiftUI
import UIKit

/// UIKit share sheet bridged to SwiftUI.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct BookmarksView: View {
    @ObservedObject private var data = BrowserData.shared
    @Environment(\.dismiss) private var dismiss
    let onOpen: (String) -> Void

    var body: some View {
        NavigationView {
            Group {
                if data.bookmarks.isEmpty {
                    ContentUnavailable(icon: "book", title: "No bookmarks",
                                       message: "Tap the menu and “Add bookmark” while browsing.")
                } else {
                    List {
                        ForEach(data.bookmarks) { bm in
                            Button { onOpen(bm.url) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(bm.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                    Text(bm.url).font(.caption).foregroundColor(.secondary).lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete { $0.forEach { data.removeBookmark(data.bookmarks[$0]) } }
                    }
                }
            }
            .navigationTitle("Bookmarks")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct HistoryView: View {
    @ObservedObject private var data = BrowserData.shared
    @Environment(\.dismiss) private var dismiss
    let onOpen: (String) -> Void

    var body: some View {
        NavigationView {
            Group {
                if data.history.isEmpty {
                    ContentUnavailable(icon: "clock", title: "No history",
                                       message: "Pages you visit will appear here.")
                } else {
                    List(data.history) { entry in
                        Button { onOpen(entry.url) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.title.isEmpty ? entry.url : entry.title)
                                    .font(.subheadline.weight(.medium)).lineLimit(1)
                                Text(entry.url).font(.caption).foregroundColor(.secondary).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("History")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear") { data.clearHistory() }.disabled(data.history.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

struct PasswordsView: View {
    @ObservedObject private var store = PasswordStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var revealed: Set<String> = []

    var body: some View {
        NavigationView {
            Group {
                if store.credentials.isEmpty {
                    ContentUnavailable(icon: "key", title: "No saved passwords",
                                       message: "When you sign in to a site, you'll be offered to save the login here.")
                } else {
                    List {
                        ForEach(store.credentials) { cred in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(cred.domain).font(.subheadline.weight(.semibold))
                                Text(cred.username.isEmpty ? "(no username)" : cred.username)
                                    .font(.caption).foregroundColor(.secondary)
                                HStack {
                                    Text(revealed.contains(cred.id) ? cred.password : "••••••••")
                                        .font(.caption.monospaced())
                                    Spacer()
                                    Button(revealed.contains(cred.id) ? "Hide" : "Show") {
                                        if revealed.contains(cred.id) { revealed.remove(cred.id) }
                                        else { revealed.insert(cred.id) }
                                    }
                                    .font(.caption)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .onDelete { $0.forEach { store.delete(store.credentials[$0]) } }
                    }
                }
            }
            .navigationTitle("Passwords")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct MediaListView: View {
    let items: [DetectedMedia]
    let onPlay: (URL) -> Void
    let onDownload: (DetectedMedia) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            Group {
                if items.isEmpty {
                    ContentUnavailable(icon: "film", title: "No videos found",
                                       message: "Start playing a video and it will show up here.")
                } else {
                    List(items) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.filename).font(.subheadline.weight(.medium)).lineLimit(1)
                            Text(item.url).font(.caption2).foregroundColor(.secondary).lineLimit(1)
                            HStack(spacing: 12) {
                                Button {
                                    if let url = URL(string: item.url) { onPlay(url) }
                                } label: { Label("Play", systemImage: "play.circle") }
                                Button { onDownload(item) } label: {
                                    Label(item.isHLS ? "Stream only" : "Download", systemImage: "arrow.down.circle")
                                }
                                .disabled(item.isHLS)
                            }
                            .font(.footnote)
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Videos on page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// Simple empty-state placeholder (works on iOS 15, unlike `ContentUnavailableView`).
struct ContentUnavailable: View {
    let icon: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 48)).foregroundColor(.secondary)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundColor(.secondary)
                .multilineTextAlignment(.center).padding(.horizontal, 40)
        }
    }
}
