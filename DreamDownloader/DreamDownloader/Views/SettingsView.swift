import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        NavigationView {
            Form {
                Section {
                    Stepper(value: $settings.maxConcurrentDownloads, in: 1...8) {
                        infoRow("Simultaneous files", "\(settings.maxConcurrentDownloads)")
                    }
                    Stepper(value: $settings.connectionsPerFile, in: 1...16) {
                        infoRow("Connections per file", "\(settings.connectionsPerFile)")
                    }
                    Stepper(value: $settings.segmentThresholdMB, in: 1...100) {
                        infoRow("Split files above", "\(settings.segmentThresholdMB) MB")
                    }
                } header: {
                    Text("Downloads")
                } footer: {
                    Text("Multiple connections speed up large files by fetching several byte ranges at once, the way Internet Download Manager does. Servers that don't support ranges fall back to a single connection.")
                }

                Section {
                    TextField("Home page", text: $settings.homePage)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                } header: {
                    Text("Browser")
                }

                Section {
                    infoRow("Saved to", "On My iPhone › Dream Downloader")
                } header: {
                    Text("Files")
                } footer: {
                    Text("Finished downloads appear in the Files app under this app's folder, where you can move, share or open them.")
                }

                Section {
                    infoRow("Version", appVersion)
                } footer: {
                    Text("Dream Downloader — a multi-connection download manager with a built-in browser.")
                }
            }
            .navigationTitle("Settings")
        }
        .navigationViewStyle(.stack)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundColor(.secondary)
        }
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}
