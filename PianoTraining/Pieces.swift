import Foundation
import Observation

/// A passage of a piece that is practised in every key.
struct Excerpt: Codable, Equatable, Identifiable {
    var id: String
    /// Bars of the piece, from 0; `after`: also the first beat after them.
    var bars: Range<Int>, after = true
    /// It comes in the training.
    var isOn = true
}

/// A piece, or a passage by itself: read from a file or a picture, or written by hand.
struct Work: Codable, Equatable, Identifiable {
    enum Source: String, Codable { case file, picture, hand, own }
    /// One time through a bar: the share that was right, and whether it went much slower than the rest.
    struct Play: Codable, Equatable { var share: Double, isSlow = false }

    var id: String
    var sheet: Sheet
    var source: Source
    var added = Date()
    var excerpts: [Excerpt] = []
    /// Of each bar, the last ones at the end.
    var plays: [Int: [Play]] = [:]

    var title: String { sheet.title.isEmpty ? "Without a name" : sheet.title }

    /// The hands that have notes in these bars.
    func staves(_ bars: Range<Int>) -> Set<Int> {
        Set(sheet.bars[bars].flatMap { bar in bar.voices.flatMap { voice in voice.events.flatMap { $0.pitches.map { $0.isAcross ? 1 - voice.staff : voice.staff } } } })
    }

    func name(_ bars: Range<Int>) -> String { bars.count == 1 ? "bar \(bars.lowerBound + 1)" : "bars \(bars.lowerBound + 1) to \(bars.upperBound)" }
    func name(_ excerpt: Excerpt) -> String { excerpt.bars == 0..<sheet.bars.count ? title : "\(title), \(name(excerpt.bars))" }

    /// Where it goes wrong again and again: in two of the last three times a tenth or more of the bar, or hesitation.
    func isWeak(_ bar: Int) -> Bool { (plays[bar] ?? []).suffix(3).filter { $0.share < 0.9 || $0.isSlow }.count > 1 }
    /// Those bars, up to four neighbours together.
    var weak: [Range<Int>] {
        sheet.bars.indices.filter(isWeak).reduce(into: [Range<Int>]()) { all, bar in
            if let last = all.last, last.upperBound == bar, last.count < 4 { all[all.count - 1] = last.lowerBound..<bar + 1 } else { all.append(bar..<bar + 1) }
        }
    }
}

/// The pieces on the iPad, one file each, and the passages made from them.
@MainActor @Observable
final class Pieces {
    /// The checks set another folder.
    static var shared = Pieces()

    private(set) var all: [Work] = []
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let queue = DispatchQueue(label: "pieces")

    /// Ready scores in the app's private files: each with its title, unpacked when it is opened.
    struct Shelf: Identifiable {
        struct Entry: Decodable, Identifiable { let id: String, title: String, composer: String, offset: Int, length: Int }
        /// The file's name.
        let id: String
        let title: String, entries: [Entry]
        fileprivate let file: Data

        fileprivate init?(_ id: String, _ title: String) {
            guard let file = Bundle.main.url(forResource: id, withExtension: "pieces").flatMap({ try? Data(contentsOf: $0, options: .mappedIfSafe) }), file.prefix(4) == Data("PCS1".utf8) else { return nil }
            let length = Int(UInt32(littleEndian: file.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }))
            guard let entries = try? JSONDecoder().decode([Entry].self, from: file[8..<8 + length]) else { return nil }
            (self.id, self.title, self.entries, self.file) = (id, title, entries, file)
        }

        /// The composers as they stand in the file, each once.
        var composers: [String] { entries.reduce(into: []) { if $0.last != $1.composer, !$0.contains($1.composer) { $0.append($1.composer) } } }
    }
    @ObservationIgnored private(set) lazy var shelves = [Shelf("Own", "My scores"), Shelf("Studies", "Studies")].compactMap { $0 }

    init(_ folder: URL = .applicationSupportDirectory.appending(path: "pieces")) {
        self.folder = folder
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "json" {
            do { all.append(try JSONDecoder().decode(Work.self, from: Data(contentsOf: file))) } catch {
                log.error("piece not read: \(file.lastPathComponent, privacy: .public) \(error, privacy: .public)")
            }
        }
        all.sort { $0.added > $1.added }
    }

    subscript(_ id: String) -> Work? { all.first { $0.id == id } }

    static func newID() -> String { String(UUID().uuidString.prefix(8)).lowercased() }

    func save(_ piece: Work) {
        if let index = all.firstIndex(where: { $0.id == piece.id }) { all[index] = piece } else { all.insert(piece, at: 0) }
        queue.async { [folder] in
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try JSONEncoder().encode(piece).write(to: folder.appending(path: piece.id + ".json"), options: .atomic)
            } catch { log.error("piece not written: \(error, privacy: .public)") }
        }
    }

    func delete(_ id: String) {
        all.removeAll { $0.id == id }
        queue.async { [folder] in
            for name in [id + ".json", id + ".jpg"] { try? FileManager.default.removeItem(at: folder.appending(path: name)) }
        }
    }

    /// Waits until all is on the disk.
    func flush() { queue.sync {} }

    /// The picture that a piece was read from.
    func picture(_ id: String) -> URL { folder.appending(path: id + ".jpg") }
    func save(picture: Data, of id: String) {
        queue.async { [folder] in
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try picture.write(to: folder.appending(path: id + ".jpg"), options: .atomic)
            } catch { log.error("picture not written: \(error, privacy: .public)") }
        }
    }

    /// A ready score as a piece; the same one again if it was opened before.
    func open(_ entry: Shelf.Entry, of shelf: Shelf) throws -> Work {
        let id = shelf.id.lowercased() + "-" + entry.id
        if let piece = self[id] { return piece }
        let text = try (Data(shelf.file[entry.offset..<entry.offset + entry.length]) as NSData).decompressed(using: .lzma) as Data
        var sheet = try Sheet(file: text)
        (sheet.title, sheet.composer) = (entry.title, entry.composer)
        let piece = Work(id: id, sheet: sheet, source: .own)
        save(piece)
        return piece
    }

    // MARK: What is practised

    /// A passage in a key, in its own one from memory ("heart"), or in its piece ("in"), as the course names it: "3f2a91bc/1:7".
    func find(_ item: String) -> (piece: Work, excerpt: Excerpt, key: MusicKey?)? {
        let parts = item.split(separator: ":")
        guard parts.count == 2, let slash = parts[0].lastIndex(of: "/"), let piece = self[String(parts[0][..<slash])],
              let excerpt = piece.excerpts.first(where: { $0.id == parts[0] }) else { return nil }
        return (piece, excerpt, parts[1] == "heart" ? piece.sheet.key(at: excerpt.bars.lowerBound) : Int(parts[1]).map(MusicKey.init))
    }

    /// The passages in the order in which they come in: each in its own key, then in its neighbours by the circle of fifths, all 15
    /// signatures; at last within its piece. From memory it comes once it is known in its own key (Course.swift).
    var items: [String] {
        var out: [(place: Int, item: String)] = []
        for piece in all.reversed() { for excerpt in piece.excerpts where excerpt.isOn { out += items(of: excerpt, piece).enumerated().map { ($0.offset, $0.element) } } }
        return out.enumerated().sorted { ($0.element.place, $0.offset) < ($1.element.place, $1.offset) }.map(\.element.item)
    }

    /// The same of one passage.
    func items(of excerpt: Excerpt, _ piece: Work) -> [String] {
        let own = piece.sheet.sharps(at: excerpt.bars.lowerBound), mode = piece.sheet.isMinor ? 22 : 7
        let keys = (-7...7).sorted { (abs($0 - own), -$0) < (abs($1 - own), -$1) }
        let all = keys.map { "\(excerpt.id):\(mode + $0)" }
        return [all[0], "\(excerpt.id):heart"] + all.dropFirst() + (excerpt.bars.count < piece.sheet.bars.count ? ["\(excerpt.id):in"] : [])
    }

    /// The passage ready to be engraved: in its key, or with two bars before and after it.
    func sheet(_ item: String, rhythm: Sheet.Rhythm? = nil) throws -> Sheet {
        guard let (piece, excerpt, key) = find(item) else { throw Sheet.Unfit("no such passage") }
        guard let key else {
            return piece.sheet.excerpt(max(0, excerpt.bars.lowerBound - 2)..<min(piece.sheet.bars.count, excerpt.bars.upperBound + 2))
        }
        var sheet = piece.sheet.excerpt(excerpt.bars, after: excerpt.after)
        if let rhythm { sheet.play(rhythm) }
        return try sheet.transposed(to: key.sharps)
    }

    func name(_ item: String) -> String? {
        find(item).map { piece, excerpt, key in piece.name(excerpt) + (item.hasSuffix(":heart") ? " by heart" : key.map { " in \($0.name)" } ?? " within the piece") }
    }

    @discardableResult func add(_ bars: Range<Int>, of id: String) -> Excerpt? {
        guard var piece = self[id] else { return nil }
        if let same = piece.excerpts.firstIndex(where: { $0.bars == bars }) {
            piece.excerpts[same].isOn = true
            save(piece)
            return piece.excerpts[same]
        }
        let number = (piece.excerpts.compactMap { Int($0.id.split(separator: "/").last ?? "") }.max() ?? 0) + 1
        let excerpt = Excerpt(id: "\(id)/\(number)", bars: bars)
        piece.excerpts.append(excerpt)
        save(piece)
        return excerpt
    }

    /// How each bar went; the last eight times are kept.
    func played(_ id: String, _ plays: [Int: Work.Play]) {
        guard var piece = self[id], !plays.isEmpty else { return }
        for (bar, play) in plays { piece.plays[bar] = ((piece.plays[bar] ?? []) + [play]).suffix(8) }
        save(piece)
    }
}

extension Sheet {
    /// The tick at which each bar begins, and the end of the last one.
    var begins: [Int] { bars.indices.reduce(into: [0]) { $0.append($0.last! + ticks(of: $1)) } }

    /// Another rhythm for notes of equal length, to get a run even.
    enum Rhythm: String, Codable, CaseIterable { case long = "Long, short", short = "Short, long", staccato = "Staccato" }

    mutating func play(_ rhythm: Rhythm) {
        for bar in bars.indices {
            for voice in bars[bar].voices.indices {
                var events = bars[bar].voices[voice].events
                let starts = Self.starts(events, bar: ticks(of: bar))
                if rhythm == .staccato {
                    for i in events.indices where !events[i].pitches.isEmpty && !events[i].isGrace {
                        events[i].marks.insert("staccato")
                        (events[i].slurBegins, events[i].slurEnds) = (0, 0)
                    }
                } else {
                    var i = 0
                    while i + 1 < events.count {
                        let (a, b) = (events[i], events[i + 1]), long = Int(a.length.plain)
                        if a.length == b.length, a.length.type >= 8, a.length.type <= 32, a.length.dots == 0, !a.length.isTuplet, a.gap == nil, b.gap == nil, !a.isGrace, !b.isGrace,
                           !a.pitches.isEmpty, !b.pitches.isEmpty, starts[i] % (2 * long) == 0 {
                            events[i + (rhythm == .long ? 0 : 1)].length.dots = 1
                            events[i + (rhythm == .long ? 1 : 0)].length.type *= 2
                            i += 2
                        } else { i += 1 }
                    }
                }
                bars[bar].voices[voice].events = events
            }
        }
    }
}
