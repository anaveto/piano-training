import Foundation
import Testing

/// Where a bass note lies that a chord symbol asks for. The symbol names no octave; the place comes from books on lead sheets: low, about C2 to G3, under all other notes, and near the note before. "No leaps of a seventh are allowed", leaps "up to an octave"
/// (the sources stand with the rule in `Sources`). "surely it's one or the other? what is the standard way lead sheets are meant to be read?"
@MainActor struct BassLineTests {
    init() { begin() }

    // MARK: The rule

    /// "C major first chord C note C3, second chord G7 and any of G1 G2 G3 G4 G5 etc all are equally acceptable? that seems unlikely."
    @Test(arguments: [("G1", 31, false), ("G2", 43, true), ("G3", 55, true), ("G4", 67, false), ("G5", 79, false), ("F2", 41, true), ("F3", 53, true), ("D3", 50, true), ("D2", 38, false), ("B2", 47, true), ("C2", 36, true)])
    func afterC3(_ name: String, _ key: Int, _ isRight: Bool) {
        #expect(BassLine.right(key % 12, after: 48, upTo: BassLine.top, on: 21...108).contains(key) == isRight, "\(name)")
    }

    /// At the upper edge no A follows G3 without a leap of a seventh or a note over G3: the nearest one is right, and no other.
    @Test func atTheEdgeTheNearestOne() { #expect(BassLine.right(9, after: 55, upTo: BassLine.top, on: 21...108) == [45]) }

    /// From C3 to C5 no A lies low enough: nothing tells where it belongs.
    @Test func onFewKeysThereMayBeNone() {
        #expect(BassLine.right(9, after: 48, upTo: BassLine.top, on: 48...72).isEmpty)
        #expect(BassLine.right(7, after: 48, upTo: BassLine.top, on: 48...72) == [55])
    }

    // MARK: What the app writes

    /// The bass notes of a page that are struck, each with its bar: the lowest of each stroke, or only the strokes of one key.
    private func basses(_ sheet: Sheet, _ left: BassLine.Left) -> [(bar: Int, key: Int, over: Int)] {
        var out: [(bar: Int, key: Int, over: Int)] = [], isHeld = false
        for (number, bar) in sheet.bars.enumerated() {
            let high = bar.voices.filter { $0.staff == 0 }.flatMap(\.events).flatMap(\.pitches).map(\.key).min() ?? 128
            for event in bar.voices.filter({ $0.staff == 1 }).flatMap(\.events) {
                defer { isHeld = event.pitches.contains(where: \.isTied) }
                guard let low = event.pitches.map(\.key).min(), !isHeld, left != .alone || event.pitches.count == 1 else { continue }
                out.append((number, low, high))
            }
        }
        return out
    }
    /// What of a line is no line of a bass.
    private func faults(_ line: [Int], most: Int) -> [String] {
        zip(line, line.dropFirst()).filter { ![0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 12].contains(abs($0 - $1)) }.map { "from \($0) to \($1)" } + line.filter { $0 > most }.map { "\($0) is too high" }
    }

    /// Every way in which the left hand has the bass notes, in tunes of every kind.
    @Test(.enabled(if: LeadBook.isThere), arguments: LeadWay.allCases.filter { $0.basses != nil }) func theWrittenBassOfATune(_ way: LeadWay) {
        let book = LeadBook.shared
        var made = 0, wrong: [String] = []
        for index in stride(from: 0, to: book.all.count, by: 20) { for sharps in [-5, -2, 0, 3, 6] {
            let place = book.all[index]
            guard let own = LeadExercise(book.tunes[place.tune], book.music(place), way, sharps: sharps, tempo: 80) else { continue }
            made += 1
            let found = faults(basses(own.sheet, way.basses!).map(\.key), most: way == .position ? 127 : 55)
            if !found.isEmpty { wrong.append("\(book.id(place)) in \(sharps): \(found)") }
        } }
        #expect(made > 500 && wrong.isEmpty, "\(wrong.count) of \(made): \(wrong.prefix(8))")
    }

    /// The bass that the app plays itself is heard as an example.
    @Test(.enabled(if: LeadBook.isThere), arguments: [LeadWay.rootless, .spread]) func theBassThatTheAppPlaysInATune(_ way: LeadWay) {
        let book = LeadBook.shared
        var made = 0, wrong: [String] = []
        for index in stride(from: 0, to: book.all.count, by: 20) { for sharps in [-5, 0, 6] {
            let place = book.all[index]
            guard let own = LeadExercise(book.tunes[place.tune], book.music(place), way, sharps: sharps, tempo: 80) else { continue }
            made += 1
            let found = faults(own.bass.map(\.key), most: 55)
            if !found.isEmpty { wrong.append("\(book.id(place)) in \(sharps): \(found)") }
        } }
        #expect(made > 300 && wrong.isEmpty, "\(wrong.count) of \(made): \(wrong.prefix(8))")
    }

    /// Every progression in every key, over all its rounds: the left hand's bass, and that of the app.
    @Test(arguments: Voicing.allCases) func theBassOfAProgression(_ voicing: Voicing) {
        var made = 0, wrong: [String] = []
        for progression in Progression.all where voicing.suits(progression) { for key in 0..<12 {
            guard let own = HarmonyExercise(progression, voicing, in: MusicKey(rawValue: key + (progression.isMinor ? 15 : 0)), tempo: 80) else { continue }
            made += 1
            let found = (voicing.basses.map { left in faults(basses(own.sheet, left).map(\.key), most: left == .chord ? 127 : 55) } ?? []) + faults(own.bass.map(\.key), most: 55)
            if !found.isEmpty { wrong.append("\(progression.id) in \(own.key.name): \(found)") }
        } }
        #expect(made > 50 && wrong.isEmpty, "\(wrong.count) of \(made): \(wrong.prefix(8))")
    }

    /// In a style the first bass notes of the bars, in the left hand or the app's. A walking line has no leap between any two of its notes; in a montuno the app's bass note comes at the end of the bar before.
    @Test(arguments: Style.all.map(\.id)) func theBassOfAStyle(_ id: String) throws {
        let style = try #require(Style.named[id])
        var made = 0, wrong: [String] = []
        for progression in Progression.all where style.suits(progression) && !progression.chords.contains(where: { $0.beats < 4 }) { for key in 0..<12 {
            guard let own = HarmonyExercise(progression, style, in: MusicKey(rawValue: key + (progression.isMinor ? 15 : 0)), tempo: 80) else { continue }
            made += 1
            let all = style.left.isEmpty ? own.bass.map { (bar: $0.start / style.ticks, key: $0.key) } : basses(own.sheet, .all).map { (bar: $0.bar, key: $0.key) }
            let isWalking = (style.left.isEmpty ? style.bass : style.left) == "walk"
            let line = isWalking ? all.map(\.key) : Dictionary(grouping: all, by: \.bar).sorted { $0.key < $1.key }.map { style.id == "montuno" ? $0.value.last!.key : $0.value[0].key }, found = faults(line, most: 55)
            if !found.isEmpty { wrong.append("\(progression.id) in \(own.key.name): \(found)") }
        } }
        #expect(made > 0 && wrong.isEmpty, "\(wrong.count) of \(made): \(wrong.prefix(8))")
    }

    // MARK: What is right

    /// A progression by hand, its keys given chord by chord, in free tempo: the marks of the notes in the left hand, and what is said.
    private func played(_ progression: String, _ voicing: Voicing, _ key: Int, _ chords: [[Int]], _ more: (inout Settings) -> Void = { _ in }) throws -> (marks: [Mark?], info: [String], octaves: String?) {
        var settings = Settings()
        (settings.autoHarmony, settings.harmony.progressions, settings.harmony.voicings, settings.harmony.keys) = (false, [progression], [voicing], [MusicKey(rawValue: key)])
        more(&settings)
        let own = Sitting(.harmony, with: settings), reader = own.reader, passage = reader.passages[0]
        own.hand.due = .infinity
        own.hand.go(Clock.now + 1)
        for keys in chords {
            for key in keys { reader.key(key, true, Clock.now); reader.key(key, false, Clock.now + 0.1) }
            Clock.now += 0.5
            reader.advance(to: Clock.now)
        }
        let notes = passage.piece.notes.indices.filter { passage.piece.notes[$0].staff == 1 && passage.piece.notes[$0].key > 0 && passage.piece.notes[$0].end > passage.piece.notes[$0].start }.sorted { passage.piece.notes[$0].start < passage.piece.notes[$1].start }
        defer { reader.stop() }
        return (notes.prefix(chords.count).map { passage.marks[$0] }, passage.reasons.flatMap(\.info), passage.octaves)
    }

    /// "is the left hand's d supposed to be D2 or D3? i played d3, the app says D2, yet it was green." After E2 it is D2, and D3 would be a seventh; after E3 it is D3, and D2 would be more than an octave. What comes after the wrong one is right again: one mistake counts once.
    @Test(arguments: [([40, 38, 36], [true, true, true], nil), ([40, 50, 36], [true, false, true], "D3 is a seventh from the bass note before, E2. D2 is 2 half steps away"), ([52, 50, 48], [true, true, true], nil),
                      ([52, 38, 48], [true, false, true], "D2 is more than an octave from the bass note before, E3. D3 is 2 half steps away")] as [([Int], [Bool], String?)])
    func theUsersD(_ keys: [Int], _ isRight: [Bool], _ says: String?) throws {
        let own = try played("i-♭VII-♭VI-V", .root, 23, keys.map { [$0] })
        #expect(own.marks == isRight.map { $0 ? .right : .wrong }, "\(own)")
        #expect(own.info.first { $0.hasPrefix("The right note") } == says.map { "The right note, but " + $0 }, "\(own.info)")
    }

    /// On 25 keys from C3 the page says "Play it one octave higher than written": C4, G3, A3, F3 are right there, though C4 is higher than a bass goes elsewhere. C3 lies there as well; C5 is no bass note.
    @Test(arguments: [([60, 55, 57, 53], true), ([48, 55, 57, 53], true), ([72, 55, 57, 53], false)]) func onFewKeysItIsRightWhereThePageSaysSo(_ keys: [Int], _ isRight: Bool) throws {
        let own = try played("I-V-vi-IV", .root, 7, keys.map { [$0] }) { $0.keyCount = 25 }
        #expect(own.octaves == "Play it one octave higher than written")
        #expect(own.marks == [isRight ? .right : .wrong, .right, .right, .right], "\(own)")
    }

    /// From C3 to the G of the next chord.
    @Test(arguments: [(31, "G1 is more than an octave from the bass note before, C3. G2 is 5 half steps away"), (43, nil), (55, nil), (67, "too high for a bass note: G3 is the highest. G2 is right")] as [(Int, String?)])
    func aGAfterC3(_ key: Int, _ says: String?) throws {
        let own = try played("I-V-vi-IV", .root, 7, [[48], [key]])
        #expect(own.marks == [.right, says == nil ? .right : .wrong], "\(own)")
        #expect(own.info.first { $0.hasPrefix("The right note") } == says.map { "The right note, but " + $0 }, "\(own.info)")
    }

    /// The bass lies under the chord of the right hand.
    @Test func theBassIsTheLowestNote() throws {
        let own = try played("I-V-vi-IV", .close, 7, [[48, 40, 43, 36]])
        #expect(own.marks == [.wrong] && own.info.contains { $0.contains("the bass note is the lowest of all") }, "\(own)")
    }

    /// A chord from its root up: another of its notes at the bottom is no chord on its root. It may lie higher than a bass note alone.
    @Test(arguments: [([48, 52, 55], true), ([60, 64, 67], true), ([52, 55, 60], false)]) func aChordOnItsRoot(_ keys: [Int], _ isRight: Bool) throws {
        let own = try played("I-V-vi-IV", .position, 7, [keys])
        #expect(own.marks == [isRight ? .right : .wrong], "\(own)")
        #expect(own.info.contains { $0.contains("the bass note is the lowest of all. C3 E3 G3 is right") || $0.contains("the bass note is the lowest of all. C4 E4 G4 is right") } != isRight, "\(own.info)")
    }

    /// With the beat the same note is wrong, and the exercise loses one point for it.
    @Test func withTheBeat() throws {
        var settings = Settings()
        (settings.autoHarmony, settings.harmony.progressions, settings.harmony.voicings, settings.harmony.keys, settings.harmony.isFree) = (false, ["I-V-vi-IV"], [.root], [MusicKey(rawValue: 7)], false)
        let own = Sitting(.harmony, with: settings)
        // The first round is in free tempo and does not count.
        own.hand.change = { [unowned own] number, tick, _, hit in
            guard number == own.reader.passages.firstIndex(where: { !$0.isFree }), tick == Set(own.reader.passages[number].piece.notes.filter { $0.staff == 1 && $0.key > 0 }.map(\.start)).sorted()[1] else { return [hit] }
            return [Hit(key: 31, on: hit.on, off: hit.off, vel: hit.vel)]
        }
        _ = try own.report("% right")
        let passage = try #require(own.reader.passages.first { !$0.isFree })
        #expect(passage.score.points == Double(passage.score.count) - 1, "\(passage.score), \(passage.reasons.map(\.info))")
        #expect(passage.reasons.map(\.words) == [["over an octave from the bass note before"]] || passage.reasons.map(\.words) == [["a seventh from the bass note before"]], "\(passage.reasons.map(\.info))")
        own.reader.stop()
    }

    // MARK: What is said before the first note

    /// "how was i supposed to know that?": the line above the music names the place, and the button next to it shows it from C to G.
    @Test(arguments: LeadWay.allCases.filter { $0.basses != nil }.map { (Subject.leads, "\($0.rawValue):0") } + Voicing.allCases.filter { $0.basses != nil }.map { (.harmony, "I-V-vi-IV:\($0.rawValue):7") } + Style.all.filter { $0.basses != nil }.map { (.leads, "\($0.id):0") })
    func thePlaceIsSaid(_ subject: Subject, _ item: String) throws {
        let own = try #require(Guide.of(subject, item, Settings(), .init(shown: .symbols, waits: false, isCheckUp: false))), row = try #require(own.rows.first { $0.head == "Where the bass note lies" })
        let isChord = item.contains("position")
        #expect(own.task.contains(isChord ? "Stay near the chord before." : "Keep the bass note low, and near the one before."), "\(own.task)")
        #expect(row.text.contains(isChord ? "after C E G on C3 comes G B D on G2 or G3, not on G1 or G4" : "after C3 comes G2 or G3, not G1, G4 or G5"), "\(row.text)")
        #expect(!own.rows.contains { $0.text.contains("left hand’s note may lie in any octave") })
    }

    /// In a check-up it is said, too: it is what counts.
    @Test func inACheckUpToo() throws {
        let own = try #require(Guide.of(.leads, "bass:0", Settings(), .init(shown: .symbols, waits: false, isCheckUp: true)))
        #expect(own.rows.contains { $0.head == "Where the bass note lies" })
    }

    /// Where the left hand is free it is advice.
    @Test(arguments: LeadWay.allCases.filter(\.isFree)) func aFreeLeftHandIsTold(_ way: LeadWay) throws {
        let own = try #require(Guide.of(.leads, "\(way.rawValue):0", Settings(), .init(shown: .symbols, waits: false, isCheckUp: false)))
        #expect(own.rows.first { $0.head == "Where the bass note lies" }?.text.hasSuffix("Here this is advice and does not count; only the lowest note does.") == true)
    }

    /// Where the octave of the page counts, or the notes stand there, nothing else is said.
    @Test(arguments: [true, false]) func withTheNotesThereItIsTheWrittenOctave(_ isExact: Bool) throws {
        var settings = Settings()
        settings.exact = isExact
        let own = try #require(Guide.of(.leads, "bass:0", settings, .init(shown: isExact ? .symbols : .notes, waits: false, isCheckUp: false)))
        #expect(!own.rows.contains { $0.head == "Where the bass note lies" } && !own.task.contains("near the one before"))
    }
}
