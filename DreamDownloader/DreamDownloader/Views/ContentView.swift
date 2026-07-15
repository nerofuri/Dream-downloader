import SwiftUI

struct ContentView: View {
    @ObservedObject private var manager = DownloadManager.shared

    var body: some View {
        TabView {
            DownloadsListView()
                .tabItem { Label("Downloads", systemImage: "arrow.down.circle") }
                .badge(activeCount)

            BrowserView()
                .tabItem { Label("Browser", systemImage: "globe") }

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(Theme.brandStart)
    }

    private var activeCount: Int {
        manager.downloads.filter { $0.status == .downloading || $0.status == .queued }.count
    }
}
