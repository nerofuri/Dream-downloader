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
                        row("Simultaneous files", "square.stack.3d.up.fill",
                            gradient: Theme.gradient, value: "\(settings.maxConcurrentDownloads)")
                    }
                    Stepper(value: $settings.connectionsPerFile, in: 1...32) {
                        row("Connections per file", "bolt.horizontal.fill",
                            color: Color(hex: 0x3B82F6), value: "\(settings.connectionsPerFile)")
                    }
                    Stepper(value: $settings.segmentThresholdMB, in: 1...100) {
                        row("Split files above", "scissors",
                            color: Color(hex: 0x14B8A6), value: "\(settings.segmentThresholdMB) MB")
                    }
                } header: {
                    Text("Downloads")
                } footer: {
                    Text("Speed comes from parallelism: each file is split into several byte ranges fetched at once over separate connections — exactly how Internet Download Manager works. Servers without range support fall back to one connection automatically.")
                }

                // MARK: Browser
                Section {
                    HStack {
                        IconTile(system: "magnifyingglass", color: Color(hex: 0xEF4444))
                        Picker("Search engine", selection: $settings.searchEngineRaw) {
                            ForEach(SearchEngine.allCases) { Text($0.title).tag($0.rawValue) }
                        }
                        .pickerStyle(.menu)
                    }
                    HStack {
                        IconTile(system: "house.fill", color: Color(hex: 0x6366F1))
                        TextField("Home page", text: $settings.homePage)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                    }
                    Toggle(isOn: $settings.adBlockEnabled) {
                        row("Ad blocker", "shield.lefthalf.filled", color: Color(hex: 0x22C55E))
                    }
                    Toggle(isOn: $settings.blockPopups) {
                        row("Block pop-ups", "hand.raised.fill", color: Color(hex: 0xF97316))
                    }
                    Toggle(isOn: $settings.javaScriptEnabled) {
                        row("JavaScript", "curlybraces", color: Color(hex: 0xEAB308))
                    }
                    Toggle(isOn: $settings.desktopMode) {
                        row("Request desktop sites", "desktopcomputer", color: Color(hex: 0x64748B))
                    }
                } header: {
                    Text("Browser")
                } footer: {
                    Text("The ad blocker uses native content-blocking rules to stop common ad and tracker requests and hide ad slots. Changes apply the next time a page loads.")
                }

                // MARK: Privacy
                Section {
                    Toggle(isOn: $settings.savePasswordsEnabled) {
                        row("Offer to save passwords", "key.fill", color: Color(hex: 0x3B82F6))
                    }
                    Button {
                        showPasswords = true
                    } label: {
                        HStack {
                            row("Saved passwords", "lock.rectangle.stack.fill", gradient: Theme.gradient)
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
                    HStack {
                        IconTile(system: "folder.fill", color: Color(hex: 0x0EA5E9))
                        Text("Saved to")
                        Spacer()
                        Text("Files › Dream Downloader").foregroundColor(.secondary).font(.footnote)
                    }
                } header: {
                    Text("Files")
                } footer: {
                    Text("Finished downloads appear in the Files app under this app's folder, and video files play in the built-in VLC-powered player.")
                }

                Section {
                    HStack {
                        IconTile(system: "info.circle.fill", color: Color(hex: 0x64748B))
                        Text("Version")
                        Spacer()
                        Text(appVersion).foregroundColor(.secondary)
                    }
                } footer: {
                    Text("Dream Downloader — a multi-connection download manager with a built-in browser and video player.")
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showPasswords) { PasswordsView() }
        }
        .navigationViewStyle(.stack)
    }

    private func row(_ title: String, _ icon: String,
                     gradient: LinearGradient? = nil,
                     color: Color = Theme.brandStart,
                     value: String? = nil) -> some View {
        HStack(spacing: 12) {
            IconTile(system: icon, color: color, gradient: gradient)
            Text(title)
            if let value {
                Spacer()
                Text(value).foregroundColor(.secondary)
            }
        }
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}
