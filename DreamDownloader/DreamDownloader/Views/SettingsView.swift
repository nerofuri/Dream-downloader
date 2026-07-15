import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var showPasswords = false

    var body: some View {
        NavigationView {
            Form {
                // MARK: Downloads
                Section {
                    Stepper(value: $settings.maxConcurrentDownloads, in: 1...8) {
                        infoRow("Simultaneous files", "\(settings.maxConcurrentDownloads)")
                    }
                    Stepper(value: $settings.connectionsPerFile, in: 1...32) {
                        infoRow("Connections per file", "\(settings.connectionsPerFile)")
                    }
                    Stepper(value: $settings.segmentThresholdMB, in: 1...100) {
                        infoRow("Split files above", "\(settings.segmentThresholdMB) MB")
                    }
                } header: {
                    Text("Downloads")
                } footer: {
                    Text("Speed comes from parallelism: each file is split into several byte ranges fetched at once over separate connections — exactly how Internet Download Manager works. More connections help most when a server limits the speed of a single connection. Servers without range support fall back to one connection automatically.")
                }

                // MARK: Browser
                Section {
                    Picker("Search engine", selection: $settings.searchEngineRaw) {
                        ForEach(SearchEngine.allCases) { engine in
                            Text(engine.title).tag(engine.rawValue)
                        }
                    }
                    TextField("Home page", text: $settings.homePage)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    Toggle("Ad blocker", isOn: $settings.adBlockEnabled)
                    Toggle("Block pop-ups", isOn: $settings.blockPopups)
                    Toggle("JavaScript", isOn: $settings.javaScriptEnabled)
                    Toggle("Request desktop sites", isOn: $settings.desktopMode)
                } header: {
                    Text("Browser")
                } footer: {
                    Text("The ad blocker uses native content-blocking rules to stop common ad and tracker requests and hide ad slots. Changes apply the next time a page loads.")
                }

                // MARK: Privacy
                Section {
                    Toggle("Offer to save passwords", isOn: $settings.savePasswordsEnabled)
                    Button { showPasswords = true } label: {
                        HStack {
                            Label("Saved passwords", systemImage: "key")
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote).foregroundColor(.secondary)
                        }
                    }
                    .tint(.primary)
                } header: {
                    Text("Passwords")
                } footer: {
                    Text("Logins are stored securely in the iOS Keychain and filled in automatically on matching sites.")
                }

                // MARK: Files
                Section {
                    infoRow("Saved to", "On My iPhone › Dream Downloader")
                } header: {
                    Text("Files")
                } footer: {
                    Text("Finished downloads appear in the Files app under this app's folder, and video files can be played in the built-in VLC-powered player.")
                }

                Section {
                    infoRow("Version", appVersion)
                } footer: {
                    Text("Dream Downloader — a multi-connection download manager with a built-in browser and video player.")
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showPasswords) { PasswordsView() }
        }
        .navigationViewStyle(.stack)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundColor(.secondary)
        }
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}
