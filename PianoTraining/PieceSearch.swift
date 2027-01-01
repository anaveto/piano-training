import CoreGraphics
import Foundation
import Observation

/// What was played or photographed, and the pieces that it may be from.
@MainActor @Observable
final class PieceSearch {
    enum Phase: Equatable { case empty, recording, reading(Double), searching, done }
    /// What the list came from: the bound for a picture is another one.
    enum Origin { case keys, picture }

    private(set) var phase = Phase.empty
    private(set) var heard = Heard()
    private(set) var matches: [Identifier.Match] = []
    /// How many at the top are likely.
    private(set) var likely = 0
    private(set) var origin = Origin.keys
    /// By the words above the music, with its place among the matches.
    private(set) var named: (work: ListedPiece, match: Identifier.Match?, fits: Bool)?
    private(set) var problem: String?
    /// Also in the other eleven keys.
    private(set) var isEveryKey = false
    /// What is being looked for: a test waits for its end.
    @ObservationIgnored private(set) var work: Task<Void, Never>?
    @ObservationIgnored private var read: [Identifier.Note] = []

    /// Read while the user plays, and given back when the page is left.
    @ObservationIgnored private(set) var identifier: Identifier?
    @ObservationIgnored private var loading: Task<Identifier?, Never>?
    // no fault: twice it would only be read again
    private func load() { if loading == nil { loading = Task.detached(priority: .userInitiated) { [collection] in Identifier(collection) } } }
    nonisolated static let file = Bundle.main.url(forResource: "Identify", withExtension: "notes")
    nonisolated static var isThere: Bool { file != nil }

    /// What the user named after an earlier search.
    private(set) var known = Known.read()
    @ObservationIgnored private let collection: URL?
    @ObservationIgnored private let list: PieceList

    /// A test gives it a collection and a list of its own.
    init(_ collection: URL? = PieceSearch.file, _ list: PieceList = .shared) { (self.collection, self.list) = (collection, list) }

    func piece(_ match: Identifier.Match) -> Identifier.Piece {
        guard match.piece < 0 else { return identifier!.pieces[match.piece] }
        let own = known[-1 - match.piece]
        return .init(id: own.id, composer: own.composer, title: own.title, source: .checked)
    }
    func notes(_ match: Identifier.Match) -> [Identifier.Note] { identifier?.notes(match, known: match.item < 0 ? known.map(\.score) : []) ?? [] }

    /// The next search finds it.
    func name(_ id: String, _ title: String, _ composer: String) {
        let notes = origin == .keys ? heard.notes : read
        guard !notes.isEmpty else { return }
        known.append(Known(id: id, title: title, composer: composer, notes))
        do { try Known.write(known) } catch { log.error("named piece not written: \(error, privacy: .public)") }
        find(notes)
    }
    var hasNotes: Bool { !(origin == .keys ? heard.notes : read).isEmpty }

    func record(more: Bool) {
        work?.cancel()
        if !more { (heard, matches, named, likely) = (Heard(), [], nil, 0) }
        heard.begin()
        load()
        (phase, origin, problem, isEveryKey) = (.recording, .keys, nil, false)
    }

    func key(_ key: Int, _ down: Bool, _ time: Double) { if phase == .recording { heard.key(key, down, time) } }

    func stop() {
        guard phase == .recording else { return }
        heard.end()
        log.notice("what is this piece: \(self.heard.notes.count) notes played")
        find(heard.notes)
    }

    func everyKey() {
        isEveryKey = true
        find(origin == .keys ? heard.notes : read)
    }

    func leave() {
        work?.cancel()
        (phase, matches, identifier, loading) = (.empty, [], nil, nil)
    }

    private func find(_ notes: [Identifier.Note], headings: [String] = []) {
        work?.cancel()
        phase = .searching
        load()
        let shifts = isEveryKey ? Array(-6...6) : [0], isPage = origin == .picture, known = known, began = Date(), loading = loading, list = list
        work = Task {
            guard let own = await loading?.value else { (phase, problem) = (.done, "This copy of the app has no collection to search."); return }
            let (found, words) = await Task.detached(priority: .userInitiated) { (own.find(notes, isPage: isPage, shifts: shifts, known: known.map(\.score)), Heading(headings).work(in: list)) }.value
            guard !Task.isCancelled else { return }
            (identifier, matches) = (own, found)
            likely = Likelihood.likely(found, notes, isPage: isPage)
            if let work = words ?? named?.work {
                // It stands above the others, once. Where only one of the two says which piece of a set it is, that one counts.
                let place = matches.prefix(max(20, likely)).firstIndex { match in piece(match).id.map { $0 == work.id || $0.hasPrefix(work.id + "-") || work.id.hasPrefix($0 + "-") } ?? false }
                let match = place.map { matches.remove(at: $0) }, heard = match.flatMap { piece($0).id }.flatMap { list[$0] }
                named = (heard.map { $0.id.count > work.id.count ? $0 : work } ?? work, match, place.map { $0 < likely } ?? false)
                if named!.fits { likely -= 1 }
            }
            phase = .done
            log.notice("what is this piece: \(isPage ? "a picture" : "played", privacy: .public), \(notes.count) notes, words \(headings, privacy: .public), by the heading \(words?.id ?? "none", privacy: .public); \(found.prefix(5).map { own.line($0) }.joined(separator: " | "), privacy: .public)")
            Self.keep(notes, isPage, found.prefix(5).map { own.line($0) })
            log.notice("what is this piece: \(self.matches.count) matches, \(self.likely) likely, after \(Date().timeIntervalSince(began)) s")
        }
    }

    /// The notes of a search beside the log, to be tried again.
    private static func keep(_ notes: [Identifier.Note], _ isPage: Bool, _ matches: [String]) {
        struct Search: Encodable { let time: Date, isPage: Bool, notes: [[Double]], matches: [String] }
        let own = Search(time: .now, isPage: isPage, notes: notes.map { [$0.time, Double($0.key), $0.length] }, matches: matches)
        guard let data = try? JSONEncoder().encode(own) else { return }
        let name = log.keep(data, "search.json")
        log.notice("what is this piece: its notes are kept as \(name, privacy: .public)")
    }

    /// What is read of a picture (IdentifyView.swift): its pages, the words above the music and the notes. A test puts its own there.
    struct Picture {
        let count: Int
        let words: @Sendable () async -> [String]
        /// `progress`: the page that is read, and how much of it, 0 to 1.
        let sheet: @MainActor (_ progress: @escaping @Sendable (Int, Double) -> Bool) async throws -> Sheet
    }

    func look(_ open: @escaping () -> Picture) {
        work?.cancel()
        (heard, matches, named, likely, problem, origin, isEveryKey, phase) = (Heard(), [], nil, 0, nil, .picture, false, .reading(0))
        load()
        work = Task {
            let picture = open(), count = picture.count
            async let words = picture.words()
            var sheet: Sheet?
            do {
                sheet = try await picture.sheet { page, share in
                    Task { @MainActor in if case .reading(let now) = self.phase { self.phase = .reading(max(now, (Double(page) + share) / Double(count))) } }
                    return true
                }
            } catch { log.error("picture not read: \(error, privacy: .public)") }
            let headings = await words
            guard !Task.isCancelled else { return }
            read = (sheet?.sounding(tempo: 60, .plain) ?? []).map { Identifier.Note(time: $0.on, key: $0.key, length: $0.off - $0.on) }
            if read.isEmpty { problem = "No music was found in the picture." }
            find(read, headings: headings)
        }
    }
}

extension KnownPiece {
    /// The lines of text in the upper part of the page, from the top. `box`: its place, from the lower left corner, 0 to 1.
    static func lines(_ found: [(text: String, confidence: Float, box: CGRect)]) -> [Line] {
        found.filter { $0.box.maxY > 0.6 }.sorted { ($1.box.maxY, $0.box.minX) < ($0.box.maxY, $1.box.minX) }.compactMap { one in
            // Notes read as letters come with a certainty of 0.3, print with 1.
            one.confidence >= 0.5 ? .init(text: one.text, x: one.box.minX, y: 1 - one.box.maxY, height: one.box.height) : nil
        }
    }

    /// One below the other, as the notes have their places.
    static func pictures(_ pages: [(image: CGImage?, height: Double)]) -> [(image: CGImage, top: Double)] {
        var pictures: [(image: CGImage, top: Double)] = [], top = 0.0
        for page in pages {
            if let image = page.image { pictures.append((image, top)) }
            top += page.height
        }
        return pictures
    }

    /// The typed score of a piece that the app holds.
    static func score(_ id: String, in shelf: Pieces.Shelf?) -> Sheet? { shelf.flatMap { shelf in shelf.entries.first { $0.id == id }.flatMap { try? Sheet(file: shelf.text($0)) } } }
}
