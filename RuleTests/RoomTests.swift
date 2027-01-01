import Foundation
import Testing

/// As it is at first, on a keyboard with so many keys.
@MainActor private func settings(_ keys: Int, _ change: (inout Settings) -> Void = { _ in }) -> Settings {
    var own = Settings()
    (own.keyCount, own.mostKeys) = (keys, 88)
    change(&own)
    return own
}

/// Keyboards of every size: nothing asks for a key that is not there, what is played on the keys that are there counts, and what does not fit waits.
@MainActor struct RoomTests {
    init() { begin(); Room.moved = 0 }

    nonisolated static let sizes = [25, 32, 37, 49, 61, 76]

    /// From C to C two octaves lie on 25 keys, from D to D they do not, whichever button is pressed; three octaves need 37.
    @Test func whatLies() {
        let small = Room(keys: 25)
        #expect(small.range == 48...72 && small.fits(48, 72) && small.fits(60, 84) && small.fits(24, 48))
        #expect(!small.fits(50, 74) && small.fits(50, 72) && !small.fits(48, 73))
        #expect(!small.fits(48, 84) && Room(keys: 37).fits(48, 84) && !Room(keys: 32).fits(48, 84))
        #expect(small.lacks([48, 84]) == 37 && small.lacks([50, 74]) == 27 && small.lacks([60, 72]) == nil)
        #expect(Room.whole.fits(21, 108) && Room(keys: 61).range == 36...96 && Room(keys: 76).range.contains(28) && Room(keys: 49).range == 36...84)
        for keys in Paired.sizes { #expect(Room(keys: keys).range.count == keys, "\(keys)") }
    }

    /// A button moves the keys by octaves: what is struck tells, and all goes on from there.
    @Test func theButtons() {
        let small = Room(keys: 25)
        #expect(small.lift(60, 72) == 0 && small.lift(72, 84) == -12 && small.lift(36, 55) == 12)
        small.hear(80)
        #expect(Room.moved == 12 && small.lift(72, 84) == 0 && small.lift(60, 72) == 0 && small.lift(48, 72) == 12)
        small.hear(50)
        #expect(Room.moved == 0)
        Room.whole.hear(100)
        #expect(Room.moved == 0)
    }

    /// The questions of all kinds, by ear and of Theory, in keys in which they lie there.
    @Test(arguments: sizes) func questions(_ keys: Int) {
        let settings = settings(keys), room = settings.room
        for (own, items) in [(settings.heard, settings.heard.path), (settings.byEar, settings.byEar.path), (settings.shifted, settings.shifted.path)] {
            for item in items where !Quiz.isWhole(item) && room.takes(item, of: .byEar) {
                #expect(own.keys(for: item, all: true).contains { key in (0..<8).contains { _ in asked(item, in: key, on: room)?.fits(room) == true } }, "\(item) on \(keys) keys")
            }
        }
        for item in settings.theory.path { #expect(every.contains { Question.theory(item, in: $0, tempo: 90, most: 10)?.fits(room) == true }, "\(item) on \(keys) keys") }
        #expect(settings.noteItems.compactMap(Int.init).allSatisfy(room.range.contains) && settings.noteItems.contains { Int($0) != nil })
    }

    private var every: [MusicKey] { MusicKey.major.union(MusicKey.minor).sorted { $0.rawValue < $1.rawValue } }
    /// A question as its training makes it.
    private func asked(_ item: String, in key: MusicKey, on room: Room) -> Question? {
        guard let kind = Quiz.kind(item) else { return nil }
        if kind.isShift { return .shifted(item, in: key, heard: Shift.other(than: key, among: every), tempo: 90, given: true, on: room) }
        return kind == .hands ? .hands(item, in: key, tempo: 90, given: true, on: room) : Question(item, in: key, tempo: 90, given: true)
    }

    /// A whole tune lies on the keys in every key and at each step of its way, with a bass below it where one is asked for; one that goes farther waits.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: sizes) func wholeTunes(_ keys: Int) throws {
        let settings = settings(keys), room = settings.room
        for (subject, path) in [(Subject.byEar, settings.byEar.path), (.shift, settings.shifted.path)] {
            let all = path.filter(Quiz.isWhole), there = all.filter { room.takes($0, of: subject) }
            #expect(!there.isEmpty && (keys > 61 || there.count < all.count), "\(subject): \(there.count) of \(all.count)")
            for item in stride(from: 0, to: there.count, by: max(1, there.count / 8)).map({ there[$0] }) {
                let kind = try #require(Quiz.kind(item)), tune = try #require(kind.isShift ? Shift.tune(item) : LeadBook.shared.named[Quiz.rest(item)])
                for key in every where key.isMinor == tune.minor {
                    guard let whole = WholeTune(tune, kind.isShift ? Shift.song(item) : nil, in: key) else { continue }
                    for step in whole.walk(kind) {
                        guard var own = whole.question(item, step, tempo: 90, given: true, upper: 40, low: 72) else { continue }
                        own.lie(on: room)
                        #expect(own.fits(room), "\(item) in \(key.name), \(step.form)")
                        if let want = own.want, !want.chords.isEmpty { let line = want.line.map(\.key); #expect(room.fits(line.min()! - 12, line.max()!), "\(item) in \(key.name), with its bass") }
                    }
                }
            }
        }
        for item in settings.solo.items() where room.takes(item, of: .solo) {
            guard let (song, way) = Songs.split(item), let tune = LeadBook.shared.named[song.id], let own = SoloExercise(tune, way) else { continue }
            #expect(room.fits(own.line.map(\.key)), "\(item)")
        }
    }

    /// Every way to play a lead sheet for which there are enough keys.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: LeadWay.allCases, [25, 37]) func eachWay(_ way: LeadWay, _ keys: Int) throws {
        let settings = settings(keys) { own in (own.autoLeads, own.leads.ways) = (false, [way]) }, (reader, _, _, hand) = session(.leads, settings)
        guard way.least <= keys else { return }
        reader.start(settings, waiting: false)
        #expect(reader.phase == .playing, "\(way) does not begin on \(keys) keys: \(reader.report ?? "")")
        hand.go(Clock.now + 60)
        #expect(!hand.struck.isEmpty && hand.struck.allSatisfy(settings.room.range.contains), "\(hand.struck.sorted())")
        #expect(reader.passages.allSatisfy { $0.fits(settings.room) && $0.extras.isEmpty }, "\(reader.passages.filter { !$0.extras.isEmpty }.map(\.id))")
        reader.stop()
    }

    /// Each step of Leaving notes out has pages that lie on the keys, and what is played there belongs to them.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces"), arguments: SpareStep.allCases, [25, 49]) func leftOut(_ step: SpareStep, _ keys: Int) throws {
        let settings = settings(keys) { own in (own.autoSpare, own.spare.step, own.spare.levelLow, own.spare.levelHigh) = (false, step, 10, 60) }, (reader, _, _, hand) = session(.spare, settings)
        guard settings.room.takes(step.rawValue, of: .spare) else { return }
        reader.start(settings, waiting: false)
        #expect(reader.phase == .playing, "\(step) does not begin on \(keys) keys: \(reader.report ?? "")")
        hand.go(Clock.now + 60)
        #expect(!hand.struck.isEmpty && hand.struck.allSatisfy(settings.room.range.contains), "\(hand.struck.sorted())")
        #expect(reader.passages.allSatisfy { $0.fits(settings.room) && $0.extras.isEmpty }, "\(reader.passages.filter { !$0.extras.isEmpty }.map(\.id))")
        reader.stop()
    }

    /// The range that is set for Notes lies above or below all keys: its notes wait, chords by ear are asked, and nothing ends the app.
    @Test(arguments: [(84, 108), (21, 40), (84, 84), (72, 108)]) func theRangeLiesElsewhere(_ low: Int, _ high: Int) async throws {
        let own = settings(25) { ($0.autoLow, $0.autoHigh) = (low, high) }, statistics = Statistics(scratch.appending(path: UUID().uuidString)), course = Course(.notes, own, scratch.appending(path: UUID().uuidString))
        #expect(own.noteItems.isEmpty == (low != 72) && course.waitsForKeys && !course.path.isEmpty)
        #expect(!settings(88) { ($0.autoLow, $0.autoHigh) = (low, high) }.noteItems.isEmpty)
        let engine = EarTrainer(Player(), statistics, course)
        engine.enter(); engine.start(own)
        for number in 1...3 { #expect(await engine.answer(statistics, on: own.room), "\(number): \(engine.stands ?? "nothing is asked")") }
        engine.stop()
    }

    /// Improvisation by its rules: the line to copy lies on the keys, and copied there it is right.
    @Test(arguments: [("scale", "I7*4-IV7*2-I7*2-V7-IV7-I7-V7"), ("guide", "ii7-V7-Imaj7*2"), ("tones", "I-V-vi-IV"), ("motif", "vi-IV-I-V")], sizes)
    func improvisedOnItsKeys(_ piece: (way: String, progression: String), _ keys: Int) async throws {
        let own = try Soloing(piece.way, piece.progression, keys: keys), room = own.settings.room
        own.isExact = true
        own.solo.toggle()
        await own.until { $0.solo.phase == .said }
        let line = try #require(own.solo.exercise).line.map(\.key)
        #expect(own.struck.allSatisfy(room.range.contains) && room.fits(line), "\(own.struck.sorted())")
        #expect(own.says(": ([89][0-9]|100)% right · the line: ([0-9]+) of \\2 notes"), "\(own.solo.report ?? "nothing")")
        own.solo.stop()
    }

    /// Improvisation counts as much where the line goes across middle C: on few keys in every way of playing, a motif on all 88 keys, too, and there also with chords of the left hand under it.
    @Test(arguments: [("scale", "I7*4-IV7*2-I7*2-V7-IV7-I7-V7"), ("guide", "ii7-V7-Imaj7*2"), ("altered", "ii7-V7-Imaj7*2"), ("motif", "vi-IV-I-V")], [true, false])
    func acrossTheMiddle(_ piece: (way: String, progression: String), _ isWhole: Bool) throws {
        let way = try #require(SoloWay(rawValue: piece.way)), progression = try #require(Progression.named[piece.progression])
        if isWhole, way != .motif { return }
        for turn in SoloExercise.motifs.indices {
            var own = SoloExercise(progression, way, in: MusicKey(rawValue: 7), turn: turn, plan: .init())
            if !isWhole { own.middle = 0 }
            func judged(_ by: Int, chords: Bool = false) -> SoloExercise.Result {
                let line = (own.line + own.line.map { .init(key: $0.key, on: $0.on + own.copied, off: $0.off + own.copied, force: 1) }).map { SoloExercise.Hit(key: $0.key + by, beat: $0.on, end: $0.off) }
                // In one's own bars only: nothing is copied but the line.
                let under = !chords ? [] : own.moments.filter { $0.from >= own.copied }.flatMap { moment in (40...51).filter { moment.guide.contains($0 % 12) }.map { SoloExercise.Hit(key: $0, beat: moment.from, end: moment.to) } }
                return own.judged((line + under).sorted { $0.beat < $1.beat })
            }
            let asWritten = judged(0), lower = judged(-12)
            #expect(asWritten.share >= 0.8 && lower.text == asWritten.text && lower.share == asWritten.share, "\(turn): \(asWritten.text) and \(lower.text)")
            if isWhole { #expect(judged(0, chords: true).share == asWritten.share, "\(turn): \(judged(0, chords: true).text)") }
        }
    }

    /// The first note of a motif is missing, and the left hand strikes a chord there: the chord does not stand in for it.
    @Test func aChordIsNoNoteOfTheLine() throws {
        for turn in SoloExercise.motifs.indices where SoloExercise.motifs[turn].beats[0] == 0 {
            let own = SoloExercise(try #require(Progression.named["vi-IV-I-V"]), .motif, in: MusicKey(rawValue: 7), turn: turn, plan: .init())
            func judged(chords: Bool) -> Double {
                let line = own.line.map { SoloExercise.Hit(key: $0.key, beat: $0.on, end: $0.off) } + own.line.filter { $0.on.truncatingRemainder(dividingBy: 4) != 0 }.map { .init(key: $0.key < 60 ? $0.key + 12 : $0.key, beat: $0.on + own.copied, end: $0.off + own.copied) }
                let under = !chords ? [] : own.moments.filter { $0.from >= own.copied }.flatMap { moment in [48, 52, 55].map { SoloExercise.Hit(key: $0, beat: moment.from, end: moment.to) } }
                return own.judged((line + under).sorted { $0.beat < $1.beat }).share
            }
            #expect(judged(chords: true) == judged(chords: false), "\(turn): \(judged(chords: true)) with chords")
        }
    }

    /// The octave is told by all keys together. A button has moved the keys and nobody has said so: both hands begin with the same note, and it is right where it is written.
    @Test(arguments: [0, 2]) func theOctaveIsTold(_ shift: Int) throws {
        let piece = try sheet([(0, "C5:4 D5:4 E5:4 C5:4 | G4:4 C5:4 E5:4 D5:4"), (1, "C4:1 | C4:1")]).engraved(theEngraver, tolerant: true).piece
        let settings = settings(25) { ($0.options.transposes, $0.options.shift) = (shift != 0, shift) }
        func judged(_ by: Int, _ change: ([Hit]) -> [Hit] = { $0 }) -> Passage {
            Room.moved = 0
            let passage = Passage(piece, settings, tempo: 60, extract: ("x", "", 1))
            passage.schedule(start: 10, tick: 0.5 / 480)
            play(passage, change(exact(passage).map { Hit(key: $0.key - passage.lift + by, on: $0.on, off: $0.off) }))
            return passage
        }
        #expect(judged(0).lift == -12)
        for by in [0, -12, 12] { let own = judged(by); #expect(own.extras.isEmpty && own.marks.allSatisfy { $0 == nil || $0 == .right }, "\(by): \(row(own))") }
        // A key that is struck afterwards, to name a note, means the one that it was in the music.
        for by in [0, -12, 12] {
            let own = judged(by)
            for hit in exact(own) {
                let written = hit.key - own.lift - shift, named = Set(own.places(of: written + shift + by).compactMap { $0.note.map { own.piece.notes[$0].key } })
                #expect(named == [written], "\(by): \(written) names \(named)")
            }
        }
        // One key in a wrong octave, at the beginning or later, is one mistake and takes nothing else with it.
        for wrong in [1, 4, 6] {
            let own = judged(-12) { hits in hits.enumerated().map { index, hit in index == wrong ? Hit(key: hit.key + 12, on: hit.on, off: hit.off) : hit } }
            #expect(own.marks.count { $0 == .wrong } <= 1, "\(wrong): \(row(own))")
            // The keys before it have told the octave.
            if wrong > 1 { #expect(!own.extras.isEmpty, "\(wrong): \(row(own))") }
        }
        // A key that still belongs to the music before tells nothing.
        let own = Passage(piece, settings, tempo: 60, extract: ("x", "", 1))
        own.schedule(start: 10, tick: 0.5 / 480)
        Room.moved = 0
        _ = own.own(72 + shift, at: 9.95)
        play(own, exact(own))
        #expect(own.extras.isEmpty && own.marks.allSatisfy { $0 == nil || $0 == .right }, "\(row(own))")
    }

    /// A question asks in a key in which it lies on 25 keys, and any octave is right.
    @Test func askedOnFewKeys() async throws {
        let own = settings(25), course = Course(.theory, own, scratch.appending(path: UUID().uuidString)), asker = Asker(Player(), Statistics(scratch.appending(path: UUID().uuidString)), course)
        asker.enter(); asker.start(own)
        for number in 0..<12 {
            await go(20) { asker.phase == .answering }
            let question = try #require(asker.question, "no question \(number + 1)")
            #expect(question.fits(own.room), "\(question.item)")
            asker.skip()
        }
        asker.stop()
    }

    /// Three octaves go to a keyboard with 37 keys and not to one with 25; more waits for more.
    @Test func whatWaits() throws {
        func items(_ keys: Int) -> Set<String> { Set(Course(.technique, settings(keys), scratch.appending(path: UUID().uuidString)).path) }
        let sets = [25, 32, 37, 49, 61, 88].map(items)
        for (small, large) in zip(sets, sets.dropFirst()) { #expect(small.isSubset(of: large) && small.count < large.count) }
        #expect(sets.last!.count == Settings().technique.items.count)
        // Both hands an octave apart over one octave: from C on it goes over 25 keys, from D on over 27.
        let c = "major:run:\(7)", d = "major:run:\(9)"
        #expect(sets[0].contains(c) && !sets[0].contains(d) && sets[2].contains(d))
        // What the table says holds for the notes.
        for item in sets[0] {
            let (group, key) = try #require(Drill.split(item)), drill = try #require(Drill(group)), keys = drill.fitted(in: key, Room(keys: 25)).hands(in: key).joined().joined().map(\.key)
            if drill.form != .reach { #expect(Room(keys: 25).fits(keys), "\(item)") }
        }
    }

    /// On 37 keys each progression lies with each way to play it; on 25 what does not is left out once it is known.
    @Test func progressions() async throws {
        let items = Settings().harmony.items()
        for item in items.shuffled().prefix(400) { #expect(Voiced.isLying(item, Room(keys: 37)), "\(item)") }
        let small = Room(keys: 25)
        // Two trainings ask at the same time, and both are told; what is known is not looked at again.
        var told = 0, asked = 0
        while !Voiced.knows(items, on: small) {
            asked += 2
            for _ in 0..<2 { Voiced.measure(items, on: small) { told += 1 } }
            while told < asked { try await Task.sleep(for: .milliseconds(50)) }
        }
        Voiced.measure(items, on: small) { told += 1 }
        #expect(told == asked)
        let left = items.filter { Voiced.lies($0, on: small) }
        #expect(left.count > items.count / 2 && left.count < items.count)
        #expect(left.shuffled().prefix(100).allSatisfy { Voiced.isLying($0, small) })
    }

    /// A day on the small keyboard takes nothing from the piano: not its levels, not what is known, and its check-up waits.
    @Test func thePianoKeepsItsOwn() throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let folder = scratch.appending(path: UUID().uuidString), piano = settings(88), small = settings(25), course = Course(.technique, piano, folder)
        #expect(course.awaitsPlacement)
        course.adopt(small)
        #expect(!course.awaitsPlacement && !course.isPlacing && course.waitsForKeys)
        course.begin([])
        #expect(!course.isPlacing)
        course.adopt(piano)
        #expect(course.awaitsPlacement && course.path.count == piano.technique.items.count)
        // A small one alone has nothing to wait for.
        var only = small
        only.mostKeys = 25
        course.adopt(only)
        #expect(!course.waitsForKeys && course.awaitsPlacement)
    }

    /// Two octaves in both hands, on a keyboard with 25 keys that is the only one: it is the keys that lack.
    @Test func onlyKeysAreMissing() throws {
        var own = settings(25) { $0.technique.materials = ["major"]; $0.technique.chosen = true }
        own.mostKeys = 25
        let folder = scratch.appending(path: UUID().uuidString), some = Course(.technique, own, folder)
        #expect(!some.isEmpty && !some.lacksKeys)
        own.technique.keys = Set(MusicKey.major.filter { $0.rawValue == 9 }); own.technique.forms = [.run]
        let none = Course(.technique, own, folder)
        #expect(none.isEmpty && none.lacksKeys)
        // Nothing is chosen that there could be: more keys would not help.
        own.technique.keys = Set(MusicKey.minor)
        let empty = Course(.technique, own, folder)
        #expect(empty.isEmpty && !empty.lacksKeys)
    }

    /// Clean at its goal on enough days in all keys that lie on 25: there it rests. On the piano it is at work again, because its other keys were never played. What was done there in all keys rests on both.
    @Test(arguments: [Subject.technique, .harmony]) func learnedInTheKeysThatLie(_ subject: Subject) async throws {
        let small = settings(25) { $0.harmony.isFree = false }, piano = settings(88) { $0.harmony.isFree = false }, course = Course(subject, small, scratch.appending(path: UUID().uuidString)), speeds = Speeds.shared
        if subject == .harmony { while !Voiced.knows(piano.harmony.items(), on: small.room) { try await Task.sleep(for: .milliseconds(50)) }; await Task.yield(); course.adopt(small) }
        var today = 0
        speeds.today = { today }; course.today = { today }
        func group(_ item: String) -> String { subject == .technique ? Drill.split(item)!.group : Harmony.group(item) }
        let here = Dictionary(grouping: course.path, by: group).mapValues(\.count), all = Dictionary(grouping: Course(subject, piano, scratch.appending(path: UUID().uuidString)).path, by: group).mapValues(\.count)
        let name = try #require(here.filter { $0.value >= 2 && $0.value < all[$0.key]! }.min { ($0.value, $0.key) < ($1.value, $1.key) }?.key), id = subject == .technique ? name : Course.id(harmony: name)
        func exercise() -> Course.Exercise? { course.parts.lazy.flatMap(course.exercises).first { $0.id == name } }
        func learn() {
            for _ in 0..<400 where speeds.records[id]?.isDone != true {
                today += 1
                while var climb = subject == .technique ? exercise().flatMap({ speeds.climb($0.id, $0.keys, start: $0.goal, most: $0.goal, limit: Climb.unlimited, small.push) }) : course.climb(harmony: name) {
                    while !climb.isOver {
                        let tempo = climb.tempo
                        if case .graded = climb.round { _ = climb.count(.clean, small.push) } else { _ = climb.count(.free, small.push) }
                        _ = speeds.keep(climb, of: id, clean: tempo)
                    }
                    if subject == .technique { course.climbed(exercise()!, climb) } else { course.climbed(harmony: name, climb) }
                }
            }
        }
        learn()
        let done = try #require(speeds.records[id])
        #expect(done.isDone && done.due > today + 1, "\(name): \(done.account(today))")
        course.adopt(piano)
        let open = try #require(speeds.records[id])
        #expect(!open.isDone && open.due <= today, "\(name) rests on the piano: \(open.account(today))")
        #expect(course.path.contains { group($0) == name && !course.isPutAway($0) })
        // Learned there in all keys it rests, on the small keyboard, too, and when the piano is back.
        learn()
        let whole = try #require(speeds.records[id])
        for own in [small, piano] { course.adopt(own); #expect(speeds.records[id] == whole) }
        #expect(whole.isDone)
    }

    /// Scales in both hands were the notes of a rhythm on the piano. On few keys the rhythm comes on other notes, and is not tapped in their place.
    @Test(arguments: [25, 32, 37, 49]) func aRhythmStaysOnNotes(_ keys: Int) throws {
        let item = "eighths:\(Rhythm.notes)", own = settings(keys) { $0.rhythmOrder = [item] }, (reader, _, _, _) = session(.rhythm, own)
        let skill = try #require(Rhythm.split(item)?.skill)
        var kept = Rhythm.exercise(skill, with: [], in: skill.metres, bars: own.rhythm.bars, .beatLeft, on: .scale, key: MusicKey(rawValue: 9), tempo: 60, seed: 1)
        (kept.item, kept.asked) = (item, own.rhythm.bars)
        #expect((kept.lying(on: own.room) == nil) == (keys < 49))
        Speeds.shared.keep(kept, of: item)
        reader.start(own, waiting: false)
        let first = try #require(reader.passages.first)
        #expect(first.item == item && first.tapping?.split == nil && first.fits(own.room), "\(first.caption)")
        reader.stop()
    }

    /// Before all extracts are measured, a rhythm in real pieces unpacks only some of them for a keyboard with few keys.
    @Test func aRealPieceComesAtOnce() throws {
        let library = Library(), things = Skill.all.map(\.id).filter(RhythmBook.things.contains)
        if library.extracts.isEmpty { return }
        for id in things.prefix(5) {
            let before = library.extracts.indices.count(where: library.knows)
            _ = Rhythm.exercise("\(id):\(Rhythm.piece)", level: 10, tempo: 60, on: Room(keys: 25), library)
            #expect(library.extracts.indices.count(where: library.knows) - before <= 40, "\(id)")
        }
    }

    /// Reading on 25 keys brings music far below the reader's level: right, it takes nothing away.
    @Test func theLevelStays() {
        let course = Course(.keys, settings(88), scratch.appending(path: UUID().uuidString)), item = course.path[0]
        for number in 0..<30 { course.played(extract: "a\(number)", style: "x", level: 7, item, share: 0.86, staves: [1, 1], alone: false) }
        let level = course.level("x")
        #expect(level > 4)
        course.adopt(settings(25))
        for number in 0..<10 { course.played(extract: "b\(number)", style: "x", level: 1, item, share: 1, staves: [1, 1], alone: false) }
        #expect(course.level("x") == level)
        course.adopt(settings(88))
        #expect(course.level("x") == level)
    }
}

/// The trainings with music, played on the keys that there are. The two longest cases are suites of their own, so that they run beside the others.
@MainActor struct RoomPlayedTests {
    init() { begin(); Room.moved = 0 }

    /// Two minutes of each training with music, by the automatic mode: every key that has to be struck is there, and played there it is right.
    @Test(arguments: [Subject.rhythm, .technique, .harmony, .leads, .transposing, .keys], [25, 37, 49, 61, 76, 88])
    func playedOnItsKeys(_ subject: Subject, _ keys: Int) async throws {
        let settings = settings(keys), (reader, _, _, hand) = session(subject, settings), room = settings.room
        if subject == .leads, !LeadBook.isThere || subject == .keys && Library.shared.extracts.isEmpty { return }
        // A staccato note is let go in its middle.
        hand.change = { number, tick, _, hit in
            let own = reader.passages[number]
            return [isShort(own, hit.key - own.lift, tick) ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit]
        }
        reader.start(settings, waiting: false)
        #expect(reader.phase == .playing, "\(subject) does not begin on \(keys) keys: \(reader.report ?? "")")
        hand.go(Clock.now + 120)
        #expect(reader.playing > 1)
        #expect(hand.struck.allSatisfy(room.range.contains), "\(hand.struck.sorted()) on \(room.range)")
        for passage in reader.passages { #expect(passage.fits(room), "\(passage.id)") }
        let wrong = reader.passages.filter { !$0.extras.isEmpty || $0.marks.contains { $0 == .wrong || $0 == .off } }
        #expect(try #require(reader.accuracy) == 1, "\(reader.accuracy ?? 0): \(wrong.prefix(2).map { "\($0.id) lift \($0.lift) shift \($0.shift) extras \($0.extras.count): \(row($0))" })")
        reader.stop()
    }
}

/// The trainings that ask, answered on the keys that there are.
@MainActor struct RoomAnsweredTests {
    init() { begin(); Room.moved = 0 }

    /// Eight questions of each training that asks, answered on the keys that there are: all right.
    @Test(arguments: [Subject.notes, .byEar, .shift, .chords, .theory], [25, 37, 49, 61, 76]) func answeredOnItsKeys(_ subject: Subject, _ keys: Int) async throws {
        let own = settings(keys), statistics = Statistics(scratch.appending(path: UUID().uuidString)), course = Course(subject, own, scratch.appending(path: UUID().uuidString)), player = Player()
        let engine: any Asking = switch subject {
        case .chords: ChordTrainer(player, statistics, course)
        case .theory, .shift: Asker(player, statistics, course)
        default: EarTrainer(player, statistics, course)
        }
        engine.enter(); engine.start(own)
        for number in 1...8 {
            await go(60) { engine.takesAnswer }
            let asked = engine.stands ?? "nothing is asked"
            #expect(await engine.answer(statistics, on: own.room), "\(number): \(asked) on \(keys) keys")
        }
        #expect(engine.score.right == engine.score.answers && engine.strays == 0)
        engine.stop()
    }
}
