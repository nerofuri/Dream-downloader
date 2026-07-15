import SwiftUI
import UIKit

/// A single row in the downloads list, showing progress, speed, ETA and
/// contextual actions.
struct DownloadRowView: View {
    @ObservedObject var item: DownloadItem
    let manager: DownloadManager

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: iconName)
                    .foregroundColor(iconColor)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.fileName)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                actionButtons
            }

            if item.status == .downloading || item.status == .paused {
                ProgressView(value: item.progress)
                    .progressViewStyle(.linear)
                if item.segments.count > 1 {
                    Text("\(item.segments.count) connections")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: Subviews

    @ViewBuilder private var actionButtons: some View {
        switch item.status {
        case .downloading:
            iconButton("pause.circle.fill") { manager.pause(item) }
        case .paused, .failed:
            iconButton("play.circle.fill") { manager.resume(item) }
        case .queued:
            ProgressView()
        case .completed:
            iconButton("square.and.arrow.up") { share() }
        case .canceled:
            iconButton("arrow.clockwise.circle") { manager.retry(item) }
        }
    }

    private func iconButton(_ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.title2)
        }
        .buttonStyle(.plain)
        .foregroundColor(.accentColor)
    }

    // MARK: Derived display values

    private var subtitle: String {
        switch item.status {
        case .downloading:
            var parts = ["\(Format.bytes(item.downloadedBytes)) / \(Format.bytes(item.totalBytes))"]
            if item.speed > 0 { parts.append(Format.speed(item.speed)) }
            if let eta = item.eta { parts.append(Format.duration(eta) + " left") }
            return parts.joined(separator: " · ")
        case .paused:
            return "Paused · \(Format.bytes(item.downloadedBytes)) / \(Format.bytes(item.totalBytes))"
        case .queued:
            return "Queued"
        case .completed:
            return "Completed · \(Format.bytes(item.downloadedBytes))"
        case .failed:
            return "Failed · \(item.errorMessage ?? "Unknown error")"
        case .canceled:
            return "Canceled"
        }
    }

    private var iconName: String {
        switch item.status {
        case .completed: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .canceled: return "xmark.circle.fill"
        default: return fileIcon(for: item.fileName)
        }
    }

    private var iconColor: Color {
        switch item.status {
        case .completed: return .green
        case .failed: return .orange
        case .canceled: return .secondary
        default: return .accentColor
        }
    }

    private func fileIcon(for name: String) -> String {
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "mp4", "mov", "mkv", "avi", "webm": return "film"
        case "mp3", "wav", "aac", "flac", "m4a": return "music.note"
        case "jpg", "jpeg", "png", "gif", "heic", "webp": return "photo"
        case "pdf": return "doc.richtext"
        case "zip", "rar", "7z", "tar", "gz": return "doc.zipper"
        case "ipa", "apk": return "app.badge"
        default: return "doc"
        }
    }

    private func share() {
        let url = manager.fileURL(for: item)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let av = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        UIApplication.shared.topViewController?.present(av, animated: true)
    }
}

extension UIApplication {
    /// Finds the frontmost view controller for presenting share sheets.
    var topViewController: UIViewController? {
        let scene = connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
