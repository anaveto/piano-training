import Foundation

/// A pianist's playing of a piece, as notes, most of them with the video of it.
struct Performance: Decodable, Identifiable, Hashable {
    /// The piece in the shelf of scores that it belongs to, and its own name.
    let piece: String, id: String
    let player: String, year: Int?
    /// The video on YouTube, and the second of it at which the notes begin to count.
    let video: String?, start: Double?
    let seconds: Double
    /// Teachers and others whom the source does not name have no name of their own.
    let isNamed: Bool?
    /// "classical", "jazz" or "pop": a recording without a score, whose own notes take its place; `piece` is its tune.
    let style: String?
    /// The recording whose notes it plays too.
    let ground: String?
    /// False where the program that wrote the notes down did not hear when the pedal goes up: how long they sound says nothing.
    let pedal: Bool?
    /// The file that holds its notes, where one is not enough.
    fileprivate let part: Int?
    fileprivate let offset: Int, length: Int

    /// A recording that the user added; its notes stand in a file of its own.
    init(added id: String, piece: String, player: String, seconds: Double, style: String?, video: String?, start: Double?) {
        (self.piece, self.id, self.player, self.seconds, self.style, self.video, self.start) = (piece, id, player, seconds, style, video, start)
        (year, isNamed, ground, pedal, part, offset, length) = (nil, nil, nil, nil, nil, -1, 0)
    }
    var isAdded: Bool { offset < 0 }
    /// A video that was only chosen has none: it is watched and played after.
    var hasNotes: Bool { !isAdded || seconds > 0 }

    static func == (a: Performance, b: Performance) -> Bool { a.id == b.id && a.piece == b.piece && a.player == b.player && a.seconds == b.seconds && a.start == b.start }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// The performances in the app's private files, those of a piece in the order in which they are proposed.
final class Performances: Sendable {
    static let shared = Performances(Bundle.main.url(forResource: "Performances", withExtension: "data"))
    static let isThere = Bundle.main.url(forResource: "Performances", withExtension: "data") != nil

    let all: [String: [Performance]]
    /// The pieces with two performances or more, the easiest first.
    let order: [String]
    let levels: [String: Double]
    /// The recordings without a score by style and tune, and the tunes of each style, the easiest first.
    let solos: [String: [Performance]], tunes: [String: [String]]
    private let files: [Int: Data]

    private struct Head: Decodable { let performances: [Performance], order: [String], levels: [String: Double], tunes: [String: [String]]? }

    init(_ url: URL?) {
        guard let url, let file = try? Data(contentsOf: url, options: .mappedIfSafe), file.prefix(4) == Data("PRF1".utf8) else { (all, order, levels, solos, tunes, files) = ([:], [], [:], [:], [:], [:]); return }
        let length = Int(UInt32(littleEndian: file.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }))
        guard let head = try? JSONDecoder().decode(Head.self, from: file[8..<8 + length]) else { (all, order, levels, solos, tunes, files) = ([:], [], [:], [:], [:], [:]); return }
        (all, order, levels) = (Dictionary(grouping: head.performances.filter { $0.style == nil }, by: \.piece), head.order, head.levels)
        var files = [1: file]
        for part in Set(head.performances.compactMap(\.part)) { files[part] = try? Data(contentsOf: url.deletingLastPathComponent().appending(path: url.deletingPathExtension().lastPathComponent + "-\(part).data"), options: .mappedIfSafe) }
        self.files = files
        solos = Dictionary(grouping: head.performances.filter { $0.style != nil }) { Self.tune($0.style!, $0.piece) }
        tunes = head.tunes ?? [:]
    }

    static func tune(_ style: String, _ title: String) -> String { style + "/" + title }

    /// The notes of one in the files. A note that the pedal holds sounds on, as in the sources.
    func strokes(_ performance: Performance) throws -> [Stroke] {
        guard let file = files[performance.part ?? 1], file.count >= performance.offset + performance.length else { throw CocoaError(.fileNoSuchFile) }
        let data = try (Data(file[performance.offset..<performance.offset + performance.length]) as NSData).decompressed(using: .lzma) as Data
        // By columns: how long after the note before (ms), how long it sounds (4 ms), key, velocity.
        let count = data.count / 6
        var time = 0
        return data.withUnsafeBytes { bytes in
            (0..<count).map { index in
                func word(_ at: Int) -> Int { Int(UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: at, as: UInt16.self))) }
                time += word(2 * index)
                return Stroke(key: Int(bytes[4 * count + index]), on: Double(time) / 1000, off: Double(time + 4 * word(2 * (count + index))) / 1000, velocity: Int(bytes[5 * count + index]))
            }
        }
    }

    /// The ready score to which a name belongs: one of the page Repertoire by its number there, one of the other shelves with the shelf's name before it.
    @MainActor static func score(_ name: String) -> (entry: Pieces.Shelf.Entry, shelf: Pieces.Shelf)? {
        if let shelf = Pieces.shared.scores, let entry = shelf.entries.first(where: { $0.id == name }) { return (entry, shelf) }
        for shelf in Pieces.shared.shelves where name.hasPrefix(shelf.id.lowercased() + "-") {
            if let entry = shelf.entries.first(where: { shelf.id.lowercased() + "-" + $0.id == name }) { return (entry, shelf) }
        }
        return nil
    }

    /// The piece after this one on the way from easy to hard.
    func next(after piece: String) -> String? { order.firstIndex(of: piece).flatMap { $0 + 1 < order.count ? order[$0 + 1] : nil } }
}
