import Foundation
import Combine

/// Lifecycle state of a download.
enum DownloadStatus: String, Codable {
    case queued
    case downloading
    case paused
    case completed
    case failed
    case canceled

    var isActive: Bool { self == .downloading }
    var isTerminal: Bool { self == .completed || self == .canceled }
}

/// One byte-range slice of a download. IDM-style multi-connection downloads
/// split a file into several of these and fetch them concurrently.
final class DownloadSegment: Codable, Identifiable {
    let index: Int
    let start: Int64
    /// Inclusive end offset. `-1` means "unknown length / stream to EOF"
    /// (used when the server does not support range requests).
    let end: Int64
    var downloaded: Int64
    var isFinished: Bool
    /// Opaque resume token produced by `cancel(byProducingResumeData:)`.
    var resumeData: Data?

    init(index: Int, start: Int64, end: Int64) {
        self.index = index
        self.start = start
        self.end = end
        self.downloaded = 0
        self.isFinished = false
        self.resumeData = nil
    }

    /// Expected number of bytes for a bounded segment, or `nil` when the
    /// length is unknown.
    var expectedLength: Int64? {
        end >= 0 ? (end - start + 1) : nil
    }
}

/// A single file the user has asked to download. This is the observable unit
/// the UI binds to; a `Snapshot` is persisted to disk so downloads survive
/// app relaunches.
final class DownloadItem: ObservableObject, Identifiable {
    let id: UUID
    let url: URL
    let createdAt: Date

    @Published var fileName: String
    /// Total size in bytes, or `-1` when unknown.
    @Published var totalBytes: Int64
    @Published var downloadedBytes: Int64
    @Published var status: DownloadStatus
    @Published var segments: [DownloadSegment]
    /// Instantaneous transfer rate in bytes/second.
    @Published var speed: Double
    @Published var errorMessage: String?

    /// Whether the origin server advertised `Accept-Ranges: bytes`.
    var supportsRange: Bool
    /// Cookie header captured from the in-app browser session, if any.
    var cookieHeader: String?

    init(id: UUID = UUID(),
         url: URL,
         fileName: String,
         totalBytes: Int64 = -1,
         supportsRange: Bool = false,
         cookieHeader: String? = nil) {
        self.id = id
        self.url = url
        self.createdAt = Date()
        self.fileName = fileName
        self.totalBytes = totalBytes
        self.downloadedBytes = 0
        self.status = .queued
        self.segments = []
        self.speed = 0
        self.errorMessage = nil
        self.supportsRange = supportsRange
        self.cookieHeader = cookieHeader
    }

    /// Fraction complete in `0...1`, or `0` when the size is unknown.
    var progress: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, Double(downloadedBytes) / Double(totalBytes))
    }

    /// Estimated seconds remaining, or `nil` when it cannot be computed.
    var eta: TimeInterval? {
        guard totalBytes > 0, speed > 1 else { return nil }
        let remaining = Double(totalBytes - downloadedBytes)
        guard remaining > 0 else { return 0 }
        return remaining / speed
    }

    // MARK: Persistence

    /// Codable, task-free representation stored on disk.
    struct Snapshot: Codable {
        let id: UUID
        let url: URL
        let createdAt: Date
        let fileName: String
        let totalBytes: Int64
        let downloadedBytes: Int64
        let status: DownloadStatus
        let segments: [DownloadSegment]
        let supportsRange: Bool
        let cookieHeader: String?
    }

    var snapshot: Snapshot {
        Snapshot(id: id,
                 url: url,
                 createdAt: createdAt,
                 fileName: fileName,
                 totalBytes: totalBytes,
                 downloadedBytes: downloadedBytes,
                 // In-flight downloads are persisted as paused so they can be
                 // resumed manually after a relaunch.
                 status: status == .downloading || status == .queued ? .paused : status,
                 segments: segments,
                 supportsRange: supportsRange,
                 cookieHeader: cookieHeader)
    }

    convenience init(snapshot s: Snapshot) {
        self.init(id: s.id,
                  url: s.url,
                  fileName: s.fileName,
                  totalBytes: s.totalBytes,
                  supportsRange: s.supportsRange,
                  cookieHeader: s.cookieHeader)
        self.downloadedBytes = s.downloadedBytes
        self.status = s.status
        self.segments = s.segments
    }
}
