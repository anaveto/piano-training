import Foundation
import Testing

/// Rhythm by itself and by hand: which kind comes, what the app plays before it, and what is said of it.
@MainActor struct RhythmTests {
    init() { begin() }

    @Test func quartersFirst() throws {
        let own = try Sitting(.rhythm, "{}")
        #expect(own.names == ["Quarters and halves"])
        #expect(try own.report("% right").hasPrefix("Quarters and halves: 100% right"))
    }

    /// Two rhythms against each other: four notes of the right hand in the time of three of the left.
    @Test func fourAgainstThree() throws {
        let own = try Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"kind":"Polyrhythm","ratio":{"right":4,"left":3,"beats":1}}}"#)
        #expect(own.names == ["4 against 3"])
        let beat = own.reader.passages[0].piece.notes.filter { $0.key > 0 && $0.start < 480 }
        #expect([0, 1].map { staff in beat.filter { $0.staff == staff }.count } == [4, 3])
        #expect(try own.report("% right").hasPrefix("4 against 3: 100% right"))
    }

    /// On any key a rhythm has no key signature: whatever keys are chosen for the scales, it is one exercise. On notes it is one for each key.
    @Test(arguments: [("Any key", [7]), ("One note", [3, 9]), ("Scales", [3, 9])]) func tappedItIsOneExercise(_ on: String, _ keys: [Int]) throws {
        let settings = try Settings(saved: Data(#"{"rhythm":{"kind":"Polyrhythm","on":"\#(on)","keys":[9,3]}}"#.utf8))
        #expect(settings.rhythm.works.map(\.keys) == [keys])
    }

    /// Two polyrhythms in turns are an exercise of their own, with a speed of its own, for each second one; without the turns the second one changes nothing.
    @Test(arguments: [(true, 3), (false, 1)]) func inTurnsWithAnotherOne(_ switches: Bool, _ count: Int) {
        var own = Settings().rhythm
        (own.kind, own.switches) = (.against, switches)
        let names = [Ratio(right: 4, left: 3), Ratio(right: 2, left: 3), Ratio(right: 5, left: 4)].map { other in own.other = other; return own.works.map(\.id) }
        #expect(Set(names).count == count, "\(names)")
    }
    @Test func twoRhythmsOnScalesAreInTheKeyThatIsChosen() throws {
        let own = try Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"kind":"Polyrhythm","on":"Scales","keys":[9]}}"#)
        #expect(own.reader.passages[0].piece.key.name == "D")
    }

    /// An echo: the app plays the rhythm, then it is the user's turn, with nothing of it on the page.
    @Test func echo() throws {
        let own = try Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"kind":"Echo"}}"#), first = own.reader.passages[0], second = own.reader.passages[1]
        #expect(own.names == ["Echo"])
        #expect(own.reader.takesTurns)
        #expect(first.tapping?.isHeard == true && second.tapping?.isHeard == false)
        #expect(first.piece.notes.map(\.start) == second.piece.notes.map(\.start))
        #expect(second.secret == Set(second.piece.notes.indices))
        own.hand.go(Clock.now + 60) { own.reader.turn == .listen }
        #expect(own.reader.turn == .listen)
        own.hand.go(Clock.now + 60) { own.reader.turn == .play }
        #expect(own.player.performed.count == 1)
        #expect(own.reader.turn == .play && own.reader.playing == 1)
        #expect(try own.report("% right").contains(": 100% right"))
        #expect(own.reader.accuracy == 1)
    }

    /// A metre of one's own, on notes, with both hands.
    @Test func ownMetreOnNotes() throws {
        let own = try Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"skills":["uneven"],"own":[{"groups":[3,2,3],"unit":8}],"metres":[{"groups":[3,2,3],"unit":8}],"on":"Five fingers","hands":"Both"}}"#), first = own.reader.passages[0]
        #expect(own.names == ["Eighths in twos and threes, both hands"])
        #expect(first.caption?.contains("8/8 (3+2+3)") == true)
        #expect(first.piece.bar == 1920 && first.tapping?.split == nil)
        #expect(first.beats.span(3) == 1920)
        let report = try own.report("% right")
        #expect(report.hasPrefix("Eighths in twos and threes, both hands: 100% right"))
    }

    /// A change in the middle of an exercise: one of the colours leaves it, another count-off lets it begin again whole, and by hand in place of the automatic mode another one comes, which is said.
    @Test func changedInTheMiddle() throws {
        let own = try Sitting(.rhythm, "{}"), reader = own.reader
        var settings = own.settings
        // The first round is one in free tempo; the one after it has the beat.
        try own.until { !$0.reader.passages[$0.reader.playing].isFree && $0.reader.count == nil }
        own.hand.go(Clock.now + 1)
        let number = reader.playing, exercise = reader.passages[number].piece.notes
        func plays() -> Bool { reader.phase == .playing && reader.playing == number && reader.passages[number].piece.notes.map(\.start) == exercise.map(\.start) }
        #expect(plays() && reader.report?.contains("the new settings") != true)
        settings.noteColors.toggle()
        reader.adopt(settings)
        #expect(plays() && reader.count == nil)
        // Six beats before it, and from its beginning.
        settings.countdown = 6
        reader.adopt(settings); own.hand.again()
        own.hand.go(Clock.now + 20) { reader.count == 1 }
        #expect(plays() && reader.count == 1 && reader.counted == 6 && reader.from == 0)
        #expect(reader.report?.contains("the new settings") != true)
        settings.autoRhythm = false
        reader.adopt(settings); own.hand.again()
        #expect(try #require(reader.report).contains("the new settings"))
        #expect(reader.passages[reader.playing].caption?.contains("Free tempo, round 1") == true)
        reader.stop()
    }

    /// The area of what is played is switched off: from the beat at hand it is played to its end, and nothing of that area comes after it.
    @Test func itsAreaIsSwitchedOffInTheMiddle() throws {
        let own = try Sitting(.rhythm, #"{"leavesAreas":true}"#), reader = own.reader, course = reader.course
        try own.until { !$0.reader.passages[$0.reader.playing].isPractice && $0.reader.count == nil }
        let number = reader.playing, now = reader.passages[number], part = course.part(of: try #require(now.item))
        try #require(now.bars.count > 2)
        own.hand.go(now.start + now.sounds(now.bars[1] + Piece.quarter / 2) * now.tick)
        var settings = own.settings
        settings.practiceWithoutAreas.insert(Area(subject: .rhythm, part: part).id)
        reader.adopt(settings); own.hand.again()
        #expect(reader.playing == number && reader.passages[number] === now)
        #expect((now.bars[1]..<now.bars[2]).contains(reader.from), "goes on from \(reader.from)")
        try own.until { $0.reader.phase == .stopped || $0.reader.answered > number }
        #expect(reader.passages.dropFirst(number + 1).allSatisfy { $0.item.map(course.part) != part }, "\(reader.passages.map { $0.item ?? "nothing" })")
        reader.stop()
    }

    /// After mistakes a tune is heard once more and played in free tempo, and then the same with its beat. What is changed in the round in free tempo holds for the one with the beat, too, which does not stand on the page yet.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func theRoundAfterItIsByTheNewRules() throws {
        let own = try Sitting(.transposing, #"{"autoTransposing":false,"ahead":2,"transposing":{"isFree":false,"listens":true,"music":["tunes"]}}"#), reader = own.reader
        func isGraded(_ passage: Passage) -> Bool { !passage.isPractice && passage.tapping?.isHeard != true }
        func keys(_ passage: Passage) -> [Int] { passage.piece.notes.map(\.key) }
        own.hand.change = { _, _, _, hit in [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] }
        try own.until { own in
            let now = own.reader.passages[own.reader.playing]
            return now.isPractice && now.isFree && now.tapping?.isHeard != true && own.reader.passages.prefix(own.reader.playing).contains { isGraded($0) && keys($0) == keys(now) }
        }
        own.hand.change = { _, _, _, hit in [hit] }
        let number = reader.playing, now = reader.passages[number]
        try #require(reader.passages.dropFirst(number).allSatisfy { !isGraded($0) })
        var settings = own.settings
        settings.timing += 25
        reader.adopt(settings); own.hand.again()
        try own.until { $0.reader.playing > number && isGraded($0.reader.passages[$0.reader.playing]) }
        let next = reader.passages[reader.playing]
        #expect(keys(next) == keys(now) && next.settings.timing == settings.timing)
        reader.stop()
    }

    /// Technique asks for evenness, and music does not; no rule that is changed while it is played makes another thing of it.
    @Test(arguments: [(.technique, true), (.harmony, false), (.leads, false), (.keys, false)] as [(Subject, Bool)]) func evennessIsAskedForWhereItWas(_ subject: Subject, _ isAsked: Bool) async throws {
        guard subject != .leads || LeadBook.isThere else { return }
        if subject == .keys { guard await Bank.isThere else { return } }
        let own = try Sitting(subject, #"{"technique":{"isFree":false,"practice":"Off"}}"#), reader = own.reader
        #expect((reader.passages[0].strict != nil) == isAsked)
        var settings = own.settings
        settings.countdown += 1
        reader.adopt(settings); own.hand.again()
        #expect((reader.passages[reader.playing].strict != nil) == isAsked)
        reader.stop()
    }

    // MARK: Patterns

    /// How often a place of a pattern went wrong is counted from where the pattern begins anew: in each bar, or in every second one where it is two bars long.
    @Test(arguments: [("tresillo", [0, 1920, 3840, 5760]), ("habanera", [0, 960, 1920, 2880]), ("son32", [0, 3840]), ("son23", [0, 3840]), ("hemiola", [0, 2880])]) func whereAPatternBeginsAnew(_ id: String, _ starts: [Int]) throws {
        let skill = try #require(Skill.named[id])
        #expect(Rhythm.exercise(skill, with: [], in: skill.metres, bars: 4, .right, on: .tap, key: MusicKey(rawValue: 7), tempo: 60, seed: 1).starts == starts)
    }
    /// Any other rhythm begins anew with each beat.
    @Test func aFigureBeginsAnewWithEachBeat() throws {
        let own = Rhythm.exercise(try #require(Skill.named["eighths"]), with: [], in: [Metre([4], 4)], bars: 2, .right, on: .tap, key: MusicKey(rawValue: 7), tempo: 60, seed: 1)
        #expect(own.starts == [0, 480, 960, 1440, 1920, 2400, 2880, 3360])
    }
    /// The bossa nova clave begins with either of its bars: the first of them has no rest before its first stroke. Begun with the second one, it had its beginning a bar before.
    @Test(arguments: [(false, [0, 3840]), (true, [-1920, 1920, 5760])]) func aPatternThatBeginsInItsMiddle(_ isTurned: Bool, _ starts: [Int]) throws {
        let skill = try #require(Skill.named["bossa"])
        let own = try #require((0..<30).lazy.map { Rhythm.exercise(skill, with: [], in: skill.metres, bars: 4, .right, on: .tap, key: MusicKey(rawValue: 7), tempo: 60, seed: $0) }.first { $0.sheet.bars[0].voices[0].events[0].pitches.isEmpty == isTurned })
        #expect(own.starts == starts)
    }

    // MARK: A figure from beat to beat

    /// A bar of one hand by its beats: at which of them something else stands than the plain beat.
    private func places(_ events: [Sheet.Event], _ skill: Skill, _ metre: Metre) -> Set<Int> {
        var at = 0.0, isHeld = false, notes: [(start: Int, text: String)] = []
        for event in events {
            notes.append((Int(at.rounded()), "\(event.length.ticks) \(event.pitches.isEmpty) \(isHeld) \(event.marks.sorted())"))
            at += event.length.ticks
            isHeld = event.pitches.first?.isTied == true
        }
        var begin = 0, out: Set<Int> = []
        for (beat, part) in metre.parts.enumerated() {
            let plain = skill.plain(metre.unit == 16 ? 2 * part : part).signs.map { "\($0.length.ticks / (metre.unit == 16 ? 2 : 1)) false false []" }, own = notes.filter { (begin..<begin + part).contains($0.start) }
            // A quarter note off the beat is none of the plain ones.
            if own.map(\.text) != plain || own.first?.start != begin { out.insert(beat) }
            begin += part
        }
        return out
    }

    /// Every figure in every metre that it fits, with one hand and with both: on one beat after the other, on two, all through the bar, then mixed. Every bar is full, and the figure stands where the step says.
    @Test(arguments: Skill.all.map(\.id)) func eachFigureFromBeatToBeat(_ id: String) throws {
        let skill = try #require(Skill.named[id]), metres = Set(skill.metres + (Metre.common + [Metre([2, 3, 3], 16), Metre([3, 3, 3], 16)]).filter(skill.fits)).sorted { $0.name < $1.name }
        for metre in metres {
            let steps = skill.steps(in: metre), placed = steps.filter(\.isPlaced), beats = metre.parts.count, isShort = skill.moving.allSatisfy { $0.ticks <= 720 }
            guard skill.bars.isEmpty, skill.group != .tempo, id != "changing" else { #expect(steps.isEmpty); continue }
            let single = placed.compactMap { if case .beat(let beat) = $0 { beat } else { nil } }
            // What lasts two beats or more needs two quarters side by side: in 5/8, 7/8 with the three in the middle and 8/8 there are none, and plain notes are all there is.
            let parts = metre.plain.parts, hasRoom = skill.moving.contains { $0.ticks <= 720 } || zip(parts, parts.dropFirst()).contains { $0 == 480 && $1 == 480 }
            #expect(single.isEmpty != hasRoom && single == single.sorted() && steps == single.map(Rhythm.Step.beat) + [.two, .all, .mixed, .swung].filter(steps.contains), "\(metre.name): \(steps.map(\.name))")
            #expect(steps.contains(.mixed) && Set(steps).count == steps.count)
            for step in placed {
                for hands in Rhythm.Hands.allCases {
                    let own = Rhythm.exercise(skill, with: Skill.all, in: [metre], bars: 4, hands, on: .tap, key: MusicKey(rawValue: 7), tempo: 60, step: step, seed: 1), name = "\(metre.name), \(step.name), \(hands.rawValue)"
                    #expect(own.sheet.bars.count == 4 && own.sheet.bars.indices.allSatisfy { own.sheet.excess($0) == 0 }, "\(name): not full")
                    #expect(own.details[0] == step.name && own.isSwung == nil)
                    for (number, bar) in own.sheet.bars.enumerated() {
                        // The hand that keeps the beat has quarters, also where the figure stands among even notes.
                        let staves = hands == .right || hands == .beatLeft ? [0] : hands == .both ? [0, 1] : [1], each = staves.map { places(bar.voices[$0].events, skill, metre) }, all = each.reduce(Set<Int>()) { $0.union($1) }
                        #expect(each.reduce(0) { $0 + $1.count } == all.count, "\(name), bar \(number + 1): both hands have it at once")
                        switch step {
                        case .beat(let beat):
                            #expect(all.min() == beat && all.max()! - beat == all.count - 1 && (!isShort || all.count == 1), "\(name), bar \(number + 1): \(all.sorted())")
                            if hands == .both { #expect(each[number % 2] == all, "\(name), bar \(number + 1): the hands take turns") }
                        case .two: #expect(!isShort || all.count == 2 && (hands != .both || each.allSatisfy { $0.count == 1 }), "\(name), bar \(number + 1): \(all.sorted())")
                        default: #expect(!isShort || all.count == (0..<beats).filter { beat in skill.moving.contains { $0.fits(at: beat, in: metre) } }.count, "\(name), bar \(number + 1): \(all.sorted())")
                        }
                    }
                }
            }
        }
    }

    @Test(arguments: [("eighths:1", "4/4", "on beat 1, on beat 2, on beat 3, on beat 4, on two beats, all through the bar, mixed with others"),
                      ("eighths:2", "3/4", "on beat 1, on beat 2, on beat 3, on two beats, all through the bar, mixed with others"),
                      ("eighths:3", "2/4", "on beat 1, on beat 2, all through the bar, mixed with others"),
                      ("quarters:1", "4/4", "on beat 1, on beat 3, all through the bar, mixed with others"),
                      ("rests:1", "4/4", "on beat 1, on beat 2, on beat 3, on beat 4, on two beats, mixed with others"),
                      ("dotted:1", "4/4", "on beat 1, on beat 3, all through the bar, mixed with others, the same bars with swing"),
                      ("dotted:3", "3/4", "on beat 1, on beat 2, mixed with others, the same bars with swing"),
                      ("compound:1", "6/8", "on beat 1, on beat 2, all through the bar, mixed with others"),
                      ("compound:3", "12/8", "on beat 1, on beat 2, on beat 3, on beat 4, on two beats, all through the bar, mixed with others"),
                      ("five4:1", "5/4 (3+2)", "on beat 1, on beat 2, on beat 3, on beat 4, on beat 5, on two beats, all through the bar, mixed with others"),
                      ("uneven:3", "7/8 (2+2+3)", "on beat 1, on beat 2, on beat 3, on two beats, all through the bar, mixed with others"),
                      ("eighths:\(Rhythm.notes)", "3/4", ""), ("son32:1", "4/4", ""), ("changing:1", "2/4", ""), ("slower:1", "4/4", ""), ("3v2:0", "", "")])
    func stepsOfAFigure(_ item: String, _ metre: String, _ wanted: String) {
        #expect(Rhythm.steps(item).map(\.name).joined(separator: ", ") == wanted)
        if let (skill, _, way) = Rhythm.split(item), let skill { #expect(skill.metre(way).name == metre) }
    }

    /// Day after day in the app: one step after the other, each in the same bars until they were perfect at the full tempo. On every third day it goes wrong. Mixed bars come swung once more; after the last step there are others each time that they were perfect.
    /// Figures of one beat: one that fills a bar of 2/4 leaves nothing to be mixed where no other rhythm is chosen.
    @Test(arguments: ["eighths", "mixed", "accents"]) func aStepIsLearnedAtItsFullTempo(_ id: String) throws {
        let settings = try Settings(saved: Data(#"{"waitForPedal":false,"rhythm":{"chosen":true,"skills":["\#(id)"],"varied":0}}"#.utf8)), folder = scratch.appending(path: UUID().uuidString)
        struct Turn { let day: Int, step: Int?, notes: [[Int]], isLearned: Bool, swing: Double }
        var turns: [String: [Turn]] = [:], day = 0
        // On simple notes and in real pieces it has no steps.
        let ways = settings.rhythm.items.count { !Rhythm.steps($0).isEmpty }
        while day < 200, turns.values.filter({ own in own.filter { $0.step == nil }.count > 2 }).count < ways {
            day += 1
            let (reader, _, _, hand) = session(.rhythm, settings, in: folder), now = day
            Speeds.shared.today = { now }; reader.course.today = { now }
            hand.step = 0.02
            reader.start(settings, waiting: false)
            let item = try #require(reader.passages.first?.item), steps = Rhythm.steps(item)
            /// Put away today: the one of the day before stands there until the first round is over.
            func isOver() -> Bool { Speeds.shared.climbs["rhythm/\(item):0"].map { $0.day == now && $0.isOver } == true }
            // On simple notes it has no steps: it is played to its end, as on any other day.
            if steps.isEmpty { hand.go(Clock.now + 1200, stop: isOver); reader.stop(); continue }
            let kept = try #require(Speeds.shared.bars[item]), notes = kept.sheet.bars.flatMap { $0.voices.flatMap { $0.events.map { [Int($0.length.ticks), $0.pitches.count, $0.marks.count] } } }
            // Every third note comes late: where all of them do, nobody has played it, and the round comes again without a count.
            var number = 0
            if day % 3 == 0 { hand.change = { _, tick, _, hit in number += 1; return [Hit(key: hit.key, on: hit.on + (number % 3 == 0 ? 0.2 : 0), off: hit.off + 0.2)] } }
            if let step = kept.step { #expect(reader.passages[0].caption?.contains(steps[step].name) == true, "\(reader.passages[0].caption ?? "")") }
            hand.go(Clock.now + 1200, stop: isOver)
            let climb = try #require(Speeds.shared.climbs["rhythm/\(item):0"]), before = reader.passages.filter { $0.item == item }
            #expect(isOver() && climb.isLearned == (day % 3 != 0), "day \(day), \(item): \(climb.account); \(reader.phase), \(reader.passages.map { "\($0.item ?? "") \($0.isSought ? "free" : "in time") \($0.isDone) \($0.score)" })")
            #expect(Set(before.map { $0.piece.notes.map(\.start) }).count == 1, "day \(day): the same bars in each round")
            turns[item, default: []].append(Turn(day: day, step: kept.step, notes: notes, isLearned: climb.isLearned, swing: before[0].tapping?.swing ?? 0))
            reader.stop()
        }
        #expect(turns.count == ways)
        for (item, own) in turns {
            let steps = Rhythm.steps(item), isDone = own.lastIndex { $0.step != nil }.map { $0 + 1 } ?? 0
            #expect(own[0].step == 0 && own[..<isDone].allSatisfy { $0.step != nil } && Set(own.compactMap(\.step)) == Set(steps.indices), "\(item): \(own.map(\.step))")
            for (last, next) in zip(own, own.dropFirst()) {
                if let step = last.step {
                    #expect(next.step == (last.isLearned ? step + 1 < steps.count ? step + 1 : nil : step), "\(item), day \(next.day)")
                    if !last.isLearned || next.step != nil { #expect((next.notes == last.notes) == (!last.isLearned || steps[next.step!] == .swung), "\(item), day \(next.day): the bars of \(steps[step].name), then of \(next.step.map { steps[$0].name } ?? "none"): \(next.notes.map { $0.map(String.init).joined(separator: ",") }.joined(separator: " "))") }
                    #expect((last.swing > 0.6) == (steps[step] == .swung), "\(item), day \(last.day): swing \(last.swing)")
                } else { #expect((next.notes == last.notes) == !last.isLearned, "\(item), day \(next.day): after the last step") }
            }
            #expect(own.count - isDone > 2, "\(item): mixed bars go on")
        }
    }

    /// Learned on three days, and today one slip: the tempo stays, and the same bars come again. Once they are clean at that tempo there are others.
    @Test(arguments: [false, true]) func barsStayUntilTheyAreClean(_ isClean: Bool) throws {
        let item = "syncopes:1", id = Course.id(rhythm: item), skill = try #require(Skill.named["syncopes"]), settings = Settings()
        let bars = Rhythm.exercise(skill, with: [], in: skill.metres, bars: 4, .left, on: .tap, key: MusicKey(rawValue: 7), tempo: 60, seed: 5)
        let goal = Course(.rhythm, settings, scratch.appending(path: UUID().uuidString)).goal(rhythm: item)
        UserDefaults.standard.set(try JSONSerialization.data(withJSONObject: ["\(id):0": ["tempo": goal, "day": 3, "isOver": true, "goals": 3] as [String: Any]]), forKey: "lastSpeeds")
        UserDefaults.standard.set(try JSONSerialization.data(withJSONObject: [id: ["turns": [Int](), "isDone": true, "due": 5, "gap": 2, "atGoal": 3] as [String: Any]]), forKey: "records")
        Speeds.shared = Speeds()
        let course = Course(.rhythm, settings, scratch.appending(path: UUID().uuidString))
        (Speeds.shared.today, course.today) = ({ 5 }, { 5 })
        Speeds.shared.keep(bars, of: item)
        try #require(course.step(rhythm: item) == nil)
        var climb = try #require(course.climb(rhythm: item))
        for _ in 0..<40 where !climb.isOver { _ = climb.count(climb.free != nil ? .free : isClean ? .clean : .mistake, settings.push, isLate: true) }
        try #require(climb.isOver && climb.isLearned == isClean)
        _ = Speeds.shared.keep(climb, of: id, clean: isClean ? goal : nil)
        course.climbed(rhythm: item, climb)
        #expect(Speeds.shared.records[id]?.isDone == true)
        #expect((Speeds.shared.bars[item] == bars) != isClean)
    }

    /// What an older version kept: bars that are worked go on until they are learned; what was learned, or taken by the check-up, does not begin at beat 1; what was begun and has no bars does, at its tempo.
    @Test func whatWasBegunStays() throws {
        let skill = try #require(Skill.named["syncopes"]), old = Rhythm.exercise(skill, with: [], in: skill.metres, bars: 4, .left, on: .tap, key: MusicKey(rawValue: 7), tempo: 60, seed: 5)
        var plain = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        for name in ["step", "isSwung"] { plain[name] = nil }
        func keep(_ name: String, _ value: [String: Any]) throws { UserDefaults.standard.set(try JSONSerialization.data(withJSONObject: value), forKey: name) }
        try keep("bars", ["syncopes:1": plain])
        try keep("lastSpeeds", ["rhythm/syncopes:1:0": ["tempo": 58, "day": 3, "isOver": true, "limit": 63], "rhythm/offbeats:1:0": ["tempo": 48, "day": 3, "isOver": true, "limit": 60], "rhythm/eighths:1:0": ["tempo": 120, "day": 3, "isOver": true, "goals": 3]])
        try keep("records", ["rhythm/eighths:1": ["turns": [Int](), "isDone": true, "due": 5, "gap": 2, "atGoal": 3], "rhythm/offbeats:1": ["turns": [48], "isDone": false, "due": 4, "gap": 0]])
        Speeds.shared = Speeds()
        let settings = try Settings(saved: Data(#"{"waitForPedal":false,"rhythm":{"chosen":true,"skills":["syncopes"]}}"#.utf8)), own = Sitting(.rhythm, with: settings), course = own.reader.course
        #expect(course.step(rhythm: "syncopes:1") == nil && own.reader.passages[0].item == "syncopes:1")
        #expect(Speeds.shared.bars["syncopes:1"] == old && own.reader.passages[0].hand == 1)
        #expect(own.reader.passages[0].caption?.contains("on beat") == false)
        #expect(course.step(rhythm: "eighths:1") == nil && course.step(rhythm: "offbeats:1") == 0 && course.step(rhythm: "syncopes:2") == 0)
        #expect(course.climb(rhythm: "offbeats:1")?.before == 48)
        course.settled(["syncopes:3"])
        #expect(course.step(rhythm: "syncopes:3") == nil)
        #expect(course.step(rhythm: "3v2:0") == nil && course.step(rhythm: "eighths:1~one") == nil)
    }

    /// The accents are written. Whether they were louder is told, and makes a mistake only where the dynamics count in Scales and exercises.
    @Test(arguments: [("Shown", false, true), ("Counts", false, false), ("Counts", true, true)]) func accents(_ dynamics: String, _ isLouder: Bool, _ isClean: Bool) throws {
        let own = try Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"skills":["accents"]},"technique":{"dynamics":"\#(dynamics)"}}"#), first = own.reader.passages[1]
        let accents = try #require(first.tapping?.accents), count = accents[0].count
        #expect(count > 1 && accents[0].isSubset(of: Set(first.piece.notes.map(\.start))))
        own.hand.change = { number, tick, _, hit in
            let isAccent = own.reader.passages[number].tapping?.accents.first?.contains(tick) == true
            return [Hit(key: hit.key, on: hit.on, off: hit.off, vel: isLouder && isAccent ? 72 : 60)]
        }
        let report = try own.report("accents")
        #expect(report.contains("accents \(isLouder ? count : 0) of \(count)"), "\(report)")
        #expect(first.isClean == isClean, "\(report)")
        #expect(report.contains("no louder than the notes around it") == !isClean, "\(report)")
    }
}
