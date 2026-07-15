import SwiftUI
import WebKit

/// Chrome-for-iPhone–style browser: a top omnibox, the web view, and a
/// five-button bottom toolbar (back, forward, share/downloads, tab switcher,
/// menu) with multi-tab and incognito support.
struct BrowserView: View {
    @StateObject private var tabs = BrowserTabsModel()
    @EnvironmentObject private var settings: SettingsStore
    @ObservedObject private var browserData = BrowserData.shared

    @State private var editing = false
    @State private var addressText = ""
    @State private var toast: String?

    @State private var showBookmarks = false
    @State private var showHistory = false
    @State private var showPasswords = false
    @State private var showMedia = false
    @State private var showShare = false
    @State private var showTabs = false
    @State private var playerURL: IdentifiedURL?

    private var isPrivate: Bool { tabs.activeTab?.isPrivate ?? false }

    var body: some View {
        ZStack {
            (isPrivate ? Color(.systemGray6) : Color(.systemBackground)).ignoresSafeArea()

            if let tab = tabs.activeTab {
                TabScreen(
                    tab: tab, tabs: tabs, isPrivate: isPrivate,
                    editing: $editing, addressText: $addressText,
                    onSubmit: { load(addressText) },
                    onMedia: { showMedia = true },
                    onShare: { showShare = true },
                    onTabs: { tab.takeSnapshot(); showTabs = true },
                    onNewTab: { tabs.newTab(isPrivate: isPrivate, load: url(settings.homePage), activate: true) },
                    onSavePassword: { cred in
                        PasswordStore.shared.save(domain: cred.host, username: cred.username, password: cred.password)
                        showToast("Password saved")
                    },
                    menu: { menu(for: tab) }
                )
                .onChange(of: tab.id) { _ in editing = false }
            }

            if let toast { ToastLabel(text: toast) }
        }
        .onAppear {
            if let tab = tabs.activeTab, tab.urlString.isEmpty { load(settings.homePage) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .didStartBrowserDownload)) { note in
            showToast("Downloading \((note.object as? String) ?? "file")…")
        }
        .sheet(isPresented: $showBookmarks) { BookmarksView { open($0) } }
        .sheet(isPresented: $showHistory) { HistoryView { open($0) } }
        .sheet(isPresented: $showPasswords) { PasswordsView() }
        .sheet(isPresented: $showMedia) {
            MediaListView(items: tabs.activeTab?.detectedMedia ?? [],
                          onPlay: { playerURL = IdentifiedURL(url: $0) },
                          onDownload: { downloadMedia($0) })
        }
        .sheet(isPresented: $showShare) {
            if let s = tabs.activeTab?.urlString, let url = URL(string: s) { ShareSheet(items: [url]) }
        }
        .fullScreenCover(isPresented: $showTabs) { TabSwitcherView(tabs: tabs) }
        .fullScreenCover(item: $playerURL) { item in
            VideoPlayerView(url: item.url, title: item.url.lastPathComponent)
        }
    }

    // MARK: Menu (Chrome-style overflow)

    @ViewBuilder private func menu(for tab: BrowserTab) -> some View {
        Button { tabs.newTab(isPrivate: false, load: url(settings.homePage), activate: true) } label: {
            Label("New Tab", systemImage: "plus.square")
        }
        Button { tabs.newTab(isPrivate: true, load: url(settings.homePage), activate: true) } label: {
            Label("New Incognito Tab", systemImage: "eyeglasses")
        }

        Divider()

        Button {
            browserData.toggleBookmark(title: tab.title, url: tab.urlString)
            showToast(browserData.isBookmarked(tab.urlString) ? "Bookmarked" : "Removed bookmark")
        } label: {
            Label(browserData.isBookmarked(tab.urlString) ? "Remove Bookmark" : "Add Bookmark",
                  systemImage: browserData.isBookmarked(tab.urlString) ? "star.fill" : "star")
        }
        Button { showBookmarks = true } label: { Label("Bookmarks", systemImage: "book") }
        Button { showHistory = true } label: { Label("History", systemImage: "clock.arrow.circlepath") }
        Button { showPasswords = true } label: { Label("Passwords", systemImage: "key") }
        Button { showShare = true } label: { Label("Share…", systemImage: "square.and.arrow.up") }

        Divider()

        Toggle(isOn: $settings.desktopMode) { Label("Request Desktop Site", systemImage: "desktopcomputer") }
        Button { load(settings.homePage) } label: { Label("Home", systemImage: "house") }
        Button(role: .destructive) { clearBrowsingData() } label: {
            Label("Clear Browsing Data", systemImage: "trash")
        }
    }

    // MARK: Actions

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { withAnimation { toast = nil } }
    }

    private func open(_ urlString: String) {
        showBookmarks = false; showHistory = false
        load(urlString)
    }

    private func url(_ text: String) -> URL? { URL(string: normalize(text)) }

    private func normalize(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let looksLikeURL = trimmed.contains(".") && !trimmed.contains(" ")
        if looksLikeURL {
            return (trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")) ? trimmed : "https://" + trimmed
        }
        return settings.searchEngine.searchURL(for: trimmed)
    }

    private func load(_ text: String) {
        let target = normalize(text)
        guard let u = URL(string: target), let tab = tabs.activeTab else { return }
        addressText = target
        editing = false
        tab.load(u)
    }

    private func downloadMedia(_ media: DetectedMedia) {
        guard let u = URL(string: media.url) else { return }
        if media.isHLS { showToast("HLS streams can be played but not downloaded"); return }
        DownloadManager.shared.add(url: u)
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

// MARK: - Tab screen (observes the active tab)

private struct TabScreen<MenuContent: View>: View {
    @ObservedObject var tab: BrowserTab
    @ObservedObject var tabs: BrowserTabsModel
    let isPrivate: Bool
    @Binding var editing: Bool
    @Binding var addressText: String
    let onSubmit: () -> Void
    let onMedia: () -> Void
    let onShare: () -> Void
    let onTabs: () -> Void
    let onNewTab: () -> Void
    let onSavePassword: (PendingCredential) -> Void
    @ViewBuilder let menu: () -> MenuContent

    var body: some View {
        VStack(spacing: 0) {
            OmniBox(tab: tab, isPrivate: isPrivate,
                    editing: $editing, addressText: $addressText,
                    onSubmit: onSubmit,
                    onReloadStop: { tab.isLoading ? tab.stop() : tab.reload() })
            TabStrip(tabs: tabs, onNew: onNewTab)
            ProgressBar(tab: tab)
            WebViewHost(tab: tab).id(tab.id)
            BottomToolbar(tab: tab, tabs: tabs, isPrivate: isPrivate,
                          onMedia: onMedia, onShare: onShare, onTabs: onTabs, menu: menu)
        }
        .alert("Save password?", isPresented: alertBinding, presenting: tab.pendingCredential) { cred in
            Button("Save") { onSavePassword(cred) }
            Button("Not now", role: .cancel) { tab.pendingCredential = nil }
        } message: { cred in
            Text("Save your login for \(cred.host)?")
        }
    }

    private var alertBinding: Binding<Bool> {
        Binding(get: { tab.pendingCredential != nil },
                set: { if !$0 { tab.pendingCredential = nil } })
    }
}

// MARK: - Omnibox

private struct OmniBox: View {
    @ObservedObject var tab: BrowserTab
    let isPrivate: Bool
    @Binding var editing: Bool
    @Binding var addressText: String
    let onSubmit: () -> Void
    let onReloadStop: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            if editing {
                Image(systemName: "magnifyingglass").font(.footnote).foregroundColor(.secondary)
                TextField("Search or type URL", text: $addressText)
                    .textFieldStyle(.plain)
                    .keyboardType(.webSearch)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .focused($focused)
                    .onSubmit { onSubmit(); focused = false }
                Button { addressText = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                }
            } else {
                Image(systemName: isPrivate ? "eyeglasses" : (tab.urlString.hasPrefix("https") ? "lock.fill" : "globe"))
                    .font(.footnote)
                    .foregroundColor(isPrivate ? .primary : .secondary)
                Spacer(minLength: 0)
                Text(displayDomain)
                    .font(.subheadline)
                    .lineLimit(1)
                    .foregroundColor(.primary)
                Spacer(minLength: 0)
                Button(action: onReloadStop) {
                    Image(systemName: tab.isLoading ? "xmark" : "arrow.clockwise")
                        .font(.footnote).foregroundColor(.secondary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Capsule().fill(Color(.secondarySystemBackground)))
        .contentShape(Capsule())
        .onTapGesture {
            guard !editing else { return }
            addressText = tab.urlString
            editing = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focused = true }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .onChange(of: focused) { f in if !f { editing = false } }
    }

    private var displayDomain: String {
        guard let host = URL(string: tab.urlString)?.host else {
            return tab.urlString.isEmpty ? "Search or type URL" : tab.urlString
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

private struct ProgressBar: View {
    @ObservedObject var tab: BrowserTab
    var body: some View {
        Group {
            if tab.isLoading {
                ProgressView(value: tab.progress)
                    .progressViewStyle(.linear)
                    .frame(height: 2)
                    .tint(.accentColor)
            } else {
                Color.clear.frame(height: 2)
            }
        }
    }
}

// MARK: - Bottom toolbar

private struct BottomToolbar<MenuContent: View>: View {
    @ObservedObject var tab: BrowserTab
    @ObservedObject var tabs: BrowserTabsModel
    let isPrivate: Bool
    let onMedia: () -> Void
    let onShare: () -> Void
    let onTabs: () -> Void
    @ViewBuilder let menu: () -> MenuContent

    var body: some View {
        HStack(spacing: 0) {
            toolbarButton("chevron.backward", enabled: tab.canGoBack) { tab.goBack() }
            Spacer(minLength: 0)
            toolbarButton("chevron.forward", enabled: tab.canGoForward) { tab.goForward() }
            Spacer(minLength: 0)
            if tab.detectedMedia.isEmpty {
                toolbarButton("square.and.arrow.up", enabled: true, action: onShare)
            } else {
                Button(action: onMedia) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.title3)
                        .overlay(alignment: .topTrailing) {
                            Text("\(tab.detectedMedia.count)")
                                .font(.system(size: 10, weight: .bold)).foregroundColor(.white)
                                .padding(4).background(Circle().fill(Color.red)).offset(x: 8, y: -8)
                        }
                        .frame(width: 46, height: 44)
                        .contentShape(Rectangle())
                }
            }
            Spacer(minLength: 0)
            Button(action: onTabs) {
                TabCountIcon(count: tabs.count)
                    .frame(width: 46, height: 44)
                    .contentShape(Rectangle())
            }
            Spacer(minLength: 0)
            // Larger hit area makes the overflow menu reliable to tap.
            Menu { menu() } label: {
                Image(systemName: "ellipsis")
                    .font(.title3)
                    .frame(width: 46, height: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(isPrivate ? Color(.systemGray5) : Color(.secondarySystemBackground))
    }

    private func toolbarButton(_ name: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.title3)
                .frame(width: 46, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .foregroundColor(enabled ? .accentColor : .secondary)
    }
}

// MARK: - Tab strip (multiple tabs visible in one screen)

private struct TabStrip: View {
    @ObservedObject var tabs: BrowserTabsModel
    let onNew: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tabs.tabs) { tab in
                    TabChip(tab: tab,
                            isActive: tab.id == tabs.activeID,
                            onSelect: { if tab.id != tabs.activeID { tabs.switchTo(tab.id) } },
                            onClose: { tabs.closeTab(tab) })
                }
                Button(action: onNew) {
                    Image(systemName: "plus")
                        .font(.body.weight(.medium))
                        .frame(width: 36, height: 30)
                        .background(Capsule().fill(Color(.secondarySystemBackground)))
                        .contentShape(Capsule())
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 5)
        }
    }
}

private struct TabChip: View {
    @ObservedObject var tab: BrowserTab
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: tab.isPrivate ? "eyeglasses" : "globe")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            Text(chipTitle)
                .font(.caption)
                .lineLimit(1)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.secondary)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .frame(maxWidth: 160)
        .background(
            Capsule().fill(Theme.gradientH).opacity(isActive ? 0.18 : 0)
                .background(Capsule().fill(Color(.secondarySystemBackground)))
        )
        .overlay(
            Capsule().strokeBorder(isActive ? Theme.gradientH : LinearGradient(colors: [.clear, .clear], startPoint: .leading, endPoint: .trailing), lineWidth: 1.5)
        )
        .contentShape(Capsule())
        .onTapGesture(perform: onSelect)
    }

    private var chipTitle: String {
        if !tab.title.isEmpty && tab.title != "New Tab" { return tab.title }
        if let host = URL(string: tab.urlString)?.host {
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }
        return "New Tab"
    }
}

/// The Chrome tab-count square with the number inside.
struct TabCountIcon: View {
    let count: Int
    var body: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .strokeBorder(Color.accentColor, lineWidth: 2)
            .frame(width: 24, height: 24)
            .overlay(
                Text("\(min(count, 99))")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.accentColor)
            )
    }
}

private struct ToastLabel: View {
    let text: String
    var body: some View {
        VStack {
            Text(text)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Capsule().fill(Color.accentColor))
                .foregroundColor(.white)
                .padding(.top, 8)
            Spacer()
        }
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

/// Wraps a URL so it can drive `.fullScreenCover(item:)`.
struct IdentifiedURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}
