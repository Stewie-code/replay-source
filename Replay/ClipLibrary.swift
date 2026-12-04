import AVFoundation
import Foundation

struct ClipLibrary {
    let root: URL

    init(root: URL = URL.applicationSupportDirectory.appending(path: "Replay/Clips", directoryHint: .isDirectory)) {
        self.root = root
    }

    func prepare() throws {
        try createPrivateDirectory(at: root)

        let manager = FileManager.default
        let folders = try manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        for folder in folders {
            if folder.lastPathComponent.hasPrefix(".draft-") {
                try manager.removeItem(at: folder)
            } else if folder.lastPathComponent.hasPrefix(".deleted-") {
                try? manager.removeItem(at: folder)
            }
        }
    }

    func list() throws -> [ReplayClip] {
        let manager = FileManager.default
        let folders = try manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        return folders.compactMap { folder in
            guard let id = UUID(uuidString: folder.lastPathComponent),
                  let data = try? Data(contentsOf: folder.appending(path: "clip.json")),
                  let record = try? JSONDecoder().decode(Record.self, from: data) else { return nil }
            let movie = folder.appending(path: record.fileName)
            guard manager.fileExists(atPath: movie.path) else { return nil }
            return ReplayClip(id: id, createdAt: record.createdAt, duration: record.duration, url: movie)
        }
        .sorted { $0.createdAt > $1.createdAt }
    }

    @MainActor
    func save(at date: Date, render: (URL) async throws -> Void) async throws -> ReplayClip {
        try createPrivateDirectory(at: root)
        let manager = FileManager.default
        let id = UUID()
        let draft = root.appending(path: ".draft-\(id.uuidString)", directoryHint: .isDirectory)
        let final = root.appending(path: id.uuidString, directoryHint: .isDirectory)
        try createPrivateDirectory(at: draft)
        defer { try? manager.removeItem(at: draft) }

        let timestamp = date.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false))
            .replacingOccurrences(of: ":", with: "-")
        let fileName = "Replay-\(timestamp).mp4"
        let movie = draft.appending(path: fileName)
        try await render(movie)

        let asset = AVURLAsset(url: movie)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0,
              try await !asset.loadTracks(withMediaType: .video).isEmpty else {
            throw ReplayError.emptyClip
        }
        let record = Record(createdAt: date, duration: duration, fileName: fileName)
        try JSONEncoder().encode(record).write(to: draft.appending(path: "clip.json"), options: .atomic)
        try manager.moveItem(at: draft, to: final)
        return ReplayClip(id: id, createdAt: date, duration: duration, url: final.appending(path: fileName))
    }

    func delete(_ clip: ReplayClip) throws {
        let manager = FileManager.default
        let folder = root.appending(path: clip.id.uuidString, directoryHint: .isDirectory)
        let discarded = root.appending(path: ".deleted-\(UUID().uuidString)", directoryHint: .isDirectory)
        do {
            try manager.moveItem(at: folder, to: discarded)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return
        }

        // A same-directory move removes the entire clip from the library before cleanup.
        try? manager.removeItem(at: discarded)
    }

    private func createPrivateDirectory(at url: URL) throws {
        var attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        #if os(iOS)
        attributes[.protectionKey] = FileProtectionType.completeUntilFirstUserAuthentication
        #endif
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: attributes)
        var location = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try location.setResourceValues(values)
    }

    private struct Record: Codable {
        let createdAt: Date
        let duration: TimeInterval
        let fileName: String
    }
}
