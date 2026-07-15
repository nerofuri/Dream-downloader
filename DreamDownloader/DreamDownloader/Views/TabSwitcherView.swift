import SwiftUI
import UIKit

/// Chrome-style tab grid: thumbnail cards with close buttons, a Tabs/Incognito
/// segmented switch, and a "+" to open a new tab.
struct TabSwitcherView: View {
    @ObservedObject var tabs: BrowserTabsModel
    @Environment(\.dismiss) private var dismiss

    @State private var incognito = false

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    private var shownTabs: [BrowserTab] { tabs.tabs.filter { $0.isPrivate == incognito } }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $incognito) {
                Label("Tabs", systemImage: "square.on.square").tag(false)
                Label("Incognito", systemImage: "eyeglasses").tag(true)
            }
            .pickerStyle(.segmented)
            .padding()

            ScrollView {
                if shownTabs.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: incognito ? "eyeglasses" : "square.on.square")
                            .font(.system(size: 44)).foregroundColor(.secondary)
                        Text(incognito ? "No incognito tabs" : "No tabs")
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 80)
                } else {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(shownTabs) { tab in
                            TabCard(tab: tab,
                                    isActive: tab.id == tabs.activeID,
                                    onSelect: { tabs.switchTo(tab.id); dismiss() },
                                    onClose: { tabs.closeTab(tab) })
                        }
                    }
                    .padding(.horizontal)
                }
            }

            bottomBar
        }
        .background((incognito ? Color(.systemGray6) : Color(.systemBackground)).ignoresSafeArea())
    }

    private var bottomBar: some View {
        HStack {
            Button("Done") { dismiss() }
                .font(.body.weight(.semibold))
            Spacer()
            Button {
                tabs.newTab(isPrivate: incognito,
                            load: URL(string: SettingsStore.shared.homePage), activate: true)
                dismiss()
            } label: {
                Image(systemName: "plus").font(.title2)
            }
            Spacer()
            Text("\(shownTabs.count) tab\(shownTabs.count == 1 ? "" : "s")")
                .font(.footnote).foregroundColor(.secondary)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(.thinMaterial)
    }
}

private struct TabCard: View {
    @ObservedObject var tab: BrowserTab
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                thumbnail
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(isActive ? Color.accentColor : Color(.separator),
                                          lineWidth: isActive ? 2.5 : 0.5)
                    )
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundColor(.white)
                        .background(Circle().fill(Color.black.opacity(0.45)))
                }
                .padding(6)
            }
            .onTapGesture(perform: onSelect)

            Text(tab.title.isEmpty ? "New Tab" : tab.title)
                .font(.caption.weight(.medium))
                .lineLimit(1)
            Text(domain)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder private var thumbnail: some View {
        if let image = tab.snapshot {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            ZStack {
                Color(.secondarySystemBackground)
                Image(systemName: tab.isPrivate ? "eyeglasses" : "globe")
                    .font(.system(size: 34)).foregroundColor(.secondary)
            }
        }
    }

    private var domain: String {
        guard let host = URL(string: tab.urlString)?.host else { return tab.urlString }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
