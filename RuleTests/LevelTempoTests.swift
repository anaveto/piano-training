import Foundation
import Testing

/// ""Too hard" goes down to your slowest tempo" the too hard and too easy buttons were for the category of exercise, not the tempo" (1 January 2027): no press changes a tempo, neither the app's own nor one that the player chose.
@MainActor struct LevelTempoTests {
    init() { begin(); Speeds.shared = Speeds(isKept: false); Pieces.shared = Pieces(scratch.appending(path: UUID().uuidString)) }

    private func course(_ subject: Subject, _ settings: Settings) -> Course {
        let own = Course(subject, settings, scratch.appending(path: UUID().uuidString))
        (own.today, Speeds.shared.today) = ({ 100 }, { 100 })
        own.begin()
        return own
    }
    /// Beats a minute at which each of these comes next.
    private func tempos(_ own: Course) -> [String] {
        own.ladder.map { thing in
            let item = own.things[thing]![0], climb: Climb? = switch own.subject {
            case .rhythm: own.climb(rhythm: item)
            case .harmony: own.climb(harmony: own.group(item))
            default: nil
            }
            guard [.rhythm, .harmony].contains(own.subject) else { return "\(thing) \(own.tempo(harmony: own.group(item)))" }
            return "\(thing) \(climb.map { "\($0.tempo)" } ?? "rests")"
        }
    }

    /// Pressed again and again, from the easiest thing, from the hardest and from one that was played faster or slower before: everything comes at the tempo at which it would have come.
    @Test(arguments: [Subject.rhythm, .harmony, .solo], Level.allCases) func noPressChangesATempo(_ subject: Subject, _ level: Level) {
        var settings = Settings()
        settings.harmony.isFree = false
        let own = course(subject, settings), all = own.ladder.sorted { own.levelOf[$0]! < own.levelOf[$1]! }, first = own.things[level == .easy ? all.first! : all.last!]![0]
        own.set(tempo: 85, for: first)
        let before = tempos(own), last = "\(Speeds.shared.last) \(Speeds.shared.best)"
        var item = first, presses = 0
        while presses < 20 {
            presses += 1
            let said = own.say(level, of: item)
            #expect(tempos(own) == before, "after press \(presses), on \(item)")
            guard let next = said.next else { break }
            item = next
        }
        #expect(presses > 2 && "\(Speeds.shared.last) \(Speeds.shared.best)" == last)
    }

    /// The easiest exercise of Technique is too hard, again and again: it comes at its tempo each time, and does not rest.
    @Test func inTechniqueToo() throws {
        let own = course(.technique, .byGroups), all = own.parts.flatMap(own.exercises), first = try #require(all.min { own.height(ofGroup: $0.group) < own.height(ofGroup: $1.group) }), key = first.keys[0]
        func tempo() throws -> Int { try #require(Speeds.shared.climb(first.id, [key], start: Int(own.start(first).rounded()), most: first.goal, limit: own.limit(first), least: own.least, per: own.per(first), reads: false, own.settings.push.once)).tempo }
        let before = try tempo()
        for _ in 0..<5 {
            let said = own.say(.hard, of: first, key)
            #expect(said.next == nil && own.words(said).contains("begins anew: nothing is easier here"), "\(own.words(said))")
            #expect(try tempo() == before && !Speeds.shared.rests(first.id, key))
        }
    }

    /// The very first exercise, in free tempo or at a tempo by hand: its tempo is not kept, and how hard the next tunes are is. The app ended there (1 January 2027).
    @Test(arguments: [Subject.leads, .transposing]) func theFirstOneAtAnotherTempo(_ subject: Subject) throws {
        let own = course(subject, Settings()), item = own.path[0], before = own.tempo(harmony: own.group(item))
        #expect(own.level(named: own.group(item)) == nil)
        own.played(harmony: item, share: 1, at: 80)
        #expect(own.level(named: own.group(item)) == nil && own.tempo(harmony: own.group(item)) == before)
        #expect(["~tune", "~yours"].contains { own.level(named: $0) ?? 0 > 1 })
    }

    /// Only after a mistake of today: on the next day, and where it was clean today and is taken up again, the first steps are the large ones.
    @Test func inLargeStepsOnTheNextDay() throws {
        let speeds = Speeds(isKept: false), push = Settings().push
        speeds.today = { 100 }
        func step(_ verdict: [Climb.Turn]) throws -> Int {
            var climb = try #require(speeds.climb("a", [0], start: 60, push))
            climb.beginBeat()
            let from = climb.tempo
            for own in verdict { _ = climb.count(own, push) }
            _ = speeds.keep(climb, of: "a", clean: verdict == [.clean] ? from : nil)
            return climb.tempo - from
        }
        #expect(try step([.clean]) == 20)
        speeds.rework("a", [0])
        #expect(try step([.clean]) == 20)
    }

    // MARK: A piece

    /// Eight bars at 100 quarter notes a minute.
    private func open(_ more: (inout SightReader.Part) -> Void = { _ in }, with settings: Settings = Settings()) -> Sitting {
        let right = Array(repeating: "C4:4 D4:4 E4:4 F4:4 | G4:2 E4:2", count: 4).joined(separator: " | "), left = Array(repeating: "C3:2 G3:2 | E3:2 C3:2", count: 4).joined(separator: " | ")
        var sheet = sheet([(0, right), (1, left)], title: "Little tune")
        sheet.tempo = 100
        let own = Work(id: Pieces.newID(), sheet: sheet, source: .hand)
        Pieces.shared.save(own)
        var part = SightReader.Part(id: own.id, bars: own.sheet.bars.indices, tempo: 100)
        more(&part)
        return Sitting(.passages, with: settings, part)
    }
    private func now(_ own: Sitting) -> String {
        let reader = own.reader
        guard reader.phase != .stopped else { return "over" }
        let passage = reader.passages[reader.playing], hand = passage.hand.map { $0 == 0 ? "right" : "left" }
        return [hand, reader.timing.map { $0.isFree ? "free" : "\($0.tempo)" } ?? "free"].compactMap { $0 }.joined(separator: " ")
    }
    private func press(_ level: Level, _ own: Sitting) -> String { own.reader.skip(level); own.hand.skipped(); return now(own) }

    /// The tempo that was set above the music stays with one hand, with the other and with both; "Undo" leads back, and keeps it, too.
    @Test(arguments: [false, true]) func atTheTempoByHand(_ getsFaster: Bool) {
        let own = open { $0.pushes = getsFaster }
        own.reader.set(tempo: 80); own.hand.again()
        #expect(now(own) == "80")
        #expect(press(.hard, own) == "right 80")
        Notices.shared.accept(); own.hand.skipped()
        #expect(now(own) == "80")
        #expect([press(.hard, own), press(.easy, own), press(.easy, own)] == ["right 80", "left 80", "80"])
        own.reader.stop()
    }

    /// In free tempo, which the player chose, it stays so. "Undo": both hands again, in free tempo.
    @Test func inFreeTempoByHand() {
        let own = open()
        own.reader.set(free: true); own.hand.again()
        #expect(now(own) == "free")
        #expect(press(.hard, own) == "right free")
        Notices.shared.accept(); own.hand.skipped()
        #expect(now(own) == "free" && own.reader.timing == Timing(tempo: 100, isFree: true))
        #expect(press(.easy, own) == "over")
    }

    // MARK: In a session

    private func sitting(_ subject: Subject) throws -> Sitting { try Sitting(subject, #"{"harmony":{"isFree":false},"byEar":{"isFree":false}}"#) }

    /// In free tempo that the player chose, a press speaks of the same thing as with the metronome, and what comes next has its beat.
    @Test(arguments: [Subject.technique, .rhythm, .harmony, .leads, .transposing, .byEar], Level.allCases) func inFreeTempo(_ subject: Subject, _ level: Level) throws {
        guard subject != .leads || LeadBook.isThere else { return }
        func said(_ isFree: Bool) throws -> (was: String, text: String, reader: SightReader) {
            Speeds.shared = Speeds(isKept: false)
            let own = try sitting(subject), reader = own.reader
            // By ear the first ones are found without a beat.
            try own.until { _ in reader.timing != nil }
            if isFree { reader.set(free: true); own.hand.again(); try #require(reader.timing?.isFree == true) }
            let was = reader.passages[reader.playing].id
            reader.skip(level); own.hand.skipped()
            return (was, try #require(Notices.shared.open?.text), reader)
        }
        let usual = try said(false), free = try said(true)
        #expect(free.was != usual.was || free.text == usual.text, "\(free.text), not \(usual.text)")
        #expect(free.reader.timing?.isFree == false && !free.reader.verdict.isOpen)
        #expect(free.text.contains(level == .easy ? "counts as known" : "“"), "\(free.text)")
        usual.reader.stop(); free.reader.stop()
    }

    /// Done with it in free tempo: in the break after it a press speaks of what stands there, as after a round with the metronome.
    @Test(arguments: [Subject.technique, .rhythm, .harmony], Level.allCases) func afterARoundInFreeTempo(_ subject: Subject, _ level: Level) throws {
        let own = try sitting(subject), reader = own.reader, first = reader.passages[reader.playing].id
        reader.set(free: true); own.hand.again()
        try own.until { $0.reader.report?.hasPrefix("Free tempo: 100%") == true && !$0.reader.asksDone }
        let number = reader.playing, stands = try #require(reader.passages[number].item)
        reader.skip(level); own.hand.skipped()
        let text = try #require(Notices.shared.open?.text), title = reader.course.title(stands)
        #expect(text.hasPrefix("“\(title.prefix(6))"), "\(text), but \(title) stands there, after \(first)")
        #expect(reader.playing > number && reader.passages[number].isSkipped && reader.phase == .playing)
        reader.stop()
    }

    /// With things that are chosen by hand: the tempo that the player set, whatever is pressed, and the next one that is set.
    @Test(arguments: [Subject.leads, .transposing], Level.allCases) func theTempoByHandStays(_ subject: Subject, _ level: Level) throws {
        guard subject != .leads || LeadBook.isThere else { return }
        var settings = try Settings(saved: Data((subject == .leads ? #"{"autoLeads":false}"# : #"{"autoTransposing":false}"#).utf8))
        if subject == .leads { settings.leads.tempo = 90 } else { settings.transposing.tempo = 90 }
        // In quarter notes, as it is set: what comes may have another metre.
        let own = Sitting(subject, with: settings), reader = own.reader
        var tempo: Int { reader.passages[reader.playing].tempo }
        for _ in 0..<8 {
            #expect(tempo == 90)
            reader.skip(level); own.hand.skipped()
        }
        reader.set(tempo: try #require(reader.timing).tempo + 15); own.hand.again()
        let set = tempo
        #expect(set > 90)
        for _ in 0..<3 { reader.skip(level); own.hand.skipped(); #expect(tempo == set) }
        reader.stop()
    }

    /// Chosen by hand there may be nothing easier: it comes again at the same tempo. Up from there comes what was too hard, although it had its turn today.
    @Test(arguments: [(Subject.rhythm, #"{"autoRhythm":false}"#), (.technique, #"{"autoTechnique":false}"#), (.harmony, #"{"autoHarmony":false,"harmony":{"isFree":false}}"#)]) func chosenByHand(_ subject: Subject, _ saved: String) throws {
        let own = try Sitting(subject, saved), reader = own.reader, first = try #require(reader.timing).tempo
        for number in 1...15 {
            reader.skip(number <= 12 ? .hard : .easy); own.hand.skipped()
            try #require(reader.phase == .playing, "nothing comes after \(number)")
            #expect(reader.timing?.tempo == first, "after \(number)")
        }
        reader.stop()
    }

    /// The same in Improvisation.
    @Test(arguments: Level.allCases) func improvisation(_ level: Level) async throws {
        var settings = try Settings(saved: Data(#"{"autoSolo":false}"#.utf8))
        settings.solo.tempo = 90
        let (reader, player, statistics, _) = session(.solo, settings), solo = Soloist(player, statistics, reader.course)
        solo.enter()
        solo.start(settings, waiting: false)
        for _ in 0..<8 { solo.skip(level); #expect(solo.timing?.tempo == 90) }
        solo.set(tempo: 75)
        for _ in 0..<3 { solo.skip(level); #expect(solo.timing?.tempo == 75) }
        solo.stop()
    }
}
