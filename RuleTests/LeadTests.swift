import Foundation
import Testing

/// Lead sheets and what else is played in time: how it is called, that it is right as written, and how the pedal holds it.
@MainActor struct LeadTests {
    init() { begin() }

    /// The next line comes to the top of the page as the one before is over, nearly two minutes long.
    @Test func eachLineGoesAsItIsOver() throws {
        (Hand.turns, Hand.odd) = ([:], [])
        var settings = Settings(); settings.once = true
        let (reader, _, _, hand) = session(.leads, settings)
        reader.start(settings, waiting: false)
        #expect(reader.passages.count > 1 && reader.passages[0].symbols.contains { !$0.name.isEmpty })
        hand.go(Clock.now + 110)
        #expect(Hand.odd.isEmpty, "\(Hand.odd)")
        #expect(Hand.turns.values.reduce(0, +) >= 3, "\(Hand.turns)")
        reader.stop()
    }

    @Test func automaticTuneAsWritten() throws {
        let settings = Settings(), (reader, _, _, hand) = session(.leads, settings)
        reader.start(settings, waiting: false)
        hand.go(Clock.now + 90) { reader.report != nil }
        let tune = try #require(reader.passages[0].caption?.components(separatedBy: "\n").first?.components(separatedBy: ", ").first)
        #expect(reader.report?.hasPrefix(tune) == true && reader.report?.contains(": 100% right") == true, "\(reader.report ?? "nothing")")
        reader.stop()
    }

    /// Swung or even as the tune is known, and turned round for one tune alone.
    @Test func swingOfATune() throws {
        var leads = Leads()
        let swung = try tune("Autumn Leaves"), even = try tune("Autumn In New York")
        #expect(swung.canSwing && even.canSwing && leads.isSwung(swung) && !leads.isSwung(even))
        leads.turnSwing(of: swung)
        #expect(!leads.isSwung(swung) && !leads.isSwung(even))
        leads.turnSwing(of: even)
        #expect(!leads.isSwung(swung) && leads.isSwung(even) && leads.tunes.isEmpty)
        leads.turnSwing(of: swung)
        leads.turnSwing(of: even)
        #expect(leads == Leads())
    }

    /// A chosen tune with chord symbols alone: the notes of the chords come up once they were played.
    @Test func chosenTuneBySymbols() throws {
        let (settings, own) = try chosen(.left), (reader, _, _, hand) = session(.leads, settings)
        reader.start(settings, waiting: false)
        let first = reader.passages[0]
        #expect(reader.passages.allSatisfy { $0.caption?.hasPrefix(own.title) == true && $0.caption?.contains("tune and chords") == true }, "\(reader.passages.map { $0.caption ?? "" })")
        #expect(!first.secret.isEmpty && first.symbols.allSatisfy { !$0.name.isEmpty })
        // The first chord shows where to begin.
        let begins = first.secret.map { first.piece.notes[$0].start }.min()
        #expect(first.secret.allSatisfy { first.isSeen($0) == (first.piece.notes[$0].start == begins) })
        hand.go(first.start + first.sounds(first.piece.ticks / 2) * first.tick)
        #expect(first.secret.contains(where: first.isSeen) && first.secret.contains { !first.isSeen($0) })
        hand.go(Clock.now + 90) { reader.report != nil }
        #expect(first.secret.allSatisfy(first.isSeen))
        #expect(reader.report?.contains("\(own.title) in C: 100% right") == true, "\(reader.report ?? "nothing")")
        reader.stop()
    }

    /// The first chord of a tune in C, a C, stands on its root each time: under the tune in the left hand, and in the right hand while the app plays the tune.
    @Test(arguments: [(LeadWay.left, 1), (.block, 0)]) func theFirstChordStandsOnItsRoot(_ way: LeadWay, _ staff: Int) throws {
        for _ in 0..<6 {
            let (settings, _) = try chosen(way), reader = session(.leads, settings).r
            reader.start(settings, waiting: false)
            let own = reader.passages[0], notes = own.secret.map { own.piece.notes[$0] }.filter { $0.staff == staff && $0.key > 0 }, begin = try #require(notes.map(\.start).min())
            let chord = Set(notes.filter { $0.start == begin }.map(\.key)).sorted()
            #expect(chord.count == 3 && chord[0] % 12 == 0, "\(chord)")
            #expect(own.symbols.first?.name == "C")
            reader.stop()
        }
    }

    /// Whatever way a tune is played, the left hand stays under all that the right one has in the same bar.
    @Test(arguments: LeadWay.allCases) func handsKeepTheirPlace(_ way: LeadWay) {
        let book = LeadBook.shared
        var asked = 0, made = 0
        for index in stride(from: 0, to: book.all.count, by: 20) { for sharps in [-5, -2, 0, 3, 6] {
            let (tune, extract) = (book.tunes[book.all[index].tune], book.all[index].extract)
            asked += 1
            guard let own = LeadExercise(tune, extract, way, sharps: sharps, tempo: 80) else { continue }
            made += 1
            #expect(barWhereHandsMeet(own.sheet) == nil, "\(tune.title), \(extract), \(sharps) signs")
        } }
        // Not by leaving tunes out. On 1 January 2027: 1,080 to 1,145 of 1,145, with fills 814.
        #expect(Double(made) >= (way == .fills ? 0.65 : 0.9) * Double(asked), "\(made) of \(asked)")
    }

    /// The app plays the tune, the chords are the user's.
    @Test func chosenTuneAccompanied() throws {
        let (settings, own) = try chosen(.block), (reader, player, _, hand) = session(.leads, settings)
        reader.start(settings, waiting: false)
        let first = reader.passages[0], line = try #require(first.tapping?.bass)
        #expect(first.isPerformed && first.plays == "The app plays the tune" && !line.isEmpty, "\(first.plays ?? "nothing")")
        hand.go(Clock.now + 90) { reader.report != nil }
        let sounded = try #require(player.performed.first)
        #expect(sounded.notes.count == line.count && abs((sounded.at ?? 0) - first.start) < 0.001)
        #expect(reader.report?.contains("\(own.title) in C: 100% right") == true, "\(reader.report ?? "nothing")")
        reader.stop()
    }

    // MARK: The same of other trainings

    private static let common = #""once":true,"push":{"firstTempo":140},"gap":2,"gapSame":2,"waitForPedal":true"#
    private static let ends: [(Subject, String, String)] = [
        (.keys, #""autoKeys":false,"levelLow":0,"levelHigh":5,"tempo":90,"sightKeys":[7]"#, "First steps: .*"),
        (.technique, #""autoTechnique":false,"technique":{"materials":["major"],"forms":["Five fingers in one place"],"tempo":100,"drill":{"figure":2}}"#, "C major.*five fingers in one place.*"),
        (.technique, #""autoTechnique":false,"technique":{"materials":["major"],"forms":["One key, other fingers"],"tempo":100,"drill":{"figure":4,"octaves":1}}"#, "C major.*each key with changing fingers.*"),
        (.harmony, #""autoHarmony":false,"harmony":{"progressions":["ii7-V7-Imaj7*2"],"voicings":["upper"],"tempo":140}"#, ".*upper structures.*"),
        (.leads, #""autoLeads":false,"leads":{"ways":["stride"],"keys":[0],"tempo":140}"#, ".*tune and stride.*"),
        (.leads, #""autoLeads":false,"leads":{"ways":["walking"],"keys":[0],"tempo":140}"#, ".*tune and walking bass.*"),
        (.leads, #""autoLeads":false,"leads":{"ways":["fills"],"keys":[0],"tempo":140}"#, ".*tune with fills.*")]

    /// What is chosen comes under its name, and is right as written.
    @Test(arguments: ends.indices) func chosenAndPlayed(_ number: Int) throws {
        let (subject, json, title) = Self.ends[number], settings = try Settings(saved: Data("{\(Self.common),\(json)}".utf8)), (reader, _, _, hand) = session(subject, settings)
        reader.start(settings, waiting: settings.waitForPedal)
        #expect(reader.phase == .ready)
        let caption = try #require(reader.passages.first?.caption)
        #expect(caption.wholeMatch(of: try Regex("(?s)" + title)) != nil, "\(caption)")
        reader.resume()
        hand.go(Clock.now + 180) { reader.report?.contains("% right") == true }
        // The loudness of a first step is said, too.
        #expect(reader.report?.contains(subject == .keys ? "% right" : "100% right") == true, "\(reader.report ?? "nothing"); \(reader.passages[0].account)")
        #expect(reader.passages[0].shownExtras.isEmpty && reader.passages[0].marks.allSatisfy { $0 == nil || $0 == .right })
        reader.stop()
    }

    /// Up to one beat three fifths of a note are enough, also of each one of three in a swung beat.
    @Test(arguments: ["Gee Baby, Ain't I Good To You", "Boplicity"]) func threeInASwungBeat(_ title: String) throws {
        var settings = try Settings(saved: Data("{\(Self.common),\(Self.ends[4].1)}".utf8))
        settings.leads.tunes = [try tune(title).id]
        let (reader, _, _, hand) = session(.leads, settings)
        reader.start(settings, waiting: false)
        let first = reader.passages[0], beat = Double(Piece.quarter) * first.tick
        // The one in the middle ends where the off-beat of the other hand is late.
        #expect(first.piece.notes.contains { $0.end - $0.start == Piece.quarter / 3 && $0.start % Piece.quarter == Piece.quarter / 3 && first.sounds($0.start + Piece.quarter / 5) - first.sounds($0.start) > Double(Piece.quarter) * 0.3 })
        hand.change = { _, _, _, hit in
            var own = hit
            if own.off - own.on < beat * 1.01 { own.off = own.on + (own.off - own.on) * 0.65 }
            return [own]
        }
        hand.go(Clock.now + 180) { reader.report?.contains("% right") == true }
        #expect(reader.report?.contains("100% right") == true, "\(reader.report ?? "nothing"); \(first.reasons.map(\.info))")
        reader.stop()
    }

    /// It waits for the pedal; the line is copied, and what is one's own fits.
    @Test(arguments: [("few", "I-V-vi-IV"), ("altered", "ii7-V7-Imaj7*2")]) func improvisationThatFits(_ way: String, _ progression: String) async throws {
        let own = try Soloing(way, progression), solo = own.solo
        own.isExact = true
        await go(3)
        #expect(solo.phase == .ready && own.player.clicks.isEmpty && own.player.performed.isEmpty)
        solo.toggle()
        #expect(solo.exercise?.way.rawValue == way && solo.exercise?.progression.id == progression && solo.phase == .playing)
        await own.until { $0.solo.phase == .said }
        #expect(own.says("100% right"), "\(solo.report ?? "nothing")")
        #expect(solo.accuracy == 1)
        solo.stop()
        #expect(solo.phase == .stopped)
    }

    /// The trainings that ask: a pause is silent, and the question that stood open comes again.
    @Test(arguments: [Subject.notes, .byEar, .chords, .theory]) func pedalOfQuestions(_ subject: Subject) async throws {
        var settings = Settings()
        settings.waitForPedal = true
        let folder = scratch.appending(path: UUID().uuidString), player = Player(), statistics = Statistics(folder.appending(path: "statistics")), course = Course(subject, settings, folder.appending(path: "course"))
        let engine: any Asking = switch subject {
        case .chords: ChordTrainer(player, statistics, course)
        case .theory: Asker(player, statistics, course)
        default: EarTrainer(player, statistics, course)
        }
        func open() -> String? {
            if let own = engine as? ChordTrainer { return own.chord.map { "\($0.id)" } }
            if let own = engine as? Asker { return own.phase == .answering ? own.question.map { "\($0.item) \($0.notes)" } : nil }
            guard let own = engine as? EarTrainer else { return nil }
            switch own.part {
            case .notes: return own.notes.phase == .answering ? "\(own.notes.question)" : nil
            case .short: return own.short.phase == .answering ? own.short.question.map { "\($0.item) \($0.notes)" } : nil
            case .rows: return own.rows.phase == .playing ? own.rows.passages.last?.id : nil
            }
        }
        engine.enter()
        await go(3)
        #expect(open() == nil && player.performed.isEmpty)
        engine.start(settings)
        await go(20) { open() != nil }
        let asked = try #require(open())
        for _ in 0..<2 {
            engine.hold()
            let sounded = player.performed.count
            await go(5)
            #expect(player.performed.count == sounded && engine.turn == nil)
            engine.start(settings)
            await go(20) { open() != nil }
            #expect(open() == asked)
        }
        #expect(engine.score.answers == 0)
        engine.stop()
    }
}

/// The tune whose name begins so.
private func tune(_ title: String) throws -> Tune { try #require(LeadBook.shared.tunes.first { $0.title == title }) }

/// One tune by hand, in C, one way.
private func chosen(_ way: LeadWay) throws -> (settings: Settings, tune: Tune) {
    var settings = Settings()
    let own = try tune("America the Beautiful")
    (settings.autoLeads, settings.leads.ways, settings.leads.keys, settings.leads.tunes) = (false, [way], [0], [own.id])
    settings.once = true
    return (settings, own)
}
