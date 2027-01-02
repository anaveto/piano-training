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

    /// On 25 keys a question of Theory fits where each of its chords lies there by itself, in any octave. A line does not go from one octave to another, and what was heard has to lie there as a whole.
    @Test(arguments: [(.cadence, false, [[48, 52, 55], [72, 76, 79]], true), (.cadence, false, [[48, 52, 79], [72, 76, 79]], false), (.cadence, true, [[48], [79]], false), (.cadence, true, [[48], [72]], true),
                      (.progression, false, [[48, 52, 55], [72, 76, 79]], false), (.progression, false, [[48, 52, 55], [64, 67, 72]], true)] as [(Quiz.Kind, Bool, [[Int]], Bool)])
    func eachMomentOfTheoryByItself(_ kind: Quiz.Kind, _ isLine: Bool, _ moments: [[Int]], _ fits: Bool) {
        var own = Question(item: "x", kind: kind, key: MusicKey(rawValue: 7))
        (own.answer, own.isLine) = (moments.map { $0.map(Written.init(key:)) }, isLine)
        #expect(own.fits(Room(keys: 25)) == fits && own.fits(.whole))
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
                        guard let own = whole.question(item, step, tempo: 90, given: true, upper: 40, low: 72)?.lying(on: room) else { continue }
                        let asked = (own.given + own.answer).joined().map(\.key), tune = own.sounds.prefix(own.upper ?? 0).map(\.key)
                        #expect(own.fits(room) && asked.allSatisfy(room.range.contains), "\(item) in \(key.name), \(step.form): \(asked)")
                        // The tune sounds on the keys, too, and what has to be found in it or under it sounds just there.
                        #expect(!tune.isEmpty && tune.allSatisfy(room.range.contains), "\(item) in \(key.name), \(step.form) sounds \(tune)")
                        if step.form != .chords { #expect(Set(asked).isSubset(of: own.sounds.map(\.key)), "\(item) in \(key.name), \(step.form): \(asked) is not what sounds") }
                        if let want = own.want, !want.chords.isEmpty { let line = want.line.map(\.key); #expect(room.fits(line.min()! - 12, line.max()!), "\(item) in \(key.name), with its bass") }
                    }
                }
            }
        }
        for item in settings.solo.items() where room.takes(item, of: .solo) {
            guard let (song, way) = Songs.split(item), let tune = LeadBook.shared.named[song.id], let own = SoloExercise(tune, way) else { continue }
            var there = own
            there.lie(on: room)
            #expect(there.line.map(\.key).allSatisfy(room.range.contains) && Set(zip(own.line, there.line).map { $1.key - $0.key }).count == 1, "\(item): \(there.line.map(\.key))")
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

    /// The page of a tune is made once to see whether it lies on the keys, and anew for other keys, another way and another key.
    @Test func aTuneIsLookedAtOnce() {
        var looked = 0
        func lies(_ keys: Int, _ way: LeadWay = .heart, sharps: Int = 0, moved: Int = 0) -> Bool {
            LeadBook.shared.lies(.init(place: .init(tune: -1, extract: 1), way: way, sharps: sharps, style: nil, up: 0, room: Room(keys: keys), moved: moved)) { looked += 1; return keys > 30 }
        }
        #expect(!lies(25) && !lies(25) && looked == 1)
        #expect(lies(37) && !lies(25, .bass) && !lies(25, sharps: 1) && !lies(25, moved: 12) && looked == 5)
        #expect(lies(37) && !lies(25) && looked == 5)
    }

    /// Before all of the music was measured, too, each passage goes as far as its own notes.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func eachTellsItsReach() throws {
        let library = Library()
        #expect(!library.isMeasured)
        for index in stride(from: 0, to: library.extracts.count, by: library.extracts.count / 60) {
            let keys = try library.music(index).root.every("note").compactMap { $0.attributes["key"].flatMap(Int.init) }, own = library.reach(index), low = try #require(keys.min()), high = try #require(keys.max())
            #expect((Int(min(own.right.low, own.left.low)), Int(max(own.right.high, own.left.high))) == (low, high), "\(library.id(index))")
            for room in [25, 37, 49, 61].map(Room.init(keys:)) { #expect(own.fits(room, sharps: Int(own.sharps)) == room.fits(low, high), "\(library.id(index)) on \(room.name)") }
        }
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

    /// In another key: it sounds on the keys where it is heard and where it is asked for, also after a mistake, and with the same distances.
    @Test(arguments: sizes, [0, 12]) func inAnotherKeyItSoundsThere(_ keys: Int, _ moved: Int) throws {
        Room.moved = moved
        let settings = settings(keys), room = settings.room, there = room.range.lowerBound + moved...room.range.upperBound + moved
        for item in settings.shifted.path where Quiz.kind(item).map({ !$0.isWhole && $0 != .both }) == true {
            for key in settings.shifted.keys(for: item, all: true) {
                guard let plain = asked(item, in: key, on: room), plain.fits(room) else { continue }
                let question = plain.lying(on: room), first = try #require(question.back.first), then = try #require(first.goal.first), heard = try #require(question.asHeard).map(\.key)
                for (own, sounds) in [(question, question.sounds.map(\.key)), (first, heard), (then, then.sounds.map(\.key))] {
                    let asked = (own.given + own.answer).joined().map(\.key)
                    try #require(asked.allSatisfy(there.contains) && Set(own.notes).isSubset(of: sounds), "\(item) in \(own.key.name): \(asked) sounds \(sounds)")
                }
                try #require(first.sounds.map(\.key) == heard && then.notes == question.notes, "\(item) in \(key.name) is another one after a mistake")
                try #require(question.notes.map { $0 - question.notes[0] } == plain.notes.map { $0 - plain.notes[0] }, "\(item) in \(key.name)")
            }
        }
    }

    /// Both hands by ear: all that sounds lies on the keys, and so do both lines that are looked for.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces"), arguments: [25, 37, 61]) func bothHandsSoundThere(_ keys: Int) throws {
        let settings = settings(keys), room = settings.room
        for (number, item) in (settings.byEar.path + settings.shifted.path).filter({ Quiz.kind($0)?.base == .hands }).enumerated() {
            // What does not lie there is not asked.
            guard let plain = asked(item, in: every[number % every.count], on: room), plain.fits(room) else { continue }
            let question = plain.lying(on: room), want = try #require(question.want), lines = (want.line + want.low).map(\.key)
            #expect(question.sounds.allSatisfy { room.range.contains($0.key) } && lines.allSatisfy(room.range.contains) && Set(lines).isSubset(of: question.sounds.map(\.key)), "\(item): \(lines) sounds \(question.sounds.map(\.key))")
            #expect(Set(zip(plain.sounds, question.sounds).map { $1.key - $0.key }).count == 1, "\(item) is another one")
        }
    }

    /// Every kind by ear, also after an octave button: what has to be found stands and sounds on the keys as they are then, with the same distances, and can be written.
    @Test(arguments: sizes, [0, 12, -12]) func everyQuestionSoundsThere(_ keys: Int, _ moved: Int) throws {
        Room.moved = moved
        let settings = settings(keys), room = settings.room, lowest = room.range.lowerBound + moved, highest = room.range.upperBound + moved
        for (own, items) in [(settings.heard, settings.heard.path), (settings.byEar, settings.byEar.path)] {
            for item in items {
                for key in own.keys(for: item, all: true) {
                    guard let plain = Question(item, in: key, tempo: 90, given: true), plain.fits(room) else { continue }
                    let question = plain.lying(on: room), asked = (question.given + question.answer).joined().map(\.key)
                    try #require(asked.allSatisfy { $0 >= lowest && $0 <= highest }, "\(item) in \(key.name): \(asked)")
                    try #require(question.notes.map { $0 - question.notes[0] } == plain.notes.map { $0 - plain.notes[0] } && Set(question.sounds.map(\.on)) == Set(plain.sounds.map(\.on)), "\(item) in \(key.name) is another one")
                    // What is asked for is heard just there.
                    try #require(Set(question.notes).isSubset(of: question.sounds.map(\.key)), "\(item) in \(key.name): \(question.notes) sounds \(question.sounds.map(\.key))")
                    // So does all that is not asked for: the chords that tell the key before a note, those over a bass, and the bass below chords.
                    try #require((question.sounds.map(\.key) + question.parts.joined().flatMap { $0.notes.map(\.key) }).allSatisfy { $0 >= lowest && $0 <= highest }, "\(item) in \(key.name) sounds \(question.sounds.map(\.key))")
                    func moments(_ question: Question) -> [[Int]] { Dictionary(grouping: question.sounds, by: \.on).sorted { $0.key < $1.key }.map { $0.value.map(\.key) } }
                    for (own, before) in zip(moments(question), moments(plain)) {
                        let (new, old) = (Set(own.map { $0 % 12 }), Set(before.map { $0 % 12 }))
                        // The same chord; over a bass it may lack a note that has no key above it, and the bass stays the lowest.
                        try #require(plain.kind == .bass ? new.isSubset(of: old) && own.min()! % 12 == before.min()! % 12 : new == old, "\(item) in \(key.name): \(before) sounds as \(own)")
                    }
                    if [.bass, .progression].contains(plain.kind) {
                        // What sounds is what the page shows.
                        let shown = question.parts[0].indices.map { place in Set(question.parts.flatMap { $0[place].notes.map(\.key) }) }
                        try #require(shown == moments(question).map(Set.init), "\(item) in \(key.name) shows \(shown)")
                    }
                    if !plain.parts.isEmpty { try #require(question.sheet(tempo: 90) != nil && (question.hand == nil || question.parts.indices.contains(question.hand!)), "\(item) in \(key.name)") }
                }
            }
        }
    }

    /// Theory: the answer sounds on the keys; a note that is read from its clef stays on its line.
    @Test(arguments: sizes) func everyAnswerOfTheorySoundsThere(_ keys: Int) throws {
        let settings = settings(keys), room = settings.room
        // A passage of a real piece has a test of its own: to read each piece in each key and leave it out again took 14 of 31 minutes of all tests (version 39).
        for item in settings.theory.path where Quiz.kind(item)?.isExample == false {
            for key in MusicKey.major.union(MusicKey.minor) {
                guard let plain = Question.theory(item, in: key, tempo: 90, most: 10), plain.fits(room), plain.tune == nil else { continue }
                let question = plain.lying(on: room)
                try #require(question.sounds.allSatisfy { room.range.contains($0.key) }, "\(item) in \(key.name) sounds \(question.sounds.map(\.key))")
                try #require(question.clef == nil || question.answer == plain.answer, "\(item) is read elsewhere")
            }
        }
    }

    /// The line to copy and the bars to answer, over every progression in every key: as a whole on two octaves and more.
    @Test(arguments: sizes) func everyLineToCopyLiesThere(_ keys: Int) throws {
        let settings = settings(keys) { $0.solo.progressions = Set(Progression.all.map(\.id)); $0.solo.ways = Set(SoloWay.allCases) }, room = settings.room
        for item in settings.solo.list where Songs.split(item) == nil {
            let own = try #require(Solo.split(item)), key = try #require(Harmony.key(item))
            let plain = SoloExercise(own.progression, own.way, in: key, turn: 3, plan: .init())
            var there = plain
            there.lie(on: room)
            let (old, new) = ((plain.line + plain.phrases).map(\.key), (there.line + there.phrases).map(\.key))
            try #require(new.allSatisfy(room.range.contains), "\(own.progression.id) \(own.way) in \(key.name): \(new)")
            try #require(Set(zip(old, new).map { $1 - $0 }).count <= 1, "\(own.progression.id) \(own.way) in \(key.name) is another line: \(old) as \(new)")
        }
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
        #expect(own.struck.allSatisfy(room.range.contains) && line.allSatisfy(room.range.contains), "\(own.struck.sorted()), \(line)")
        #expect(own.player.sounded.contains { Set(line).isSubset(of: $0) }, "\(line) is not what was heard")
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

    /// A trill on the highest of 25 keys has no key above it there: it waits for a larger keyboard. One that lies there is right an octave lower, too, and left out it is wrong.
    @Test func aTrillNeedsTheKeyAboveIt() throws {
        func trilled(_ notes: String) throws -> Piece {
            var own = sheet([(0, notes)])
            own.bars[0].voices[0].events[3].marks = ["trill-mark"]
            return try own.engraved(theEngraver, tolerant: true).piece
        }
        let high = Passage(try trilled("C4:4 E5:4 G5:4 C6:4"), settings(25), tempo: 60, extract: ("x", "", 1)), settings = settings(25)
        #expect(!high.fits(settings.room) && high.fits(Room(keys: 32)) && high.fits(.whole))
        let piece = try trilled("C6:4 E6:4 G6:4 A6:4")
        for adorns in [true, false] {
            Room.moved = 0
            let own = Passage(piece, settings, tempo: 60, extract: ("x", "", 1))
            #expect(own.fits(settings.room) && own.lift == -24)
            own.schedule(start: 10, tick: 0.5 / 480)
            play(own, exact(own, adorns: adorns))
            #expect(own.marks.count { $0 == .wrong } == (adorns ? 0 : 1) && own.extras.isEmpty, "\(adorns): \(row(own))")
        }
    }

    /// A small key may have the name of a note in the other hand that is due with it: the first grace note, or the upper key with which a trill begins. It is not taken for that one, in time and in free tempo, also where all of it is played in another octave.
    @Test(arguments: [("grace", 0), ("grace", -12), ("trill", 0), ("trill", 12)], [true, false]) func aSmallKeyIsNoNoteOfTheOtherHand(_ sign: (name: String, by: Int), _ isTimed: Bool) throws {
        Room.moved = 0
        var line = sign.name == "grace" ? sheet([(0, "A4:4 C5:4 B4:4 A4:4 | C5:1"), (1, "A3:8g G3:4 A3:4 G3:4 E3:4 | C3:1")]) : sheet([(0, "G4:4 A4:4 B4:4 G4:4 | C5:1"), (1, "A3:4 G3:4 F3:4 E3:4 | C3:1")])
        if sign.name == "trill" { line.bars[0].voices[0].events[0].marks.insert("trill-mark") }
        let own = Passage(try line.engraved(theEngraver, tolerant: true).piece, settings(37), tempo: 60, extract: ("x", "", 1))
        #expect(own.fits(settings(37).room) && own.lift == 0)
        own.bars = line.begins
        own.schedule(start: 100, tick: own.pace)
        // The trill begins with the A above its G, as the left hand strikes the A below.
        let hits = (sign.name == "grace" ? exact(own) : exact(own).filter { $0.on > 100.9 || $0.key == 57 } + [69, 67, 69, 67].enumerated().map { Hit(key: $1, on: 99.999 + 0.2 * Double($0), off: 100.15 + 0.2 * Double($0)) })
            .map { Hit(key: $0.key + sign.by, on: $0.on, off: $0.off) }.sorted { $0.on < $1.on }
        if isTimed { play(own, hits) } else {
            own.free()
            for hit in hits { own.add(press: hit.key, at: hit.on, as: own.follow(own.own(hit.key, at: hit.on), at: hit.on, velocity: 60)) }
            own.finish(at: hits.last!.on + 1)
            own.judge()
        }
        #expect(own.extras.isEmpty && !own.marks.contains { $0 == .wrong || $0 == .off }, "\(row(own)), wrong keys \(own.extras.map(\.key)): \(own.reasons.map(\.info))")
    }

    /// On a small keyboard the first key tells the octave, by what is written near it: not by a grace note or a trill of the other hand that is long past or still to come and has a key of the same name.
    @Test(arguments: [("A4:4 C5:4 B4:4 D5:4 | C5:1", "r:2 A3:8g G3:2 | C3:1", nil, 0, 69, -12), ("C5:4 A4:4 B4:4 D5:4 | C5:1", "A3:8g G3:2 r:2 | C3:1", nil, 1, 69, -12),
                      ("r:2 G4:2 | C5:1", "A3:4 C4:4 r:2 | C3:1", 1, 0, 57, 12), ("G4:2 r:2 | C5:1", "r:2 A3:4 C4:4 | C3:1", 0, 2, 57, 12)] as [(String, String, Int?, Int, Int, Int)])
    func whatIsFarTellsNoOctave(_ right: String, _ left: String, _ trill: Int?, _ beat: Int, _ key: Int, _ by: Int) throws {
        Room.moved = 0
        var music = sheet([(0, right), (1, left)])
        if let trill { music.bars[0].voices[0].events[trill].marks.insert("trill-mark") }
        let own = Passage(try music.engraved(theEngraver, tolerant: true).piece, settings(37), tempo: 60, extract: ("x", "", 1))
        #expect(own.fits(settings(37).room))
        own.schedule(start: 100, tick: own.pace)
        let time = 100 + Double(beat), found = own.match(own.own(key + by, at: time), at: time)
        #expect(found != nil && abs(found!.late) < 0.01, "taken for \(own.own(key + by, at: time))")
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

    /// Hard pieces for both hands go over more keys: what is hardly ever found there waits, and the easy ones come.
    @Test(arguments: [(25, 8), (32, 10), (37, 12)]) func realPiecesByEar(_ keys: Int, _ last: Int) {
        let path = Course(.byEar, settings(keys), scratch.appending(path: UUID().uuidString)).path
        #expect(path.filter { $0.hasPrefix("hands:") } == (1...last).map { "hands:\($0)" })
    }

    /// Three octaves go to a keyboard with 37 keys and not to one with 25; more waits for more.
    @Test func whatWaits() async throws {
        for keys in [25, 32, 37, 49, 61] { await known(.technique, Settings().technique.items, on: Room(keys: keys)) }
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
        for item in items where Harmony.style(item) == nil { #expect(Harmony.isLying(item, Room(keys: 37)), "\(item)") }
        let small = Room(keys: 25)
        // Two trainings ask at the same time, and both are told; what is known is not looked at again.
        var told = 0, asked = 0
        while !Lying.harmony.knows(items, on: small) {
            asked += 2
            for _ in 0..<2 { Lying.harmony.measure(items, on: small) { told += 1 } }
            while told < asked { try await Task.sleep(for: .milliseconds(50)) }
        }
        Lying.harmony.measure(items, on: small) { told += 1 }
        #expect(told == asked)
        let left = items.filter { Lying.harmony.lies($0, on: small) }
        #expect(left.count > items.count / 2 && left.count < items.count)
        #expect(left.shuffled().prefix(100).allSatisfy { Harmony.isLying($0, small) })
    }

    /// In some styles the left hand goes up to a tenth: what does not lie on 37 keys is left out. On 49 all 1,440 lie (version 39, 1 January 2027).
    @Test(arguments: [(Room(keys: 37), true), (Room(keys: 49), false), (Room(keys: 61), false), (Room(keys: 88, only: 36...96), false)]) func progressionsInAStyle(_ room: Room, _ waits: Bool) async {
        let items = Settings().harmony.items().filter { Harmony.style($0) != nil }
        await known(.harmony, items, on: room)
        let there = items.filter { room.takes($0, of: .harmony) }
        #expect(!there.isEmpty && (there.count < items.count) == waits, "\(there.count) of \(items.count)")
        for item in there { #expect(Harmony.isLying(item, room), "\(item)") }
    }

    /// On two octaves hardly a tune has a place for its chords and a bass below them; where the app has the bass, it does.
    @Test(arguments: [("halves", 25, false), ("halves", 32, true), ("reggae", 25, true), ("tenths", 37, false), ("tenths", 49, true)]) func aStyleOfALeadSheet(_ style: String, _ keys: Int, _ isThere: Bool) {
        #expect(Room(keys: keys).takes("\(style):0", of: .leads) == isThere)
    }

    /// Each style of a lead sheet on the fewest keys on which it comes: it begins, and what it asks for is there.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: Style.all.map(\.id)) func eachStyle(_ id: String) throws {
        let style = try #require(Style.named[id]), settings = settings(style.least) { own in (own.autoLeads, own.leads.ways, own.leads.rhythms) = (false, [], [id]) }, (reader, _, _, hand) = session(.leads, settings)
        reader.start(settings, waiting: false)
        #expect(reader.phase == .playing, "\(id) does not begin on \(style.least) keys: \(reader.report ?? "")")
        hand.go(Clock.now + 60)
        #expect(!hand.struck.isEmpty && hand.struck.allSatisfy(settings.room.range.contains), "\(hand.struck.sorted())")
        #expect(reader.passages.allSatisfy { $0.fits(settings.room) }, "\(reader.passages.filter { !$0.fits(settings.room) }.map(\.id))")
        reader.stop()
    }

    /// Four octaves of the piano from F2 are set: each style that has a place there begins, and asks for no other key.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: Style.all.filter { $0.least <= 49 }.map(\.id)) func eachStyleOnAPart(_ id: String) throws {
        let settings = settings(88) { own in (own.keyRange, own.autoLeads, own.leads.ways, own.leads.rhythms) = (41...89, false, [], [id]) }, (reader, _, _, hand) = session(.leads, settings)
        reader.start(settings, waiting: false)
        #expect(reader.phase == .playing, "\(id) does not begin: \(reader.report ?? "")")
        hand.go(Clock.now + 30)
        #expect(!hand.struck.isEmpty && hand.struck.allSatisfy((41...89).contains), "\(hand.struck.sorted())")
        reader.stop()
    }

    /// An exercise comes on the keys on which all its notes lie, over one octave or over more; a leap where one of its passages does. By the notes of each, in every key: a left hand that begins lower there,
    /// or two hands that leap one after the other, lie otherwise than in C.
    @Test(arguments: [25, 37, 49, 76]) func exercisesByTheirNotes(_ keys: Int) async throws {
        let room = Room(keys: keys), all = Technique().items, some = stride(from: 0, to: all.count, by: 23).map { all[$0] }
        await known(.technique, all, on: room)
        for item in some {
            let (group, key) = try #require(Drill.split(item)), drill = try #require(Drill(group))
            let ways: [Drill] = drill.exam != nil ? [drill] : (drill.form == .reach ? Array(0..<drill.leap.passages) : Array(1...drill.range)).map { number in
                var own = drill
                if drill.form == .reach { own.seed = number } else { own.octaves = number }
                return own
            }
            let isThere = ways.contains { room.fits($0.hands(in: key).joined().joined().map(\.key)) }
            #expect(Lying.technique.lies(item, on: room) == isThere && room.takes(item, of: .technique) == isThere, "\(item) on \(keys) keys")
        }
    }

    /// The passages of a leap come in turn. On few keys only those do that lie there, each of them; on a whole keyboard all.
    @Test func passagesThatLie() throws {
        let key = MusicKey(rawValue: 7), room = Room(keys: 49), leap = try #require(Drill("major:leap.1-1.24.a"))
        func lies(_ own: Drill) -> Bool { room.fits(own.hands(in: key).joined().joined().map(\.key)) }
        let all = (0..<leap.leap.passages).map { leap.numbered($0, in: key, .whole) }, there = all.filter(lies).map(\.seed)
        #expect(all.map(\.seed) == [0, 1, 2, 3, 4, 5, 6] && !there.isEmpty && there.count < 7, "\(there)")
        #expect((0..<2 * there.count).map { leap.numbered($0, in: key, room).seed } == there + there)
    }

    /// Another keyboard is chosen: what lies there is looked for beside everything else, and nothing waits for it. Until it is known the check-up waits; then the exercises that go farther are gone.
    @Test(.timeLimit(.minutes(1))) func chosenAndKnownLater() async throws {
        let piano = settings(88), own = settings(88) { ($0.keyRange, $0.mostKeys) = (43...70, 88) }, course = Course(.technique, piano, scratch.appending(path: UUID().uuidString)), all = course.path.count
        try #require(!Lying.technique.knows(piano.technique.items, on: own.room))
        course.adopt(own)
        #expect(course.path.count == all && course.waitsForKeys)
        while course.path.count == all { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!course.path.isEmpty && course.path.allSatisfy { own.room.takes($0, of: .technique) } && course.waitsForKeys)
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
    @Test func onlyKeysAreMissing() async throws {
        await known(.technique, Settings().technique.items, on: Room(keys: 25))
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
        let small = settings(25) { $0.harmony.isFree = false }, piano = settings(88) { $0.harmony.isFree = false }
        await known(subject, subject == .harmony ? piano.harmony.items() : piano.technique.items, on: small.room)
        let course = Course(subject, small, scratch.appending(path: UUID().uuidString)), speeds = Speeds.shared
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

    /// Tapped, a rhythm goes on any key: on few keys, and on a part of them without the one that is drawn, it is the same page as on the piano and does not wait for more of them.
    @Test(arguments: [(25, nil), (37, nil), (88, 55...79), (61, 60...69)] as [(Int, ClosedRange<Int>?)], Rhythm.Hands.allCases) func aTappedRhythmStaysAsItIs(_ keys: (all: Int, only: ClosedRange<Int>?), _ hands: Rhythm.Hands) throws {
        let skill = try #require(Skill.named["eighths"]), own = Rhythm.exercise(skill, with: [], in: skill.metres, bars: 2, hands, on: .tap, key: MusicKey(rawValue: 7), tempo: 60, seed: 1)
        #expect(own.lying(on: Room(keys: keys.all, only: keys.only))?.sheet == own.sheet)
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

    // MARK: Performing, finding mistakes and real pieces

    /// Performing on so many keys, with nothing kept from another test. "Small" goes from C4 to C6, "Wide" from C3 to C6, which needs 37 keys, "High" is the small one two octaves up.
    @MainActor private final class Stage {
        let settings: Settings, takes = Takes(scratch.appending(path: UUID().uuidString)), course: Course, statistics = Statistics(scratch.appending(path: UUID().uuidString))
        let small, wide, high: Work
        init(_ keys: Int, _ part: ClosedRange<Int>? = nil) {
            var own = Settings()
            (own.keyCount, own.keyRange, own.mostKeys) = (keys, part, 88)
            (settings, course) = (own, Course(.performing, own, scratch.appending(path: UUID().uuidString)))
            func piece(_ id: String, _ right: String, _ left: String) -> Work {
                let four = { (bars: String) in Array(repeating: bars, count: 3).joined(separator: " | ") }
                let own = Work(id: id, sheet: sheet([(0, four(right)), (1, four(left))], title: id), source: .hand)
                Pieces.shared.save(own)
                return own
            }
            small = piece("Small", "C5:4 E5:4 G5:4 C6:4 | B5:4 G5:4 F5:4 D5:4", "C4:2 E4:2 | G4:2 F4:2")
            wide = piece("Wide", "C5:4 E5:4 G5:4 C6:4 | B5:4 G5:4 F5:4 D5:4", "C3:2 E3:2 | G3:2 F3:2")
            high = piece("High", "C7:4 E7:4 G7:4 C8:4 | B7:4 G7:4 F7:4 D7:4", "C6:2 E6:2 | G6:2 F6:2")
            (Takes.shared, Takes.room, takes.today) = (takes, { own.room }, { 100 })
        }
        func end() { (Takes.shared, Takes.room) = (Takes(scratch.appending(path: UUID().uuidString)), { .whole }) }

        /// The piece as it is written, each key so many half steps away; `change` strikes another key.
        func plays(_ piece: Work, by: Int, change: (Int, Int) -> Int = { $1 }) async throws -> (entry: Takes.Entry, told: String?) {
            let own = Performer(.cold, [Performer.Music(piece, isHeart: false)], settings.performing, course, statistics, Player())
            own.open()
            defer { own.leave() }
            let told = own.octaves
            for chord in own.music.ground.start...own.music.ground.goal {
                let keys = own.music.ground.keys(chord).map { change(chord, $0 + by) }
                for key in keys { own.key(key, true, at: Clock.now, velocity: 60) }
                for key in keys { own.key(key, false, at: Clock.now + 0.3, velocity: 0) }
                Clock.now += 0.5
            }
            Clock.now += 60
            own.tick()
            // One that has not come to its end is ended by "Done".
            own.close()
            await comes { own.phase == .over }
            return (try #require(own.entries.first, "it does not end"), told)
        }
    }

    /// On 25 keys only what lies there is performed: the wide piece comes in nothing that the app chooses, needs 37 keys, and waits in the user's own programme. With 37 keys and with 88 it is there.
    @Test(arguments: [(25, nil, false), (32, nil, false), (37, nil, true), (61, nil, true), (88, nil, true), (88, 48...72, false), (88, 48...84, true)] as [(Int, ClosedRange<Int>?, Bool)])
    func whatIsPerformed(_ keys: Int, _ part: ClosedRange<Int>?, _ isWide: Bool) {
        let own = Stage(keys, part), limits = own.settings.performing, takes = own.takes
        defer { own.end() }
        var good = Outcome()
        (good.isReached, good.share) = (true, 1)
        for piece in [own.wide, own.small] { takes.add(.init(day: takes.today() - 1, work: piece.id, title: piece.title, bars: 0..<6, verdict: good, line: "", more: "", isRight: true), [], pedal: []) }
        #expect(takes.lacks(own.wide) == (isWide ? nil : 37) && takes.lacks(own.small) == nil && takes.lacks(own.high) == nil)
        #expect(Set(takes.inWork(limits).map(\.id)) == (isWide ? ["Small", "Wide"] : ["Small"]))
        #expect(Set(takes.programme(pieces: 9, minutes: 0).map(\.id)) == (isWide ? ["Small", "Wide"] : ["Small"]))
        for step in [Performing.Step.cold, .on, .start, .heart, .row] { for music in takes.music(step, limits, level: 1, days: 0) { #expect(isWide || music.id != "Wide", "\(step)") } }
        // Chosen by hand it is not begun, not even for a day.
        takes.choose("Wide")
        #expect(takes.piece(limits)?.id == (isWide ? "Wide" : "Small"))
        #expect(takes.music(.cold, limits, own: "Wide", level: 1, days: 0).map(\.id) == (isWide ? ["Wide"] : []))
        takes.programme = ["Wide", "Small"]
        #expect(takes.programme(pieces: 2, minutes: 0).map(\.id) == (isWide ? ["Wide", "Small"] : ["Small"]) && takes.programme == ["Wide", "Small"])
        // Bars of it that lie there can be played.
        #expect(own.settings.room.takes("cold", of: .performing))
    }

    /// A piece that was only begun has bars and no notes: no step is played with it, on the piano or on few keys, and the others go on.
    @Test(arguments: [25, 88]) func aPieceOfRests(_ keys: Int) {
        let own = Stage(keys), limits = own.settings.performing
        defer { own.end() }
        for id in ["Small", "Wide", "High"] { Pieces.shared.delete(id) }
        Pieces.shared.save(Work(id: "Empty", sheet: sheet([(0, "r:1 | r:1"), (1, "r:1 | r:1")], title: "Empty"), source: .hand))
        #expect(own.takes.piece(limits) == nil && own.takes.inWork(limits).isEmpty)
        for step in Performing.Step.allCases { #expect(own.takes.music(step, limits, own: "Empty", level: 1, days: 0).isEmpty, "\(step)") }
        for step in [Performing.Step.cold, .on, .start, .heart, .row] { #expect(own.takes.music(step, limits, level: 1, days: 0).isEmpty, "\(step)") }
    }

    /// Without a piece for these keys the steps wait for a keyboard that has them; a short one from the app's collection still comes.
    @Test func noPieceLies() {
        let own = Stage(25), limits = own.settings.performing
        defer { own.end() }
        for id in ["Small", "High"] { Pieces.shared.delete(id) }
        #expect(own.takes.piece(limits) == nil && own.takes.programme(pieces: 2, minutes: 0).isEmpty && own.takes.heart == nil)
        for step in Performing.Step.allCases { #expect(own.settings.room.takes(step.rawValue, of: .performing) == (step == .take), "\(step)") }
        #expect(!own.takes.isThere(.on, limits) && !own.takes.isThere(.start, limits) && Room.whole.takes("cold", of: .performing))
    }

    /// The small piece is played where its keys are, an octave lower than it is written, and that is said before; after a button it may be any octave. The high one lies three lower. Each is right as a whole, and kept as it stands on the page.
    @Test(arguments: [("Small", -12, "Play it one octave lower than written"), ("Small", 0, nil), ("Small", 12, nil), ("High", -36, "Play it three octaves lower than written"), ("High", -24, nil)])
    func performedOnItsKeys(_ id: String, _ by: Int, _ words: String?) async throws {
        Room.moved = 0
        let own = Stage(25), piece = try #require(Pieces.shared[id]), (entry, told) = try await own.plays(piece, by: by)
        defer { own.end() }
        if let words { #expect(told == words) }
        #expect(entry.verdict.isReached && !entry.verdict.wentBack && entry.verdict.share == 1 && entry.isRight, "\(entry.line) \(entry.more)")
        own.takes.flush()
        #expect(Set(own.takes.sound(entry.id)?.map(\.key) ?? []) == Set(piece.sheet.bars.flatMap { $0.voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } }))
    }

    /// A slip takes nothing else with it, at the first chord either: the octave is that of all other keys.
    @Test(arguments: [0, 1, 7]) func aSlipInTheTake(_ wrong: Int) async throws {
        Room.moved = 0
        let own = Stage(25), (entry, _) = try await own.plays(own.small, by: -12) { chord, key in chord == wrong ? key + 1 : key }
        defer { own.end() }
        #expect(entry.verdict.isReached && !entry.verdict.wentBack && entry.verdict.share > 0.85 && entry.verdict.share < 1, "\(entry.verdict.share)")
    }

    /// On the piano nothing is told of octaves, and another one is not the piece.
    @Test func thePianoHasOneOctave() async throws {
        let own = Stage(88), (right, told) = try await own.plays(own.small, by: 0), (lower, _) = try await own.plays(own.small, by: -12)
        defer { own.end() }
        #expect(told == nil && right.verdict.share == 1 && right.isRight)
        #expect(lower.verdict.share < 0.7, "\(lower.verdict.share)")
    }

    /// Two octaves are set on the piano: the piece is played there, and the page says so.
    @Test func performedOnAPart() async throws {
        let own = Stage(88, 48...72), (entry, told) = try await own.plays(own.small, by: -12)
        defer { own.end() }
        #expect(told == "Play it one octave lower than written" && entry.verdict.share == 1 && entry.isRight)
    }

    /// What is told where nothing lies there, and how many keys the bars need.
    @Test func whatIsToldOfAPart() {
        let part = Room(keys: 88, only: 48...72), small = Room(keys: 25)
        #expect(part.none == "None of your pieces lies on the keys from C3 to C5, which are set for the keyboard in use." && small.none == "None of your pieces lies on the 25 keys of the keyboard in use.")
        #expect(part.needs(37) == "These bars need 37 keys, and 25 are set for the keyboard in use." && small.needs(37) == "These bars need 37 keys, and the keyboard in use has 25.")
    }

    /// Short pieces from the app's collection: all of each lies on the keys, whichever level is asked for.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces"), arguments: [Room(keys: 25), Room(keys: 37), Room(keys: 88, only: 53...77)], [1.0, 4]) func shortPieces(_ room: Room, _ level: Double) throws {
        var seen: Set<String> = []
        for _ in 0..<2 {
            let own = try #require(Shorts.shared.next(level: level, bars: 8...16, not: seen, on: room)), sheet = try #require(Shorts.shared.sheet(own))
            #expect((8...16).contains(sheet.bars.count) && room.fits(sheet.ends(sheet.bars.indices)), "\(Shorts.shared.id(own)): \(sheet.ends(sheet.bars.indices))")
            seen.insert(Shorts.shared.id(own))
        }
    }

    /// Where the page has more keys than the keyboard, a key marks the notes of its name in every octave, from the first one on, and plays them; on the piano it marks its own.
    @Test func aMistakeInAnyOctave() throws {
        let piece = try sheet([(0, "C5:4 D5:4 E5:4 C6:4 | G5:4 C5:4 E5:4 D5:4"), (1, "C3:2 G3:2 | C3:1")]).engraved(theEngraver, tolerant: true).piece
        let slips = try #require(Slips(piece, hand: nil, tempo: 100)), small = Room(keys: 25)
        let own = Slipped(item: "what", step: .what, id: "x", title: "x", slips: slips, played: slips.right, mistakes: [], wrong: 0)
        func keys(_ key: Int, _ room: Room) -> [Int] { own.places(key, on: room).compactMap { $0.note.map { piece.notes[$0].key } } }
        #expect(keys(60, small) == [48, 72, 84, 48, 72] && keys(48, small) == keys(72, small))
        #expect(keys(72, .whole) == [72, 72] && keys(60, .whole).isEmpty)
        // No B stands there: the ones beside it, in every octave.
        #expect(keys(59, small) == [48, 72, 84, 48, 72])
        #expect(own.has([48, 84], in: [60], on: small) && !own.has([48, 79], in: [60], on: small) && !own.has([48], in: [60], on: .whole) && own.has([48], in: [48, 50], on: .whole))
    }

    /// Three questions of Finding mistakes by the pedals and the keys that are there: each is right, and so is the beat that is played after it.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces"), arguments: [(25, nil), (49, nil), (88, 48...72), (88, 60...71)] as [(Int, ClosedRange<Int>?)])
    func mistakesFound(_ keys: Int, _ part: ClosedRange<Int>?) async throws {
        let own = settings(keys) { ($0.keyRange, $0.autoFinding, $0.finding.chosen, $0.finding.kinds, $0.finding.tempo) = (part, false, ["what"], ["missed", "extra", "wrong"], 160) }, room = own.room
        let course = Course(.mistakes, own, scratch.appending(path: UUID().uuidString)), finder = MistakeFinder(Player(), Statistics(scratch.appending(path: UUID().uuidString)), course)
        finder.enter(); finder.start(own)
        for number in 1...3 {
            await go(60) { finder.phase == .asking && finder.question != nil }
            let question = try #require(finder.question, "no question \(number)"), mistake = try #require(question.mistakes.first), key = try #require(question.right.first { $0.note == mistake.note }).key
            _ = finder.act(question.wrong == 0 ? .left : .right)
            for _ in 0...(try #require(question.places(key, on: room).firstIndex { $0.note == mistake.note })) { finder.key(room.near(key), true); finder.key(room.near(key), false) }
            for _ in 0...(try #require(finder.kinds.firstIndex(of: mistake.kind))) { _ = finder.act(.right) }
            _ = finder.act(.middle)
            #expect(finder.isCorrect == true, "\(number): \(mistake.words), \(finder.marks)")
            let wanted = try #require(finder.wanted)
            #expect((wanted + [key]).allSatisfy { room.range.contains(room.near($0)) })
            for key in wanted { finder.key(room.near(key), true) }
            #expect(finder.isFixed, "\(number): \(wanted.sorted())")
            await go(60) { finder.question?.id != question.id }
        }
        finder.stop()
    }

    /// The key of a mistake is one of the twelve: on fewer keys Finding mistakes waits for more.
    @Test(arguments: [(60...64, false), (60...70, false), (60...71, true), (53...77, true)]) func mistakesNeedTheTwelve(_ part: ClosedRange<Int>, _ isThere: Bool) {
        let own = settings(88) { $0.keyRange = part }, course = Course(.mistakes, own, scratch.appending(path: UUID().uuidString))
        #expect(course.isEmpty == !isThere && course.lacksKeys == !isThere)
    }

    /// The real pieces of Scales and exercises: each lies on the keys, and a pattern for which there is none is not taken from those that are to come.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces with the patterns"), arguments: [Room(keys: 25), Room(keys: 37), Room(keys: 88, only: 53...77)]) func realPieces(_ room: Room) {
        let groups = Set(Settings().technique.items.compactMap { Drill.split($0)?.group }).filter { Figures.name($0) != nil }.sorted()
        var there = 0
        for group in groups {
            let row = Figures.row(group, 3, on: room)
            #expect((row != nil) == Figures.isThere(group, on: room), "\(group)")
            guard let row else { continue }
            there += 1
            #expect((try? Library.shared.piece(row.extract, in: row.key)).map { room.fits($0.notes.map(\.key).filter { $0 > 0 }) } == true, "\(row.id)")
        }
        #expect(there > groups.count / 2 && Figures.isThere(groups[0], on: .whole))
    }

    // MARK: Fingering, a wall and playing with others

    /// A run in groups goes in any octave, each group in one of its own; with a wrong key the group comes again. With all 88 keys it goes where it is written.
    @Test func theGroupsOfARun() {
        let run = [[60], [62], [64], [65], [67], [69]], groups = [0..<3, 3..<6]
        func played(_ keys: [Int], lift: Int?) -> Fingering.Walk {
            var walk = Fingering.Walk(run, groups, lift: lift)
            keys.forEach { walk.press($0) }
            return walk
        }
        #expect(played([48, 50, 52], lift: -12).range == 3..<6 && played([48, 50, 52, 77, 79, 81], lift: -12).isJoined)
        #expect(played([48, 50, 52, 77, 79, 81, 48, 50, 52, 53, 55, 57], lift: -12).isOver)
        #expect(played([48, 51, 50, 52], lift: -12).range == 0..<3 && played([48, 62, 52], lift: -12).at == 1)
        #expect(played([60, 62, 64], lift: nil).range == 3..<6 && played([48, 50, 52], lift: nil).at == 0)
    }

    /// An octave in one hand, whose upper note is struck first: it is still the octave of the page.
    @Test(arguments: [[60, 72], [72, 60]]) func anOctaveInAGroup(_ keys: [Int]) {
        var walk = Fingering.Walk([[60, 72], [62, 74]], [0..<2], lift: 0)
        keys.forEach { walk.press($0) }
        #expect(walk.at == 1)
    }

    /// The fingers of a passage from C2 to E4 were found on the piano. It does not come on 25 keys, and is there again with 32.
    @Test(arguments: [(25, false), (32, true), (88, true)]) func aPassageThatWasFound(_ keys: Int, _ isThere: Bool) {
        Fingering.Shelf.shared = .init(isKept: false)
        defer { Fingering.Shelf.shared = .init(isKept: false) }
        Fingering.Shelf.shared["five:1"] = .init(source: "x", from: 0, bars: 2, hand: 0, fingers: [[[1]], []], tempo: 60, day: 1, ends: [36, 64])
        #expect(settings(keys).room.takes("five:1", of: .fingers) == isThere)
    }

    /// A part of the piano is set: the passage that comes lies there. On three keys there is none, and it says so.
    @Test(.enabled(if: Fingering.isThere, "this copy of the app has no passages"), arguments: [(48...72, true), (53...77, true), (60...71, true), (60...62, false)]) func aPassageOnAPart(_ part: ClosedRange<Int>, _ isThere: Bool) {
        Fingering.Shelf.shared = .init(isKept: false)
        defer { Fingering.Shelf.shared = .init(isKept: false) }
        let own = settings(88) { ($0.keyRange, $0.autoFingers, $0.fingering.stages) = (part, false, [.five]) }
        let trainer = Fingerer(Player(), Statistics(scratch.appending(path: UUID().uuidString)), Course(.fingers, own, scratch.appending(path: UUID().uuidString)))
        trainer.start(own, waiting: true)
        #expect((trainer.line.map { own.room.fits($0.ends) } ?? false) == isThere && trainer.isOut == !isThere)
        // With all keys there is one.
        let piano = settings(88) { ($0.autoFingers, $0.fingering.stages) = (false, [.five]) }
        trainer.adopt(piano); trainer.start(piano, waiting: true)
        #expect(trainer.line != nil && !trainer.isOut)
        trainer.stop()
    }
    @Test func nothingOnAPart() {
        #expect(Room(keys: 88, only: 60...62).nothing == "Nothing of this lies on the keys from C4 to D4, which are set for the keyboard in use" && Room(keys: 25).nothing == "Nothing of this lies on the 25 keys of the keyboard in use")
    }

    /// Of the hard pieces nothing lies on two octaves.
    @Test(arguments: [(25, "page:1", false), (32, "page:1", true), (25, "five:1", true)]) func hardPassagesWait(_ keys: Int, _ item: String, _ isThere: Bool) {
        Fingering.Shelf.shared = .init(isKept: false)
        defer { Fingering.Shelf.shared = .init(isKept: false) }
        #expect(settings(keys).room.takes(item, of: .fingers) == isThere)
    }

    /// A scale stopped the player over as many octaves as the piano has. On 25 keys that wall waits; one that was found there is worked there, and later on the piano, too.
    @Test func aWallWaits() throws {
        func walled(_ keys: Int, over octaves: Int?) -> Walled? {
            var wall = Wall(key: 7, tempo: 200, place: 4, hand: 0, day: 0)
            wall.octaves = octaves
            return Course(.technique, settings(keys), scratch.appending(path: UUID().uuidString)).walled("major:run", wall)
        }
        let small = try #require(walled(25, over: nil)), large = try #require(walled(88, over: nil))
        #expect(Room(keys: 25).fits(small.line.ends) && !Room(keys: 25).fits(large.line.ends))
        #expect(walled(25, over: large.octaves) == nil && walled(88, over: small.octaves)?.line.ends == small.line.ends)
    }

    /// Four bars with a singer, from C5 to C6, the left hand an octave under the right one.
    private func together() throws -> OthersExercise {
        let text = #"{"id": "x", "title": "Together", "composer": "", "kind": "song", "tempo": 90, "bars": 4, "changes": [], "cuts": [["strict", 0, 4, 20, 1]], "own": [0], "other": [1], "at": 0, "size": 0}"#
        let piece = try JSONDecoder().decode(DuetPiece.self, from: Data(text.utf8))
        let own = sheet([(0, "C6:4 D6:4 E6:4 G6:4 | C7:4 B6:4 G6:4 F6:4 | E6:4 F6:4 G6:4 A6:4 | G6:2 C6:2"), (1, "C5:2 E5:2 | G5:2 F5:2 | E5:2 C5:2 | D5:2 C5:2")])
        let other = sheet([(0, "G5:2 E5:2 | C5:2 D5:2 | E5:2 F5:2 | D5:2 C5:2")])
        return try #require(OthersExercise(.strict, 1, piece, piece.cuts[0], (own, other, []), curves: [], turn: 0, tempo: 1))
    }
    /// Each note in time, so many half steps away; `change` strikes another key.
    private func played(_ own: OthersExercise, _ by: Int, on keys: Int, change: (Int, Int) -> Int = { $1 }) -> OthersRun.Result {
        let room = Room(keys: keys)
        var run = OthersRun(own, lift: room.isWhole ? nil : own.lift(on: room))
        run.begin(at: 100)
        for (number, moment) in own.moments.enumerated() {
            for key in moment.keys.sorted() { run.press(change(number, key + by), 60, at: run.time(moment.tick)) }
        }
        return run.result(volume: 60, latest: 1000)
    }

    /// On 25 keys the part goes from C5 to C7, and counts one octave lower or two, or as it is written; on 61 too. On the piano it counts only as it is written.
    @Test(arguments: [(25, -24, true), (25, -12, true), (25, 0, true), (61, -12, true), (88, 0, true), (88, -12, false)]) func withAPartner(_ keys: Int, _ by: Int, _ isGood: Bool) throws {
        let own = try together(), result = played(own, by, on: keys)
        #expect(own.fits(Room(keys: keys)) && result.isGood == isGood && (result.hits == own.moments.count) == isGood, "\(result.hits) of \(own.moments.count)")
    }
    @Test func thePartnerSaysTheOctave() throws { #expect(Room.octaves(try together().lift(on: Room(keys: 25))) == "Play it two octaves lower than written") }

    /// A wrong key at every second time stays wrong in any octave.
    @Test func wrongKeysWithAPartner() throws {
        let own = try together(), result = played(own, -24, on: 25) { $0 % 2 == 0 ? $1 : $1 + 1 }
        #expect(!result.isGood && result.hits < own.moments.count * 3 / 4, "\(result.hits) of \(own.moments.count)")
    }

    /// Every step has music on 25 keys and on 49: the piano part where it lies there, else the tune of a song. With all 88 keys it is never the tune.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music with a partner"), arguments: OthersStep.allCases, [(25, nil), (49, nil), (88, nil), (88, 48...72), (88, 53...77)] as [(Int, ClosedRange<Int>?)])
    func eachStepWithAPartner(_ step: OthersStep, _ place: (keys: Int, part: ClosedRange<Int>?)) throws {
        var own = settings(place.keys) { $0.keyRange = place.part }
        (own.autoOthers, own.others.step) = (false, step)
        let trainer = Duettist(Player(), Statistics(scratch.appending(path: UUID().uuidString)), Course(.others, own, scratch.appending(path: UUID().uuidString)))
        trainer.start(own, waiting: true)
        let exercise = try #require(trainer.exercise)
        #expect(exercise.fits(own.room) && (!own.room.isWhole || !exercise.isInstead), "\(exercise.title)")
    }

    /// Only the lower parts of duets are chosen, by hand: what does not lie there is not asked for, and the page says so.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music with a partner")) func nothingLiesThere() {
        var own = settings(25)
        (own.autoOthers, own.others.step, own.others.part, own.others.partners) = (false, .trouble, .lower, [.pianist])
        let trainer = Duettist(Player(), Statistics(scratch.appending(path: UUID().uuidString)), Course(.others, own, scratch.appending(path: UUID().uuidString)))
        trainer.start(own, waiting: true)
        #expect(trainer.exercise == nil && trainer.isEmpty && own.room.nothing == "Nothing of this lies on the 25 keys of the keyboard in use")
        // With the piano it is there again.
        #expect(trainer.isOut)
        let piano = settings(88) { $0.autoOthers = false; $0.others = own.others }
        trainer.adopt(piano); trainer.start(piano, waiting: true)
        #expect(trainer.exercise != nil && !trainer.isOut)
    }

    /// The tune that stands in for the piano part leaves the level of the piano parts as it was, and counts for the step.
    @Test func theLevelWithAPartnerStays() {
        let course = Course(.others, settings(25), scratch.appending(path: UUID().uuidString)), item = "strict:1", level = course.duetLevel(.strict)
        course.played(others: item, mark: "w:x:0", level: level, isGood: true, notes: 1, together: 1, isInstead: true)
        #expect(course.duetLevel(.strict) == level && course[item].steps == 1)
        course.played(others: item, mark: "w:y:0", level: level, isGood: true, notes: 1, together: 1)
        #expect(course.duetLevel(.strict) > level)
    }

    /// The player marks a bar with a key: on few keys the D of any octave.
    @Test func theBarOfAKey() throws {
        let own = try together()
        #expect(own.places(50, on: Room(keys: 25)).map(\.note) == [0, 3] && own.places(86).map(\.note) == [0] && own.places(50).isEmpty)
    }
}

/// The trainings with music, played on the keys that there are. The two longest cases are suites of their own, so that they run beside the others.
@MainActor struct RoomPlayedTests {
    init() { begin(); Room.moved = 0 }

    /// Two minutes of each training with music, by the automatic mode: every key that has to be struck is there, and played there it is right.
    @Test(arguments: [Subject.rhythm, .technique, .harmony, .leads, .transposing, .keys], [25, 37, 49, 61, 76, 88])
    func playedOnItsKeys(_ subject: Subject, _ keys: Int) async throws {
        let settings = settings(keys), (reader, player, _, hand) = session(subject, settings), room = settings.room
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
        // What the app plays first sounds on the keys on which it is played afterwards.
        for (heard, answer) in zip(reader.passages, reader.passages.dropFirst()) where heard.tapping?.isHeard == true && answer.tapping?.split == nil {
            let sound = player.performed.first { $0.at == heard.start }?.notes.map(\.key) ?? [], asked = answer.piece.notes.indices.filter { answer.piece.notes[$0].key > 0 && answer.isPlayed($0) }.map { answer.piece.notes[$0].key + answer.shift + answer.lift }
            #expect(Set(asked).isSubset(of: sound), "\(heard.id): \(Set(asked).sorted()) is asked for, \(Set(sound).sorted()) was heard")
        }
        let wrong = reader.passages.filter { !$0.extras.isEmpty || $0.marks.contains { $0 == .wrong || $0 == .off } }
        #expect(try #require(reader.accuracy) == 1, "\(reader.accuracy ?? 0): \(wrong.prefix(2).map { "\($0.id) lift \($0.lift) shift \($0.shift) extras \($0.extras.count): \(row($0))" })")
        reader.stop()
    }
}

/// The trainings that ask, answered on the keys that there are.
@MainActor struct RoomAnsweredTests {
    init() { begin(); Room.moved = 0 }

    /// The user's own case of 1 January 2027: D, D, C, B♭ was heard above the 25 keys, up to D5, and looked for an octave lower. Every phrase of the level, in every key, sounds as it is to be played.
    @Test func aMelodySoundsOnTheKeys() {
        let own = settings(25), statistics = Statistics(scratch.appending(path: UUID().uuidString)), player = Player()
        let reader = SightReader(player, statistics, Course(.byEar, own, scratch.appending(path: UUID().uuidString)))
        for key in MusicKey.major.sorted(by: { $0.rawValue < $1.rawValue }) {
            for phrase in 0..<12 {
                guard let question = Question("melody:1", in: key, tempo: 90, given: true, phrase: phrase), question.fits(own.room) else { continue }
                let count = player.sounded.count
                reader.ask(question, own, isNew: false)
                Hand(reader, statistics).go(Clock.now + 30) { player.sounded.count > count }
                let heard = player.sounded.dropFirst(count).first ?? []
                #expect(!heard.isEmpty && heard.allSatisfy((48...72).contains), "\(question.says) in \(key.name): \(heard)")
                #expect(heard.map { $0 - heard[0] } == question.notes.map { $0 - question.notes[0] }, "another melody")
                reader.stop()
            }
        }
    }

    /// "I don't know": the chord, the note or the answer that is shown then lies on the keys, too, and sounds there.
    @Test(arguments: [25, 37, 49, 61, 76]) func whatIsToldLiesThere(_ keys: Int) async {
        let own = settings(keys) { $0.chordShowAnswer = true }, statistics = Statistics(scratch.appending(path: UUID().uuidString)), player = Player()
        let engine = ChordTrainer(player, statistics, Course(.chords, own, scratch.appending(path: UUID().uuidString)))
        engine.enter(); engine.start(own)
        for number in 1...12 {
            await go(60) { engine.isOpen }
            let count = player.sounded.count
            engine.pass()
            let shown = engine.answer.map(\.key)
            #expect(!shown.isEmpty && shown.allSatisfy(own.room.range.contains), "\(number): \(shown) on \(keys) keys")
            await go(5) { player.sounded.count > count }
            #expect(player.sounded.last == shown, "\(number): \(shown) is shown")
        }
        engine.stop()
    }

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
            let count = player.sounded.count - (subject == .theory ? 0 : 1)
            #expect(await engine.answer(statistics, on: own.room), "\(number): \(asked) on \(keys) keys")
            if subject == .theory || subject == .chords { await go(5) { player.sounded.count > count } }
            // All that sounds, also what is not asked for.
            let heard = player.sounded.dropFirst(max(0, count)).first ?? []
            #expect(heard.allSatisfy(own.room.range.contains), "\(asked) sounds \(heard) on \(keys) keys")
        }
        #expect(engine.score.right == engine.score.answers && engine.strays == 0)
        engine.stop()
    }
}
