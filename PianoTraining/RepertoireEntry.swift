import Foundation

/// The page of one piece of the repertoire (RepertoirePiece in RepertoireView.swift): what it says of the piece, and what the user's entries and the work on it change in the list.
@MainActor struct RepertoireEntry {
    let id: String
    /// It is read once or twice and not learned: it goes on no list.
    var isSight = false
    /// Its name, where it is in no list.
    var named: (title: String, composer: String)?
    var mine = Repertoire.shared

    var work: ListedPiece? { mine.list[id] }
    var own: OwnPiece? { mine[id] }
    var title: String { work?.title ?? own?.title ?? named?.title ?? "" }
    var composer: String { work.map(mine.list.composer) ?? own?.composer ?? named?.composer ?? "" }
    /// Its page at IMSLP.
    var address: String? { work?.page ?? mine.list.page(title: title, composer: composer) }

    // MARK: What it says

    var about: String { [composer, work?.of ?? "", work?.era?.name ?? "", work?.bars.map { "\($0) bars" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ") }

    /// How hard it may be, where nobody has graded it and it is not on the user's list.
    var guess: String? { work == nil && own == nil ? mine.list.guess(title, by: composer)?.text : nil }
    /// What is said of a level that the app guessed.
    var estimated: String? { own.flatMap { $0.isGuessed == true ? "The app’s guess\($0.byNotes == true ? " from the notes" : ""): two of three such pieces lie within it. Set the level if you know better." : nil } }

    /// How hard it is for this user, where other pieces have shown it.
    var forYou: (level: String, why: String)? {
        guard let play = work?.play, let shift = OwnLevels(mine.all, mine.list, .shared).shift[id] else { return nil }
        return ("about \((play + shift).formatted(.number.precision(.fractionLength(1))))", shift > 0 ? "It took you more practice than other pieces of its level. Next pieces counts with it." : "It took you less practice than other pieces of its level. Next pieces counts with it.")
    }

    /// What it trains clearly, the most first.
    var trains: String? {
        guard let work else { return nil }
        let trains = Trained.allCases.filter { work.strength($0) >= 75 }.sorted { work.strength($0) > work.strength($1) }
        return trains.isEmpty ? nil : trains.prefix(5).map(\.name).joined(separator: ", ")
    }

    var isPlayedToday: Bool { own?.played.contains { Calendar.current.isDate($0, inSameDayAs: .practice) } ?? false }
    var lastPlayed: Date? { own?.played.max() }
    /// Only what can be played is kept ready.
    var ready: (isOn: Bool, back: Date?)? { own.flatMap { $0.state == .can ? ($0.pause != nil, $0.due) : nil } }
    /// What is in no list has the name and the level that the user gives it.
    var isOwn: Bool { own != nil && work == nil }

    static func line(_ part: ListedPiece) -> String { part.levels + (part.isTyped ? " · score in the app" : "") }
    func line(_ other: ListedPiece) -> String { "\(mine.list.composer(other)) · \(other.levels)" }

    /// Easier (-1), alike and harder pieces.
    static let ways = [(-1, "Easier, of the same kind"), (0, "More like this"), (1, "Harder, of the same kind")]
    func like() async -> [Int: [ListedPiece]] {
        guard let work else { return [:] }
        let list = mine.list
        return await Task.detached { Dictionary(uniqueKeysWithValues: [-1, 0, 1].map { ($0, list.like(work, $0)) }) }.value
    }

    // MARK: What changes it

    func change(_ how: (inout OwnPiece) -> Void) {
        guard var own else { return }
        how(&own)
        mine.put(own)
    }

    /// Comes back after 7 days at first.
    func keep(ready: Bool) { change { $0.pause = ready ? 7 : nil } }
    /// The user knows better than the app's estimate.
    func set(level: Double?) { change { ($0.level, $0.isGuessed, $0.span) = (level, false, nil) } }

    /// `false`: it is asked first, as what is kept nowhere else would go with it. Nothing: off the list.
    @discardableResult func set(_ state: OwnPiece.State?) -> Bool {
        guard let state else {
            if own?.isKept == true { return false }
            mine.remove(id)
            return true
        }
        if let work { mine.add(work, state) } else {
            var own = own ?? OwnPiece(id: id, title: title, composer: composer)
            mine.move(&own, state)
            mine.put(own)
        }
        return true
    }

    /// A piece that was taken off the list and added again has its notes again. `use`: those of the scores that came in.
    func known(_ use: () -> String?) {
        guard let own, own.work.flatMap({ Pieces.shared[$0] }) == nil, let work = use() else { return }
        change { $0.work = work }
    }

    /// The notes that open, or why none do.
    enum Opened: Equatable { case notes(String), problem(String) }

    /// Opens notes in Pieces: these, or the ready score of the list. `works`: to work on them, not only to look.
    func open(_ notes: String?, works: Bool) -> Opened {
        if let notes, Pieces.shared[notes] != nil { if works { begin(notes) }; return .notes(notes) }
        guard let work, let (entry, shelf) = Pieces.shared.score(of: work) else {
            log.error("no score to open of \(id): \(Pieces.shared.scores?.entries.count ?? 0) scores are here")
            return .problem("The score is not in this copy of the app.")
        }
        do {
            let piece = try Pieces.shared.open(entry, of: shelf)
            log.notice("\(works ? "work on" : "a look at") \(work.id, privacy: .public): score \(entry.id, privacy: .public) of \(shelf.id, privacy: .public), \(piece.sheet.bars.count) bars")
            if works { begin(piece.id) }
            return .notes(piece.id)
        } catch {
            log.error("\(entry.title, privacy: .public): \(error, privacy: .public)")
            return .problem("“\(entry.title)” cannot be shown.")
        }
    }

    /// Work on a piece puts it among those that are learned.
    private func begin(_ notes: String) {
        if isSight, own == nil { mine.readAtSight(id) } else if own == nil || own?.state == .want { set(.learning) }
        change { $0.work = notes }
    }
}

extension OwnPiece {
    /// The days on which it was played, the book and the remarks are kept nowhere else.
    var isKept: Bool { !played.isEmpty || !book.isEmpty || !note.isEmpty }
    var loss: String { isKept ? "The days on which you played it, its book and your remarks go with it." : "Nothing else goes with it." }
}

/// The time that a piece kept ready takes, once it has come back, belongs to the day's share for what comes back.
@MainActor struct ReturnTime {
    private var isBack = false

    nonisolated init() {}

    mutating func turn(isPlayed: Bool, _ work: String) {
        if isPlayed {
            isBack = Repertoire.shared.isDue(work: work)
            if isBack { Returning.shared.count(isBack: false) }
        } else if isBack {
            isBack = false
            Returning.shared.count(isBack: true)
        }
    }
}
