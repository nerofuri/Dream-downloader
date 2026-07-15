import SwiftUI
import UIKit

/// The Downloads tab: a live list of every download with a queue summary and
/// a manual "add URL" entry point.
struct DownloadsListView: View {
    @ObservedObject var manager = DownloadManager.shared
    @State private var showingAdd = false
    @State private var playerURL: IdentifiedURL?

    var body: some View {
        NavigationView {
            Group {
                if manager.downloads.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .navigationTitle("Downloads")
            .fullScreenCover(item: $playerURL) { item in
                VideoPlayerView(url: item.url, title: item.url.lastPathComponent)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Button(role: .destructive) {
                            manager.clearFinished()
                        } label: {
                            Label("Clear finished", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAdd) {
                AddDownloadView()
            }
        }
        .navigationViewStyle(.stack)
    }

    private var list: some View {
        List {
            ForEach(manager.downloads) { item in
                DownloadRowView(item: item, manager: manager,
                                onPlay: { playerURL = IdentifiedURL(url: $0) })
                    .cardBackground()
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            manager.remove(item)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        if item.status == .downloading || item.status == .paused || item.status == .queued {
                            Button {
                                manager.cancel(item)
                            } label: {
                                Label("Cancel", systemImage: "xmark")
                            }
                            .tint(.orange)
                        }
                    }
            }
        }
        .listStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Theme.gradient)
                    .frame(width: 96, height: 96)
                    .shadow(color: Theme.brandStart.opacity(0.4), radius: 16, y: 8)
                Image(systemName: "arrow.down.to.line")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundColor(.white)
            }
            Text("No downloads yet")
                .font(.title3.bold())
            Text("Tap ＋ to add a link, or browse the web and downloads start automatically.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 44)
            Button {
                showingAdd = true
            } label: {
                Label("Add Download", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 22).padding(.vertical, 12)
                    .background(Capsule().fill(Theme.gradient))
                    .foregroundColor(.white)
                    .shadow(color: Theme.brandStart.opacity(0.35), radius: 8, y: 4)
            }
            .padding(.top, 4)
        }
    }
}

/// Sheet for pasting a URL to download manually.
struct AddDownloadView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var urlText = ""
    @State private var fileName = ""

    var body: some View {
        NavigationView {
            Form {
                Section("Link") {
                    TextField("https://example.com/file.zip", text: $urlText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                }
                Section("File name (optional)") {
                    TextField("Leave blank to auto-detect", text: $fileName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section {
                    Button {
                        paste()
                    } label: {
                        Label("Paste from clipboard", systemImage: "doc.on.clipboard")
                    }
                }
            }
            .navigationTitle("Add Download")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Download") { start() }
                        .disabled(URL(string: urlText.trimmingCharacters(in: .whitespaces)) == nil)
                }
            }
            .onAppear(perform: prefillFromClipboard)
        }
    }

    private func prefillFromClipboard() {
        if urlText.isEmpty,
           let s = UIPasteboard.general.string,
           s.hasPrefix("http") {
            urlText = s
        }
    }

    private func paste() {
        if let s = UIPasteboard.general.string { urlText = s }
    }

    private func start() {
        let trimmed = urlText.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: trimmed) else { return }
        let name = fileName.trimmingCharacters(in: .whitespaces)
        DownloadManager.shared.add(url: url, suggestedName: name.isEmpty ? nil : name)
        dismiss()
    }
}
