import SwiftUI
import UIKit

/// A single row in the downloads list, showing progress, speed, ETA, a live
/// multi-connection bar, and contextual actions.
struct DownloadRowView: View {
    @ObservedObject var item: DownloadItem
    let manager: DownloadManager
    var onPlay: ((URL) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                iconBadge
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.fileName)
                        .font(.subheadline.weight(.semibold))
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
                if item.segments.count > 1, item.totalBytes > 0 {
                    SegmentBar(segments: item.segments, total: item.totalBytes,
                               active: item.status == .downloading)
                        .frame(height: 6)
                } else {
                    GradientProgressBar(value: item.progress)
                }
                HStack {
                    if item.segments.count > 1 {
                        Label("\(item.segments.count) connections", systemImage: "bolt.horizontal.fill")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    if item.totalBytes > 0 {
                        Text("\(Int(item.progress * 100))%")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.gradientH)
                    }
                }
            }
        }
    }

    // MARK: Subviews

    private var iconBadge: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(badgeStyle)
                .frame(width: 42, height: 42)
                .shadow(color: usesGradient ? Theme.brandStart.opacity(0.35) : .clear, radius: 5, y: 2)
            Image(systemName: iconName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(badgeIconColor)
        }
    }

    private var usesGradient: Bool {
        switch item.status {
        case .completed, .downloading, .paused, .queued: return true
        case .failed, .canceled: return false
        }
    }

    private var badgeStyle: AnyShapeStyle {
        switch item.status {
        case .completed, .downloading, .paused, .queued: return AnyShapeStyle(Theme.gradient)
        case .failed: return AnyShapeStyle(Color.orange.opacity(0.18))
        case .canceled: return AnyShapeStyle(Color.secondary.opacity(0.18))
        }
    }

    private var badgeIconColor: Color {
        switch item.status {
        case .completed, .downloading, .paused, .queued: return .white
        case .failed: return .orange
        case .canceled: return .secondary
        }
    }

    @ViewBuilder private var actionButtons: some View {
        switch item.status {
        case .downloading:
            iconButton("pause.circle.fill") { manager.pause(item) }
        case .paused, .failed:
            iconButton("play.circle.fill") { manager.resume(item) }
        case .queued:
            ProgressView()
        case .completed:
            HStack(spacing: 14) {
                if isVideo, let onPlay {
                    iconButton("play.rectangle.fill") { onPlay(manager.fileURL(for: item)) }
                }
                iconButton("square.and.arrow.up") { share() }
            }
        case .canceled:
            iconButton("arrow.clockwise.circle") { manager.retry(item) }
        }
    }

    private func iconButton(_ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: name).font(.title2) }
            .buttonStyle(.plain)
            .foregroundColor(.accentColor)
    }

    // MARK: Derived values

    private var isVideo: Bool {
        let ext = (item.fileName as NSString).pathExtension.lowercased()
        return ["mp4", "mov", "m4v", "mkv", "avi", "flv", "wmv", "webm", "mp3", "m4a", "wav", "flac"].contains(ext)
    }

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
        case .completed: return isVideo ? "play.rectangle.fill" : "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .canceled: return "xmark.circle.fill"
        default: return fileIcon(for: item.fileName)
        }
    }

    private func fileIcon(for name: String) -> String {
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "mp4", "mov", "mkv", "avi", "webm", "m4v", "flv", "wmv": return "film"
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

/// A proportional multi-connection progress bar: one slice per segment, each
/// filling as its byte range downloads. Gives the classic IDM "several bars
/// filling at once" look.
struct SegmentBar: View {
    let segments: [DownloadSegment]
    let total: Int64
    let active: Bool

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 1.5) {
                ForEach(segments) { seg in
                    let weight = seg.expectedLength.map { Double($0) / Double(total) } ?? (1.0 / Double(segments.count))
                    let frac: Double = {
                        guard let len = seg.expectedLength, len > 0 else { return seg.isFinished ? 1 : 0 }
                        return min(1, Double(seg.downloaded) / Double(len))
                    }()
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule().fill(Theme.gradientH)
                            .frame(width: max(0, (geo.size.width * weight - 1.5) * frac))
                    }
                    .frame(width: max(2, geo.size.width * weight - 1.5))
                }
            }
        }
    }
}

extension UIApplication {
    var topViewController: UIViewController? {
        let scene = connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
