import Foundation

/// Centralises the on-disk locations the app uses.
enum FileStore {
    private static let fm = FileManager.default

    /// User-visible destination for finished files (surfaces in the Files app
    /// because `UIFileSharingEnabled` / `LSSupportsOpeningDocumentsInPlace`
    /// are set).
    static var downloadsDirectory: URL {
        let base = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Downloads", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Scratch space for partially downloaded segment files.
    static func tempDirectory(for itemID: UUID) -> URL {
        let base = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base
            .appendingPathComponent("DreamDownloader", isDirectory: true)
            .appendingPathComponent(itemID.uuidString, isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func segmentFile(itemID: UUID, segmentIndex: Int) -> URL {
        tempDirectory(for: itemID).appendingPathComponent("seg_\(segmentIndex).part")
    }

    static func clearTemp(for itemID: UUID) {
        try? fm.removeItem(at: tempDirectory(for: itemID))
    }

    /// Returns a non-colliding destination URL, appending ` (1)`, ` (2)`… when
    /// a file of the same name already exists.
    static func uniqueDestination(fileName: String) -> URL {
        let dir = downloadsDirectory
        let ext = (fileName as NSString).pathExtension
        let stem = (fileName as NSString).deletingPathExtension
        var candidate = dir.appendingPathComponent(fileName)
        var counter = 1
        while fm.fileExists(atPath: candidate.path) {
            let newName = ext.isEmpty ? "\(stem) (\(counter))" : "\(stem) (\(counter)).\(ext)"
            candidate = dir.appendingPathComponent(newName)
            counter += 1
        }
        return candidate
    }

    // MARK: State persistence

    private static var stateURL: URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? fm.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("downloads.json")
    }

    static func saveSnapshots(_ snapshots: [DownloadItem.Snapshot]) {
        do {
            let data = try JSONEncoder().encode(snapshots)
            try data.write(to: stateURL, options: .atomic)
        } catch {
            NSLog("DreamDownloader: failed to save state — \(error)")
        }
    }

    static func loadSnapshots() -> [DownloadItem.Snapshot] {
        guard let data = try? Data(contentsOf: stateURL) else { return [] }
        return (try? JSONDecoder().decode([DownloadItem.Snapshot].self, from: data)) ?? []
    }
}
