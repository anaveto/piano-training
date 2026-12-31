import Foundation
import Testing

/// A perfect run counts as perfect, and what fails one is seen on the page and named.
@MainActor struct PerfectTests {
    init() { begin() }

    /// Every key right and in time, and softer than the p that is printed. It gets faster, and the page tells the loudness; where the dynamics count it fails, and the page shows where and says why.
    @Test(arguments: [("as the app came until 35.11", #"{"levels":[22,32,44,56,68,82,96,110],"options":{"dynamics":"Counts"},"playing":{"options":{"dynamics":"Counts"}}}"#, false),
                      ("dynamics that count", #"{"levels":[22,32,44,56,68,82,96,110],"technique":{"dynamics":"Shown"},"playing":{"options":{"dynamics":"Counts"}}}"#, true)])
    func softerThanP(_ name: String, _ saved: String, _ isStrict: Bool) throws {
        var music = sheet([(0, "C4:8 E4:8 r:8 A4:8 G4:8 E4:8 | D4:8 F4:8 r:8 B4:8 A4:8 D4:8 | F4:8 E4:8 r:2")], time: (3, 4)); music.tempo = 80
        music.bars[0].signs = [Sheet.Sign(name: "p", staff: 0, tick: 0)]
        var work = Work(id: Pieces.newID(), sheet: music, source: .hand); work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]; Pieces.shared.save(work)
        // How the user strikes this keyboard on the whole, as the app keeps it.
        UserDefaults.standard.set(1.0, forKey: "touch")
        let settings = try Settings(saved: Data(saved.utf8)), (reader, _, _, hand) = session(.passages, settings)
        reader.start(settings, waiting: false)
        hand.change = { number, tick, _, hit in
            // Up to 80 ms late, held as long as the music asks, one key of two softer than the other.
            let place = Set(reader.passages[number].piece.notes.filter { $0.key > 0 }.map(\.start)).sorted().firstIndex(of: tick)!, late = Double(place % 5) * 0.02
            return [Hit(key: hit.key, on: hit.on + late, off: hit.off + late, vel: place % 2 == 0 ? 34 : 28)]
        }
        hand.go(Clock.now + 200) { reader.answered >= 2 }
        let run = reader.passages[1], said = try #require(reader.report), colours = run.piece.notes.indices.filter { run.piece.notes[$0].key > 0 }.map { run.shown($0) }
        #expect(run.score.count > 0 && reader.passages[0].isFree && !run.isFree)
        #expect(said.contains("p too soft"), "\(said)")
        if isStrict {
            #expect(said.contains("not clean at 60: bar 1: p too soft · 4 in free tempo, then 40"), "\(said)")
            #expect(colours.first == .off)
        } else {
            #expect(said.contains("clean at 60, now 65") && !said.contains("not clean"), "\(said)")
            #expect(colours.allSatisfy { $0 == .right })
            hand.go(Clock.now + 60) { reader.answered >= 3 }
            #expect(!reader.passages[2].isFree && reader.passages[2].tempo == 65)
        }
        reader.stop()
    }

    /// Colour and verdict are one: a run that is green all over is clean, whole and perfect, and one that failed has its reason. Each reason by itself, and players by chance.
    @Test func greenAllOverIsPerfect() throws {
        func signs(_ sheet: Sheet, _ all: [(bar: Int, name: String, tick: Int)]) -> Sheet { var own = sheet; for one in all { own.bars[one.bar].signs = (own.bars[one.bar].signs ?? []) + [Sheet.Sign(name: one.name, staff: 0, tick: one.tick)] }; return own }
        let line = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 F4:4 E4:4 D4:4 | C4:4 E4:4 G4:4 r:4")]), runs = sheet([(0, Array(repeating: "C4:16 D4:16 E4:16 F4:16 G4:16 F4:16 E4:16 D4:16 C4:16 D4:16 E4:16 F4:16 G4:16 F4:16 E4:16 D4:16", count: 2).joined(separator: " | "))])
        let chords = sheet([(0, "C4+E4+G4:4 C4+F4+A4:4 B3+F4+G4:4 C4+E4+G4:4 | C4+E4+G4:4 C4+F4+A4:4 B3+F4+G4:4 C4+E4+G4:4"), (1, "C3:4 F3:4 G3:4 C3:4 | C3:4 F3:4 G3:4 C3:4")])
        let music: [(name: String, sheet: Sheet)] = [("a line", signs(line, [(0, "p", 0), (1, "f", 0)])), ("a crescendo", signs(line, [(0, "p", 0), (0, "crescendo", 480), (1, "stop", 1440), (2, "f", 0)])), ("runs", runs), ("chords", signs(chords, [(0, "mf", 0)]))]
        var counted = Settings(), told = Settings(), wrong: [String] = [], met: [String: Int] = [:], runsPlayed = 0, green = 0
        (counted.options.dynamics, counted.options.melody, counted.options.pedal) = (.counted, .counted, .counted)
        (told.options.dynamics, told.options.melody, told.options.pedal) = (.shown, .shown, .shown)
        var dice = Dice()
        func random(_ most: Double) -> Double { Double.random(in: -most...most, using: &dice) }
        /// One run, and whether the page and the count say the same of it.
        func judge(_ name: String, _ own: Passage) {
            _ = own.express(touch: 0)
            runsPlayed += 1
            let shown = own.piece.notes.indices.compactMap(own.shown), isGreen = !shown.contains { $0 != .right } && own.shownExtras.isEmpty, score = own.score, isWhole = own.next == nil, why = own.flaws { own.bar(at: $0) }
            if isGreen { green += 1 }
            if isGreen, isWhole, !own.isClean || AtSight.percent(score.points / Double(max(1, score.count))) < 100 { wrong.append("\(name): green all over, and failed: \(own.account)") }
            if !own.isClean, isWhole, why.isEmpty { wrong.append("\(name): failed without a reason: \(own.account)") }
            if own.isClean != why.isEmpty { wrong.append("\(name): \(own.isClean ? "clean" : "failed"), and the page says \(why)") }
            if !own.isClean { for one in own.reasons.flatMap(\.words) { met[one, default: 0] += 1 } }
        }
        func passage(_ sheet: Sheet, _ settings: Settings, isStrict: Bool, tempo: Int = 60) -> Passage {
            let own = Passage(try! sheet.engraved(theEngraver, tolerant: true).piece, settings, tempo: tempo, extract: ("x", "", 1), strict: isStrict ? settings.strict : nil)
            own.bars = sheet.begins; own.schedule(start: 100, tick: own.pace)
            return own
        }
        for (name, sheet) in music { for (rule, settings) in [("counted", counted), ("told", told)] { for isStrict in [true, false] {
            for round in 0..<60 {
                let own = passage(sheet, settings, isStrict: isStrict, tempo: [40, 60, 90, 120][round % 4]), fault = round % 15, chosen = Int.random(in: 0..<8, using: &dice), spread = round < 30 ? 0.004 : 0.03, level = [30, 60, 90][round % 3]
                var hits: [Hit] = []
                for (index, hit) in exact(own).enumerated() {
                    var hit = hit
                    let late = random(spread), isChosen = index == chosen
                    (hit.on, hit.off, hit.vel) = (hit.on + late, hit.off + late, max(10, min(120, level + Int(random(4)))))
                    switch fault {
                    case 1 where isChosen: continue
                    case 2 where isChosen: hit.key += 1
                    case 3 where isChosen: hit.on += 0.15
                    case 4 where isChosen: hit.on -= 0.12
                    case 5 where isChosen: hit.off = hit.on + 0.1 * (hit.off - hit.on)
                    case 6 where isChosen: hit.off += 1.2
                    case 7 where isChosen: hit.vel = min(127, hit.vel + 45)
                    case 8 where isChosen: hit.vel = max(5, hit.vel - 45)
                    case 9 where isChosen: hits.append(Hit(key: hit.key + 1, on: hit.on + 0.2, off: hit.on + 0.3))
                    case 10: hit.on += index % 4 == 1 ? 0.04 : 0
                    case 11: hit.on += hit.key < 60 ? 0.05 : 0
                    case 12: hit.off += index == exact(own).count - 1 ? 1.5 : 0
                    default: break
                    }
                    hits.append(hit)
                }
                // The pedal: with each beat, never lifted, or not at all.
                let beat = 480 * own.tick
                var pedal: [(at: Double, down: Bool)] = fault == 13 ? [(at: 100.1, down: true)] : []
                if fault == 14 { for count in 0..<8 { let at = 100 + Double(count) * beat; pedal += [(at: at + 0.02, down: false), (at: at + 0.15, down: true)] } }
                play(own, hits, pedal: pedal)
                judge("\(name), \(rule)\(isStrict ? ", strict" : ""), round \(round)", own)
            }
        } } }
        #expect(wrong.isEmpty, "\(wrong.count) of \(runsPlayed): \(wrong.prefix(4).joined(separator: "\n"))")
        #expect(green > 100)
        // Each reason failed one.
        for reason in ["missed", "late", "early", "short", "long", "extra", "loud", "soft", "held into rest"] { #expect(met[reason] ?? 0 > 0, "\(reason) of \(met)") }
        #expect(met.keys.contains { $0.hasPrefix("played ") } && met.keys.contains { $0.hasPrefix("pedal") }, "\(met)")
    }

    /// What the page says of a note that was held too long names what would be right.
    @Test(arguments: [(false, "C long, held 1.6 instead of 1 s"), (true, "C long for staccato, held 1 s where up to 0.75 s is green")])
    func heldTooLong(_ isStaccato: Bool, _ says: String) throws {
        var line = sheet([(0, "C4:4 D4:4 E4:4 F4:4")])
        if isStaccato { line.bars[0].voices[0].events[0].marks = ["staccato"] }
        let own = Passage(try line.engraved(theEngraver, tolerant: true).piece, Settings(), tempo: 60, extract: ("x", "", 1))
        own.bars = line.begins; own.schedule(start: 100, tick: own.pace)
        play(own, exact(own).map { $0.key == 60 && !isStaccato ? Hit(key: 60, on: $0.on, off: $0.on + 1.6) : $0 })
        let told = own.flaws(isPerfect: true) { own.bar(at: $0) }
        #expect(told == [says], "\(told): \(own.account)")
    }

    /// By ear the page tells of a round how many notes were missed, as the struck keys cannot show those, and nothing else: no name, no place, no length, no rest.
    @Test(arguments: [("missed", ["1 note missed"]), ("wrong", []), ("more", []), ("late", []), ("early", []), ("short", []), ("long", []), ("into the rest", [])])
    func byEar(_ fault: String, _ says: [String]) throws {
        let line = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 r:4 A4:2")])
        let piece = try line.engraved(theEngraver, tolerant: true).piece
        func round(_ isByEar: Bool) -> Passage {
            let tapping = Passage.Tapping(share: 100, isByEar: isByEar, isCopied: isByEar, secret: isByEar ? Set(piece.notes.indices) : [])
            let own = Passage(piece, Settings(), tempo: 60, extract: ("x", "", 1), tapping: tapping)
            own.bars = line.begins; own.schedule(start: 100, tick: own.pace)
            play(own, exact(own).flatMap { hit -> [Hit] in
                switch (fault, hit.key) {
                case ("missed", 64): []
                case ("wrong", 64): [Hit(key: 66, on: hit.on, off: hit.off)]
                case ("more", 64): [hit, Hit(key: 70, on: hit.on + 0.5, off: hit.on + 0.7)]
                case ("late", 64): [Hit(key: 64, on: hit.on + 0.17, off: hit.off)]
                case ("early", 64): [Hit(key: 64, on: hit.on - 0.17, off: hit.off)]
                case ("short", 64): [Hit(key: 64, on: hit.on, off: hit.on + 0.08)]
                case ("long", 64): [Hit(key: 64, on: hit.on, off: hit.on + 1.6)]
                case ("into the rest", 67): [Hit(key: 67, on: hit.on, off: hit.on + 1.6)]
                default: [hit]
                }
            })
            return own
        }
        let own = round(true), read = round(false)
        #expect(own.flaws(isPerfect: true) { own.bar(at: $0) } == says && own.loss == nil)
        // Something was not right, and a page to read from says more of it.
        #expect(own.score.points < Double(own.score.count) || !own.presses.allSatisfy { own.mark($0) == .right }, "\(own.score)")
        let named = read.flaws(isPerfect: true) { read.bar(at: $0) }
        #expect(fault == "short" || !named.isEmpty && named != says, "\(named)")
    }

    /// By ear, too, colour and verdict are one: where every struck key is green and no note is told as missed, all points are there.
    @Test func greenByEarIsPerfect() throws {
        let music = [sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 r:4 A4:2")]), sheet([(0, "C4:8 r:8 E4:8 F4:8 r:4 G4:4 | A4:8 G4:8 r:4 C4:2")]), sheet([(0, "C4+E4+G4:2 r:4 C4+F4+A4:4 | B3+F4+G4:4 r:4 C4+E4+G4:2")])]
        var dice = Dice(), wrong: [String] = [], green = 0, failed = 0
        for (number, line) in music.enumerated() {
            let piece = try line.engraved(theEngraver, tolerant: true).piece
            for round in 0..<240 {
                let tapping = Passage.Tapping(share: 100, isByEar: true, isCopied: true, secret: Set(piece.notes.indices))
                let own = Passage(piece, Settings(), tempo: [40, 60, 90, 120][round % 4], extract: ("x", "", 1), tapping: tapping)
                own.bars = line.begins; own.schedule(start: 100, tick: own.pace)
                let all = exact(own), chosen = Int.random(in: all.indices, using: &dice), much = Double.random(in: 0...1, using: &dice)
                play(own, all.enumerated().flatMap { index, hit -> [Hit] in
                    guard index == chosen else { return [hit] }
                    return switch round / 4 % 6 {
                    case 1: [Hit(key: hit.key, on: hit.on + 0.3 * much, off: hit.off + 0.3 * much)]
                    case 2: [Hit(key: hit.key, on: hit.on - 0.3 * much, off: hit.off)]
                    case 3: [Hit(key: hit.key, on: hit.on, off: hit.on + much * (hit.off - hit.on))]
                    case 4: [Hit(key: hit.key, on: hit.on, off: hit.off + 1.5 * much)]
                    case 5: much < 0.5 ? [] : [Hit(key: hit.key + 1, on: hit.on, off: hit.off)]
                    default: [hit]
                    }
                })
                let isGreen = !own.presses.isEmpty && own.presses.allSatisfy { own.mark($0) == .right } && own.flaws(isPerfect: true) { own.bar(at: $0) }.isEmpty, isWhole = own.score.points == Double(own.score.count)
                if isGreen { green += 1 }; if !isWhole { failed += 1 }
                if isGreen != isWhole { wrong.append("line \(number), round \(round), kind \(round / 4 % 6): \(isGreen ? "green, and not all points" : "all points, and not green"): \(own.score) \(own.account)") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of 720: \(wrong.prefix(5).joined(separator: "\n"))")
        #expect(green > 100 && failed > 100, "\(green) green, \(failed) failed")
    }

    /// The same in Improvisation: keys that were all green copied the line perfectly, and where one is yellow, red or missing the page names it.
    @Test(arguments: ["tones", "scale", "guide", "motif"], [0.0, 0.3, 0.5, -0.5, 0.9])
    func copiedLine(_ way: String, _ late: Double) throws {
        let own = SoloExercise(try #require(Progression.named["ii7-V7-Imaj7*2"]), try #require(SoloWay(rawValue: way)), in: MusicKey(rawValue: 7), plan: .init())
        for chosen in own.line.indices {
            for isMissing in [false, true] {
                var hits: [SoloExercise.Hit] = [], marks: [Mark] = []
                for (index, note) in own.line.enumerated() where !(isMissing && index == chosen) {
                    let beat = note.on + (index == chosen ? late : 0)
                    marks.append(own.mark(note.key, at: beat, after: hits)); hits.append(.init(key: note.key, beat: beat))
                }
                let result = own.judged(hits), isPerfect = result.line == 1, isNamed = result.text.contains(" · bar ")
                #expect(isPerfect == (!isMissing && marks.allSatisfy { $0 == .right }), "\(chosen) \(marks) \(result.text)")
                #expect(isNamed != isPerfect, "\(result.text)")
                // By ear its place is not told.
                #expect(!own.judged(hits, isWritten: false).text.contains("bar "))
            }
        }
    }

    /// Shares of the tries, below 0 for one that is broken off, and which of them is the last.
    private static let tries: [(shares: [Double], last: Int)] = [
        ([0.8], 1), ([0.795], 1), ([0.85], 1), ([0.9], 1), ([0.97], 1), ([1], 1), ([0.79, 0.95], 2), ([0.794, 0.945], 2), ([0.5, 0.94, 0.95], 3), ([0.5, 0.94, 0.944, 0.95], 4),
        ([0.5, 1], 2), ([0.5, 0.94, 1], 3), ([0.5, 0.94, 0.9, 1], 4), ([0.5, 0.94, 0.9, 0.94], 4), ([-1, -1, -1, -1], 4), ([-1, 0.85, 0.95], 3)]
    /// New music is over with a first time within the range that is aimed at, with 95 of 100 when it comes again, or after four tries. One that is broken off counts, too, and what comes after it is no first time.
    /// The user, 31 December 2026: "when replaying sight-read extracts, they can be considered done after 95%+, they don't have to go all the way to 100%", "or when the first read-through is within the target range".
    @Test(arguments: tries)
    func fourTries(_ shares: [Double], _ last: Int) {
        var own = AtSight(bars: .init(first: 80, done: 95, most: 4)), ends: [Bool] = []
        for share in shares { if share < 0 { own.breakOff() } else { own.count(share) }; ends.append(own.isOver) }
        #expect(ends == (1...shares.count).map { $0 == last })
        #expect(own.words == (last == 1 ? nil : shares.last == 1 ? "perfect, on to the next one" : shares.last! >= 0.945 ? "on to the next one" : "4 tries, on to the next one"))
    }

    /// Its numbers are settings: each at its lowest and at its highest value.
    @Test func whatIsEnoughIsSet() {
        func tries(_ first: Int, _ done: Int, _ most: Int, _ shares: [Double]) -> Int {
            var own = AtSight(bars: .init(first: first, done: done, most: most))
            for share in shares where !own.isOver { own.count(share) }
            return own.isOver ? own.tries : 0
        }
        #expect(tries(0, 95, 4, [0]) == 1 && tries(100, 95, 4, [0.999, 0.95]) == 2 && tries(100, 95, 4, [1]) == 1)
        #expect(tries(80, 50, 4, [0.49, 0.5]) == 2 && tries(80, 50, 4, [0.49, 0.49, 0.49]) == 0)
        // 100: until it is perfect.
        #expect(tries(80, 100, 4, [0.5, 0.999, 1]) == 3 && tries(80, 100, 4, [0.5, 0.999, 0.999]) == 0)
        // One try: each passage once, also where it was broken off.
        #expect(tries(80, 95, 1, [0]) == 1 && tries(80, 95, 10, [0.5] + Array(repeating: 0.94, count: 8)) == 0 && tries(80, 95, 10, [0.5] + Array(repeating: 0.94, count: 12)) == 10)
        var left = AtSight(bars: .init(first: 80, done: 95, most: 1)); left.breakOff()
        #expect(left.isOver && left.words == nil)
        // Fewer tries, set while the third one goes on: it is the last.
        var fewer = AtSight(bars: .init(first: 80, done: 95, most: 4)); fewer.count(0.5); fewer.count(0.5)
        fewer.bars.most = 1
        #expect(fewer.now == "try 3 of 3, until it is 95% right")
        fewer.count(0.5)
        #expect(fewer.isOver)
    }

    /// The first time what is within the range of its own training is enough; in Automatic practice the range that is set there. What an earlier version saved has the first values.
    @Test func theRangeIsThatOfTheTraining() throws {
        var settings = try Settings(saved: Data(#"{"target":90,"margin":3,"leadsTarget":70,"leadsMargin":0,"practiceBlock":10}"#.utf8))
        #expect(settings.bars(.keys) == .init(first: 87, done: 95, most: 4) && settings.bars(.byEar) == settings.bars(.keys))
        #expect(settings.bars(.leads).first == 70 && settings.bars(.solo).first == 80 && settings.bars(.rhythm).first == 80)
        #expect(settings.practiceCheckUp == 5 && settings.practiceBlock == 10)
        #expect(Settings().bars(.keys).first == 75)
        (settings.replayDone, settings.replayMost, settings.target, settings.margin) = (100, 1, 10, 50)
        #expect(settings.bars(.keys) == .init(first: 0, done: 100, most: 1))
        for (low, high) in [(80, 90), (80, 85), (50, 52), (81, 84), (98, 100), (50, 100)] {
            (settings.practiceLow, settings.practiceHigh) = (low, high)
            let own = Practice([:], Statistics(FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)), settings).settings
            for subject in [Subject.keys, .byEar, .leads, .solo, .rhythm] { #expect(own.bars(subject).first == low, "\(subject) \(low) to \(high)") }
        }
    }
}

/// The same chances each time.
private struct Dice: RandomNumberGenerator { var state: UInt64 = 7; mutating func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state } }
