import SwiftUI

/// "What is this piece?" (IdentifyView.swift): what is offered there, which pieces stand in which part of the list, which one is heard, and what comes on the user's list.
@MainActor @Observable
final class IdentifyDesk {
    let search: PieceSearch
    private let mine: Repertoire
    private(set) var playing: Int?
    /// How often something was played: the end of an earlier one says nothing.
    @ObservationIgnored private var turn = 0
    /// The page of a piece lies above this one.
    @ObservationIgnored var isBelow = false
    var showsCamera = false
    var isNaming = false
    /// The piece that was put on the user's list last, and the page that is opened from the line that says so.
    private(set) var added: String?
    var opened: String?

    init(_ search: PieceSearch? = nil, _ mine: Repertoire? = nil) { (self.search, self.mine) = (search ?? PieceSearch(), mine ?? .shared) }

    private var list: PieceList { mine.list }

    /// The line at the top that says what was put on the list.
    var told: OwnPiece? { added.flatMap { mine[$0] } }
    func undo() { if let added { mine.remove(added) }; added = nil }
    func open() { opened = added }

    func appear() { isBelow = false }
    func disappear(_ player: Player) {
        stop(player)
        if !isBelow { search.leave() }
    }

    // MARK: Play or show it

    /// Before anything was looked for.
    var hint: String? { search.phase == .empty ? "Play some of the piece, from anywhere, as long as you like. 40 notes or more work best. For a picture, the first lines of the music are enough." : nil }
    /// More can be added to what was played.
    var goesOn: Bool { !search.heard.notes.isEmpty && search.origin == .keys }   // no fault: a picture takes away what was played
    var begin: String { search.heard.notes.isEmpty ? "Record" : "Start over" }

    func record(more: Bool, _ player: Player) {
        stop(player)
        search.record(more: more)
    }
    /// The keyboard came or went: what was played until then is looked for.
    func keyboard(isGone: Bool) { if isGone { search.stop() } }

    func photograph(_ player: Player) { player.stop(); showsCamera = true }
    func show(_ player: Player, _ open: @escaping () -> PieceSearch.Picture) {
        showsCamera = false
        stop(player)
        search.look(open)
    }

    private func stop(_ player: Player) {
        player.stop()
        playing = nil
    }

    // MARK: What it may be

    struct Row {
        /// Its number on the user's list, where it is or would be.
        let id: String
        let title: String, composer: String, detail: String
        let match: Identifier.Match?, source: Identifier.Piece.Source?
        var more: String { [composer, detail].filter { !$0.isEmpty }.joined(separator: " · ") }
        var warning: String? { source == .unsure ? "The name is not checked" : nil }
    }

    /// By the words above the music, and what the music says to that.
    var heading: (row: Row, says: String)? {
        search.named.map { named in
            (Row(id: named.work.id, title: named.work.title, composer: list.composer(named.work), detail: detail(named.work), match: named.match, source: nil), named.fits ? "The music fits too." : "Only the words say so: the music was not recognised.")
        }
    }
    var likely: (title: String, matches: ArraySlice<Identifier.Match>)? {
        search.likely > 0 ? (search.likely == 1 ? "Likely" : "Likely, the best first", search.matches.prefix(search.likely)) : nil
    }
    /// The others, and nothing of them where there was too little to look for.
    var others: (title: String, matches: ArraySlice<Identifier.Match>)? {
        let others = search.matches.dropFirst(search.likely)
        return others.isEmpty ? nil : (isFound ? "Unlikely from here on" : "Not certain, the best first", others)
    }
    var isTooFew: Bool { others == nil && !isFound }

    private var isFound: Bool { search.likely > 0 || search.named?.fits ?? false }
    var offersEveryKey: Bool { !search.isEveryKey && !search.matches.isEmpty && !isFound }

    /// What to do where nothing fits well.
    var advice: String? {
        isFound ? nil : search.origin == .picture ? "None of them fits well: the piece may be missing here, as most film and pop music is." : search.heard.notes.count < 40 ? "\(search.heard.notes.count) note\(search.heard.notes.count == 1 ? " is" : "s are") few. Record more, or play one to hear whether it is the piece."
            : "None of them fits well: the piece may be missing here, as most film and pop music is. Play one to hear the passage that fits best."
    }

    func row(_ match: Identifier.Match) -> Row {
        let piece = search.piece(match), work = piece.id.flatMap { list[$0] }
        return Row(id: work?.id ?? (match.piece < 0 ? piece.id : nil) ?? OwnPiece.id(piece.title, piece.composer), title: work?.title ?? piece.title, composer: work.map(list.composer) ?? piece.composer, detail: work.map(detail) ?? "", match: match, source: piece.source)
    }

    /// What it is a part of, and its levels.
    private func detail(_ work: ListedPiece) -> String { [work.of ?? "", work.levels].filter { !$0.isEmpty }.joined(separator: " · ") }

    /// How it stands on the user's list.
    func state(_ row: Row) -> String? { mine[row.id]?.state.rawValue }

    func everyKey(_ player: Player) { player.stop(); search.everyKey() }

    /// The passage that fits is heard; tapped again, it stops.
    func play(_ match: Identifier.Match, _ player: Player) {
        if playing == match.piece { player.stop(); return playing = nil }
        let notes = search.notes(match)
        guard let last = notes.map({ $0.time + $0.length }).max() else { return }
        do { _ = try player.perform(notes.map { Sheet.Sounding(key: $0.key, on: $0.time, off: $0.time + $0.length) }) } catch { return log.error("not played: \(error, privacy: .public)") }
        (playing, turn) = (match.piece, turn + 1)
        Task { [turn] in
            try? await Clock.wait(last + 0.3)
            if self.turn == turn { playing = nil }
        }
    }

    // MARK: The user's list

    func askName(_ player: Player) { player.stop(); isNaming = true }

    /// The piece has this name, and the next search finds it.
    func name(_ work: ListedPiece?, _ title: String, _ composer: String) {
        let own = work.map { mine.add($0) } ?? OwnPiece(id: OwnPiece.id(title, composer), title: title, composer: composer)
        if work == nil { mine.put(own) }
        search.name(own.id, own.title, own.composer)
        withAnimation { added = own.id }
    }

    func add(_ row: Row) {
        if let work = list[row.id] { mine.add(work) } else { mine.put(OwnPiece(id: row.id, title: row.title, composer: row.composer)) }
        withAnimation { added = row.id }
    }
}

/// What is written for the name of a piece that was not found: one of the list, or as it is written.
struct PieceName {
    var title = "", composer = ""
    var written: (title: String, composer: String) { (title.trimmingCharacters(in: .whitespaces), composer.trimmingCharacters(in: .whitespaces)) }
    func found(in list: PieceList) -> [ListedPiece] { written.title.count < 3 ? [] : list.search("\(written.composer) \(written.title)", most: 20).works }
}
