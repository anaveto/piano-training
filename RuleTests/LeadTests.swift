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
            let place = book.all[index], tune = book.tunes[place.tune]
            asked += 1
            guard let own = LeadExercise(tune, book.music(place), way, sharps: sharps, tempo: 80) else { continue }
            made += 1
            #expect(barWhereHandsMeet(own.sheet) == nil, "\(tune.title), \(book.id(place)), \(sharps) signs")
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

    /// What a free left hand plays of each chord: all of its notes, and the bass note lowest; struck together from below or from above, or one after another.
    enum Touch: CaseIterable { case upward, downward, broken }
    /// Every way with a free left hand, for a round in free tempo: what the page names, and of each symbol when it comes and all notes of its chord, the bass note an octave below them.
    private func round(_ way: LeadWay) throws -> (passage: Passage, chords: [(tick: Int, keys: [Int])], tune: [(tick: Int, key: Int)]) {
        // A whole tune, sixteen bars with triads, sevenths and a diminished chord.
        let (settings, _) = try chosen(way, "Nearer, My God, to Thee"), (reader, _, _, _) = session(.leads, settings)
        reader.start(settings, waiting: false)
        reader.stop()
        let own = try #require(reader.passages.first).practice(isFree: true, keepsSecret: true), unders = try #require(own.tapping?.unders), types = try #require(own.music?.chords.flatMap { $0 })
        own.free()
        try #require(!unders.isEmpty && types.count == unders.count, "\(types.count) chords, \(unders.count) symbols")
        let chords: [(tick: Int, keys: [Int])] = try zip(unders, types).map { under, type in
            let name = try #require(own.tapping?.symbols.first { $0.tick == under.from && "CDEFGAB".contains($0.name.prefix(1)) }?.name), sign = name.dropFirst().prefix(1)
            let naturals: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11], natural = try #require(naturals[name.first!])
            let root = sign == "♯" || sign == "#" ? natural + 1 : sign == "♭" || sign == "b" ? natural + 11 : natural
            let tones: [Int] = type.intervals.map { (root + $0.semitones) % 12 + 36 }
            return (under.from, [24 + under.bass] + tones.sorted())
        }
        let tune = own.hand == 1 ? [] : own.piece.notes.filter { $0.staff == 0 && $0.key > 0 && $0.end > $0.start }.map { ($0.start, $0.key) }
        return (own, chords, tune)
    }

    /// Any notes that tell the chord are right, and in free tempo no key is wrong: a whole chord is one chord, whatever its keys come in, and the place in the music goes on with what is played, no further.
    @Test(arguments: LeadWay.allCases.filter(\.isFree), Touch.allCases) func wholeChordsInFreeTempo(_ way: LeadWay, _ touch: Touch) throws {
        let (own, chords, tune) = try round(way), ticks = Set(chords.map(\.tick) + tune.map(\.tick)).sorted()
        var time = 1.0
        for (number, tick) in ticks.enumerated() {
            let chord = chords.first { $0.tick == tick }?.keys ?? []
            for key in (touch == .downward ? chord.reversed() : chord) + tune.filter({ $0.tick == tick }).map(\.key) {
                own.follow(key, at: time, velocity: 80)
                time += touch == .broken ? 0.2 : 0.005
            }
            #expect(own.place <= (number + 1 < ticks.count ? ticks[number + 1] : tick), "after what stands at \(tick) the place is \(own.place)")
            time += 0.5
        }
        #expect(own.extras.isEmpty, "\(own.extras.map { ($0.key, $0.tick) })")
        let missing = own.piece.notes.indices.filter { own.isPlayed($0) && own.piece.notes[$0].key > 0 && own.piece.notes[$0].end > own.piece.notes[$0].start && own.marks[$0] != .right }
        #expect(missing.isEmpty, "not green: \(missing.map { (own.piece.notes[$0].start, own.piece.notes[$0].key) })")
    }

    /// All orders of four keys.
    private static let orders: [[Int]] = (0..<64).map { [$0 / 16, $0 / 4 % 4, $0 % 4] }.filter { Set($0).count == 3 }.map { $0 + [6 - $0.reduce(0, +)] }

    /// What is struck together is one chord, in whichever order its keys arrive, also where it has most of its tones in common with the one before and the tune rests on its note. Its bass note and its third or
    /// seventh are found, no key is a wrong one, and the next chord does not begin before it is struck.
    @Test(arguments: orders) func aChordInAnyOrder(_ order: [Int]) {
        // C, Em, Am, F, C7, C: the bass note, the keys above it, which of them tell the chord; and the tune.
        let round: [(keys: [Int], telling: Set<Int>, tune: Int?)] = [
            ([36, 52, 55, 60], [4], 76), ([40, 55, 59, 64], [7], nil), ([45, 52, 57, 60], [0], nil), ([41, 53, 57, 60], [9], 77), ([36, 52, 55, 58], [4, 10], nil), ([36, 52, 55, 60], [4], 76),
        ]
        var steps: [[Int]] = [], names: [Int] = [], sides: [Int] = [], free: [Int: Follower.Free] = [:]
        for own in round {
            let first = names.count
            (free[first], free[first + 1]) = (.init(tones: [own.keys[0] % 12], isLow: true, top: 76), .init(tones: own.telling, isLow: false, top: 76))
            names += [Follower.anywhere + own.keys[0] % 12, Follower.anywhere + own.telling.min()!]
            if let tune = own.tune { names.append(tune) }
            sides += [1, 1] + (own.tune == nil ? [] : [0])
            steps.append(Array(first..<names.count))
        }
        let chords = round.enumerated().map { number, own in Follower.Chord(from: number, fits: Set(own.keys.map { $0 % 12 }), top: 76) }
        var hands = Follower(steps, names: names, sides: sides, starts: [0], free: free, chords: chords), time = 1.0
        for (number, own) in round.enumerated() {
            let played: [Int] = order.map { own.keys[$0] } + [own.tune].compactMap { $0 }
            for key in played {
                hands.hear([key, Follower.anywhere + key % 12], at: time, velocity: 80)
                time += 0.005
                #expect(!hands.isSure || hands.fits && hands.now <= number, "key \(key) of chord \(number + 1): at \(hands.now + 1)")
            }
            time += 0.6
        }
        #expect(hands.isSure && hands.path.keys.sorted() == Array(names.indices), "\(hands.path.keys.sorted())")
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
private func chosen(_ way: LeadWay, _ title: String = "America the Beautiful") throws -> (settings: Settings, tune: Tune) {
    var settings = Settings()
    let own = try tune(title)
    (settings.autoLeads, settings.leads.ways, settings.leads.keys, settings.leads.tunes) = (false, [way], [0], [own.id])
    settings.once = true
    return (settings, own)
}
