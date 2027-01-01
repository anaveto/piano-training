import SwiftUI
import UniformTypeIdentifiers

/// The page of the repertoire (RepertoireView.swift): which pieces come next and when they are chosen anew, what the search finds here and online, the user's own pieces in their order, and the files that come in and go out.
@MainActor @Observable
final class RepertoireDesk {
    private let mine: Repertoire
    /// Without the list of pieces, as in the public copy, nothing comes next.
    private let hasList: Bool
    @ObservationIgnored private let lookup: PieceLookup
    var wish: NextPieces.Wish { Wishes.shared.wish }
    private(set) var picks: [NextPieces.Pick] = []
    /// What is being chosen: a test waits for its end.
    @ObservationIgnored private(set) var choosing: Task<Void, Never>?
    private(set) var isChosen = false
    private(set) var centre: Double?
    /// Likes and dislikes as the suggestions were made with them, and weak areas that the user left out.
    private var liking = Liking()
    private(set) var leftOut: [Trained] = []
    var text = ""
    private(set) var found: (works: [ListedPiece], bare: [PieceList.Bare], isSure: Bool) = ([], [], false)
    /// What the libraries know of a search for which the list has nothing; no answer yet while they are asked.
    private(set) var online: PieceLookup.Answer?
    private(set) var isAsking = false
    var gives: Paper?
    var message: String?
    var unclear: [Repertoire.Unclear] = []
    /// The piece that was added by hand last, and the one whose page is opened from there.
    private(set) var added: String?
    var opened: String?

    init(_ mine: Repertoire? = nil, hasList: Bool = PieceList.isThere, _ lookup: PieceLookup = .shared) { (self.mine, self.hasList, self.lookup) = (mine ?? .shared, hasList, lookup) }

    private var list: PieceList { mine.list }

    // MARK: Next pieces

    /// What the next pieces go by: with another one they are chosen anew.
    struct Basis: Equatable { let wish: NextPieces.Wish, isRead: Bool, books: Set<String>, taste: Taste }
    var basis: Basis { Basis(wish: wish, isRead: SkillMap.shared.isRead, books: Books.shared.pieces, taste: mine.taste) }

    /// `moves`: seen, as a row goes and the next one comes.
    func choose(_ courses: Courses, moves: Bool = false) {
        guard hasList else { return }
        let reads = courses.keys.reader.map { Scale.reading.level($0) }
        let next = NextPieces(list: list, own: mine.all, unwanted: mine.unwanted, seen: mine.seen, liking: mine.liking, weak: NextPieces.weak(SkillMap.shared.report.lines), reads: reads, day: Date.days(since: 2001), shifts: OwnLevels(mine.all, list, .shared), within: wish.fromBooks ?? false && !Books.shared.all.isEmpty ? Books.shared.pieces : nil), wish = wish
        liking = next.liking
        leftOut = wish.focus.isEmpty && wish.aims == nil ? next.weak.prefix(4).map(\.area).filter { next.liking.hidden.contains(PieceTag(.trains, $0.rawValue)) } : []
        choosing?.cancel()
        choosing = Task {
            let new = await Task.detached(priority: .userInitiated) { next.picks(wish) }.value
            guard !Task.isCancelled else { return }
            if new.map(\.id) != picks.map(\.id) {   // no fault: for the log
                log.notice("next pieces around level \(next.centre.formatted(.number.precision(.fractionLength(1)))), reads \(reads?.formatted(.number.precision(.fractionLength(1))) ?? "nothing yet", privacy: .public), wish \(wish.shift) \(wish.stay.rawValue, privacy: .public) \((wish.focus.map(\.rawValue) + (wish.aims ?? [])).joined(separator: "+"), privacy: .public); weakest \(next.weak.prefix(5).map { "\($0.area.rawValue) \($0.share.map { "\(Int(100 * $0))%" } ?? "unknown")" }.joined(separator: ", "), privacy: .public)")
                for pick in new { log.notice("  \(pick.id, privacy: .public) for \(pick.area?.rawValue ?? "sight reading", privacy: .public), play \(pick.work.play ?? 0), read \(pick.work.read ?? 0), trains it \(pick.area.map(pick.work.strength) ?? 0)") }
            }
            withAnimation(moves ? .default : nil) { (picks, isChosen, centre) = (new, true, next.centre) }
        }
    }

    /// It never comes again, and another one takes its place.
    func refuse(_ pick: NextPieces.Pick, _ courses: Courses) { mine.refuse(pick.id); choose(courses, moves: true) }

    func line(_ pick: NextPieces.Pick) -> String { Self.joined(list.composer(pick.work), pick.work.levels, Books.shared.names(with: pick.id)) }
    /// What of it is liked or not, the clearest first.
    func marks(_ pick: NextPieces.Pick) -> [(tag: PieceTag, likes: Bool)] { Array(liking.marks(pick.work, list).prefix(5)) }

    /// What stands there instead of the pieces.
    var without: String? { picks.isEmpty ? isChosen ? wish.fromBooks ?? false ? "Nothing in your books fits what is chosen here." : "Nothing fits what is chosen here." : "Looking…" : nil }

    /// Left out for now, beside the areas that need work.
    var paused: [PieceTag] { mine.taste.choices.filter { $0.value == .paused }.keys.compactMap(PieceTag.init(id:)).filter { tag in !leftOut.contains { $0.rawValue == tag.value && tag.group == .trains } }.sorted { $0.name < $1.name } }
    func bringBack(_ tag: PieceTag) { mine.taste.choices[tag.id] = nil }
    func bringBack(_ area: Trained) { bringBack(PieceTag(.trains, area.rawValue)) }

    // MARK: The user's pieces

    /// What comes back: one at a time, and only while the day has room for it; and what is said of the others.
    var back: (now: [OwnPiece], rest: String?)? {
        guard !mine.due.isEmpty else { return nil }
        let now = Returning.shared.isOpen ? Array(mine.due.prefix(1)) : [], rest = mine.due.count - now.count
        return (now, rest > 0 ? now.isEmpty ? "\(counted(rest, "piece")) kept ready can wait: what comes back has had its share of today." : "\(counted(rest, "more piece")) after that, as far as the day's share goes." : nil)
    }

    /// By how far the user is with them, then by composer and title.
    var groups: [(state: OwnPiece.State, pieces: [OwnPiece])] {
        [OwnPiece.State.learning, .want, .can, .once].map { state in (state, mine.all.filter { $0.state == state }.sorted { ($0.composer, $0.title) < ($1.composer, $1.title) }) }.filter { !$0.pieces.isEmpty }
    }
    var isNew: Bool { mine.all.isEmpty }

    func line(_ own: OwnPiece) -> String {
        Self.joined(own.composer, list[own.id]?.levels ?? Self.play(own.playing), own.played.max().map { "played \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "", own.book)
    }
    func remove(_ own: OwnPiece) { mine.remove(own.id) }

    private static func joined(_ parts: String...) -> String { parts.filter { !$0.isEmpty }.joined(separator: " · ") }
    private static func play(_ level: String?) -> String { level.map { "to play \($0)" } ?? "" }

    // MARK: The search

    /// Begins with each change of the words, and ends the one before.
    func search() async {
        (online, isAsking) = (nil, false)
        // Not at each letter while typing fast.
        try? await Clock.wait(0.12)
        guard !Task.isCancelled else { return }   // no fault: what is found for words that are gone is thrown away below
        let list = list, text = text
        let found = await Task.detached { list.search(text) }.value
        guard !Task.isCancelled else { return }
        self.found = found
        if !text.isEmpty { log.notice("repertoire search “\(text, privacy: .public)”: \(found.works.count) pieces, \(found.bare.count) bare titles; first \(found.works.prefix(3).map(\.id).joined(separator: ", "), privacy: .public)") }   // no fault: for the log
        await look(text)
    }

    /// Where the list has no piece with all the words, the libraries are asked once the typing has ended.
    private func look(_ text: String) async {
        guard !found.isSure, !PieceLookup.words(text).isEmpty else { return }
        isAsking = true
        try? await Clock.wait(0.7)
        guard !Task.isCancelled else { return }
        let began = Date(), answer = await lookup.pieces(text)
        guard !Task.isCancelled else { return }
        log.notice("online search “\(text, privacy: .public)”: \(answer.pieces.count) pieces in \(Int(1000 * Date().timeIntervalSince(began))) ms, silent: \(answer.silent.joined(separator: ", "), privacy: .public); first \(answer.pieces.prefix(3).map(\.id).joined(separator: ", "), privacy: .public)")
        (online, isAsking) = (answer, false)
    }

    /// The list has nothing: the piece can be added as it is written. `says`: nothing while the libraries are asked or where they have something.
    var nothing: (says: String?, text: String)? { found.works.isEmpty && found.bare.isEmpty ? (!isAsking && online?.pieces.isEmpty ?? true ? vain : nil, text) : nil }
    private var vain: String {
        guard let online else { return "Nothing found." }
        return online.silent.count == lookup.libraries.count ? "Nothing found here. No library answered: is the iPad online?" : "Nothing found, here or online."
    }

    func line(_ work: ListedPiece) -> String { Self.joined(list.composer(work), work.of ?? "", work.levels, Books.shared.names(with: work.id)) }
    func add(_ work: ListedPiece) { mine.add(work) }
    /// How it stands on the user's list.
    func state(_ id: String) -> String? { mine[id]?.state.rawValue }

    /// A title that nobody has graded, as it would stand on the user's list.
    func piece(_ one: PieceList.Bare) -> OwnPiece { Self.piece(one.title, list.name(one.c), one.guess) }
    /// On the user's list its level can be another one: set by the user, or guessed from its notes.
    func line(_ one: PieceList.Bare) -> String { Self.joined(list.name(one.c), Self.play(mine[piece(one).id]?.playing ?? one.guess?.text)) }
    func add(_ one: PieceList.Bare) { mine.put(piece(one)) }

    func line(_ one: FoundPiece) -> String { Self.joined(one.composer, Self.play(guess(one)?.text), one.book.isEmpty ? "" : "in “\(one.book)”", one.library) }
    private func guess(_ one: FoundPiece) -> Guess? { list.guess(one.title, by: one.composer) }
    func add(_ one: FoundPiece) { hand(one.title, one.composer, guess(one)) }
    /// What is said of the levels of titles that nobody has graded.
    var guessed: String? { found.bare.contains { $0.guess != nil } ? "The levels are guessed. Two of three pieces lie within what is shown." : nil }

    private static func piece(_ title: String, _ composer: String, _ guess: Guess?) -> OwnPiece { OwnPiece(id: OwnPiece.id(title, composer), title: title, composer: composer, level: guess?.level, isGuessed: guess == nil ? nil : true, span: guess?.span) }

    /// The search is over with it, and a line at the top says what was added.
    func hand(_ title: String, _ composer: String, _ guess: Guess? = nil) {
        let own = Self.piece(title, composer, guess)
        mine.put(own)
        text = ""
        withAnimation { added = own.id }
    }
    var told: OwnPiece? { text.isEmpty ? added.flatMap { mine[$0] } : nil }
    func undo() { if let added { mine.remove(added) }; added = nil }
    func open() { (opened, added) = (added, nil) }

    // MARK: Files

    /// What goes into a file.
    struct Paper: FileDocument {
        static let readableContentTypes: [UTType] = [.json, .commaSeparatedText]
        let data: Data, type: UTType
        init(data: Data, type: UTType) { (self.data, self.type) = (data, type) }
        init(configuration: ReadConfiguration) throws { (data, type) = (configuration.file.regularFileContents ?? Data(), configuration.contentType) }
        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
    }

    func give(whole: Bool) {
        do { gives = Paper(data: whole ? try mine.whole() : Data(("\u{FEFF}" + mine.table()).utf8), type: whole ? .json : .commaSeparatedText) } catch {
            log.error("repertoire not given out: \(error)")
            message = "Not saved: \(error.localizedDescription)"
        }
    }
    func given(_ result: Result<URL, any Error>) { if case .failure(let error) = result { message = "Not saved: \(error.localizedDescription)" } }

    func take(_ result: Result<URL, any Error>, _ courses: Courses) {
        do {
            let url = try result.get(), secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url), taken = mine.take(data)
            log.notice("list taken in: \(url.lastPathComponent), \(data.count) bytes, \(taken.count) pieces, unclear \(taken.unclear.map(\.line))\(taken.count > 0 && taken.unclear.isEmpty ? "" : ", kept as " + log.keep(data, url.lastPathComponent))")
            unclear = taken.unclear
            if taken.unclear.isEmpty, taken.count == 0 { message = "No piece was found in the file." }
            if taken.count > 0 {
                Notices.shared.add(.init(id: "imported", text: "\(taken.count) piece\(taken.count == 1 ? "" : "s") imported", icon: "checkmark.circle"))
                Notices.shared.gap(breakAfter: 0)
            }
            choose(courses)
        } catch {
            log.error("list not opened: \(error)")
            message = "The file was not opened: \(error.localizedDescription)"
        }
    }

    // MARK: Lines of a file that fit several pieces or none

    /// It is this piece, or none of the list: then it is added as it is written.
    func settle(_ line: Repertoire.Unclear, _ work: ListedPiece?) {
        if let work { mine.add(work, line.state ?? .once) } else { mine.put(OwnPiece(id: "own-" + Pieces.newID(), state: line.state ?? .once, title: line.line, composer: "")) }
        leaveOut(line)
    }
    func leaveOut(_ line: Repertoire.Unclear) { unclear.removeAll { $0.id == line.id } }
    func leaveOutAll() { unclear = [] }
    var asksToLeave: String { "Leave out the other \(unclear.count == 1 ? "line" : "\(unclear.count) lines")?" }
}

// MARK: What the next pieces are set to

extension NextPieces.Wish {
    /// An area that is counted in the notes is worked on.
    subscript(_ area: Trained) -> Bool {
        get { focus.contains(area) }
        set { if newValue { focus.insert(area) } else { focus.remove(area) } }
    }
    /// A manner, a style or a kind of piece.
    subscript(_ aim: PieceAim) -> Bool {
        get { aims?.contains(aim.id) ?? false }
        set {
            var own = aims ?? []
            if newValue { own.insert(aim.id) } else { own.remove(aim.id) }
            aims = own.isEmpty ? nil : own
        }
    }
    mutating func takeWeakest() { (focus, aims) = ([], nil) }

    /// What the row says.
    var chosen: String {
        let names = Trained.allCases.filter(focus.contains).map(\.name) + (aims ?? []).compactMap(PieceAim.init(id:)).map(\.name).sorted()
        return names.isEmpty ? "Your weakest areas" : names.joined(separator: ", ")
    }
}

extension PieceList {
    /// The kinds of pieces in two menus: those that are styles, and the others.
    var styles: [String] { let kinds = kinds; return PieceAim.styles.filter(kinds.contains) }
    var otherKinds: [String] { kinds.filter { !PieceAim.styles.contains($0) } }
}
