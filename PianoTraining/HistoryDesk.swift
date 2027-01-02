import Foundation

/// What the page of the history shows: the days with what was asked for of them.
@MainActor @Observable
final class HistoryList {
    enum Which: String, CaseIterable { case all = "Everything", trouble = "Wrong or under 90%", left = "Skipped or left" }

    let reader: HistoryReader
    var text = ""
    var which = Which.all
    /// Of one training alone.
    var subject: Subject?
    /// What the search goes through, by the entry: made once, when its day is read.
    @ObservationIgnored private var words: [String: (tries: Int, text: [String])] = [:]

    init(_ reader: HistoryReader? = nil, only subject: Subject? = nil) { (self.reader, self.subject) = (reader ?? HistoryReader(), subject) }

    /// The trainings of which something stands there, in the order of every list.
    var subjects: [Subject] {
        let all = Set(reader.days.flatMap(\.entries).map(\.subject))
        return Category.allCases.flatMap(\.subjects).filter { all.contains($0) || $0 == subject }
    }

    var days: [History.Day] {
        let asked = Self.plain(text)
        if asked.isEmpty, which == .all, subject == nil { return reader.days }
        return reader.days.compactMap { day in
            let own = day.entries.filter { takes($0, asked) }
            return own.isEmpty ? nil : History.Day(id: day.id, entries: own)
        }
    }
    private func takes(_ entry: History.Entry, _ asked: [String]) -> Bool {
        guard subject == nil || entry.subject == subject else { return false }
        switch which { case .all: break; case .trouble: guard entry.hadTrouble else { return false }; case .left: guard entry.tries.contains(where: { if case .left = $0.end { true } else { false } }) else { return false } }
        if asked.isEmpty { return true }
        if words[entry.id]?.tries != entry.tries.count { words[entry.id] = (entry.tries.count, Self.plain(HistoryThing(entry).words)) }
        let own = words[entry.id]!.text
        return asked.allSatisfy { word in own.contains { $0.hasPrefix(word) } }
    }
    /// "Für Elise" is found by "fur elise", and "Chopin's" by "chopin".
    private static func plain(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en")).split { !$0.isLetter && !$0.isNumber && $0 != "♯" && $0 != "♭" }.map(String.init)
    }

    /// Why the page has nothing on it.
    func empty(_ days: [History.Day]) -> String? {
        guard days.isEmpty else { return nil }
        if !reader.isWhole { return "Reading…" }
        return reader.days.isEmpty ? "Nothing was played yet. What you play, hear and answer in any training stands here afterwards." : "Nothing like that stands in your history."
    }

    /// "Today", "Yesterday", "Saturday, 26 December 2026".
    static func name(_ day: String, now: Date = .practice) -> String {
        guard let date = Statistics.date(day) else { return day }
        let today = Calendar.current.startOfDay(for: now)
        if date == today { return "Today" }
        if date == Calendar.current.date(byAdding: .day, value: -1, to: today) { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
    }
}

/// The page of one entry: its tries, its notes, and what can be done with it.
@MainActor @Observable
final class HistoryDesk {
    private(set) var thing: HistoryThing
    private let player: Player
    /// Read when the page opens: of a whole tune the drawing takes a moment.
    private(set) var notes: HistoryThing.Notes?
    private(set) var plays: [Int: [Work.Play]] = [:]
    /// The try whose bars are shown alone; at first all of the day together, so that a place that was hard is still seen once it went well.
    private(set) var shown: Int?
    /// How the same thing went on other days: the day, and what its row says.
    private(set) var otherDays: [(day: String, result: String)] = []
    private let reader: HistoryReader?
    private(set) var listening: (start: Double, clock: Sheet.Clock?)?
    private(set) var message: String?
    /// A piece, or a training with this one thing in it, that was opened from here.
    var opened: String?
    var drill: PieceDesk.Exercise?

    init(_ entry: History.Entry, _ player: Player, _ reader: HistoryReader? = nil) { (thing, self.player, self.reader) = (HistoryThing(entry), player, reader) }

    var entry: History.Entry { thing.entry }
    var isOpen: Bool { entry.isOpen }

    func read() {
        guard notes == nil else { return }
        notes = thing.notes()
        mark()
        otherDays = isOpen ? [] : reader?.others(entry).map { ($0.day, HistoryThing($0).result) } ?? []
    }

    private func mark() {
        var own = entry
        if let shown { own.tries = [own.tries[shown]] }
        plays = notes.map { HistoryThing(own).plays(on: $0.sheet) } ?? [:]
    }
    /// That try alone; once more, all of them together.
    func show(_ row: Int) {
        shown = shown == row ? nil : row
        mark()
    }

    /// Of a question by ear that got no answer: the user wants to know what it was.
    func tell() {
        thing = HistoryThing(entry.told)
        read()
    }

    // MARK: The tries

    struct Row: Identifiable, Equatable { let id: Int, when: String, how: String, more: String
        /// Its bars can be shown by themselves.
        var hasBars = false
    }
    /// The last one first.
    var rows: [Row] {
        entry.tries.enumerated().reversed().map { number, one in
            Row(id: number, when: one.at.formatted(date: .omitted, time: .shortened), how: Self.how(one, isQuestion: entry.isQuestion), more: one.isOpen ? "" : more(one.line), hasBars: notes != nil && entry.graded.count > 1 && one.share != nil && one.line.notes.contains { $0.count > 3 && $0[3] >= 0 })
        }
    }
    static func how(_ one: History.Try, isQuestion: Bool) -> String {
        switch one.end {
        case .left(let how): HistoryThing.left(how)
        case .round: "Practice round"
        case .free, .graded:
            isQuestion ? one.share == 1 ? "Right" : "Wrong" : "\(AtSight.percent(one.share ?? 0))% right" + (one.end == .free ? ", in free tempo" : "")
        }
    }
    private func more(_ line: History.Line) -> String {
        if entry.subject == .mistakes { return "" }
        guard line.chord != nil || !line.asked.isEmpty else {
            return [line.tempo.flatMap { line.kind == "free" || line.kind == "spare, no beat" ? nil : "tempo \($0)" }, line.hand.map { $0 == 0 ? "right hand" : "left hand" }].compactMap { $0 }.joined(separator: " · ")
        }
        let tone = line.tone ?? MusicKey(rawValue: 7)
        // Of notes without a chord or a key the octave is a part of the answer.
        func names(_ keys: [Int]) -> String { keys.map { line.chord == nil ? Rapid.name("\($0)")! : Chord.name(tone.written($0).note) }.joined(separator: " ") }
        // What was said at the end tells it best; a melody's name stands above the page already.
        let says = line.says.flatMap { $0.isEmpty || $0 == line.title || $0 == thing.name ? nil : $0 }
        return [line.symbol.flatMap { Int($0) == nil ? "written \($0)" : nil } ?? (entry.key == nil ? line.tone?.name : nil), says ?? (line.asked.isEmpty ? nil : "asked: \(names(line.asked))"),
                line.right == false && !line.played.isEmpty ? "played: \(names(line.played))" : nil].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Hearing it

    /// The notes of a question without a page: one after the other, those of a chord together.
    private var sounds: [Sheet.Sounding]? {
        guard let line = entry.tries.reversed().lazy.map(\.line).first(where: { !$0.asked.isEmpty || $0.chord != nil }), entry.subject != .mistakes else { return nil }
        let chord = entry.subject == .chords ? line.chord.flatMap { Chord(id: $0) } : nil, keys = chord?.notes.map(\.key) ?? line.asked
        guard !keys.isEmpty else { return nil }
        let isTogether = chord != nil || line.chord.flatMap(Quiz.kind) == .chord || line.chord?.hasPrefix("interval:t") == true
        return keys.enumerated().map { Sheet.Sounding(key: $1, on: isTogether ? 0 : 0.5 * Double($0), off: isTogether ? 1.5 : 0.5 * Double($0) + 0.48) }
    }
    var canListen: Bool { !isOpen && (notes != nil || sounds != nil) }
    func listen() {
        do {
            if let sheet = notes?.sheet {
                let tempo = entry.graded.last?.line.tempo ?? Int(sheet.speed(at: 0).rounded()), order = sheet.order, clock = sheet.clock(tempo: tempo, order: order)
                end(try player.perform(sheet.sounding(tempo: tempo, order: order)), clock, clock.end)
            } else if let sounds { end(try player.perform(sounds), nil, sounds.map(\.off).max()!) }
        } catch {
            log.error("history: not played: \(error, privacy: .public)")
            message = "The iPad cannot play it just now."
        }
    }
    private func end(_ start: Double, _ clock: Sheet.Clock?, _ seconds: Double) {
        listening = (start, clock)
        Task {
            try? await Clock.wait(start - SightReader.now + seconds)
            if listening?.start == start { listening = nil }
        }
    }
    func hush() {
        guard listening != nil else { return }
        listening = nil
        player.stop()
    }
    /// Where the music is now, in ticks.
    func position(_ begins: [Int]) -> Double? {
        guard let listening, let clock = listening.clock else { return nil }
        let tick = clock.tick(SightReader.now - listening.start)
        return tick < Double(begins.last ?? 0) ? tick : nil
    }

    // MARK: Going on with it

    /// The same notes, as often as one likes.
    var canPractise: Bool { notes != nil || { if case .piece = thing.origin { !isOpen } else { false } }() }
    func practise() {
        hush()
        guard let work = thing.work() else { return message = "Its notes cannot be opened." }
        if Pieces.shared[work.id] == nil { Pieces.shared.save(work) }
        log.notice("history: \(self.entry.what, privacy: .public) is practised again as \(work.id, privacy: .public)")
        opened = work.id
    }

    /// Its training, with this alone in it. What was not answered yet can be asked again without being named.
    var trainWord: String? {
        guard let own = thing.exercise(Store.shared.settings) else { return nil }
        // A melody is drawn from many each time: the same one comes again under "Practise it".
        return entry.isQuestion ? entry.tries.contains { History.isDrawn($0.line) } ? "Ask me more like it" : "Ask me again" : "Train it in “\(own.subject.title)”"
    }
    func train() {
        hush()
        drill = thing.exercise(Store.shared.settings)
    }

    /// The whole piece or tune; nothing where it is open as a whole already.
    var wholes: [String] { thing.wholeWithOthers(Store.shared.settings) != nil ? ["The whole piece"] : thing.wholes.map(\.word) }
    /// It is from a longer piece of which the app has no score.
    var lacksWhole: Bool { if case .extract = thing.origin { !isOpen && thing.whole == nil } else { false } }
    func openWhole(_ number: Int = 0) {
        hush()
        if let own = thing.wholeWithOthers(Store.shared.settings) { return drill = own }
        do { opened = try thing.wholes[number].open().id } catch {
            log.error("history: the whole of \(self.entry.what, privacy: .public) does not open: \(error, privacy: .public)")
            message = "The whole piece cannot be opened."
        }
    }

    /// How a bar went in what is shown, by the shares of Learn a piece (PieceDesk.went).
    func went(_ bar: Int) -> Mark? {
        guard let own = plays[bar], !own.isEmpty else { return nil }
        let share = own.reduce(0) { $0 + $1.share } / Double(own.count)
        return share < 0.75 ? .wrong : share < 0.95 || own.contains { $0.isWrong == true } ? .off : .right
    }
}
