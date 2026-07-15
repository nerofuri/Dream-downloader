import SwiftUI

/// Built-in browser tab: an address bar, navigation controls and the
/// `WebView`. Downloads triggered by page navigation are intercepted
/// automatically; the user can also force-download the current URL.
struct BrowserView: View {
    @StateObject private var model = BrowserModel()
    @EnvironmentObject private var settings: SettingsStore
    @State private var addressText: String = ""
    @State private var toast: String?
    @FocusState private var addressFocused: Bool

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                addressBar
                if model.isLoading {
                    ProgressView(value: model.progress)
                        .progressViewStyle(.linear)
                        .frame(height: 2)
                }
                WebView(model: model)
                    .ignoresSafeArea(.keyboard)
                toolbar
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
                let name = (note.object as? String) ?? "file"
                showToast("Downloading \(name)…")
            }
        }
        .navigationViewStyle(.stack)
    }

    private var addressBar: some View {
        HStack(spacing: 8) {
            Image(systemName: model.urlString.hasPrefix("https") ? "lock.fill" : "globe")
                .font(.footnote)
                .foregroundColor(.secondary)
            TextField("Search or enter address", text: $addressText)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($addressFocused)
                .submitLabel(.go)
                .onSubmit {
                    load(addressText)
                    addressFocused = false
                }
            Button {
                model.go(model.isLoading ? .stop : .reload)
            } label: {
                Image(systemName: model.isLoading ? "xmark" : "arrow.clockwise")
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    private var toolbar: some View {
        HStack {
            Button { model.go(.goBack) } label: { Image(systemName: "chevron.left") }
                .disabled(!model.canGoBack)
            Spacer()
            Button { model.go(.goForward) } label: { Image(systemName: "chevron.right") }
                .disabled(!model.canGoForward)
            Spacer()
            Button {
                forceDownloadCurrent()
            } label: {
                Image(systemName: "arrow.down.circle")
            }
            Spacer()
            Button {
                load(settings.homePage)
            } label: {
                Image(systemName: "house")
            }
        }
        .font(.title3)
        .padding(.horizontal, 28)
        .padding(.vertical, 10)
        .background(.thinMaterial)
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

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation { toast = nil }
        }
    }

    /// Interprets the address bar text as a URL or a web search.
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
            let query = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            target = "https://www.google.com/search?q=\(query)"
        }
        if let url = URL(string: target) {
            addressText = target
            model.go(.load(url))
        }
    }

    /// Downloads whatever the address bar currently points at.
    private func forceDownloadCurrent() {
        guard let url = URL(string: model.urlString) else { return }
        DownloadManager.shared.add(url: url)
        showToast("Added to downloads")
    }
}
