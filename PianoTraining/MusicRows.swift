import Foundation

// What the page of the music shows and offers in which state (SightReadingView.swift).

extension Drawing {
    static let space = 180.0
    /// For the brace, left of the staves.
    static let margin = 400.0
}

/// The rows on the page, the headings over the exercises with what can be done there in a break, and the count-offs between them.
@MainActor struct MusicRows {
    let reader: SightReader
    /// A small area over the settings of a training: a row is seen whole there, and the count stands in the sign alone.
    var isBesideSettings = false
    private var isPlaying: Bool { reader.phase == .playing }

    // MARK: The count-off

    struct Counted { let row: SightReader.Row, beats: Int? }

    /// It stands over the exercise that it counts off, and goes to the top of the page with it. `rows`: those among which the row is drawn; the reader may have taken some off the page since.
    func countOff(over row: SightReader.Row, in rows: [SightReader.Row]) -> Counted? { row.line.start == 0 && row.id > 0 ? countOff(after: rows[row.id - 1]) : nil }
    /// Only while the exercise that it counts off is not there yet.
    func countOff(under row: SightReader.Row) -> Counted? { row.id == reader.rows.count - 1 ? countOff(after: row) : nil }
    private func countOff(after row: SightReader.Row) -> Counted? {
        guard !isBesideSettings, case .counted(let beats) = reader.ending(of: row) else { return nil }
        return .init(row: row, beats: beats)
    }

    // MARK: The rows

    /// As many exercises stand ready as the page has room for by the smallest so far, and one more: none is seen to come. `high`: the height of a row.
    func provide(_ high: (SightReader.Row) -> Double) {
        var count = 0
        // Those that come may be smaller still.
        while reader.page.height > 0, reader.rows.count > count {
            count = reader.rows.count
            let least = Dictionary(grouping: reader.rows) { ObjectIdentifier($0.passage) }.values.map { $0.reduce(0) { $0 + high($1) } }.min()!
            reader.room = Int((reader.page.height / least).rounded(.up)) + 1
        }
    }

    /// Numbers stand in place of the staves.
    func isChart(_ row: SightReader.Row) -> Bool { row.passage.tapping?.chart.isEmpty == false }

    /// The rows on the page, the present one at its top; at its lower edge the music goes on, and one more stands below it.
    func open(_ height: Double, _ high: (SightReader.Row) -> Double) -> ArraySlice<SightReader.Row> {
        let rows = reader.rows
        guard rows.indices.contains(reader.current) else { return rows[...] }
        // A page of numbers stands still, as long as all of it has room.
        let now = reader.current, own = isChart(rows[now]) ? rows.indices.filter { rows[$0].passage === rows[now].passage } : []
        let first = !own.isEmpty && rows[own.first!...own.last!].reduce(0, { $0 + high($1) }) <= height ? own.first! : now
        var last = first, room = height
        while last < rows.count, room > 0 { (room, last) = (room - high(rows[last]), last + 1) }
        return rows[first..<min(last + 1, rows.count)]
    }

    /// How wide the rows are drawn: over the page, at their size in hundredths; beside the settings no wider than lets each be seen whole, with both staves, but never under half of that. `rest`: what a row takes besides its staves.
    func width(_ page: CGSize, size: Int, rest: (SightReader.Row) -> Double) -> Double {
        let wide = max(1, (page.width - 40) * Double(size) / 100)
        guard isBesideSettings, let whole = reader.rows.map({ (page.height - rest($0)) * (Drawing.margin + reader.width) / Double($0.line.height) }).min() else { return wide }
        return max(wide / 2, min(wide, whole))
    }

    /// Where the rows begin under the top of the page, each below the one before, so that all move as one; nothing for one that has left the page. `top`: the number of the row that stands there, with a part while the page moves.
    nonisolated static func tops(_ rows: [(number: Int, height: Double)], at top: Double) -> [Double?] {
        var y = -rows.reduce(0) { $0 + $1.height * min(1, max(0, top - Double($1.number))) }
        return rows.map { row in
            defer { y += row.height }
            return y + row.height < 0.5 ? nil : y
        }
    }

    /// In a break, under the last line of one that was played by ear or in another key: the same, as it was to be played. While it is played, nothing comes between what stands there.
    func showsMoved(under row: SightReader.Row) -> Bool { !isPlaying && row.line.end >= row.passage.piece.ticks }

    // MARK: The heading

    /// Over its first line; a movement that follows the one before without a break has it only in a break.
    func hasHeading(_ row: SightReader.Row) -> Bool { row.line.start == 0 && (!row.passage.goesOn || !isPlaying) }

    /// What stands in it. The buttons stand at the count-off after it where nothing stands above it: they would push the music down there.
    func heading(_ passage: Passage) -> (isThere: Bool, hasButtons: Bool) {
        let isCounted = if case .counted = reader.rows.last(where: { $0.passage === passage }).flatMap(reader.ending) { true } else { false }
        let hasButtons = hasButtons(passage) && !(isBare(passage) && isCounted) || reader.canChoose(passage)
        return (passage.caption != nil || passage.target != nil || hasButtons, hasButtons)
    }
    /// The count-off after it has its buttons.
    func hasButtonsBelow(_ passage: Passage) -> Bool { hasButtons(passage) && isBare(passage) }

    private func hasButtons(_ passage: Passage) -> Bool { isWritten(passage) || reader.canRepeat(passage) }
    private func isBare(_ passage: Passage) -> Bool { passage.caption == nil && passage.target == nil && passage.octaves == nil && !passage.isPractice }

    /// The lines of the heading. `plays`: what the app plays of it, said before the rest of the last line.
    func words(_ passage: Passage) -> (large: [String], caption: (first: String, plays: String?, last: String)?) {
        let large = [passage.isPractice ? "Practice round: this one is not graded" : nil, passage.target.map { "\(passage.tapping?.isHeard == true ? "It sounds" : "Play it") in \($0.name), \(Options.steps(passage.shift))" }, passage.octaves].compactMap { $0 }
        return (large, passage.caption.map { caption in
            let lines = caption.components(separatedBy: "\n")
            return (lines.dropLast().map { $0 + "\n" }.joined(), passage.plays, lines.last!)
        })
    }

    // MARK: What can be heard, and what is made of it

    /// "As you played it".
    func canHear(_ passage: Passage) -> Bool { !isPlaying && reader.phase != .ready && passage.heard.count > 3 }
    /// "As written": what is at hand before a key was played, too, but for what is to be found by heart.
    func isWritten(_ passage: Passage) -> Bool { canHear(passage) || reader.phase == .paused && passage.secret.isEmpty && !passage.isWithheld && reader.rows.indices.contains(reader.current) && reader.rows[reader.current].passage === passage }
    func isHeard(_ passage: Passage, asWritten: Bool) -> Bool { reader.hearing.map { $0.passage === passage && $0.asWritten == asWritten } ?? false }

    /// An exercise of the bars that went wrong: the piece in which it stands, or the button that makes one.
    enum Made: Equatable { case there(String), offered }
    func made(_ passage: Passage) -> Made? {
        // That there is one says that something went wrong.
        if !canHear(passage) || passage.isWithheld { return nil }
        if let made = passage.made { return .there(made) }
        return passage.music.flatMap { passage.stumbled(in: $0.sheet) } != nil ? .offered : nil
    }

    // MARK: Below the music

    /// The count and what was said last. `isSigned`: the sign of the pedal stands there, alone where nothing was said yet.
    func says(isSigned: Bool) -> Bool { !reader.verdict.isAsking && (!isSigned || reader.report != nil || reader.phase != .stopped) }
    /// To be read from the piano: the figures come only with the pause.
    var figures: String? { isPlaying ? nil : reader.figures }
    var said: String? { isPlaying ? reader.verdict.said : nil }
    var canSkip: Bool { reader.phase != .stopped && !reader.verdict.isOpen }
    /// The keys and pedals that play it again, and that say that it is done: the right pedal belongs to the music here.
    func again(_ settings: Settings) -> [Int]? { reader.asksAgain ? settings[act: .again].filter { $0 != 64 || reader.course.subject == .notes } : nil }
    func done(_ settings: Settings) -> (words: String, keys: [Int], isPedal: Bool)? { reader.asksDone ? (reader.asksNext ? "Next movement" : "Done", settings[act: .done].filter { $0 != 64 }, !reader.awaitsNotes) : nil }
}

extension SightReader {
    /// The page has begun, or the work goes on.
    func begin(_ settings: Settings, waiting: Bool, part: Part?, anyway: Bool) { phase == .stopped ? start(settings, waiting: waiting, part: part, anyway: anyway) : resume() }

    /// The page of the music that is being played names the training; in Sight reading what is read.
    static func title(_ subject: Subject, home: Subject, _ settings: Settings, isPractice: Bool) -> String {
        isPractice ? "Automatic practice" : subject != .keys ? home.title : settings.autoKeys ? "Automatic" : settings.reading.isBookAlone ? Course.title(settings.grade) : "Sight reading"
    }
}

extension Practice {
    /// An area that is played from music goes by the session: it ends with it, and says how far it is.
    func lead(_ reader: SightReader) {
        reader.isOver = { self.isOver(after: $0, isFollowing: true) }
        reader.onClimb = { self.climb = $0 }
        reader.onEnd = { [unowned reader] in self.finish(share: reader.accuracy) }
    }
}

extension Settings {
    /// Coloured, and with a sign that says why. The app's verdict is told by both, also where they are switched off otherwise.
    func colors(in subject: Subject) -> Bool { noteColors || asksVerdict(subject) }
    func saysWhy(in subject: Subject) -> Bool { saysWhy || asksVerdict(subject) }

    /// How far off the beat is still green: set for each of three trainings by itself.
    static func timing(of subject: Subject) -> WritableKeyPath<Settings, Int> { switch subject { case .harmony: \.harmony.timing; case .leads: \.leads.timing; case .rhythm: \.rhythm.timing; default: \.timing } }
}

extension SightReader.Row {
    /// How a note stands there: with the colour of its mark, black, dark grey as one that may be left out, grey as one that is not to be played, or not at all.
    enum Look: Equatable { case mark(Mark), black, aside, grey }
    @MainActor func look(of note: Int, colored: Bool) -> Look? {
        guard passage.isSeen(note), passage.elsewhere(note) == nil else { return nil }
        if colored, let mark = passage.shown(note) { return .mark(mark) }
        return passage.isGrey(note) ? .aside : passage.isPlayed(note) ? .black : .grey
    }

    /// The wrong keys of this line. Without colours they are not drawn: in black they would be part of the music.
    @MainActor func extras(colored: Bool) -> [Passage.Extra] { colored ? passage.shownExtras.filter { $0.tick >= Double(line.start) && $0.tick < Double(line.end) && passage.isScored(at: $0.tick) } : [] }

    /// What was played in another octave than the page has it, in its colour; black without colours.
    @MainActor func elsewhere(colored: Bool) -> [(key: Passage.Extra, mark: Mark?)] {
        passage.piece.notes.indices.compactMap { index in
            let note = passage.piece.notes[index]
            guard note.start >= line.start, note.start < line.end, let key = passage.elsewhere(index) else { return nil }
            return (.init(key: key, staff: note.staff, tick: Double(note.start), after: Double(note.start), rest: nil), colored ? passage.shown(index) : nil)
        }
    }

    /// A key that was struck by ear stands in its octave, or in the nearest that the line has room for.
    @MainActor func placed(_ key: Int, _ staff: Int, near tick: Double = 0) -> Int {
        var key = key
        while height(of: key, staff, near: tick) < 0.5 * Drawing.space { key -= 12 }
        while height(of: key, staff, near: tick) > Double(line.height) - 0.5 * Drawing.space { key += 12 }
        return key
    }
    @MainActor func height(of key: Int, _ staff: Int, near tick: Double = 0) -> Double {
        Double(staff == 0 ? line.staves[0] : line.staves.last!) + Double((staff == 0 ? 38 : 26) - passage.written(key, near: tick).step) * Drawing.space / 2
    }
    /// For as long as it was down, where there is a beat, up to the end of its line.
    @MainActor func held(_ press: Passage.Press, at x: Double) -> ClosedRange<Double>? {
        guard let end = press.end, !passage.isOpenEnded else { return nil }
        let from = x + 1.18 * Drawing.space, to = end >= Double(line.end) ? line.x(Double(line.end) - 1) : line.x(end)
        return to > from ? from...to : nil
    }

    /// What was struck of an exercise by ear, as far as it is shown, with its place in this line. Without a beat one after the other, the last ones that there is room for: they tell no lengths.
    @MainActor var presses: [(press: Passage.Press, x: Double)] {
        guard !passage.presses.isEmpty else { return [] }
        guard passage.isOpenEnded else {
            return passage.presses.compactMap { own in
                let tick = min(own.tick, Double(passage.piece.ticks) - 1)
                // The note that is given stands there itself.
                guard tick >= Double(line.start), tick < Double(line.end), own.note.map(passage.isSeen) != true else { return nil }
                return (own, line.x(tick))
            }
        }
        // After the one that is given; keys that are struck together stand together.
        let step = 3 * Drawing.space, lines = passage.piece.lines, first = passage.piece.notes.indices.contains(where: passage.isSeen) ? 1 : 0
        let rooms = lines.map { max(1, Int(($0.x(Double($0.end) - 1) - $0.x(Double($0.start))) / step)) }, before = lines.indices.filter { lines[$0].start < line.start }.reduce(0) { $0 + rooms[$1] }
        let room = lines.firstIndex { $0.start == line.start }.map { rooms[$0] } ?? 0
        var places: [Int] = []
        for (index, own) in passage.presses.enumerated() { places.append(index == 0 ? first : places.last! + ((own.tick - passage.presses[index - 1].tick) * passage.pace < 0.06 ? 0 : 1)) }
        let over = max(0, places.last! + 1 - rooms.reduce(0, +))
        return zip(passage.presses, places).compactMap { own, place in
            let place = place - over - before
            return place >= 0 && place < room && (over == 0 || place + before >= first) ? (own, line.x(Double(line.start)) + Double(place) * step) : nil
        }
    }
}

/// Whose turn it is, as the sign of it says (TurnSign.swift).
extension Turn {
    var words: String {
        switch self {
        case .listen: "Listen"
        case .soon: "Your turn in"
        case .play: "Play"
        }
    }
    var spoken: String { if case .soon(let left) = self { "\(words) \(left)" } else { words } }
    var picture: String {
        switch self {
        case .listen: "ear"
        case .soon: "metronome"
        case .play: "pianokeys"
        }
    }
}
