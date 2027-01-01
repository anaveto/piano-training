import Foundation
import Testing

/// The technical tests of the syllabus: the table against its pages, the names in the record of the speeds, and each form as pages 102 to 105 write it. All keys: tools/check-technique.swift.
@MainActor struct SyllabusTests {
    init() { begin() }

    @Test func keysInTheOrderOfTheLevels() {
        #expect(Syllabus.keys.map(\.name) == ["C", "G", "D", "Am", "A", "F", "Em", "Dm", "B♭", "Gm", "Bm", "E♭", "Cm", "E", "A♭", "Fm", "B", "D♭", "C♯m", "G♭", "G♯m", "F♯m", "B♭m", "E♭m"])
        #expect(Set(Syllabus.keys.map { Drill.pitch(of: Drill.tonic($0.sharps, Material.named[$0.isMinor ? "minor" : "major"]!)) + ($0.isMinor ? 12 : 0) }) == Set(0..<24))
    }

    /// Level, hands, octaves, note value, tempo, as the tables of the levels have them (pages 15, 19, 24, 30, 36, 42, 48, 56, 63, 70, 77 and 86).
    nonisolated static let pages: [(line: Syllabus.Line, minor: Bool?, rows: String)] = [
        (.legato, nil, "A HS 1 4 100; B HS 1 8 60; B HS 1 8 60; 1 HS 2 8 69; 2 HS 2 8 80; 3 HT 2 8 80; 4 HT 2 8 92; 5 HT 2 8 104; 6 HT 2 16 60; 7 HT 2 16 76; 8 HT 4 16 88; 9 HT 4 16 104; 10 HT 4 16 120"),
        (.staccato, nil, "A HS 1 4 100; B HS 1 8 60; 9 HT 2 16 60; 10 HT 2 16 80"),
        (.brokenTriads, nil, "A HS 1 3 60; B HS 1 3 50; 1 HS 1 3 50; 2 HS 1 3 60; 3 HS 2 3 69; 4 HT 2 3 60; 5 HT 2 3 66; 6 HT 2 3 80; 7 HT 2 16 60; 8 HT 2 16 80; 9 HT 2 16 104"),
        (.solidTriads, nil, "A HS 1 4r 72; 1 HS 1 4r 100; 2 HS 1 4r 112; 3 HS 2 4r 120; 4 HT 2 4r 120; 5 HT 2 4 66; 6 HT 2 4 80; 9 HT 2 4 80; 10 HT 2 4 120"),
        (.contrary, nil, "B HT 1 8 60; 1 HT 2 8 69; 2 HT 2 8 80; 3 HT 2 8 80; 4 HT 2 8 92; 5 HT 2 8 104; 6 HT 2 16 60; 7 HT 2 16 76; 8 HT 4 16 88; 9 HT 4 16 104"),
        (.chromatic, nil, "1 HS 1 8 69; 2 HS 1 8 80; 3 HS 1 8 80; 4 HS 1 8 104; 5 HT 1 8 104; 6 HT 2 16 60; 7 HT 2 16 76; 8 HT 2 16 88; 9 HT 4 16 104; 10 HT 2 16 80"),
        (.arpeggio, nil, "4 HS 2 8 72; 5 HS 2 8 80; 6 HS 2 8 92; 7 HT 2 16 60; 8 HT 4 16 69; 9 HT 4 16 84; 10 HT 4 16 92"),
        (.dominantBroken, false, "5 HS 1 8 72; 6 HS 2 8 88; 7 HT 2 16 60; 8 HT 2 16 80; 9 HT 2 16 104; 10 HT 2 16 96"),
        (.dominantSolid, false, "5 HS 1 4 60; 6 HS 2 4 72; 7 HT 2 4 80; 8 HT 2 4 100; 9 HT 2 4 104; 10 HT 2 4 120"),
        (.diminishedBroken, true, "6 HS 2 8 88; 7 HT 2 16 60; 8 HT 2 16 80; 9 HT 2 16 104; 10 HT 2 16 96"),
        (.diminishedSolid, true, "6 HS 2 4 72; 7 HT 2 4 80; 8 HT 2 4 100; 9 HT 2 4 104; 10 HT 2 4 120"),
        (.dominantArpeggio, false, "6 HS 2 8 92; 7 HT 2 16 60; 8 HT 4 16 69; 9 HT 4 16 84; 10 HT 4 16 92"),
        (.diminishedArpeggio, true, "6 HS 2 8 92; 7 HT 2 16 60; 8 HT 4 16 69; 9 HT 4 16 84; 10 HT 4 16 92"),
        (.alternate, nil, "9 HT 2 16 80; 10 HT 2 16 96"),
        (.brokenOctaves, nil, "9 HT 2 16 72; 10 HT 2 16 92"),
        (.third, false, "10 HT 4 16 104"), (.sixth, false, "10 HT 4 16 104")]

    @Test(arguments: pages.indices) func tableOfTheLevels(_ number: Int) {
        let (line, minor, rows) = Self.pages[number]
        #expect(Self.pages.map(\.line) == Syllabus.Line.allCases)
        for key in Syllabus.keys {
            let own = line.targets(in: key).map { target in
                let level = target.level.name.components(separatedBy: " ").last!, note = target.drill.exam!.rests ? "4r" : ["4", "8", "3", "16"][target.drill.figure - 1]
                return "\(level) \(target.isApart ? "HS" : "HT") \(target.octaves) \(note) \(target.tempo)"
            }
            #expect(own.joined(separator: "; ") == (minor ?? key.isMinor == key.isMinor ? rows : ""), "\(line.rawValue) in \(key.name)")
        }
    }

    /// Notes a minute: those in a beat times the tempo; with a rest after each chord half a chord in a beat.
    @Test func notesAMinute() {
        func notes(_ line: Syllabus.Line) -> [Int] { line.targets(in: Syllabus.keys[0]).map(\.notes) }
        #expect(notes(.legato) == [100, 120, 120, 138, 160, 160, 184, 208, 240, 304, 352, 416, 480])
        #expect(notes(.brokenTriads) == [180, 150, 150, 180, 207, 180, 198, 240, 240, 320, 416])
        #expect(notes(.solidTriads) == [36, 50, 56, 60, 60, 66, 80, 80, 120])
    }

    /// Minor scales: natural, with harmonic, then harmonic and melodic; triads on the steps of the natural one.
    @Test func whichMinor() {
        let minor = Syllabus.keys[3]
        func scales(_ line: Syllabus.Line) -> [String] { line.targets(in: minor).map { [$0.drill.material, $0.drill.exam!.next].compactMap { $0 }.joined(separator: "+") } }
        #expect(scales(.legato) == ["minor", "minor", "minor", "minor+harmonic"] + Array(repeating: "harmonic+melodic", count: 9))
        #expect(scales(.staccato) == ["minor", "minor", "harmonic+melodic", "harmonic+melodic"])
        #expect(scales(.brokenOctaves) == ["harmonic+melodic", "harmonic+melodic"])
        #expect(scales(.contrary) == ["minor"] + Array(repeating: "harmonic", count: 9))
        #expect(scales(.brokenTriads).first == "minor" && scales(.solidTriads).first == "minor")
        #expect(Syllabus.Line.legato.targets(in: minor)[3].drill.title(in: minor) == "A minor scale, natural and harmonic")
    }

    // MARK: Names

    /// Two targets have one name exactly when their notes, hands and octaves are the same, and the name leads back to the exercise.
    @Test func oneNameForTheSameNotes() throws {
        for key in [Syllabus.keys[0], Syllabus.keys[3]] {
            // What is struck: eighths have fewer bars of rest for the other hand than quarters.
            func struck(_ drill: Drill) -> [[[Drill.Tone]]] { drill.hands(in: key).map { $0.filter { !$0.isEmpty } } }
            let all = Syllabus.Line.allCases.flatMap { $0.targets(in: key) }.map { (id: $0.id, touch: $0.drill.touch, isApart: $0.isApart, notes: struck($0.drill)) }
            for one in all {
                for other in all { #expect((one.id == other.id) == (one.notes == other.notes && one.isApart == other.isApart && one.touch == other.touch), "\(one.id) and \(other.id)") }
                let (group, own) = try #require(Drill.split("\(one.id):\(key.rawValue)")), again = try #require(Drill(one.id))
                #expect(group == one.id && own == key && again.group == one.id && struck(again) == one.notes)
                #expect(!one.id.contains("~") && Set(one.id.unicodeScalars.map(\.value).filter { $0 > 127 }).isEmpty)
            }
        }
        #expect(Set(Syllabus.drills.keys).count == Syllabus.drills.count)
    }

    /// They are kept, so none may change.
    @Test func namesStay() {
        func names(_ line: Syllabus.Line, _ key: Int = 0) -> [String] { line.targets(in: Syllabus.keys[key]).map(\.id).reduce(into: []) { if $0.last != $1 { $0.append($1) } } }
        #expect(names(.legato) == ["major:pentascale-1-apart", "major:scale-1-apart", "major:scale-2-apart", "major:scale-2-both", "major:scale-4-both"])
        #expect(names(.legato, 3) == ["minor:pentascale-1-apart", "minor:scale-1-apart", "minor:scale-harmonic-2-apart", "harmonic:scale-melodic-2-apart", "harmonic:scale-melodic-2-both", "harmonic:scale-melodic-4-both"])
        #expect(names(.staccato) == ["major:pentascale-staccato-1-apart", "major:octaves-staccato-2-both"])
        #expect(names(.brokenTriads) == ["major:brokenSteps-1-apart", "M:broken-1-apart", "M:broken-2-apart", "M:broken-2-both", "M:broken-fifth-2-both", "M:brokenFull-fourth-2-both", "M:brokenFull-cadential-2-both", "M:brokenFull-long-2-both"])
        #expect(names(.solidTriads) == ["major:steps-1-apart", "M:solid-1-apart", "M:solid-2-apart", "M:solid-2-both", "M:solid-fifth-2-both", "M:solidFull-long-2-both"])
        #expect(names(.contrary) == ["major:contrary-1-both", "major:contrary-2-both", "major:formula-2-both", "major:formula-4-both"])
        #expect(names(.chromatic) == ["chromatic:scale-1-apart", "chromatic:scale-1-both", "chromatic:scale-2-both", "chromatic:scale-4-both", "chromatic:octaves-2-both"])
        #expect(names(.arpeggio) == ["M:arpeggio-2-apart", "M:arpeggio-inverted-2-both", "M:arpeggio-inverted-4-both"])
        #expect(names(.dominantBroken) == ["V7:broken-1-apart", "V7:broken-2-apart", "V7:broken-2-both", "V7:alternate-2-both"])
        #expect(names(.diminishedArpeggio, 3) == ["vii7:arpeggio-2-apart", "vii7:arpeggio-2-both", "vii7:arpeggio-4-both", "vii7:arpeggio-inverted-4-both"])
        #expect(names(.alternate) + names(.brokenOctaves) + names(.third) + names(.sixth) == ["M:alternateFull-long-2-both", "major:brokenOctaves-2-both", "major:third-4-both", "major:sixth-4-both"])
    }

    /// A pentascale that was clean at 100 on the first level stands at 100 of 120 on the next one, in this key alone.
    @Test func aTempoCountsForBoth() {
        let speeds = Speeds(isKept: false), key = Syllabus.keys[1].rawValue, all = Syllabus.Line.legato.targets(in: Syllabus.keys[1])
        speeds.today = { 10 }
        var climb = Climb(day: 10, key: key, start: 60, most: all[0].notes, per: all[0].drill.perBeat, Push())
        _ = climb.count(.free, Push())
        while !climb.isOver { _ = climb.count(.clean, Push()) }
        _ = speeds.keep(climb, of: all[0].id, clean: climb.fastest)
        speeds.today = { 11 }
        #expect(speeds.climb(all[1].id, [key], start: 60, most: all[1].notes, Push())?.before == 100)
        #expect(speeds.last["\(all[2].id):\(key)"] == nil)
        #expect(speeds.last["\(all[1].id):\(Syllabus.keys[2].rawValue)"] == nil)
    }

    /// The chromatic scale is one exercise for C major and C minor, and is written without the signature of C minor.
    @Test func chromaticIsTheSameInMinor() throws {
        for key in Syllabus.keys where key.isMinor { for target in Syllabus.Line.chromatic.targets(in: key) {
            let major = target.key(key), first = Drill.pitch(of: Drill.tonic(key.sharps, Material.named["minor"]!))
            #expect(!major.isMinor && Syllabus.keys.contains(major))
            #expect(target.drill.hands(in: key) == target.drill.hands(in: major))
            #expect(target.drill.hands(in: key)[0].first?.first.map { $0.key % 12 } == first)
        } }
        #expect(Syllabus.Line.chromatic.targets(in: Syllabus.keys[3])[0].drill.title(in: Syllabus.keys[3]) == "A chromatic scale")
        #expect(Syllabus.Line.arpeggio.targets(in: Syllabus.keys[3])[0].key(Syllabus.keys[3]) == Syllabus.keys[3])
    }

    /// The app's own exercises are what they were: no test comes among them, and what was saved is read and written as before.
    @Test func ownExercisesStay() throws {
        #expect(Technique().items.allSatisfy { Drill.split($0).flatMap { Drill($0.group) }.map { $0.exam == nil } == true })
        #expect(Drill("major:run")!.id == "major:run:2o2" && Drill("M:broken")!.id == "M:broken:2o2" && Drill("major:brokenOctaves")!.group == "major:brokenOctaves")
        let saved = try JSONEncoder().encode(Drill("major:five")!)
        #expect(!String(decoding: saved, as: UTF8.self).contains("exam"))
        #expect(try JSONDecoder().decode(Drill.self, from: saved) == Drill("major:five")!)
        let test = try #require(Syllabus.Line.legato.targets(in: Syllabus.keys[0]).first).drill
        #expect(try JSONDecoder().decode(Drill.self, from: JSONEncoder().encode(test)) == test)
    }

    // MARK: As the pages write them

    /// Notes with a space between, "C4+E4" together, "-" a rest.
    private func text(_ line: [[Drill.Tone]]) -> String {
        line.map { $0.isEmpty ? "-" : $0.map { tone in tone.letter + (tone.alter < 0 ? "b" : tone.alter > 0 ? "#" : "") + "\(tone.step / 7)" }.joined(separator: "+") }.joined(separator: " ")
    }
    /// The same so many octaves lower.
    private func lower(_ text: String, _ octaves: Int) -> String { String(text.map { $0.wholeNumberValue.map { Character("\($0 - octaves)") } ?? $0 }) }

    /// The exercise of a line on a level, on as many octaves as the example of the page has, without the chords at its end.
    private func example(_ line: Syllabus.Line, _ level: Syllabus.Level, minor: Bool = false, octaves: Int) throws -> [[[Drill.Tone]]] {
        let key = MusicKey(rawValue: minor ? 19 : 7)
        var own = try #require(line.targets(in: key).last { $0.level == level }).drill
        (own.octaves, own.exam!.close) = (octaves, nil)
        return own.hands(in: key)
    }

    /// The words about an exercise ask whether fingers stand at its notes: on 1 January 2027 the app ended there, at the first exercise of the key of the day.
    @Test func eachOneTellsWhetherItHasFingers() {
        for key in Syllabus.keys {
            let all = Syllabus.Line.allCases.flatMap { $0.targets(in: key) }
            #expect(!all.isEmpty && all.allSatisfy { !$0.drill.hasNumbers(.none) })
            let some = all.filter { $0.drill.hasNumbers(.all) }.map(\.id), legato = Syllabus.Line.legato.targets(in: key).map(\.id)
            #expect(legato.allSatisfy(some.contains), "\(key.rawValue): \(legato.filter { !some.contains($0) })")
        }
    }

    @Test func pentascale() throws {
        let key = Syllabus.keys[0], all = Syllabus.Line.legato.targets(in: key), notes = "C4 D4 E4 F4 G4 F4 E4 D4 C4 C4+E4+G4"
        for (target, rests) in [(all[0], "- - -"), (all[1], "- -")] {
            let hands = target.drill.hands(in: key)
            // First the right hand, then the left one, while the other rests.
            #expect(hands.map(text) == [notes + " " + rests, rests + " " + lower(notes, 1)])
        }
        #expect(all[0].drill.lengths(in: key)[0].map(\.type) == [4, 4, 4, 4, 4, 4, 4, 4, 2, 2, 1, 1, 1])
        #expect(all[1].drill.lengths(in: key)[1].map(\.type) == [1, 1, 8, 8, 8, 8, 8, 8, 8, 8, 2, 2])
        let sheet = try #require(Syllabus.Line.staccato.targets(in: key).first).drill.sheet(in: key), marks = sheet.bars.flatMap { $0.voices[0].events }.filter { !$0.pitches.isEmpty }.map(\.marks)
        #expect(marks == Array(repeating: ["staccato"], count: 8) + [[], []])
        // Under one slur without the chord.
        let slurs = all[0].drill.sheet(in: key).bars.flatMap { $0.voices[1].events }.filter { !$0.pitches.isEmpty }.map { [$0.slurBegins, $0.slurEnds] }
        #expect(slurs == [[1, 0]] + Array(repeating: [0, 0], count: 7) + [[0, 1], [0, 0]])
    }

    @Test func formulaPattern() throws {
        let up = "C4 D4 E4 F4 G4 A4 B4", two = "C5 D5 E5 F5 G5 A5 B5 C6 B5 A5 G5 F5 E5 D5"
        let right = "\(up) \(two) \(two) \(two) C5 B4 A4 G4 F4 E4 D4 C4"
        let left = "C3 D3 E3 F3 G3 A3 B3 C4 B3 A3 G3 F3 E3 D3 C3 D3 E3 F3 G3 A3 B3 C4 D4 E4 F4 G4 A4 B4 C5 B4 A4 G4 F4 E4 D4 C4 B3 A3 G3 F3 E3 D3 C3 D3 E3 F3 G3 A3 B3 C4 B3 A3 G3 F3 E3 D3 C3"
        #expect(try example(.contrary, .two, octaves: 2).map(text) == [right, left])
        // Over four octaves each way is two octaves long: the highest and the lowest notes, and where they come.
        let four = try example(.contrary, .eight, octaves: 4).map { $0.map { $0[0].key } }
        #expect(four.map(\.count) == [113, 113])
        #expect([0, 14, 28, 42, 56, 70, 84, 98, 112].map { four[0][$0] } == [48, 72, 96, 72, 96, 72, 96, 72, 48])
        #expect([0, 14, 28, 42, 56, 70, 84, 98, 112].map { four[1][$0] } == [36, 60, 36, 60, 84, 60, 36, 60, 36])
    }

    @Test func brokenOctaves() throws {
        let notes = "C4 C5 D4 D5 E4 E5 F4 F5 G4 G5 A4 A5 B4 B5 C5 C6 B4 B5 A4 A5 G4 G5 F4 F5 E4 E5 D4 D5 C4"
        #expect(try example(.brokenOctaves, .nine, octaves: 1).map(text) == [notes, lower(notes, 2)])
        let own = Syllabus.Line.brokenOctaves.targets(in: Syllabus.keys[0])[0].drill
        #expect(own.fingers(0, Array(own.hands(in: Syllabus.keys[0])[0].prefix(4))) == [[1], [5], [1], [5]] && own.fingers(1, Array(own.hands(in: Syllabus.keys[0])[1].prefix(4))) == [[5], [1], [5], [1]])
    }

    @Test func triadsOnEveryStep() throws {
        let key = Syllabus.keys[0], solid = Syllabus.Line.solidTriads.targets(in: key)[0].drill, broken = Syllabus.Line.brokenTriads.targets(in: key)[0].drill
        let chords = "C4+E4+G4 D4+F4+A4 E4+G4+B4 F4+A4+C5 G4+B4+D5 A4+C5+E5 B4+D5+F5 C5+E5+G5"
        #expect(solid.hands(in: key).map(text) == [chords.replacingOccurrences(of: " ", with: " - ") + " - - - - -", "- - - - " + lower(chords, 1).replacingOccurrences(of: " ", with: " - ") + " -"])
        #expect(solid.lengths(in: key)[0].prefix(16).allSatisfy { $0 == Sheet.Length() })
        #expect(broken.hands(in: key).map(text) == [chords.replacingOccurrences(of: "+", with: " ") + " - -", "- - " + lower(chords, 1).replacingOccurrences(of: "+", with: " ")])
        #expect(broken.lengths(in: key)[0].prefix(24).allSatisfy { $0 == Sheet.Length(type: 8, actual: 3, normal: 2) })
        // In A minor on the natural scale: G B D and no G sharp.
        #expect(text(Syllabus.Line.solidTriads.targets(in: Syllabus.keys[3])[0].drill.hands(in: Syllabus.keys[3])[0]).contains("G4+B4+D5"))
    }

    @Test func triadsAndTheirInversions() throws {
        let up = "C4 E4 G4 E4 G4 C5 G4 C5 E5 C5 E5 G5", down = "G5 E5 C5 E5 C5 G4 C5 G4 E4 G4 E4 C4"
        #expect(try example(.brokenTriads, .one, octaves: 1)[0].prefix(24).map { text([$0]) }.joined(separator: " ") == up + " " + down)
        let solid = "C4+E4+G4 E4+G4+C5 G4+C5+E5 C5+E5+G5 G4+C5+E5 E4+G4+C5 C4+E4+G4"
        #expect(try text(example(.solidTriads, .one, octaves: 1)[0]).hasPrefix(solid.replacingOccurrences(of: " ", with: " - ") + " - "))
        // The last chord with a quarter rest and a half rest.
        let key = Syllabus.keys[0], bars = Syllabus.Line.solidTriads.targets(in: key)[1].drill.sheet(in: key).bars
        #expect(bars[3].voices[0].events.map(\.length.type) == [4, 4, 2] && bars[3].voices[0].events.map(\.pitches.isEmpty) == [false, true, true])
        // Without rests the page has them an octave apart, where the left hand goes to a key that the right one has just left: two octaves, as in all exercises. With rests it is an octave.
        #expect(try example(.solidTriads, .five, octaves: 1).map { text($0.filter { !$0.isEmpty }) } == [lower(solid, -1), lower(solid, 1)])
        #expect(try example(.solidTriads, .four, octaves: 1).map { text($0.filter { !$0.isEmpty }) } == [solid, lower(solid, 1)])
        let full = "C4 G4 E4 C5 E4 C5 G4 E5 G4 E5 C5 G5 C5 G5 E5 C6 C6 E5 G5 C5 G5 C5 E5 G4 E5 G4 C5 E4 C5 E4 G4 C4"
        #expect(try example(.alternate, .nine, octaves: 1).map { text($0.filter { !$0.isEmpty }) } == [full, lower(full, 2)])
        // Four notes, the lowest one once more on top.
        let four = "C4+E4+G4+C5 E4+G4+C5+E5 G4+C5+E5+G5 C5+E5+G5+C6 G4+C5+E5+G5 E4+G4+C5+E5 C4+E4+G4+C5"
        #expect(try example(.solidTriads, .nine, octaves: 1).map { text($0.filter { !$0.isEmpty }) } == [four, lower(four, 2)])
        let plain = "C4 E4 G4 C5 E4 G4 C5 E5 G4 C5 E5 G5 C5 E5 G5 C6 C6 G5 E5 C5 G5 E5 C5 G4 E5 C5 G4 E4 C5 G4 E4 C4"
        #expect(try example(.brokenTriads, .seven, octaves: 1).map { text($0.filter { !$0.isEmpty }) } == [plain, lower(plain, 2)])
    }

    @Test func sevenths() throws {
        func played(_ hands: [[[Drill.Tone]]]) -> [String] { hands.map { text($0.filter { !$0.isEmpty }) } }
        let broken = "G3 B3 D4 F4 B3 D4 F4 G4 D4 F4 G4 B4 F4 G4 B4 D5 G4 B4 D5 F5 F5 D5 B4 G4 D5 B4 G4 F4 B4 G4 F4 D4 G4 F4 D4 B3 F4 D4 B3 G3"
        #expect(try played(example(.dominantBroken, .seven, octaves: 1)) == [broken, lower(broken, 1)])
        let solid = "G3+B3+D4+F4 B3+D4+F4+G4 D4+F4+G4+B4 F4+G4+B4+D5 G4+B4+D5+F5 F4+G4+B4+D5 D4+F4+G4+B4 B3+D4+F4+G4 G3+B3+D4+F4"
        // Two octaves apart, not one as on the page: see the triads.
        #expect(try played(example(.dominantSolid, .seven, octaves: 1)) == [lower(solid, -1), lower(solid, 1)])
        let alternate = "G3 D4 B3 F4 B3 F4 D4 G4 D4 G4 F4 B4 F4 B4 G4 D5 G4 D5 B4 F5 F5 B4 D5 G4 D5 G4 B4 F4 B4 F4 G4 D4 G4 D4 F4 B3 F4 B3 D4 G3"
        #expect(try played(example(.dominantBroken, .ten, octaves: 1)) == [alternate, lower(alternate, 1)])
        let diminished = "B3 D4 F4 Ab4 D4 F4 Ab4 B4 F4 Ab4 B4 D5 Ab4 B4 D5 F5 B4 D5 F5 Ab5 Ab5 F5 D5 B4 F5 D5 B4 Ab4 D5 B4 Ab4 F4 B4 Ab4 F4 D4 Ab4 F4 D4 B3"
        #expect(try played(example(.diminishedBroken, .seven, minor: true, octaves: 1)) == [diminished, lower(diminished, 1)])
        let chords = "B3+D4+F4+Ab4 D4+F4+Ab4+B4 F4+Ab4+B4+D5 Ab4+B4+D5+F5 B4+D5+F5+Ab5 Ab4+B4+D5+F5 F4+Ab4+B4+D5 D4+F4+Ab4+B4 B3+D4+F4+Ab4"
        #expect(try played(example(.diminishedSolid, .seven, minor: true, octaves: 1)) == [lower(chords, -1), lower(chords, 1)])
    }

    @Test func arpeggiosFromEachPosition() throws {
        let tonic = "C4 E4 G4 C5 E5 G5 C6 G5 E5 C5 G4 E4 C4 E4 G4 C5 E5 G5 C6 E6 C6 G5 E5 C5 G4 E4 G4 C5 E5 G5 C6 E6 G6 E6 C6 G5 E5 C5 G4"
        #expect(try example(.arpeggio, .seven, octaves: 2).map(text) == [tonic, lower(tonic, 1)])
        #expect(try example(.arpeggio, .four, octaves: 2)[0].prefix(13).map { text([$0]) }.joined(separator: " ") == "C4 E4 G4 C5 E5 G5 C6 G5 E5 C5 G4 E4 C4")
        let dominant = "G3 B3 D4 F4 G4 B4 D5 F5 G5 F5 D5 B4 G4 F4 D4 B3 G3 B3 D4 F4 G4 B4 D5 F5 G5 B5 G5 F5 D5 B4 G4 F4 D4 B3 "
            + "D4 F4 G4 B4 D5 F5 G5 B5 D6 B5 G5 F5 D5 B4 G4 F4 D4 F4 G4 B4 D5 F5 G5 B5 D6 F6 D6 B5 G5 F5 D5 B4 G4 F4"
        #expect(try example(.dominantArpeggio, .nine, octaves: 2).map(text) == [dominant, lower(dominant, 1)])
    }

    /// The chords at the end, in halves; in the last way the bass lies an octave below that of the page.
    @Test(arguments: [(5, "E4+G4+C5 D4+G4+B4 E4+G4+C5", "C3 G3 C3"), (7, "E4+G4+C5 F4+A4+C5 D4+G4+B4 E4+G4+C5", "C3 F3 G3 C3"), (8, "E4+G4+C5 F4+A4+C5 E4+G4+C5 D4+G4+B4 E4+G4+C5", "C3 F3 G3 G3 C3"),
                      (9, "E4+G4+C5 E4+A4+C5 F4+A4+C5 E4+G4+C5 D4+G4+B4 F4 E4+G4+C5", "C3 A2 F2 G2 G2 C2")])
    func chordsAtTheEnd(_ level: Int, _ right: String, _ left: String) throws {
        let key = Syllabus.keys[0], drill = try #require(Syllabus.Line.brokenTriads.targets(in: key).first { $0.level.name == "Level \(level)" }).drill, hands = drill.hands(in: key), lengths = drill.lengths(in: key)
        let sizes = [right, left].map { $0.components(separatedBy: " ").count }
        #expect(zip(hands, sizes).map { text($0.suffix($1)) } == [right, left])
        #expect(lengths[1].suffix(sizes[1]).dropLast().allSatisfy { $0.type == 2 })
        // They fill their bars.
        #expect(lengths.map { Int($0.reduce(0) { $0 + $1.ticks }.rounded()) % 1920 } == [0, 0])
        let minor = MusicKey(rawValue: 19), own = try #require(Syllabus.Line.brokenTriads.targets(in: minor).first { $0.level.name == "Level \(level)" }).drill
        #expect(text(own.hands(in: minor)[0]).contains("D4+G4+B4") && own.details.last?.hasPrefix("at the end i–") == true)
    }

    /// The seventh comes while the two outer notes of its chord stay.
    @Test func seventhInTheMiddle() throws {
        let key = Syllabus.keys[0], sheet = Syllabus.Line.solidTriads.targets(in: key)[7].drill.sheet(in: key), bar = sheet.bars[sheet.bars.count - 2]
        #expect(bar.voices[0].events.last.map { $0.pitches.map(\.key) } == [62, 71] && bar.voices[0].events.last?.length.type == 2)
        #expect(bar.voices[2].staff == 0 && bar.voices[2].events.compactMap(\.pitches.first?.key) == [67, 65] && bar.voices[2].events[0].gap == 960)
    }
}
