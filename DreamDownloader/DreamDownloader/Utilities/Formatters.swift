import Foundation

/// Human-readable formatting helpers shared across the UI.
enum Format {
    private static let byteFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowsNonnumericFormatting = false
        return f
    }()

    /// e.g. `12.4 MB`. Returns `"—"` for negative/unknown sizes.
    static func bytes(_ value: Int64) -> String {
        guard value >= 0 else { return "—" }
        return byteFormatter.string(fromByteCount: value)
    }

    /// e.g. `1.2 MB/s`.
    static func speed(_ bytesPerSecond: Double) -> String {
        guard bytesPerSecond > 0 else { return "" }
        return byteFormatter.string(fromByteCount: Int64(bytesPerSecond)) + "/s"
    }

    /// e.g. `3m 5s`, `45s`, `1h 2m`.
    static func duration(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "" }
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return "\(h)h \(m)m" }
        if m > 0 { return "\(m)m \(s)s" }
        return "\(s)s"
    }
}
