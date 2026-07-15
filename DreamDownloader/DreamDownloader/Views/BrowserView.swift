import SwiftUI
import WebKit

/// Built-in browser: address bar, navigation, an overflow menu (bookmarks,
/// history, passwords, desktop/private mode), automatic download capture,
/// on-page video detection, and password autofill/save.
struct BrowserView: View {
    @StateObject private var model = BrowserModel()
    @EnvironmentObject private var settings: SettingsStore
    @ObservedObject private var browserData = BrowserData.shared

    @State private var addressText = ""
    @State private var toast: String?
    @FocusState private var addressFocused: Bool

    @State private var showBookmarks = false
    @State private var showHistory = false
    @State private var showPasswords = false
    @State private var showMedia = false
    @State private var playerURL: IdentifiedURL?
    @State private var showShare = false

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                addressBar
                if model.isLoading {
                    ProgressView(value: model.progress)
                        .progressViewStyle(.linear)
                        .frame(height: 2)
                        .tint(.accentColor)
                }
                WebView(model: model)
                    .id(recreateToken)
                    .ignoresSafeArea(.keyboard)
                bottomBar
            }
            .navigationBarHidden(true)
            .onAppear {
                if addressText.isEmpty {
                    addressText = settings.homePage
                    load(settings.homePage)
                }
            }
            .overlay(alignment: .top) { toastView }
            .onReceive(NotificationCenter.default.publisher(for: .didStartBrowserDownload)) { note in
                showToast("Downloading \((note.object as? String) ?? "file")…")
            }
            .alert("Save password?", isPresented: passwordAlertBinding, presenting: model.pendingCredential) { cred in
                Button("Save") {
                    PasswordStore.shared.save(domain: cred.host, username: cred.username, password: cred.password)
                    showToast("Password saved")
                }
                Button("Not now", role: .cancel) {}
            } message: { cred in
                Text("Save your login for \(cred.host)?")
            }
            .sheet(isPresented: $showBookmarks) { BookmarksView { open($0) } }
            .sheet(isPresented: $showHistory) { HistoryView { open($0) } }
            .sheet(isPresented: $showPasswords) { PasswordsView() }
            .sheet(isPresented: $showMedia) {
                MediaListView(items: model.detectedMedia,
                              onPlay: { playerURL = IdentifiedURL(url: $0) },
                              onDownload: { downloadMedia($0) })
            }
            .fullScreenCover(item: $playerURL) { item in
                VideoPlayerView(url: item.url, title: item.url.lastPathComponent)
            }
            .sheet(isPresented: $showShare) {
                if let url = URL(string: model.urlString) { ShareSheet(items: [url]) }
            }
        }
        .navigationViewStyle(.stack)
    }

    /// Recreates the web view when a setting that only applies at creation time changes.
    private var recreateToken: String {
        "\(model.isPrivate)-\(settings.desktopMode)-\(settings.javaScriptEnabled)-\(settings.adBlockEnabled)"
    }

    private var passwordAlertBinding: Binding<Bool> {
        Binding(get: { model.pendingCredential != nil },
                set: { if !$0 { model.pendingCredential = nil } })
    }

    // MARK: Address bar

    private var addressBar: some View {
        HStack(spacing: 8) {
            Image(systemName: model.isPrivate ? "eyeglasses" : (model.urlString.hasPrefix("https") ? "lock.fill" : "globe"))
                .font(.footnote)
                .foregroundColor(model.isPrivate ? .purple : .secondary)
            TextField("Search or enter address", text: $addressText)
                .textFieldStyle(.plain)
                .padding(.vertical, 8).padding(.horizontal, 12)
                .background(Color(.secondarySystemBackground))
                .clipShape(Capsule())
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($addressFocused)
                .submitLabel(.go)
                .onSubmit { load(addressText); addressFocused = false }
            Button {
                model.go(model.isLoading ? .stop : .reload)
            } label: {
                Image(systemName: model.isLoading ? "xmark" : "arrow.clockwise")
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack {
            Button { model.go(.goBack) } label: { Image(systemName: "chevron.left") }
                .disabled(!model.canGoBack)
            Spacer()
            Button { model.go(.goForward) } label: { Image(systemName: "chevron.right") }
                .disabled(!model.canGoForward)
            Spacer()
            Button { showMedia = true } label: {
                Image(systemName: "arrow.down.square")
                    .overlay(alignment: .topTrailing) {
                        if !model.detectedMedia.isEmpty {
                            Text("\(model.detectedMedia.count)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .padding(4)
                                .background(Circle().fill(Color.red))
                                .offset(x: 8, y: -8)
                        }
                    }
            }
            .disabled(model.detectedMedia.isEmpty)
            Spacer()
            Button { showBookmarks = true } label: { Image(systemName: "book") }
            Spacer()
            menu
        }
        .font(.title3)
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(.thinMaterial)
    }

    private var menu: some View {
        Menu {
            Button {
                browserData.toggleBookmark(title: model.pageTitle, url: model.urlString)
                showToast(browserData.isBookmarked(model.urlString) ? "Bookmarked" : "Removed bookmark")
            } label: {
                Label(browserData.isBookmarked(model.urlString) ? "Remove bookmark" : "Add bookmark",
                      systemImage: browserData.isBookmarked(model.urlString) ? "star.fill" : "star")
            }
            Button { showShare = true } label: { Label("Share", systemImage: "square.and.arrow.up") }

            Divider()

            Button { showBookmarks = true } label: { Label("Bookmarks", systemImage: "book") }
            Button { showHistory = true } label: { Label("History", systemImage: "clock") }
            Button { showPasswords = true } label: { Label("Passwords", systemImage: "key") }

            Divider()

            Toggle(isOn: $model.isPrivate) { Label("Private browsing", systemImage: "eyeglasses") }
            Toggle(isOn: $settings.desktopMode) { Label("Desktop site", systemImage: "desktopcomputer") }

            Button {
                load(settings.homePage)
            } label: { Label("Home", systemImage: "house") }

            Button(role: .destructive) { clearBrowsingData() } label: {
                Label("Clear browsing data", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    @ViewBuilder private var toastView: some View {
        if let toast {
            Text(toast)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Capsule().fill(Color.accentColor))
                .foregroundColor(.white)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    // MARK: Actions

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { withAnimation { toast = nil } }
    }

    private func open(_ urlString: String) {
        showBookmarks = false; showHistory = false
        addressText = urlString
        load(urlString)
    }

    private func load(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var target = trimmed
        let looksLikeURL = trimmed.contains(".") && !trimmed.contains(" ")
        if looksLikeURL {
            if !trimmed.hasPrefix("http://") && !trimmed.hasPrefix("https://") {
                target = "https://" + trimmed
            }
        } else {
            target = settings.searchEngine.searchURL(for: trimmed)
        }
        if let url = URL(string: target) {
            addressText = target
            model.go(.load(url))
        }
    }

    private func downloadMedia(_ media: DetectedMedia) {
        guard let url = URL(string: media.url) else { return }
        if media.isHLS {
            showToast("HLS streams can be played but not downloaded")
            return
        }
        DownloadManager.shared.add(url: url)
        showMedia = false
        showToast("Added video to downloads")
    }

    private func clearBrowsingData() {
        let store = WKWebsiteDataStore.default()
        store.fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { records in
            store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: records) {}
        }
        BrowserData.shared.clearHistory()
        showToast("Browsing data cleared")
    }
}

/// Wraps a URL so it can drive `.fullScreenCover(item:)`.
struct IdentifiedURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}
