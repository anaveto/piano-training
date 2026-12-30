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
        #expect(!first.secret.isEmpty && first.secret.allSatisfy { !first.isSeen($0) } && first.symbols.allSatisfy { !$0.name.isEmpty })
        hand.go(first.start + first.sounds(first.piece.ticks / 2) * first.tick)
        #expect(first.secret.contains(where: first.isSeen) && first.secret.contains { !first.isSeen($0) })
        hand.go(Clock.now + 90) { reader.report != nil }
        #expect(first.secret.allSatisfy(first.isSeen))
        #expect(reader.report?.contains("\(own.title) in C: 100% right") == true, "\(reader.report ?? "nothing")")
        reader.stop()
    }

    /// The app plays the tune, the chords are the user's.
    @Test func chosenTuneAccompanied() throws {
        let (settings, own) = try chosen(.block), (reader, player, _, hand) = session(.leads, settings)
        reader.start(settings, waiting: false)
        let first = reader.passages[0], line = try #require(first.tapping?.bass)
        #expect(first.isPerformed && first.plays == "the tune" && !line.isEmpty, "\(first.plays ?? "nothing")")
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
        hand.go(Clock.now + 90) { reader.report != nil }
        // The loudness of a first step is said, too.
        #expect(reader.report?.contains(subject == .keys ? "% right" : "100% right") == true, "\(reader.report ?? "nothing")")
        #expect(reader.passages[0].shownExtras.isEmpty && reader.passages[0].marks.allSatisfy { $0 == nil || $0 == .right })
        reader.stop()
    }

    @Test(arguments: [("few", "I-V-vi-IV"), ("altered", "ii7-V7-Imaj7*2")]) func improvisationThatFits(_ way: String, _ progression: String) async throws {
        let settings = try Settings(saved: Data("{\"autoSolo\":false,\"gap\":16,\"gapSame\":16,\"solo\":{\"progressions\":[\"\(progression)\"],\"ways\":[\"\(way)\"],\"tempo\":180}}".utf8))
        let folder = scratch.appending(path: UUID().uuidString), player = Player(), solo = Soloist(player, Statistics(folder.appending(path: "statistics")), Course(.solo, settings, folder.appending(path: "course")))
        solo.enter()
        solo.start(settings, waiting: true)
        await go(3)
        #expect(solo.phase == .ready && player.clicks.isEmpty && player.performed.isEmpty)
        solo.toggle()
        let own = try #require(solo.exercise)
        #expect(own.way.rawValue == way && own.progression.id == progression && solo.phase == .playing)
        for beat in 0..<Int(own.beats) {
            await go(20) { solo.beat >= Double(beat) }
            let now = own.moments[own.moment(at: Double(beat))], fits = now.altered.isEmpty ? now.scale : now.altered, key = try #require((60...83).first { fits.contains($0 % 12) })
            solo.key(key, true, at: Clock.now)
            #expect(solo.pressed[key] == true)
            await go(0.1)
            solo.key(key, false, at: Clock.now)
        }
        await go(10) { solo.phase == .said }
        #expect(solo.report?.contains("100% right") == true, "\(solo.report ?? "nothing")")
        #expect(solo.accuracy == 1)
        solo.stop()
        #expect(solo.phase == .stopped)
    }

    /// Nothing is counted before the pedal; it holds, it goes on, and the settings hold and go on by themselves.
    @Test(arguments: [Subject.keys, .rhythm, .technique, .harmony, .leads]) func pedal(_ subject: Subject) throws {
        let settings = Settings(), (reader, player, _, hand) = session(subject, settings)
        reader.start(settings, waiting: true)
        hand.go(Clock.now + 3)
        #expect(reader.phase == .ready && reader.count == nil && player.clicks.isEmpty && player.performed.isEmpty)
        reader.resume()
        hand.go(Clock.now + 3)
        #expect(reader.phase == .playing && !player.clicks.isEmpty)
        for _ in 0..<2 {
            let ticks = player.clicks.count
            reader.hold()
            hand.go(Clock.now + 5)
            #expect(reader.phase == .paused && reader.count == nil && reader.turn == nil && player.clicks.count == ticks)
            reader.resume()
            hand.again()
            hand.go(Clock.now + 3)
            #expect(reader.phase == .playing && player.clicks.count > ticks)
        }
        reader.stop()
        #expect(reader.isAtEnd)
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
    return (settings, own)
}
