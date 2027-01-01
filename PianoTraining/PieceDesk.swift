import SwiftUI

/// What is chosen of a piece on its page, what is offered for it, and what plays (PieceView in PiecesView.swift).
@MainActor @Observable final class PieceDesk {
    /// An exercise for what a passage needs: of Technique, or of two hands that divide the beat differently.
    struct Exercise: Hashable {
        let settings: Settings
        var subject = Subject.technique
        /// Of Rapid fire by ear, whose settings name no questions: only these are asked.
        var items: [String] = []
        static func == (a: Exercise, b: Exercise) -> Bool { a.settings == b.settings && a.subject == b.subject && a.items == b.items }
        func hash(into hasher: inout Hasher) { hasher.combine(settings.technique.materials) }
    }

    let id: String, course: Course, player: Player
    private var pieces: Pieces { .shared }
    private var settings: Settings { get { Store.shared.settings } set { Store.shared.settings = newValue } }

    private var marked: Range<Int>?
    var hand = 2
    var sharps: Int?
    var part: SightReader.Part?
    var drill: Exercise?
    var draft: Draft?
    private(set) var listening: (start: Double, bars: Range<Int>, clock: Sheet.Clock)?
    private(set) var message: String?
    var showsSettings = false
    var showsOptions = false
    var prints = false
    var showsPages = false
    var showsScores = false
    /// Other notes of the piece, opened from its scores.
    var other: String?

    init(_ id: String, _ course: Course, _ player: Player) { (self.id, self.course, self.player) = (id, course, player) }

    var piece: Work? { pieces[id] }
    /// The pages that its notes were read from.
    var original: Taken? { piece.flatMap(Originals.shared.pages) }
    func show(_ new: Work) {
        (showsPages, showsScores) = (false, false)
        if new.id != id { other = new.id }
    }

    // MARK: What is chosen

    /// Bars that a change of the notes took away are no longer chosen.
    var chosen: Range<Int>? {
        get { marked.map { $0.clamped(to: 0..<(piece?.sheet.bars.count ?? 0)) }.flatMap { $0.isEmpty ? nil : $0 } }
        set { marked = newValue }
    }
    /// By a finger: what was said of the bars before goes.
    func choose(_ bars: Range<Int>?) { (chosen, message) = (bars, nil) }
    var bars: Range<Int> { chosen ?? 0..<(piece?.sheet.bars.count ?? 0) }
    /// Of the first bar that is played.
    var tempo: Int { max(10, Int((piece.map { $0.sheet.speed(at: bars.isEmpty ? 0 : bars.lowerBound) } ?? 60) * Double(settings.playing.tempo) / 100)) }
    /// By the beats of the first bar that is played.
    func shown(_ tempo: Int) -> String { (piece?.sheet.metres[bars.lowerBound].tempo(tempo)) ?? "\(tempo) quarter notes a minute" }

    func part(at tempo: Int) -> SightReader.Part {
        SightReader.Part(id: id, bars: bars, tempo: tempo, sharps: sharps, hand: hand == 2 ? nil : hand, isFree: settings.playing.isFree, repeats: settings.playing.repeats, pushes: settings.playing.pushes, asPrinted: settings.playing.asPrinted)
    }

    // MARK: What the page says

    /// Bars of which not all notes could be drawn.
    static func missing(_ missing: Set<Int>, of piece: Work) -> String? {
        let missing = missing.sorted()
        return missing.first.map { bar in (missing.count == 1 ? piece.sheet.name(bar..<bar + 1).capitalizedFirst + " is" : "Bars \(missing.map { "\(piece.sheet.number($0))" }.joined(separator: ", ")) are") + " missing here. The app has noted why." }
    }

    /// It was pushed to its limit today, each of its movements.
    var rests: Bool { settings.playing.pushes && !settings.playing.isFree && (piece.map { part(at: tempo).movements(of: $0.sheet) } ?? []).allSatisfy { Speeds.shared.rests($0.speed, 0) } }
    func fastest(_ piece: Work) -> String? {
        let all = part(at: tempo).movements(of: piece.sheet), best = all.compactMap { own in
            Speeds.shared.best[own.speed + ":0"].map { best in
                let name = all.count > 1 ? piece.sheet.movements.first { $0.contains(own.bars.lowerBound) }.flatMap(piece.sheet.name(ofMovement:)).map { "\($0) " } ?? "" : ""
                return "\(name)\(piece.sheet.metres[own.bars.lowerBound].tempo(best.tempo)), \(best.at.formatted(date: .abbreviated, time: .omitted))"
            }
        }
        return best.isEmpty ? nil : "Fastest clean: " + best.joined(separator: " · ")
    }

    /// How the last plays of a bar went; nothing where it was not played yet.
    func went(_ bar: Int, _ piece: Work) -> Mark? {
        guard let plays = piece.plays[bar]?.suffix(3), !plays.isEmpty else { return nil }
        let share = plays.reduce(0) { $0 + $1.share } / Double(plays.count)
        return piece.isWeak(bar) || share < 0.75 ? .wrong : share < 0.95 || plays.contains(where: \.isSlow) ? .off : .right
    }

    /// The left hand of the one bar that is chosen, if it can go under other chords and does not yet.
    var accompaniment: Accompaniment? {
        guard chosen?.count == 1, let bar = chosen?.lowerBound, let piece, let own = Accompaniment(piece.sheet, bar: bar, id: "\(id)/\(bar)"), !settings.harmony.own.contains(where: { $0.id == own.id }) else { return nil }
        return own
    }

    /// So many keys the chosen bars need, where the keyboard in use has too few for them.
    func lacks(_ piece: Work) -> Int? {
        guard !settings.room.isWhole, let first = bars.first else { return nil }
        let up = sharps.map { 7 * ($0 - piece.sheet.sharps(at: first)) } ?? 0
        return settings.room.lacks(piece.sheet.bars[bars].flatMap { $0.voices.filter { hand == 2 || $0.staff == hand }.flatMap { $0.events.flatMap { $0.pitches.map { $0.key + up } } } })
    }
    func lacksWords(_ piece: Work) -> String? { lacks(piece).map(settings.room.needs) }
    /// What the button says that plays it, and whether it does.
    func playWord(_ isConnected: Bool) -> String { !isConnected ? "Keyboard disconnected" : rests ? "Play it anyway" : "Play" }
    func canPlay(_ piece: Work, _ isConnected: Bool) -> Bool { lacks(piece) == nil && isConnected }

    func isPractised(_ piece: Work, _ apart: Int? = nil) -> Bool { piece.excerpts.contains { $0.bars == bars && $0.isOn && $0.apart == apart } }
    /// The upper line in both hands, so many octaves apart.
    func canPractise(_ piece: Work, _ apart: Int) -> Bool { !isPractised(piece, apart) && piece.fits(bars, apart) }

    // MARK: What the app reads better by now

    /// What a later version of the app read otherwise in its picture; whether it would have to be read anew for that, and how far that is.
    private(set) var changes: [ScanKept.Change] = []
    private(set) var isOld = false
    private(set) var progress: Double?

    func look() async {
        guard let piece, piece.source == .picture else { return }
        let own = await pieces.reading(id)?.changes ?? [], isOld = await PhotoReader.isOld(piece)
        if !Task.isCancelled { (changes, self.isOld) = (own, isOld) }
    }

    /// Those that stand in the piece; the others are only offered.
    private var made: [ScanKept.Change] { changes.filter(\.isMade) }
    /// Which bars were corrected, and which are only read otherwise: the user looks at them, takes them back, or is content.
    func later(_ piece: Work) -> [String] {
        let offered = changes.filter { !$0.isMade }
        return [made.isEmpty ? nil : "The app reads this page better now. It corrected \(piece.sheet.names(made)).",
                offered.isEmpty ? nil : "\(made.isEmpty ? "The app now reads" : "It also reads") \(piece.sheet.names(offered)) otherwise. \(offered.count == 1 ? "It stays as you have it" : "They stay as you have them"), and you choose bar by bar."].compactMap(\.self)
    }
    var lookWord: String { "Look at \(changes.count == 1 ? "it" : "them")" }
    var backWord: String? { made.isEmpty ? nil : made.count == 1 ? "Take it back" : "Take all back" }
    var leaveWord: String { made.isEmpty ? "Leave all as it is" : "All right" }

    /// The editor at the first of them.
    func look(at piece: Work) { if let first = changes.first?.bar { draft = Draft(piece, picture: picture, bars: first..<first + 1, isNew: false) } }
    func settle(takesBack: Bool) async { await pieces.settle(id, takesBack: takesBack); await look() }

    /// The picture of a piece from before its reading was kept.
    func readAgain() async {
        progress = 0
        do {
            try await PhotoReader.readAgain(id) { share in
                Task { @MainActor in if self.progress != nil { self.progress = share } }
                return true
            }
            if await pieces.reading(id)?.changes == nil { message = "The app reads it as you have it." }
        } catch {
            log.error("\(id) not read again: \(error, privacy: .public)")
            message = "No notes were found in the photo this time. Your piece stays as it is."
        }
        progress = nil
        await look()
    }

    // MARK: What is done with it

    /// `apart`: its upper line in both hands, so many octaves apart.
    func practise(_ piece: Work, _ apart: Int? = nil) {
        guard !bars.isEmpty else { return }
        pieces.add(bars, of: id, apart: apart)
        course.adopt(settings)
        message = "\(piece.sheet.name(bars).capitalizedFirst)\(apart == nil ? "" : ", its upper line in both hands"): in every key from now on, under “\(piece.isExercise == true ? "Scales and exercises" : "Learn a piece")” and in Automatic practice."
    }

    /// Its left hand goes under progressions, and under tunes in the same metre.
    func use(_ own: Accompaniment) {
        settings.harmony.own.append(own)
        let bar = piece?.sheet.name(chosen!) ?? "this bar"
        message = "The left hand of the \(bar) now comes in \(own.ticks == 1920 ? "Progressions and Lead sheets" : "Lead sheets in the same metre"), with the notes of each chord.".replacingOccurrences(of: "the bar", with: "bar")
    }

    func turnSwing(_ piece: Work) {
        var piece = piece
        piece.turnSwing()
        pieces.save(piece)
    }

    /// The editor, with the picture that the notes were read from, at the bars that are chosen.
    func change(_ piece: Work) { draft = Draft(piece, picture: picture, bars: chosen, isNew: false) }
    var picture: UIImage? { UIImage(contentsOfFile: pieces.picture(id).path) }

    /// The pedal does what the button says, while nothing lies above the page.
    func pedal(_ isConnected: Bool) { if draft == nil, !showsOptions, !showsSettings, !prints, !showsPages, !showsScores, piece != nil { play(isConnected) } }

    func play(_ isConnected: Bool) {
        hush()
        guard isConnected, !bars.isEmpty else { return }
        var own = part(at: tempo)
        own.anyway = rests
        part = own
    }

    func train(_ material: String, _ form: Drill.Form, _ repeats: Int, inPieces: Bool = false) {
        hush()
        var own = settings
        own.autoTechnique = false
        (own.technique.materials, own.technique.forms, own.technique.drill.repeats) = ([material], [form], repeats)
        own.technique.inPieces = inPieces
        drill = Exercise(settings: own)
    }

    /// Two hands that divide the beat differently: on broken chords.
    func train(_ ratio: Ratio) {
        hush()
        var own = settings
        own.autoRhythm = false
        (own.rhythm.kind, own.rhythm.ratio, own.rhythm.switches, own.rhythm.pair, own.rhythm.on) = (.against, ratio, false, .both, .broken)
        drill = Exercise(settings: own, subject: .rhythm)
    }

    // MARK: Listening

    func listen(_ piece: Work) {
        do {
            let order = piece.sheet.order(bars).map { $0 - bars.lowerBound }
            var sheet = piece.sheet.fitted.excerpt(bars)
            sheet.tempo = Int(piece.sheet.speed(at: bars.lowerBound).rounded())
            if let sharps { sheet = try sheet.transposed(to: sharps) }
            let start = try player.perform(sheet.sounding(tempo: tempo, staff: hand == 2 ? nil : hand, order: order)), own = bars, clock = sheet.clock(tempo: tempo, order: order)
            listening = (start, own, clock)
            Task {
                try? await Clock.wait(start - SightReader.now + clock.end)
                if listening?.start == start { listening = nil }
            }
        } catch {
            log.error("not played: \(error, privacy: .public)")
            message = "The iPad cannot play it just now."
        }
    }

    func hush() {
        guard listening != nil else { return }
        listening = nil
        player.stop()
    }

    /// Where the music is now, in ticks; `begins`: where each bar begins.
    func position(_ begins: [Int]) -> Double? {
        guard let listening else { return nil }
        let tick = listening.clock.tick(SightReader.now - listening.start) + Double(begins[listening.bars.lowerBound])
        return tick < Double(begins[listening.bars.upperBound]) ? tick : nil
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
