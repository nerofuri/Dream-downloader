import Foundation
import Combine

/// The download engine. Handles queueing, IDM-style multi-connection
/// (segmented) transfers, pause/resume via URLSession resume data, progress
/// aggregation, and reassembly of segments into the final file.
///
/// Threading model: all mutable state (`downloads`, the task lookup tables)
/// is touched only on the main queue. URLSession delegate callbacks arrive on
/// a private background queue; each one does the minimum synchronous work that
/// must happen there (moving the just-finished temp file) and then hops to
/// main for any state mutation.
final class DownloadManager: NSObject, ObservableObject {
    static let shared = DownloadManager()

    @Published private(set) var downloads: [DownloadItem] = []

    private var settings: SettingsStore { SettingsStore.shared }
    private var segmentThresholdBytes: Int64 { Int64(settings.segmentThresholdMB) * 1024 * 1024 }

    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.default
        // High per-host connection ceiling so many segments can run at once —
        // this parallelism is what makes IDM-style downloads fast.
        config.httpMaximumConnectionsPerHost = 32
        config.waitsForConnectivity = true
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.networkServiceType = .responsiveData
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 60 * 60 * 24
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    /// segmentKey -> active task
    private var segmentTasks: [String: URLSessionDownloadTask] = [:]
    /// task identifier -> owning (item, segment index)
    private var taskLookup: [Int: (itemID: UUID, segIndex: Int)] = [:]

    /// Speed sampling per item.
    private var speedSampleBytes: [UUID: Int64] = [:]
    private var speedSampleTime: [UUID: Date] = [:]

    private var saveDebounce: DispatchWorkItem?

    override init() {
        super.init()
        restore()
    }

    // MARK: - Public API

    /// Adds a URL to the queue and begins downloading (subject to the
    /// concurrency limit). Returns the created item.
    @discardableResult
    func add(url: URL, suggestedName: String? = nil, cookieHeader: String? = nil) -> DownloadItem {
        let name = suggestedName ?? Self.fileName(from: url)
        let item = DownloadItem(url: url, fileName: name, cookieHeader: cookieHeader)
        downloads.insert(item, at: 0)
        persistSoon()
        startIfPossible()
        return item
    }

    func pause(_ item: DownloadItem) {
        guard item.status == .downloading || item.status == .queued else { return }
        item.status = .paused
        item.speed = 0
        for seg in item.segments where !seg.isFinished {
            let key = segmentKey(item.id, seg.index)
            if let task = segmentTasks[key] {
                task.cancel(byProducingResumeData: { [weak self] data in
                    DispatchQueue.main.async {
                        seg.resumeData = data
                        self?.persistSoon()
                    }
                })
                taskLookup[task.taskIdentifier] = nil
                segmentTasks[key] = nil
            }
        }
        persistSoon()
        startIfPossible()
    }

    func resume(_ item: DownloadItem) {
        guard item.status == .paused || item.status == .failed else { return }
        item.status = .queued
        item.errorMessage = nil
        persistSoon()
        startIfPossible()
    }

    func cancel(_ item: DownloadItem) {
        for seg in item.segments {
            let key = segmentKey(item.id, seg.index)
            if let task = segmentTasks[key] {
                task.cancel()
                taskLookup[task.taskIdentifier] = nil
                segmentTasks[key] = nil
            }
        }
        item.status = .canceled
        item.speed = 0
        FileStore.clearTemp(for: item.id)
        persistSoon()
        startIfPossible()
    }

    func remove(_ item: DownloadItem) {
        cancel(item)
        FileStore.clearTemp(for: item.id)
        downloads.removeAll { $0.id == item.id }
        persistSoon()
    }

    func retry(_ item: DownloadItem) {
        item.segments = []
        item.downloadedBytes = 0
        item.errorMessage = nil
        item.status = .queued
        FileStore.clearTemp(for: item.id)
        persistSoon()
        startIfPossible()
    }

    func clearFinished() {
        for item in downloads where item.status == .completed || item.status == .canceled {
            FileStore.clearTemp(for: item.id)
        }
        downloads.removeAll { $0.status == .completed || $0.status == .canceled }
        persistSoon()
    }

    /// Final on-disk location for a completed download.
    func fileURL(for item: DownloadItem) -> URL {
        FileStore.downloadsDirectory.appendingPathComponent(item.fileName)
    }

    // MARK: - Queue scheduling

    private var activeCount: Int {
        downloads.filter { $0.status == .downloading }.count
    }

    private func startIfPossible() {
        while activeCount < max(1, settings.maxConcurrentDownloads) {
            guard let next = downloads.last(where: { $0.status == .queued }) else { break }
            begin(next)
        }
    }

    private func begin(_ item: DownloadItem) {
        item.status = .downloading
        item.errorMessage = nil
        speedSampleBytes[item.id] = item.downloadedBytes
        speedSampleTime[item.id] = Date()

        // Resume existing segments if we already have them (pause/resume path).
        if !item.segments.isEmpty {
            launchSegments(for: item)
            return
        }

        // Otherwise probe the server for size and range support, then plan.
        probe(url: item.url, cookieHeader: item.cookieHeader) { [weak self] length, acceptsRanges in
            DispatchQueue.main.async {
                guard let self, item.status == .downloading else { return }
                item.totalBytes = length ?? -1
                item.supportsRange = acceptsRanges
                item.segments = self.planSegments(totalBytes: item.totalBytes,
                                                  acceptsRanges: acceptsRanges)
                self.persistSoon()
                self.launchSegments(for: item)
            }
        }
    }

    /// Splits a file into segments based on size, range support and settings.
    private func planSegments(totalBytes: Int64, acceptsRanges: Bool) -> [DownloadSegment] {
        // Single stream when the server won't cooperate or the file is small.
        guard acceptsRanges, totalBytes > segmentThresholdBytes else {
            return [DownloadSegment(index: 0, start: 0, end: totalBytes > 0 ? totalBytes - 1 : -1)]
        }
        let count = max(1, min(settings.connectionsPerFile, 32))
        let chunk = totalBytes / Int64(count)
        var segments: [DownloadSegment] = []
        var start: Int64 = 0
        for i in 0..<count {
            let end = (i == count - 1) ? totalBytes - 1 : (start + chunk - 1)
            segments.append(DownloadSegment(index: i, start: start, end: end))
            start = end + 1
        }
        return segments
    }

    private func launchSegments(for item: DownloadItem) {
        var launched = false
        for seg in item.segments where !seg.isFinished {
            launched = true
            let key = segmentKey(item.id, seg.index)
            if segmentTasks[key] != nil { continue } // already running

            let task: URLSessionDownloadTask
            if let data = seg.resumeData {
                task = session.downloadTask(withResumeData: data)
                seg.resumeData = nil
            } else {
                seg.downloaded = 0
                task = session.downloadTask(with: request(for: item, segment: seg))
            }
            segmentTasks[key] = task
            taskLookup[task.taskIdentifier] = (item.id, seg.index)
            task.resume()
        }
        if !launched {
            // Everything was already finished — go straight to assembly.
            assemble(item)
        }
    }

    private func request(for item: DownloadItem, segment: DownloadSegment) -> URLRequest {
        var req = URLRequest(url: item.url)
        req.timeoutInterval = 60
        if let cookie = item.cookieHeader {
            req.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        if segment.end >= 0 && item.supportsRange {
            req.setValue("bytes=\(segment.start)-\(segment.end)", forHTTPHeaderField: "Range")
        }
        return req
    }

    // MARK: - Server probe

    /// Issues a lightweight ranged GET to learn the content length and whether
    /// the server honours range requests, without downloading the body.
    private func probe(url: URL, cookieHeader: String?,
                       completion: @escaping (_ length: Int64?, _ acceptsRanges: Bool) -> Void) {
        var req = URLRequest(url: url)
        req.timeoutInterval = 30
        req.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        if let cookie = cookieHeader { req.setValue(cookie, forHTTPHeaderField: "Cookie") }

        let task = session.dataTask(with: req) { _, response, _ in
            guard let http = response as? HTTPURLResponse else {
                completion(nil, false); return
            }
            // A 206 to our test range is the only reliable proof the server
            // honours ranges. Content-Range carries the full length.
            if http.statusCode == 206,
               let range = http.value(forHTTPHeaderField: "Content-Range"),
               let total = range.split(separator: "/").last.flatMap({ Int64($0) }) {
                completion(total, true)
                return
            }
            // Anything else (typically 200 with the whole body) means the server
            // ignored our range — download on a single connection, like Chrome.
            let len = http.expectedContentLength
            completion(len > 0 ? len : nil, false)
        }
        task.resume()
    }

    // MARK: - Assembly

    /// Concatenates finished segment files (in order) into the final file.
    private func assemble(_ item: DownloadItem) {
        let dest = FileStore.uniqueDestination(fileName: item.fileName)
        let fm = FileManager.default
        fm.createFile(atPath: dest.path, contents: nil)

        do {
            let handle = try FileHandle(forWritingTo: dest)
            defer { try? handle.close() }
            for seg in item.segments.sorted(by: { $0.index < $1.index }) {
                let segURL = FileStore.segmentFile(itemID: item.id, segmentIndex: seg.index)
                guard let data = try? Data(contentsOf: segURL, options: .mappedIfSafe) else {
                    throw NSError(domain: "DreamDownloader", code: 2,
                                  userInfo: [NSLocalizedDescriptionKey: "Missing segment \(seg.index)"])
                }
                try handle.write(contentsOf: data)
            }
            item.fileName = dest.lastPathComponent
            item.status = .completed
            item.speed = 0
            item.downloadedBytes = item.totalBytes > 0 ? item.totalBytes : item.downloadedBytes
            FileStore.clearTemp(for: item.id)
        } catch {
            item.status = .failed
            item.errorMessage = "Could not assemble file: \(error.localizedDescription)"
        }
        persistSoon()
        startIfPossible()
    }

    // MARK: - Helpers

    private func segmentKey(_ itemID: UUID, _ index: Int) -> String {
        "\(itemID.uuidString)#\(index)"
    }

    /// Restarts a download as a single, non-ranged connection. Used when a
    /// server ignores range requests — recovers automatically instead of
    /// failing, so the file still downloads (the way a normal browser would).
    private func fallbackToSingleConnection(_ item: DownloadItem) {
        FileStore.clearTemp(for: item.id)
        item.supportsRange = false
        item.downloadedBytes = 0
        item.speed = 0
        item.segments = [DownloadSegment(index: 0,
                                         start: 0,
                                         end: item.totalBytes > 0 ? item.totalBytes - 1 : -1)]
        speedSampleBytes[item.id] = 0
        speedSampleTime[item.id] = Date()
        persistSoon()
        launchSegments(for: item)
    }

    /// Cancels and forgets every in-flight task for an item. Used on failure so
    /// no sibling segment keeps running (which would otherwise block a later
    /// retry from re-launching that segment index).
    private func teardownTasks(for item: DownloadItem) {
        for seg in item.segments {
            let key = segmentKey(item.id, seg.index)
            if let task = segmentTasks[key] {
                task.cancel()
                taskLookup[task.taskIdentifier] = nil
                segmentTasks[key] = nil
            }
        }
    }

    private func item(for id: UUID) -> DownloadItem? {
        downloads.first { $0.id == id }
    }

    static func fileName(from url: URL) -> String {
        let last = url.lastPathComponent
        if !last.isEmpty && last != "/" {
            return last.removingPercentEncoding ?? last
        }
        return "download-\(Int(Date().timeIntervalSince1970))"
    }

    private func updateSpeed(for item: DownloadItem) {
        let now = Date()
        guard let lastTime = speedSampleTime[item.id],
              let lastBytes = speedSampleBytes[item.id] else {
            speedSampleTime[item.id] = now
            speedSampleBytes[item.id] = item.downloadedBytes
            return
        }
        let dt = now.timeIntervalSince(lastTime)
        guard dt >= 0.5 else { return }
        let db = Double(item.downloadedBytes - lastBytes)
        item.speed = max(0, db / dt)
        speedSampleTime[item.id] = now
        speedSampleBytes[item.id] = item.downloadedBytes
    }

    // MARK: - Persistence

    private func persistSoon() {
        saveDebounce?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            FileStore.saveSnapshots(self.downloads.map { $0.snapshot })
        }
        saveDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    private func restore() {
        let snapshots = FileStore.loadSnapshots()
        downloads = snapshots.map { DownloadItem(snapshot: $0) }
    }
}

// MARK: - URLSessionDownloadDelegate

extension DownloadManager: URLSessionDownloadDelegate {
    /// A segment finished. Move its temp file synchronously (the URL is only
    /// valid during this call) before hopping to main to update state.
    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        // We must read `taskLookup` here but it is only mutated on main. Capture
        // by identifier and resolve on main; move the file now to a stable name
        // keyed by the task identifier so it survives the queue hop.
        let stableTemp = location.deletingLastPathComponent()
            .appendingPathComponent("dd-\(downloadTask.taskIdentifier).tmp")
        try? FileManager.default.removeItem(at: stableTemp)
        do {
            try FileManager.default.moveItem(at: location, to: stableTemp)
        } catch {
            NSLog("DreamDownloader: could not stage finished segment — \(error)")
            return
        }

        DispatchQueue.main.async { [weak self] in
            guard let self,
                  let ref = self.taskLookup[downloadTask.taskIdentifier],
                  let item = self.item(for: ref.itemID),
                  let seg = item.segments.first(where: { $0.index == ref.segIndex }) else {
                try? FileManager.default.removeItem(at: stableTemp)
                return
            }
            // Guard against servers that advertise range support but ignore
            // the Range header (returning 200 + the whole body). Concatenating
            // such responses would corrupt the file, so transparently restart
            // the whole download on a single connection — just like Chrome.
            if item.segments.count > 1,
               let http = downloadTask.response as? HTTPURLResponse,
               http.statusCode != 206 {
                self.segmentTasks[self.segmentKey(item.id, seg.index)] = nil
                self.taskLookup[downloadTask.taskIdentifier] = nil
                try? FileManager.default.removeItem(at: stableTemp)
                self.teardownTasks(for: item)
                self.fallbackToSingleConnection(item)
                return
            }

            let segURL = FileStore.segmentFile(itemID: item.id, segmentIndex: seg.index)
            try? FileManager.default.removeItem(at: segURL)
            do {
                try FileManager.default.moveItem(at: stableTemp, to: segURL)
                seg.isFinished = true
                if let len = seg.expectedLength { seg.downloaded = len }
            } catch {
                item.status = .failed
                item.errorMessage = "Failed to save segment: \(error.localizedDescription)"
            }

            let key = self.segmentKey(item.id, seg.index)
            self.segmentTasks[key] = nil
            self.taskLookup[downloadTask.taskIdentifier] = nil

            if item.status == .failed { self.teardownTasks(for: item) }

            // When every segment is done, assemble the final file.
            if item.status == .downloading,
               item.segments.allSatisfy({ $0.isFinished }) {
                self.assemble(item)
            }
        }
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        DispatchQueue.main.async { [weak self] in
            guard let self,
                  let ref = self.taskLookup[downloadTask.taskIdentifier],
                  let item = self.item(for: ref.itemID),
                  let seg = item.segments.first(where: { $0.index == ref.segIndex }) else { return }

            // `totalBytesWritten` already includes bytes carried over by a
            // resumed transfer, so it is the authoritative per-segment total.
            seg.downloaded = totalBytesWritten

            // For a single unbounded stream we can learn the size here.
            if item.totalBytes < 0, totalBytesExpectedToWrite > 0, item.segments.count == 1 {
                item.totalBytes = totalBytesExpectedToWrite
            }

            item.downloadedBytes = item.segments.reduce(0) { $0 + $1.downloaded }
            self.updateSpeed(for: item)
        }
    }

    func urlSession(_ session: URLSession,
                    task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        guard let error = error else { return } // success handled in didFinishDownloadingTo
        let nsError = error as NSError

        DispatchQueue.main.async { [weak self] in
            guard let self,
                  let ref = self.taskLookup[task.taskIdentifier],
                  let item = self.item(for: ref.itemID) else { return }

            let key = self.segmentKey(item.id, ref.segIndex)
            self.segmentTasks[key] = nil
            self.taskLookup[task.taskIdentifier] = nil

            // Explicit cancellation (pause/cancel) — leave status as set by the
            // caller and capture resume data if the system produced any.
            if nsError.code == NSURLErrorCancelled {
                if let seg = item.segments.first(where: { $0.index == ref.segIndex }),
                   let data = nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                    seg.resumeData = data
                }
                return
            }

            // Real failure — but only surface it if the item is still meant to
            // be running.
            if item.status == .downloading {
                if let seg = item.segments.first(where: { $0.index == ref.segIndex }),
                   let data = nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                    seg.resumeData = data
                }
                item.status = .failed
                item.speed = 0
                item.errorMessage = error.localizedDescription
                self.teardownTasks(for: item)
                self.persistSoon()
                self.startIfPossible()
            }
        }
    }
}
