import Foundation

/// What was played today in Sight reading, from the record (NoteLog.swift): an exercise with one to three mistakes comes back to be heard as it was played,
/// and its player finds them.
@MainActor
final class OwnPlaying {
    /// The checks set another record.
    static var shared = OwnPlaying()

    /// A line of the record. `beat`: ticks that the tempo counts.
    struct Take: Decodable {
        let at: Double, kind: String, exercise: String, key: Int, tempo: Int, beat: Int, hand: Int?, notes: [[Int]], wrong: [[Int]]
        var name: String { "take \(Int(at))" }
        /// Notes that were red, and keys that nobody asked for.
        var faults: Int { notes.filter { $0.count > 6 && $0[3] == 0 }.count + wrong.count }
    }
    private struct Kind: Decodable { let kind: String }

    private let folder: URL
    private var day = "", read: UInt64 = 0, looked = Date.distantPast
    private var takes: [Take] = []
    /// The checks set another day.
    var today: () -> String = { Statistics.name(.practice) }

    init(_ folder: URL = .applicationSupportDirectory.appending(path: "notes")) { self.folder = folder }

    /// What was added since the last look; not more often than every other second.
    private func refresh() {
        let now = today()
        if now != day { (day, read, takes, looked) = (now, 0, [], .distantPast) }
        guard Date.now.timeIntervalSince(looked) > 2 else { return }
        looked = .now
        guard let file = try? FileHandle(forReadingFrom: folder.appending(path: now + ".jsonl")) else { return }
        defer { try? file.close() }
        guard (try? file.seek(toOffset: read)) != nil, let data = try? file.readToEnd(), let end = data.lastIndex(of: UInt8(ascii: "\n")) else { return }
        read += UInt64(end - data.startIndex + 1)
        for line in data[...end].split(separator: UInt8(ascii: "\n")) {
            guard let kind = try? JSONDecoder().decode(Kind.self, from: Data(line)).kind, kind == "reading", let take = try? JSONDecoder().decode(Take.self, from: Data(line)) else { continue }
            // Played again since: what went wrong before is no longer the last word.
            takes.removeAll { $0.exercise == take.exercise }
            takes.append(take)
        }
    }

    /// The last one that is still to be heard.
    func next(besides seen: Set<String>) -> Take? {
        refresh()
        return takes.last { 1...3 ~= $0.faults && $0.exercise.contains(":") && !$0.exercise.contains("/") && !seen.contains($0.name) }
    }
}

extension Slipped {
    /// As it was played, with what the app found wrong in it.
    @MainActor static func own(_ take: OwnPlaying.Take, _ library: Library = .shared) -> Slipped? {
        guard let index = library.extracts.indices.first(where: { library.id($0) == take.exercise }), library.extracts[index].swing == 0,
              let piece = try? library.piece(index, in: MusicKey(rawValue: take.key)), let slips = Slips(piece, hand: take.hand, tempo: take.tempo * Piece.quarter / max(1, take.beat)) else { return nil }
        let tick = 60 / Double(take.tempo) / Double(max(1, take.beat))
        func stroke(_ key: Int, _ from: Int, _ staff: Int, on: Double, lasted: Double?, _ velocity: Int) -> Slips.Stroke {
            let near = piece.notes.indices.filter { piece.notes[$0].key > 0 && piece.notes[$0].staff == staff }.min { (abs(piece.notes[$0].start - from), abs(piece.notes[$0].key - key)) < (abs(piece.notes[$1].start - from), abs(piece.notes[$1].key - key)) } ?? 0
            let length = Double(piece.notes[near].end - piece.notes[near].start) * tick
            return .init(key: key, note: near, staff: staff, tick: from, on: max(0, on), off: max(0, on) + max(0.08, lasted ?? length), velocity: velocity > 0 ? velocity : 60)
        }
        func place(_ from: Int, _ staff: Int, _ note: Int?) -> OwnVerdict.Place { .init(note: note, tick: from, staff: staff) }
        var played: [Slips.Stroke] = [], mistakes: [Slips.Mistake] = [], wrong = take.wrong.filter { $0.count > 2 }
        for note in take.notes where note.count > 6 {
            let came = note[4] > -9999, on = Double(note[0]) * tick
            let own = stroke(note[1], note[0], note[2], on: on + Double(came ? note[4] : 0) / 1000, lasted: note[5] >= 0 ? Double(note[5]) / 1000 : nil, note[6])
            if came { played.append(own) }
            guard note[3] == 0 else { continue }
            // A key close by in time was struck in its place.
            let other = came ? nil : wrong.indices.filter { wrong[$0][2] == note[2] && abs(wrong[$0][0] - note[0]) <= piece.pulse / 2 }.min { abs(wrong[$0][1] - note[1]) < abs(wrong[$1][1] - note[1]) }
            let kind: Finding.Kind = came ? .length : other == nil ? .missed : .wrong, name = slips.name(note[1])
            let words = came ? "\(name) came too \(note[4] < 0 ? "early" : "late")" : other.map { "\(slips.name(wrong[$0][1])) was played in place of \(name)" } ?? "\(name) was missing"
            if let other {
                let key = wrong.remove(at: other)
                played.append(stroke(key[1], key[0], key[2], on: Double(key[0]) * tick, lasted: nil, -1))
            }
            mistakes.append(.init(kind: kind, places: [place(note[0], note[2], own.note)], note: own.note, tick: note[0], staff: note[2], plain: 10, words: words))
        }
        for key in wrong {
            let own = stroke(key[1], key[0], key[2], on: Double(key[0]) * tick, lasted: nil, -1)
            played.append(own)
            mistakes.append(.init(kind: .extra, places: [place(key[0], key[2], nil)], note: own.note, tick: key[0], staff: key[2], plain: 10, words: "\(slips.name(key[1])) was one key too many"))
        }
        guard 1...3 ~= mistakes.count, played.count > 4 else { return nil }
        return Slipped(item: Finding.own, step: .own, id: take.exercise, title: library.title(index), slips: slips, played: played.sorted { $0.on < $1.on }, mistakes: mistakes.sorted { $0.tick < $1.tick }, wrong: 0)
    }
}
