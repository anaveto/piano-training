import Foundation
import Testing

/// "Too easy" and "Too hard" where the player chose the tempo, or free tempo, above the music, and with a slowest tempo that is set.
@MainActor struct LevelTempoTests {
    init() { begin(); Speeds.shared = Speeds(isKept: false); Pieces.shared = Pieces(scratch.appending(path: UUID().uuidString)) }

    private func course(_ subject: Subject, _ settings: Settings) -> Course {
        let own = Course(subject, settings, scratch.appending(path: UUID().uuidString))
        (own.today, Speeds.shared.today) = ({ 100 }, { 100 })
        own.begin()
        return own
    }
    /// Beats a minute at which this comes next; nothing where it rests.
    private func tempo(_ course: Course, _ item: String) -> Double? {
        guard let (id, climb) = climb(course, item) else { return [.rhythm, .harmony].contains(course.subject) ? nil : course.tempo(harmony: course.group(item)) }
        // As its page leaves it.
        _ = Speeds.shared.keep(climb, of: id, clean: nil)
        return Double(climb.tempo) / climb.per
    }
    private func climb(_ course: Course, _ item: String) -> (id: String, climb: Climb)? {
        switch course.subject {
        case .rhythm: course.climb(rhythm: item).map { (Course.id(rhythm: item), $0) }
        case .harmony: (course.climb(wanted: item)?.climb ?? course.climb(harmony: course.group(item))).map { (Course.id(harmony: course.group(item)), $0) }
        default: nil
        }
    }

    /// "configurable min tempo for everything. default 60 for rhythm exercises": the very first step is too hard again and again. It gets slower each time that it says so, and never slower than that.
    @Test(arguments: [(Subject.rhythm, nil as Int?, 60.0), (.rhythm, 50, 50), (.rhythm, 0, 20), (.harmony, 50, 50), (.harmony, nil, 20), (.solo, 50, 50), (.solo, nil, 20), (.leads, 50, 50), (.transposing, 50, 50)])
    func noSlowerThanWhatIsSet(_ subject: Subject, _ set: Int?, _ least: Double) throws {
        var settings = Settings()
        settings.harmony.isFree = false
        if let set { settings[slowest: subject] = set }
        let own = course(subject, settings), item = own.path[0]
        var row = [(try #require(tempo(own, item)), own.tuneLevel)], said = Said(level: .hard, item: item, isAgain: true)
        while row.count < 40 {
            said = own.say(.hard, of: item)
            guard said.isAgain else { break }
            row.append((try #require(tempo(own, item), "it does not come again"), own.tuneLevel))
        }
        #expect(said.next == nil && !said.isAgain, "\(row)")
        #expect(row.allSatisfy { $0.0 >= least } && row.last!.0 < least + 1, "\(row)")
        #expect(zip(row, row.dropFirst()).allSatisfy { $1.0 < $0.0 || $1.1 < $0.1 }, "\(row)")
    }

    /// The same for the first exercise of Technique, whose tempo is one of its notes.
    @Test func inTechniqueToo() throws {
        var settings = Settings.byGroups
        settings.technique.slowest = 50
        let own = course(.technique, settings), first = own.exercises(in: "Scales")[0], key = first.keys[0]
        var row: [Int] = [], said: Said?
        while row.count < 40, case .climb(let exercise, let climb) = own.nextTurn(settings.push), exercise.id == first.id {
            row.append(climb.say(climb.tempo))
            _ = Speeds.shared.keep(climb, of: first.id, clean: nil)
            said = own.say(.hard, of: first, key)
            guard said?.isAgain == true else { break }
        }
        #expect(row == [60, 50], "\(row)")
        #expect(own.words(try #require(said)).contains("comes again tomorrow: nothing is easier here"))
        #expect(Speeds.shared.rests(first.id, key))
    }

    /// "second try by 10s": what was too hard at 60 and is clean at 40 is not at 60 again at once.
    @Test(arguments: [Subject.rhythm, .harmony, .solo]) func upAgainInSmallerSteps(_ subject: Subject) throws {
        var settings = Settings()
        settings.harmony.isFree = false
        (settings.rhythm.slowest, settings.solo.first) = (0, 60)
        let own = course(subject, settings), item = own.path[0]
        #expect(tempo(own, item) == 60 && own.say(.hard, of: item).isAgain && tempo(own, item) == 40)
        if subject == .solo {
            own.played(harmony: item, share: 1)
            #expect(tempo(own, item) == 50)
        } else {
            var climb = try #require(climb(own, item)).climb
            climb.beginBeat()
            _ = climb.count(.clean, settings.push)
            #expect(climb.tempo == 50)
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

    /// What was clean today and is taken up again goes on in the large steps; what was too hard goes in smaller ones, on the next day too: "second try by 10s".
    @Test func inSmallerStepsOnTheNextDayToo() throws {
        let speeds = Speeds(isKept: false), push = Settings().push
        speeds.today = { 100 }
        func stepUp() throws -> Int {
            var climb = try #require(speeds.climb("a", [0], start: 60, push))
            climb.beginBeat()
            let from = climb.tempo
            _ = climb.count(.clean, push)
            _ = speeds.keep(climb, of: "a", clean: from)
            return climb.tempo - from
        }
        #expect(try stepUp() == 20)
        speeds.rework("a", [0])
        #expect(try stepUp() == 20)
        speeds.slow("a", 0, from: 60)
        #expect(try stepUp() == 10)
        speeds.slow("a", 0, from: 60)
        speeds.today = { 101 }
        #expect(try stepUp() == 10)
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

    /// From the tempo that was set above the music one step down or up, not from the one at which the piece was opened; and "Undo" brings that one back.
    @Test(arguments: [false, true]) func fromTheTempoByHand(_ getsFaster: Bool) {
        let own = open { $0.pushes = getsFaster }
        own.reader.set(tempo: 80); own.hand.again()
        #expect(now(own) == "80")
        #expect(press(.hard, own) == "70")
        Notices.shared.accept(); own.hand.skipped()
        #expect(now(own) == "80")
        #expect(press(.easy, own) == "90")
        own.reader.stop()
    }

    /// Too hard in free tempo, which the player chose: the right hand alone. Too easy there: with the metronome. "Undo": in free tempo again.
    @Test(arguments: [(Level.hard, "right free"), (.easy, "60")]) func inFreeTempoByHand(_ level: Level, _ next: String) {
        let own = open()
        own.reader.set(free: true); own.hand.again()
        #expect(now(own) == "free")
        #expect(press(level, own) == next)
        Notices.shared.accept(); own.hand.skipped()
        #expect(now(own) == "free" && own.reader.timing == Timing(tempo: 100, isFree: true))
        own.reader.stop()
    }

    /// Below the slowest tempo of Pieces that is set comes free tempo, and up from there it begins at that tempo.
    @Test func aPieceNoSlowerThanWhatIsSet() {
        var settings = Settings()
        settings.playing.slowest = 75
        let own = open(with: settings)
        #expect([press(.hard, own), press(.hard, own), press(.hard, own), press(.easy, own), press(.easy, own)] == ["90", "80", "free", "75", "85"])
        own.reader.stop()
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

    /// With things that are chosen by hand: two thirds of the tempo after "Too hard", and then the tempo that the player sets, as it was set.
    @Test(arguments: [Subject.leads, .transposing]) func theTempoByHandAfterIt(_ subject: Subject) throws {
        guard subject != .leads || LeadBook.isThere else { return }
        var settings = try Settings(saved: Data((subject == .leads ? #"{"autoLeads":false}"# : #"{"autoTransposing":false}"#).utf8))
        if subject == .leads { settings.leads.tempo = 90 } else { settings.transposing.tempo = 90 }
        // In quarter notes, as it is set: what comes may have another metre.
        let own = Sitting(subject, with: settings), reader = own.reader
        var tempo: Int { reader.passages[reader.playing].tempo }
        #expect(tempo == 90)
        for _ in 0..<12 where tempo == 90 { reader.skip(.hard); own.hand.skipped() }
        #expect(tempo == 60, "\(Notices.shared.open?.text ?? "")")
        reader.set(tempo: try #require(reader.timing).tempo + 15); own.hand.again()
        let set = tempo
        #expect(set > 60)
        reader.skip(); own.hand.skipped()
        #expect(tempo == set)
        reader.stop()
    }

    /// Chosen by hand there may be nothing else: it gets slower down to the slowest tempo, and stays there.
    @Test(arguments: [(Subject.rhythm, #"{"autoRhythm":false}"#, 60), (.rhythm, #"{"autoRhythm":false,"rhythm":{"slowest":0}}"#, 20), (.harmony, #"{"autoHarmony":false,"harmony":{"isFree":false,"slowest":50}}"#, 50)])
    func chosenByHand(_ subject: Subject, _ saved: String, _ least: Int) throws {
        let own = try Sitting(subject, saved), reader = own.reader
        var row: [Int] = []
        for _ in 0..<12 {
            reader.skip(.hard); own.hand.skipped()
            try #require(reader.phase == .playing, "nothing comes after \(row)")
            row.append(try #require(reader.timing).tempo)
        }
        #expect(row.last == least && row.allSatisfy { $0 >= least }, "\(row)")
        reader.stop()
    }

    /// The same in Improvisation, and never below the slowest tempo that is set.
    @Test(arguments: [(0, 60), (80, 80)]) func improvisation(_ slowest: Int, _ then: Int) async throws {
        var settings = try Settings(saved: Data(#"{"autoSolo":false}"#.utf8))
        (settings.solo.tempo, settings.solo.slowest) = (90, slowest)
        let (reader, player, statistics, _) = session(.solo, settings), solo = Soloist(player, statistics, reader.course)
        solo.enter()
        solo.start(settings, waiting: false)
        for _ in 0..<12 where solo.timing?.tempo == 90 { solo.skip(.hard) }
        #expect(solo.timing?.tempo == then)
        solo.set(tempo: 75)
        solo.skip()
        #expect(solo.timing?.tempo == 75)
        solo.stop()
    }
}
