import Foundation
import Testing

/// "it should also always be possible to manually increase or decrease the tempo" – "you should always have a button to just do something in a free tempo instead of with the metronome if it's too easy or too
/// hard".
@MainActor struct ByHandTests {
    init() { begin(); Speeds.shared = Speeds(isKept: false) }

    /// Every training whose exercises have a beat, in Automatic practice or chosen, as a session of its own.
    enum Kind: String, CaseIterable { case scales, scalesChosen, rhythms, realPieces, rhythmsChosen, echo, patterns, progressions, progressionsChosen, style, tunes, tunesChosen, transposing, transposingChosen, byEar, reading, book, piece, pieceFaster, passage
        /// Leaving notes out: a line of a page, in Automatic practice, chosen, and heard first; and a page of several lines.
        case sparing, sparingChosen, sparingHeard, page, pageHeard
        static let all = allCases.filter { (Library.isThere || ![.sparing, .sparingChosen, .sparingHeard, .page, .pageHeard].contains($0)) && ($0 != .patterns || hasFigures) }
    }
    /// The one that was opened last.
    private static var piece = ""
    private func sitting(_ kind: Kind) throws -> Sitting {
        switch kind {
        case .scales: return try Sitting(.technique, "{}")
        case .scalesChosen: return try Sitting(.technique, push: #"{"firstTempo":60}"#, keys: "7", tempo: 100)
        case .rhythms: return try Sitting(.rhythm, "{}")
        case .realPieces: return try Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"on":"In real pieces","skills":["eighths"]}}"#)
        case .rhythmsChosen: return try Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"skills":["eighths"]}}"#)
        case .echo: return try Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"kind":"Echo","skills":["eighths"]}}"#)
        // Bars of real pieces with the scale, in place of the exercise.
        case .patterns: return try Sitting(.technique, by: #""materials":["major"],"forms":["Scale or arpeggio"],"inPieces":true"#)
        case .progressions: return try Sitting(.harmony, #"{"harmony":{"isFree":false}}"#)
        case .progressionsChosen: return try Sitting(.harmony, #"{"autoHarmony":false,"harmony":{"isFree":false,"progressions":["I-V-vi-IV"]}}"#)
        case .style:
            let own = try Sitting(.harmony, #"{"autoHarmony":false,"harmony":{"progressions":["I-IV-V-I"],"voicings":[],"rhythms":["country"]}}"#)
            // Its chords are short.
            own.hand.change = { [unowned own] number, tick, key, hit in [isShort(own.reader.passages[number], key, tick) ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit] }
            return own
        case .tunes: return try Sitting(.leads, "{}")
        case .tunesChosen: return try Sitting(.leads, #"{"autoLeads":false}"#)
        case .transposing: return try Sitting(.transposing, "{}")
        case .transposingChosen: return try Sitting(.transposing, #"{"autoTransposing":false}"#)
        case .byEar: return try Sitting(.byEar, #"{"byEar":{"isFree":false}}"#)
        case .reading: return try Sitting(.keys, #"{"tempo":70}"#)
        case .book: return try Sitting(.keys, #"{"autoKeys":false,"tempo":70}"#)
        case .sparing: return try Sitting(.spare, "{}")
        case .sparingChosen, .sparingHeard, .page, .pageHeard:
            let step = kind == .page || kind == .pageHeard ? "stage" : "tune", listens = kind == .sparingHeard || kind == .pageHeard
            return try Sitting(.spare, #"{"autoSpare":false,"spare":{"step":"\#(step)","levelLow":10,"levelHigh":60,"listens":\#(listens)}}"#)
        case .piece, .pieceFaster, .passage:
            var music = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")])
            music.tempo = 100
            var work = Work(id: Pieces.newID(), sheet: music, source: .hand)
            work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]
            Pieces.shared.save(work)
            Self.piece = work.id
            return kind == .passage ? try Sitting(.passages, "{}") : Sitting(.passages, with: Settings(), .init(id: work.id, bars: 0..<3, tempo: 70, repeats: kind == .piece, pushes: kind == .pieceFaster))
        }
    }
    /// Until something with a beat is played, a second into it.
    private func intoTheBeat(_ own: Sitting) throws {
        try own.until { own in let now = own.reader.passages[own.reader.playing]; return !now.isBefore && now.isScheduled && !now.isFree && Clock.now > now.start + 1 && Clock.now < now.end - 1 }
    }
    private func now(_ own: Sitting) -> Passage { own.reader.passages[own.reader.playing] }
    /// The music of it: each note with its key, its beginning, its end and its staff.
    private func notes(_ passage: Passage) -> [[Int]] { passage.piece.notes.map { [$0.key, $0.start, $0.end, $0.staff] } }
    private func press(_ own: Sitting, _ act: (SightReader) -> Void) { act(own.reader); own.hand.again() }

    /// In the middle of a round, slower: the same music from its beginning, counted off anew, at the new tempo. What was broken off is no mistake and no try, and is not counted.
    @Test(arguments: Kind.all) func slowerWhileItIsPlayed(_ kind: Kind) throws {
        let own = try sitting(kind), reader = own.reader
        try intoTheBeat(own)
        let was = now(own), before = try #require(reader.timing), answered = reader.answered
        press(own) { $0.set(tempo: before.tempo - 5) }
        #expect(reader.timing == Timing(tempo: before.tempo - 5, isFree: false) && reader.phase == .playing, "\(String(describing: reader.timing))")
        try own.until { !self.now($0).isBefore && self.now($0).isScheduled }
        let again = now(own)
        #expect(again !== was && again.id == was.id && notes(again) == notes(was) && again.beatsAMinute == before.tempo - 5)
        #expect(again.caption?.contains("\(before.tempo) ") != true && (again.caption?.contains("\(before.tempo - 5) ") == true || again.caption?.contains(" a minute") != true), "\(again.caption ?? "")")
        #expect(again.start > Clock.now, "it has not begun")
        try own.until { _ in reader.count != nil || Clock.now > again.start }
        #expect(Clock.now < again.start || again.tapping?.isHeard == true, "counted off")
        let place = reader.playing
        try own.until { $0.reader.answered > max(answered, place) || $0.reader.phase == .stopped }
        #expect(again.isPlayed && reader.report?.contains("not clean") != true, "\(reader.report ?? "")")
        #expect(Speeds.shared.climbs.values.allSatisfy { $0.mistakes == nil })
        reader.stop()
    }

    /// Before the start, and in a pause: it is there when it begins, and it does not begin by itself.
    @Test(arguments: [Kind.scales, .rhythms, .tunes, .reading, .piece, .byEar], [true, false]) func whileNothingIsPlayed(_ kind: Kind, _ isBefore: Bool) throws {
        let own = try sitting(kind), reader = own.reader
        if isBefore {
            reader.stop()
            reader.start(own.settings, waiting: true, part: kind == .piece ? .init(id: Self.piece, bars: 0..<3, tempo: 70) : nil)
        } else {
            try intoTheBeat(own)
            reader.pause()
        }
        let phase = reader.phase, before = try #require(reader.timing)
        press(own) { $0.set(tempo: before.tempo + 5); $0.set(tempo: before.tempo + 10) }
        #expect(reader.timing?.tempo == before.tempo + 10 && reader.phase != .playing && phase != .playing)
        reader.resume()
        try intoTheBeat(own)
        #expect(now(own).beatsAMinute == before.tempo + 10)
        reader.stop()
    }

    /// In a round in free tempo that leads to the beat: that goes on where it stood, and the beat after it has the new tempo.
    @Test(arguments: [Kind.scales, .rhythms, .passage]) func inThePracticeRound(_ kind: Kind) throws {
        let own = try sitting(kind), reader = own.reader
        try own.until { self.now($0).isFree && self.now($0).found > 0 }
        let round = now(own), found = round.found, before = try #require(reader.timing)
        press(own) { $0.set(tempo: before.tempo - 15) }
        #expect(now(own) === round && round.found >= found && reader.phase == .playing && reader.timing?.tempo == before.tempo - 15)
        try own.until { !self.now($0).isFree }
        #expect(now(own).beatsAMinute == before.tempo - 15)
        reader.stop()
    }

    /// A piece that is played again and again keeps it, too.
    @Test func thePieceOnceMore() throws {
        let own = try sitting(.piece), reader = own.reader, before = try #require(reader.timing)
        press(own) { $0.set(tempo: before.tempo - 15) }
        let number = reader.playing
        try own.until { $0.reader.playing > number }
        #expect(reader.timing == Timing(tempo: before.tempo - 15, isFree: false) && now(own).beatsAMinute == before.tempo - 15)
        reader.stop()
    }

    /// In a check-up, too: slower, in free tempo, and back to the metronome. The check-up goes on with the same exercise.
    @Test(arguments: [Subject.rhythm, .technique, .keys, .leads, .transposing]) func inTheCheckUp(_ subject: Subject) throws {
        guard Subject.there.contains(subject) else { return }
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let own = try Sitting(subject, "{}"), reader = own.reader
        try #require(reader.isCheckUp)
        try intoTheBeat(own)
        let was = now(own), before = try #require(reader.timing)
        press(own) { $0.set(tempo: before.tempo - 5) }
        try own.until { !self.now($0).isBefore && self.now($0).isScheduled }
        #expect(reader.isCheckUp && notes(now(own)) == notes(was) && now(own).beatsAMinute == before.tempo - 5)
        press(own) { $0.set(free: true) }
        #expect(reader.isCheckUp && reader.timing?.isFree == true && now(own).isFree && notes(now(own)) == notes(was))
        press(own) { $0.set(free: false) }
        #expect(reader.isCheckUp && reader.timing == Timing(tempo: before.tempo - 5, isFree: false), "\(String(describing: reader.timing))")
        reader.stop()
    }

    /// "after the failure point is reached in an exercise, you do four free tempo rounds, get one clean round at the pre-failure tempo, and then put it away for the day": in each training that gets faster, in
    /// Automatic practice and chosen. All that is faster than the first round goes wrong.
    @Test(arguments: [Kind.scales, .scalesChosen, .rhythms, .rhythmsChosen, .progressions, .progressionsChosen, .pieceFaster, .passage]) func putAwayAfterTheFailure(_ kind: Kind) throws {
        // By themselves the chosen rhythms get no faster than the 60 at which they begin.
        let own = try kind == .rhythmsChosen ? Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"skills":["eighths"],"tempo":120}}"#) : sitting(kind), reader = own.reader
        var first: Int?
        own.hand.change = { number, tick, _, hit in
            let now = reader.passages[number]
            guard !now.isBefore, !now.isFree else { return [hit] }
            if first == nil { first = now.beatsAMinute }
            // One moment in three is left out.
            return now.beatsAMinute > first! && Set(now.piece.notes.filter { $0.key > 0 }.map(\.start)).sorted().firstIndex(of: tick).map { $0 % 3 == 1 } == true ? [] : [hit]
        }
        try own.until { _ in Speeds.shared.climbs.values.contains(where: \.isOver) || reader.phase == .stopped || reader.answered > 20 }
        let rounds = reader.passages.prefix(reader.answered).filter { $0.tapping?.isHeard != true }.map { $0.isPractice || $0.isFree ? "free" : "\($0.beatsAMinute)" }.drop { $0 == "free" }, slow = "\(first ?? 0)"
        #expect(rounds.count == 7 && Int(rounds.dropFirst().first ?? "") ?? 0 > first ?? 0, "\(Array(rounds))")
        #expect(rounds.first == slow && Array(rounds.dropFirst(2)) == ["free", "free", "free", "free", slow], "\(Array(rounds))")
        reader.stop()
    }

    /// Below the slowest tempo of Rhythm by hand, as slowly as the app plays at all; from there the app goes on by its steps, and no further down.
    @Test func belowTheSlowest() throws {
        let own = try sitting(.rhythms), reader = own.reader
        #expect(reader.timing?.tempo == 60)
        press(own) { $0.set(tempo: 30) }
        try own.until { $0.reader.passages.contains { !$0.isPractice && $0.beatsAMinute == 50 } }
        #expect(Set(reader.passages.filter { !$0.isPractice }.map(\.beatsAMinute)) == [30, 50])
        press(own) { $0.set(tempo: 1) }
        #expect(reader.timing?.tempo == 20)
        reader.stop()
    }

    /// The app was closed after it: later on the same day the exercise goes on from the tempo that was set.
    @Test(arguments: [Kind.scales, .rhythms, .progressions]) func laterThatDay(_ kind: Kind) throws {
        let own = try sitting(kind)
        press(own) { $0.set(tempo: 35) }
        let later = try sitting(kind)
        #expect(later.reader.timing == Timing(tempo: 35, isFree: false) && now(later).id == now(own).id)
        try intoTheBeat(later)
        #expect(now(later).beatsAMinute == 35)
        later.reader.stop()
    }

    /// Above 120, where the app would have ended: it is played there, and clean it is done.
    @Test func aboveTheFastest() throws {
        let own = try sitting(.scales), reader = own.reader
        press(own) { $0.set(tempo: 140) }
        try own.until { !self.now($0).isPractice && self.now($0).isScheduled }
        let first = now(own)
        #expect(first.beatsAMinute == 140)
        #expect(try own.report("clean at 140").contains("fast enough for today"))
        reader.stop()
    }

    /// It holds for what comes after it: tunes by chord symbols have one tempo for each way, and a session that is begun later goes on from there.
    @Test func theNextTuneToo() throws {
        let own = try sitting(.tunes), reader = own.reader, course = reader.course, name = Leads.group(try #require(now(own).item))
        press(own) { $0.set(tempo: 40) }
        #expect(abs(course.tempo(harmony: name) - 40) < 1)
        try own.until { $0.reader.readings.count > 1 && !self.now($0).isBefore }
        #expect(now(own).beatsAMinute > 30 && now(own).beatsAMinute <= 60)
        reader.stop()
    }

    /// What is chosen by hand is kept as the tempo of the training.
    @Test(arguments: [(Kind.tunesChosen, \Settings.leads.tempo), (.transposingChosen, \.transposing.tempo), (.reading, \.tempo), (.byEar, \.byEar.tempo), (.sparingChosen, \.tempo)].filter { Kind.all.contains($0.0) }) func itIsKept(_ kind: Kind, _ path: KeyPath<Settings, Int>) throws {
        let own = try sitting(kind), reader = own.reader
        var kept = own.settings
        reader.onSetting = { $0(&kept) }
        // By ear a question comes in free tempo at first.
        try intoTheBeat(own)
        let before = try #require(reader.timing)
        press(own) { $0.set(tempo: before.tempo - 10) }
        #expect(kept[keyPath: path] < own.settings[keyPath: path] && reader.timing?.tempo == before.tempo - 10)
        // The page hands it over again with everything else, and nothing changes.
        let passage = now(own)
        reader.adopt(kept)
        #expect(now(own) === passage)
        reader.stop()
    }

    /// A page of several lines is one: all of them have the new tempo, those too that were only heard so far, and they follow each other without a gap.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces"), arguments: [Kind.page, .pageHeard]) func allLinesOfThePage(_ kind: Kind) throws {
        let own = try sitting(kind), reader = own.reader
        try own.until { self.now($0).isScheduled && Clock.now > self.now($0).start + 1 }
        #expect(now(own).isBefore == (kind == .pageHeard))
        let tempo = try #require(reader.timing).tempo - 10
        press(own) { $0.set(tempo: tempo) }
        try own.until { $0.reader.report?.contains("of what counts") == true }
        let page = reader.passages.prefix(reader.answered), played = page.filter { !$0.isBefore }, heard = page.filter(\.isBefore)
        #expect(played.count > 1 && page.allSatisfy { $0.beatsAMinute == tempo }, "\(page.map(\.beatsAMinute))")
        #expect(played.map(\.follows) == [false] + Array(repeating: true, count: played.count - 1))
        #expect(heard.map(\.id) == (kind == .pageHeard ? played.map(\.id) : []))
        #expect(reader.report?.hasPrefix("Good page: 100%") == true, "\(reader.report ?? "")")
        reader.stop()
    }

    // MARK: Free tempo

    /// In the middle of a round with the metronome: the same music without a beat, no tick and no count from then on. When the player is done with it another exercise comes, with the metronome; it was no failure, and rests.
    @Test(arguments: Kind.all.filter { ![.byEar, .piece, .pieceFaster].contains($0) }) func inFreeTempoInstead(_ kind: Kind) throws {
        let own = try sitting(kind), reader = own.reader
        try intoTheBeat(own)
        let was = now(own), tempo = try #require(reader.timing).tempo
        press(own) { $0.set(free: true) }
        let clicks = own.player.clicks.count
        #expect(reader.timing == Timing(tempo: tempo, isFree: true) && reader.phase == .playing)
        try own.until { self.now($0).isFree && $0.reader.asksDone }
        let free = now(own)
        #expect(free.id == was.id && notes(free) == notes(was) && free.caption?.contains(" a minute") != true && free.caption?.contains("in free tempo") == was.caption?.contains(" a minute"), "\(free.caption ?? "")")
        // The count-off of the next one begins as this one is done.
        var ticks = clicks
        try own.until { if !free.isDone { ticks = $0.player.clicks.count }; return free.isDone }
        #expect(ticks == clicks, "ticks in free tempo")
        #expect(reader.report?.hasPrefix("Free tempo: 100% of the notes") == true, "\(reader.report ?? "")")
        try own.until { $0.reader.phase == .stopped || !self.now($0).isFree && self.now($0) !== free }
        #expect(reader.phase == .stopped || reader.timing?.isFree == false)
        if reader.phase != .stopped { try intoTheBeat(own) }
        #expect(Speeds.shared.climbs.values.allSatisfy { $0.mistakes == nil && $0.clean.isEmpty || !$0.isOver })
        if kind == .scales || kind == .rhythms || kind == .progressions { #expect(now(own).item != was.item || now(own).id != was.id) }
        reader.stop()
    }

    /// One line of a page in free tempo, until it is known: then the other lines of it come, with the beat and in their order, and they alone count. Nothing of the page before counts with them.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func aLineOfThePage() throws {
        let own = try sitting(.page), reader = own.reader
        var isAstray = true
        own.hand.change = { _, _, key, hit in isAstray ? [Hit(key: key + 1, on: hit.on, off: hit.off, vel: 80)] : [hit] }
        try own.until { $0.reader.report?.contains("of what counts") == true }
        isAstray = false
        try intoTheBeat(own)
        let line = now(own).id
        #expect(!now(own).follows)
        press(own) { $0.set(free: true) }
        // The first note alone, and done: it comes once more, before the next line.
        try own.until { $0.reader.asksDone }
        own.hand.ends = false
        press(own) { $0.set(free: false) }
        press(own) { $0.set(free: true) }
        let first = now(own), key = try #require(first.piece.notes.filter { $0.key > 0 }.min { $0.start < $1.start }).key
        reader.key(key, true, Clock.now); reader.key(key, false, Clock.now + 0.1)
        reader.done()
        try own.until { self.now($0) !== first }
        #expect(now(own).id == line && now(own).isFree)
        own.hand.ends = true
        own.hand.again()
        let begins = reader.playing
        try own.until { !self.now($0).isFree }
        #expect(now(own).id != line && now(own).follows)
        try own.until { $0.reader.report?.contains("of what counts") == true }
        #expect(reader.report?.contains("100% of what counts") == true, "\(reader.report ?? "")")
        #expect(reader.passages[begins..<reader.answered].allSatisfy { reader.course.isSeen(String($0.id.drop { $0 != ":" }.dropFirst())) })
        reader.stop()
    }

    /// The way back stands in the same place: the same music with the metronome, at the tempo that it had, at once and counted off.
    @Test(arguments: Kind.all.filter { $0 != .byEar }) func andBack(_ kind: Kind) throws {
        let own = try sitting(kind), reader = own.reader
        try intoTheBeat(own)
        let was = now(own), tempo = try #require(reader.timing).tempo
        press(own) { $0.set(free: true) }
        try own.until { self.now($0).isFree && self.now($0).found > 0 }
        press(own) { $0.set(free: false) }
        #expect(reader.timing == Timing(tempo: tempo, isFree: false))
        try intoTheBeat(own)
        let again = now(own)
        #expect(again.id == was.id && notes(again) == notes(was) && again.beatsAMinute == tempo && again.caption == was.caption && !again.isPractice)
        #expect(Speeds.shared.climbs.values.allSatisfy { $0.mistakes == nil })
        reader.stop()
    }

    /// By ear it is heard once more, and then looked for without a beat; and with the beat again.
    @Test func byEar() throws {
        let own = try sitting(.byEar), reader = own.reader
        try intoTheBeat(own)
        let was = now(own), tempo = try #require(reader.timing).tempo
        press(own) { $0.set(free: true) }
        try own.until { self.now($0).isSought }
        #expect(now(own).id == was.id && notes(now(own)) == notes(was) && reader.timing == Timing(tempo: tempo, isFree: true))
        press(own) { $0.set(free: false) }
        try intoTheBeat(own)
        #expect(now(own).id == was.id && notes(now(own)) == notes(was) && reader.timing == Timing(tempo: tempo, isFree: false))
        reader.stop()
    }

    /// A bass line, and a row of notes, among the questions by ear: slower in the middle of it, the same is heard again at that tempo, and it is kept in the settings.
    @Test(arguments: [(#""asksNotes":false,"heard":{"kinds":["bass"],"chosen":["bass:ii7-V7-Imaj7*2"],"tempo":90,"isFree":false}"#, 90, 70, 0.4), (#""count":4,"duration":0.4,"spacing":0.2,"heard":{"tempo":90,"isFree":false}"#, 100, 90, 0.75)])
    func aQuestionByEar(_ saved: String, _ tempo: Int, _ keptTempo: Int, _ seconds: Double) async throws {
        let player = Player(), statistics = Statistics(scratch.appending(path: UUID().uuidString)), folder = scratch.appending(path: UUID().uuidString)
        var settings = try Settings(saved: Data("{\"autoNotes\":false,\(saved)}".utf8))
        let own = EarTrainer(player, statistics, Course(.notes, settings, folder)), reader = own.rows
        reader.onSetting = { $0(&settings); own.adopt(settings) }
        own.enter(); own.start(settings)
        await go(10) { own.part == .rows && reader.phase == .playing }
        let was = reader.passages[reader.playing]
        #expect(reader.timing == Timing(tempo: tempo, isFree: false))
        reader.set(tempo: tempo - 20)
        await go(10) { reader.phase == .playing }
        let now = reader.passages[reader.playing]
        #expect(own.part == .rows && reader.timing == Timing(tempo: tempo - 20, isFree: false) && notes(now) == notes(was) && now.beatsAMinute == tempo - 20)
        #expect(abs(settings.duration + settings.spacing - seconds) < 0.01 && settings.heard.tempo == keptTempo, "\(settings.duration) \(settings.spacing) \(settings.heard.tempo)")
        reader.set(free: true)
        #expect(reader.timing?.isFree == true)
        own.stop()
    }

    /// Too hard: with half of the notes left out it comes once more, three times at the most; then the next one comes, and the climb has no failure.
    @Test func untilItIsKnown() throws {
        let own = try sitting(.scales), reader = own.reader
        press(own) { $0.set(free: true) }
        own.hand.ends = false
        let first = now(own).id
        var rounds = 0
        while rounds < 5, now(own).id == first {
            try own.until { $0.reader.asksDone }
            let passage = now(own)
            // The first note alone, and done.
            let key = passage.piece.notes.filter { $0.key > 0 }.min { $0.start < $1.start }!.key
            reader.key(key, true, Clock.now); reader.key(key, false, Clock.now + 0.1)
            reader.done()
            rounds += 1
            try own.until { self.now($0) !== passage }
        }
        #expect(rounds == 3)
        #expect(Speeds.shared.climbs.values.contains { $0.isOver && $0.mistakes == nil && $0.clean.isEmpty })
        reader.stop()
    }

    /// After three failures it would play its last rounds in free tempo and rest; a tempo set by hand there, or the metronome, keeps it at work.
    @Test(arguments: [Kind.scales, .rhythms, .progressions, .passage], [true, false]) func afterTheLastFailure(_ kind: Kind, _ isTempo: Bool) throws {
        let own = try sitting(kind), reader = own.reader
        own.hand.change = { _, tick, key, hit in tick == 0 ? [hit] : [Hit(key: key + 1, on: hit.on, off: hit.off, vel: 80)] }
        try own.until { $0.reader.report?.contains("then it rests until tomorrow") == true && self.now($0).isFree }
        if isTempo { press(own) { $0.set(tempo: 25) } } else { press(own) { $0.set(free: true) }; press(own) { $0.set(free: false) } }
        let id = now(own).id
        try intoTheBeat(own)
        #expect(now(own).id == id && (!isTempo || now(own).beatsAMinute == 25))
        reader.stop()
    }

    /// In the very first round, which is in free tempo by itself: with the metronome it begins with the beat at once.
    @Test(arguments: [Kind.scales, .rhythms, .passage]) func beforeTheFirstBeat(_ kind: Kind) throws {
        let own = try sitting(kind), reader = own.reader, tempo = try #require(reader.timing).tempo, id = now(own).id
        #expect(now(own).isFree)
        press(own) { $0.set(free: true) }
        press(own) { $0.set(free: false) }
        #expect(now(own).id == id && !now(own).isFree && reader.phase == .playing && reader.timing == Timing(tempo: tempo, isFree: false))
        reader.stop()
    }

    /// At any moment of a session in which every other round goes wrong, between two exercises and paused too: what is set holds at once, and there is something to play until the session ends by itself.
    @Test(arguments: Kind.all) func atAnyMoment(_ kind: Kind) throws {
        let own = try sitting(kind), reader = own.reader
        own.hand.change = { number, tick, key, hit in tick > 0 && number % 2 == 0 ? [Hit(key: key + 1, on: hit.on, off: hit.off, vel: 80)] : [hit] }
        var held = 0
        for _ in 0..<10 where reader.phase != .stopped {
            own.hand.go(Clock.now + .random(in: 0.1...12)) { reader.phase == .stopped }
            guard let was = reader.timing, !reader.verdict.isOpen else { continue }
            let isPaused = Int.random(in: 0..<4) == 0
            if isPaused { reader.pause() }
            guard let before = reader.timing, !reader.verdict.isOpen else { if isPaused { reader.resume(); own.hand.again() }; continue }
            let wanted = before.isFree || Int.random(in: 0..<3) == 0 ? Timing(tempo: before.tempo, isFree: !before.isFree) : Timing(tempo: max(20, before.tempo + [-25, -5, 5, 25].randomElement()!), isFree: false)
            press(own) { wanted.isFree == before.isFree ? $0.set(tempo: wanted.tempo) : $0.set(free: wanted.isFree) }
            #expect(reader.timing == wanted, "from \(was), paused \(isPaused)")
            #expect(reader.passages.indices.contains(reader.playing) && (isPaused || reader.phase == .playing))
            if isPaused { reader.resume(); own.hand.again() }
            held += 1
        }
        #expect(held > 0)
        // It goes on from there: the next ones are played and judged.
        let answered = reader.answered
        try own.until { $0.reader.phase == .stopped || $0.reader.answered > answered + 1 }
        reader.stop()
    }

    /// Skipped in free tempo, it rests as with the metronome, and the next one has its beat.
    @Test func skipped() throws {
        let own = try sitting(.scales), reader = own.reader, first = now(own).id
        press(own) { $0.set(free: true) }
        press(own) { $0.skip() }
        #expect(now(own).id != first && reader.timing?.isFree == false && Speeds.shared.climbs.values.contains { $0.isOver && $0.mistakes == nil })
        reader.stop()
    }

    /// Where the settings say free tempo there is no beat to change; and none stands there before the start or after the end.
    @Test func whereThereIsNoBeat() throws {
        #expect(try Sitting(.harmony, "{}").reader.timing == nil)
        #expect(try Sitting(.keys, #"{"readsFree":true}"#).reader.timing == nil)
        #expect(try Sitting(.byEar, #"{"byEar":{"isFree":true}}"#).reader.timing == nil)
        let own = try sitting(.scales)
        own.reader.stop()
        #expect(own.reader.timing == nil)
    }

    // MARK: Improvisation

    /// The key at hand begins again at the new tempo, in free tempo the app is silent after what it plays first, and the player's word brings the next key.
    @Test func improvisation() async throws {
        let (reader, player, statistics, _) = session(.solo, Settings()), solo = Soloist(player, statistics, reader.course)
        solo.enter()
        solo.start(Settings(), waiting: false)
        await go(60) { solo.beat > 2 }
        let first = try #require(solo.exercise), before = try #require(solo.timing)
        solo.set(tempo: before.tempo - 20)
        #expect(solo.timing == Timing(tempo: before.tempo - 20, isFree: false) && solo.beat < 0 && solo.phase == .playing && solo.exercise?.key == first.key && solo.exercise?.progression.id == first.progression.id)
        solo.set(free: true)
        #expect(solo.timing?.isFree == true && solo.isFree && solo.exercise?.key == first.key)
        await go(120) { solo.asksDone }
        #expect(solo.asksDone)
        solo.set(free: false)
        #expect(solo.timing == Timing(tempo: before.tempo - 20, isFree: false) && !solo.isFree && solo.exercise?.key == first.key && !solo.asksDone)
        solo.set(free: true)
        await go(120) { solo.asksDone }
        solo.done()
        #expect(solo.timing?.isFree == false && !solo.isFree && (solo.exercise?.key != first.key || solo.exercise?.progression.id != first.progression.id || solo.exercise?.way != first.way))
        solo.stop()
    }

    /// A song: the same one begins again at the new tempo, which is kept, and in free tempo.
    @Test(.enabled(if: !Songs.all.isEmpty, "this copy of the app has no songs"), arguments: SoloWay.allCases.filter(\.isOnSongs)) func aSong(_ way: SoloWay) async throws {
        let song = try #require(Songs.order(way, .both).first), own = try Soloing(saved: #"{"autoSolo":false,"solo":{"songs":["\#(song.id)"],"ways":["\#(way.rawValue)"],"tempo":120}}"#), solo = own.solo
        var kept = own.settings
        solo.onSetting = { $0(&kept) }
        solo.toggle()
        await own.until { $0.solo.phase == .playing && $0.solo.beat > 2 }
        let was = try #require(solo.exercise), before = try #require(solo.timing)
        solo.set(tempo: before.tempo - 30)
        let now = try #require(solo.exercise)
        #expect(solo.timing == Timing(tempo: before.tempo - 30, isFree: false) && solo.beat < 0 && kept.solo.tempo == before.tempo - 30)
        #expect(now.progression.id == was.progression.id && now.key == was.key && now.way == was.way)
        solo.set(free: true)
        #expect(solo.timing == Timing(tempo: before.tempo - 30, isFree: true) && solo.exercise?.progression.id == was.progression.id)
        solo.stop()
    }
}
