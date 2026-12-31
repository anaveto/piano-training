import Foundation
import Observation

/// Recordings that the user added: a sound file, a video while it plays, or music in the room. The app wrote down their notes itself; the sound is not kept.
@MainActor @Observable
final class Recordings {
    static let shared = Recordings()

    struct Own: Codable, Identifiable, Hashable {
        let id: String
        /// Who plays, as the user calls it.
        var player: String
        /// The piece whose score it belongs to, or nothing: then it is learned from its own notes, under its title.
        let piece: String?
        let title: String, date: Date, seconds: Double
        /// The video on YouTube that was heard, and the second of it at which the notes begin.
        let video: String?, start: Double?

        var performance: Performance { Performance(added: id, piece: piece ?? title, player: player, seconds: seconds, style: piece == nil ? Recordings.style : nil, video: video, start: start) }
    }
    nonisolated static let style = "own", folder = URL.applicationSupportDirectory.appending(path: "recordings")

    private(set) var all: [Own] = []
    @ObservationIgnored private let folder: URL
    private var index: URL { folder.appending(path: "list.json") }

    init(_ folder: URL = Recordings.folder) {
        self.folder = folder
        all = (try? JSONDecoder().decode([Own].self, from: Data(contentsOf: index))) ?? []
    }

    func of(_ piece: String) -> [Performance] { all.filter { $0.piece == piece }.map(\.performance) }

    @discardableResult func add(_ strokes: [Stroke], player: String, piece: String?, title: String, video: String? = nil) throws -> Own {
        let begin = strokes.first?.on ?? 0, own = Own(id: "own-" + UUID().uuidString, player: player, piece: piece, title: title, date: .now, seconds: (strokes.map(\.off).max() ?? 0) - begin, video: video, start: video == nil ? nil : begin)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(strokes.map { [Double($0.key), (($0.on - begin) * 1000).rounded() / 1000, (($0.off - begin) * 1000).rounded() / 1000, Double($0.velocity)] }).write(to: Self.file(own.id, folder), options: .atomic)
        all.append(own)
        try save()
        log.notice("recording added: \(strokes.count) notes, \(Int(own.seconds)) s, \(piece ?? "without a score", privacy: .public)")
        return own
    }

    func delete(_ id: String) {
        all.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: Self.file(id, folder))
        do { try save() } catch { log.error("recordings not written: \(error, privacy: .public)") }
    }

    private func save() throws { try JSONEncoder().encode(all).write(to: index, options: .atomic) }

    nonisolated private static func file(_ id: String, _ folder: URL) -> URL { folder.appending(path: id + ".json") }
    nonisolated static func strokes(_ id: String, _ folder: URL = Recordings.folder) throws -> [Stroke] {
        try JSONDecoder().decode([[Double]].self, from: Data(contentsOf: file(id, folder))).map { Stroke(key: Int($0[0]), on: $0[1], off: $0[2], velocity: Int($0[3])) }
    }
}
