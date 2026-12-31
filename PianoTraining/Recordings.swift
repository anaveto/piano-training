import Foundation
import Observation

/// Recordings that the user added: a sound file, a video on YouTube, or music in the room. The app wrote down their notes itself; the sound is not kept. A video that was only chosen has no notes yet.
@MainActor @Observable
final class Recordings {
    static var shared = Recordings()

    struct Own: Codable, Identifiable, Hashable {
        let id: String
        /// Who plays, as the user calls it.
        var player: String
        /// The piece whose score it belongs to, or nothing: then it is learned from its own notes, under its title.
        let piece: String?
        /// Without a score, the tune of the app's file beside whose recordings it stands: "jazz/Blue Monk".
        var tune: String?
        let title: String, date: Date
        /// 0 as long as its notes are not written down.
        var seconds: Double
        var hasNotes: Bool { seconds > 0 }
        /// The video on YouTube, and the second of it at which the piece begins.
        let video: String?
        var start: Double?

        /// Where it stands: at a piece, or among the recordings of a tune.
        var place: String { piece ?? tune ?? Performances.tune(Recordings.style, title) }
        var performance: Performance {
            let own = piece == nil ? place.split(separator: "/", maxSplits: 1).map(String.init) : []
            return Performance(added: id, piece: piece ?? own[1], player: player, seconds: seconds, style: own.first, video: video, start: start)
        }
    }
    nonisolated static let style = "own", folder = URL.applicationSupportDirectory.appending(path: "recordings")

    /// The video that an address names: "https://m.youtube.com/watch?v=…", "https://youtu.be/…".
    nonisolated static func video(at address: String) -> String? {
        guard let own = address.firstMatch(of: #/(?:youtu\.be\/|youtube(?:-nocookie)?\.com\/(?:watch\?(?:[^ ]*&)?v=|shorts\/|live\/|embed\/))([A-Za-z0-9_-]{11})(?![A-Za-z0-9_-])/#) else { return nil }
        return String(own.1)
    }

    private(set) var all: [Own] = []
    @ObservationIgnored private let folder: URL
    private var index: URL { folder.appending(path: "list.json") }

    init(_ folder: URL = Recordings.folder) {
        self.folder = folder
        all = (try? JSONDecoder().decode([Own].self, from: Data(contentsOf: index))) ?? []
    }

    func of(_ place: String) -> [Own] { all.filter { $0.place == place } }

    @discardableResult func add(_ strokes: [Stroke], player: String, piece: String?, title: String, video: String? = nil) throws -> Own {
        let begin = strokes.first?.on ?? 0, own = Own(id: "own-" + UUID().uuidString, player: player, piece: piece, title: title, date: .now, seconds: (strokes.map(\.off).max() ?? 0) - begin, video: video, start: video == nil ? nil : begin)
        try write(strokes, from: begin, own.id)
        all.append(own)
        try save()
        log.notice("recording added: \(strokes.count) notes, \(Int(own.seconds)) s, \(piece ?? "without a score", privacy: .public)")
        return own
    }

    /// A video that was chosen on YouTube, still without notes. `place`: the piece, or the tune where there is no score.
    @discardableResult func choose(_ video: String, player: String, title: String, place: String, hasScore: Bool, start: Double) throws -> Own {
        let own = Own(id: "own-" + UUID().uuidString, player: player, piece: hasScore ? place : nil, tune: hasScore ? nil : place, title: title, date: .now, seconds: 0, video: video, start: start)
        all.append(own)
        try save()
        log.notice("video chosen: \(video, privacy: .public) from \(Int(start)) s, \(place, privacy: .public)")
        return own
    }

    /// The notes of a chosen video, in its own seconds.
    func write(_ strokes: [Stroke], into id: String) throws {
        guard let index = all.firstIndex(where: { $0.id == id }), let begin = strokes.first?.on else { return }
        try write(strokes, from: begin, id)
        (all[index].seconds, all[index].start) = ((strokes.map(\.off).max() ?? begin) - begin, begin)
        try save()
        log.notice("notes of a chosen video: \(strokes.count), \(Int(self.all[index].seconds)) s")
    }

    /// Who plays, or where the piece begins in a video without notes.
    func change(_ id: String, player: String? = nil, start: Double? = nil) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        if let player, !player.isEmpty { all[index].player = player }
        if let start, !all[index].hasNotes { all[index].start = start }
        do { try save() } catch { log.error("recordings not written: \(error, privacy: .public)") }
    }

    func delete(_ id: String) {
        all.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: Self.file(id, folder))
        do { try save() } catch { log.error("recordings not written: \(error, privacy: .public)") }
    }

    private func save() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(all).write(to: index, options: .atomic)
    }
    private func write(_ strokes: [Stroke], from begin: Double, _ id: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(strokes.map { [Double($0.key), (($0.on - begin) * 1000).rounded() / 1000, (($0.off - begin) * 1000).rounded() / 1000, Double($0.velocity)] }).write(to: Self.file(id, folder), options: .atomic)
    }

    nonisolated private static func file(_ id: String, _ folder: URL) -> URL { folder.appending(path: id + ".json") }
    nonisolated func strokes(_ id: String) throws -> [Stroke] {
        try JSONDecoder().decode([[Double]].self, from: Data(contentsOf: Self.file(id, folder))).map { Stroke(key: Int($0[0]), on: $0[1], off: $0[2], velocity: Int($0[3])) }
    }
}
