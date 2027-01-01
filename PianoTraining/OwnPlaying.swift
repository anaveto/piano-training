import Foundation

/// What was played today in Sight reading, from the record (NoteLog.swift): an exercise with one to three mistakes comes back to be heard as it was played,
/// and its player finds them. Where it is set so (`Finding`), the days before, pieces and takes, too.
@MainActor
final class OwnPlaying {
    /// The checks set another record.
    static var shared = OwnPlaying()

    /// A line of the record. `beat`: ticks that the tempo counts.
    struct Take: Decodable {
        let at: Double, kind: String, exercise: String, key: Int, tempo: Int, beat: Int, hand: Int?, notes: [[Int]], wrong: [[Int]]
        /// Of one's own music the piece and the bars; not in the record.
        var work: String?, bars: Range<Int>?
        var name: String { "take \(Int(at))" + (bars.map { " \($0.lowerBound)" } ?? "") }
        /// Notes that were red, and keys that nobody asked for.
        var faults: Int { notes.filter { $0.count > 6 && $0[3] == 0 }.count + wrong.count }
        /// What has to be played again so that this is no longer the last word.
        fileprivate var places: [String] { bars.map { bars in bars.map { "\(work ?? "") \($0)" } } ?? [exercise] }
    }
    private struct Kind: Decodable { let kind: String }

    private let folder: URL
    private var day = "", read: UInt64 = 0, looked = Date.distantPast
    /// By their days, and those of one's own music cut into parts.
    private var takes: [String: [Take]] = [:], parts: [String: [Take]] = [:]
    /// The checks set another day.
    var today: () -> String = { Statistics.name(.practice) }
    /// Of Performing (OwnTakes.swift), by the day.
    static var performed: @MainActor (String) -> [Take] = { _ in [] }

    init(_ folder: URL = .applicationSupportDirectory.appending(path: "notes")) { self.folder = folder }

    /// What was added since the last look; not more often than every other second.
    private func refresh() {
        let now = today()
        if now != day { (day, read, takes, looked) = (now, 0, [:], .distantPast) }
        guard Date.now.timeIntervalSince(looked) > 2 else { return }
        looked = .now
        guard let file = try? FileHandle(forReadingFrom: folder.appending(path: now + ".jsonl")) else { return }
        defer { try? file.close() }
        guard (try? file.seek(toOffset: read)) != nil, let data = try? file.readToEnd(), let end = data.lastIndex(of: UInt8(ascii: "\n")) else { return }
        read += UInt64(end - data.startIndex + 1)
        takes[now, default: []] += Self.lines(data[...end])
    }

    private static func lines(_ data: Data) -> [Take] {
        data.split(separator: UInt8(ascii: "\n")).compactMap { line in
            guard let kind = try? JSONDecoder().decode(Kind.self, from: Data(line)).kind, ["reading", "piece", "passage"].contains(kind), let take = try? JSONDecoder().decode(Take.self, from: Data(line)) else { return nil }
            return kind != "reading" || take.exercise.contains(":") && !take.exercise.contains("/") ? take : nil
        }
    }

    /// Of one day, the last one at the end. A day that is over is read once.
    private func all(_ day: String, _ sources: Set<String>) -> [Take] {
        if takes[day] == nil, day != self.day { takes[day] = (try? Data(contentsOf: folder.appending(path: day + ".jsonl"))).map { Self.lines($0) } ?? [] }
        let own = takes[day] ?? [], has = { (source: Finding.Source) in sources.contains(source.rawValue) }
        let pieces = !has(.pieces) ? [] : own.filter { $0.kind != "reading" }.flatMap { take -> [Take] in
            if parts[take.name] == nil { parts[take.name] = Self.cut(take) }
            return parts[take.name]!
        }
        return ((has(.reading) ? own.filter { $0.kind == "reading" } : []) + pieces + (has(.takes) ? Self.performed(day) : [])).sorted { ($0.at, $0.bars?.lowerBound ?? 0) < ($1.at, $1.bars?.lowerBound ?? 0) }
    }

    /// The last one that is still to be heard. Played again since: what went wrong before is no longer the last word.
    func next(_ own: Finding, besides seen: Set<String>) -> Take? {
        refresh()
        guard let now = Statistics.date(day) else { return nil }
        var later: Set<String> = []
        for back in 0..<max(1, own.days) {
            guard let day = Calendar.current.date(byAdding: .day, value: -back, to: now).map({ Statistics.name($0) }) else { continue }
            for take in all(day, own.sources).reversed() {
                let isLast = !take.places.allSatisfy(later.contains)
                later.formUnion(take.places)
                if isLast, 1...max(1, own.most) ~= take.faults, !seen.contains(take.name) { return take }
            }
        }
        return nil
    }

    /// Bars of a part at most.
    nonisolated static let length = 4

    /// What was played of a piece, a few bars each. The record does not say which bars they were, but their notes do. Nothing in free tempo, where no note has a time, nor in another rhythm.
    private static func cut(_ take: Take) -> [Take] {
        let work = take.kind == "piece" ? take.exercise : take.exercise.lastIndex(of: "/").map { String(take.exercise[..<$0]) } ?? ""
        guard let sheet = Pieces.shared[work]?.sheet, take.notes.contains(where: { $0.count > 6 && $0[4] != 0 && $0[4] != -9999 }) else { return [] }
        let once = cut(take, work, sheet, Array(sheet.bars.indices))
        guard sheet.hasRepeats else { return once }
        // Played with its repeats.
        let own = sheet.writtenOut, all = cut(take, work, own.sheet, own.bars)
        return all.count > once.count ? all : once
    }

    /// `page`: which bar of the piece each bar of the sheet is.
    private static func cut(_ take: Take, _ work: String, _ sheet: Sheet, _ page: [Int]) -> [Take] {
        let begins = sheet.begins, key = MusicKey(rawValue: take.key)
        func bars(_ notes: [[Int]], from: Int) -> [Set<[Int]>] {
            var out = [Set<[Int]>](repeating: [], count: sheet.bars.count - from), bar = from
            for note in notes.sorted(by: { $0[0] < $1[0] }) {
                while bar < sheet.bars.count, note[0] >= begins[bar + 1] - begins[from] { bar += 1 }
                if bar < sheet.bars.count { out[bar - from].insert([note[0] - begins[bar] + begins[from], note[1]]) }
            }
            return out
        }
        let written = bars((0...1).filter { take.hand == nil || take.hand == $0 }.flatMap { sheet.sounding(tempo: 60, staff: $0, .plain) }.map { [Int((480 * $0.on).rounded()), $0.key] }, from: 0)
        /// The bars from this one on whose notes are those of the record, so many keys higher; the first one may have some that are tied to the bar before.
        func same(_ first: Int, _ notes: [[Int]]) -> (shift: Int, bars: [Bool])? {
            let played = bars(notes, from: first)
            guard let start = played.indices.first(where: { !played[$0].isEmpty }), let low = written[first + start].map({ $0[1] }).min(), let own = played[start].map({ $0[1] }).min() else { return nil }
            let shift = sheet.sharps(at: first) == key.sharps ? 0 : own - low
            let all = played.indices.map { bar in
                let notes = Set(written[first + bar].map { [$0[0], $0[1] + shift] })
                return !notes.isEmpty && (bar == 0 ? played[bar].isSuperset(of: notes) : played[bar] == notes)
            }
            return all[start] ? (shift, all) : nil
        }
        // First the bars that begin like it.
        let near = (take.notes.map { $0[0] }.min() ?? 0) + 2 * (sheet.bars.indices.map { sheet.ticks(of: $0) }.max() ?? 0), few = take.notes.filter { $0[0] < near }
        guard let (first, found) = sheet.bars.indices.filter({ same($0, few) != nil }).compactMap({ first in same(first, take.notes).map { (first, $0) } }).max(by: { $0.1.bars.count(where: \.self) < $1.1.bars.count(where: \.self) }) else { return [] }
        return stride(from: 0, to: found.bars.count, by: length).compactMap { from -> Take? in
            // A chord to end on is no bar.
            guard let last = found.bars[from..<min(from + length, found.bars.count)].lastIndex(of: true), found.bars[from...last].allSatisfy(\.self) else { return nil }
            let own = first + from..<first + last + 1, sharps = sheet.sharps(at: own.lowerBound) + (found.shift == 0 ? 0 : key.sharps - sheet.sharps(at: first))
            guard -7...7 ~= sharps, zip(page[own], page[own].dropFirst()).allSatisfy({ $1 == $0 + 1 }) else { return nil }
            func moved(_ notes: [[Int]]) -> [[Int]] {
                let begin = begins[own.lowerBound] - begins[first], end = begins[own.upperBound] - begins[first]
                return notes.filter { $0[0] >= begin && $0[0] < end }.map { [$0[0] - begin] + $0.dropFirst() }
            }
            return Take(at: take.at, kind: take.kind, exercise: take.exercise, key: sharps + 7 + (sheet.isMinor ? 15 : 0), tempo: take.tempo, beat: take.beat, hand: take.hand, notes: moved(take.notes), wrong: moved(take.wrong), work: work, bars: page[own.lowerBound]..<page[own.lowerBound] + own.count)
        }
    }
}

extension Slipped {
    @MainActor private static func music(_ take: OwnPlaying.Take, _ library: Library) -> (piece: Piece, title: String)? {
        if let bars = take.bars {
            guard let work = take.work.flatMap({ Pieces.shared[$0] }), bars.upperBound <= work.sheet.bars.count, let engraver = library.engraver,
                  let piece = try? work.sheet.excerpt(bars).transposed(to: MusicKey(rawValue: take.key).sharps).engraved(engraver, tolerant: true).piece else { return nil }
            return (piece, "\(work.title), \(work.sheet.name(bars))")
        }
        guard let index = library.named([take.exercise])[take.exercise], library.extracts[index].swing == 0, let piece = try? library.piece(index, in: MusicKey(rawValue: take.key)) else { return nil }
        return (piece, library.title(index))
    }

    /// As it was played, with what the app found wrong in it.
    @MainActor static func own(_ take: OwnPlaying.Take, _ library: Library = .shared) -> Slipped? {
        guard let (piece, title) = music(take, library), let slips = Slips(piece, hand: take.hand, tempo: take.tempo * Piece.quarter / max(1, take.beat)) else { return nil }
        // A piece that was changed since, or a tie into its first bar.
        if take.bars != nil, Set(slips.right.map { [$0.tick, $0.key] }) != Set(take.notes.map { Array($0.prefix(2)) }) { return nil }
        // A red note that came as near to its time as the right ones is red for something that the record does not tell: its ornament, or the player's own mark.
        let near = take.notes.filter { $0.count > 6 && $0[3] == 2 }.map { abs($0[4]) }.max() ?? 0
        if take.notes.contains(where: { $0.count > 6 && $0[3] == 0 && $0[4] > -9999 && abs($0[4]) <= near }) { return nil }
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
        guard !mistakes.isEmpty, played.count > 4 else { return nil }
        return Slipped(item: Finding.own, step: .own, id: take.exercise + (take.bars.map { " \($0.lowerBound)" } ?? ""), title: title, slips: slips, played: played.sorted { $0.on < $1.on }, mistakes: mistakes.sorted { $0.tick < $1.tick }, wrong: 0)
    }
}
