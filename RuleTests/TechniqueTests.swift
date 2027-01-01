import Foundation
import Testing

/// Scales and exercises: what comes, in which order and how fast, and what is said of it. Each session begins with settings as the app keeps them.
@MainActor struct TechniqueTests {
    init() { begin() }

    /// What is chosen comes in the chosen keys and the order that is set, one key until it is learned: the next one does not stand on the page yet.
    @Test func oneKeyAtATime() throws {
        let own = try Sitting(.technique, #"{"autoTechnique":false,"technique":{"materials":["major","harmonic","dorian","M"],"keys":[4,10,25],"drill":{"figure":4}}}"#)
        #expect(own.settings.technique.exercises.map(\.drill.group) == ["major:run", "harmonic:run", "dorian:run", "M:run"])
        // A wrong key in the first one that is graded.
        own.hand.change = { number, tick, _, hit in number == 1 && tick == 960 ? [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] : [hit] }
        #expect(own.names == ["E♭ major scale"])
        let report = try own.report("% right")
        #expect(report.contains("% right · not clean at 60: bar 1 of 2: ") && report.contains(" played instead of "), "\(report)")
        #expect(!report.contains("100% right"))
        #expect(own.names == ["E♭ major scale"])
        // Its figures stand there for when the music rests.
        let figures = try #require(own.reader.figures)
        #expect(figures.contains("time ± ") && figures.contains(" ms apart"))
        own.reader.pause()
        #expect(own.reader.phase == .paused)
        own.reader.resume(); own.hand.again()
        #expect(try own.report("% right").contains("100% right"))
        #expect(try #require(own.reader.accuracy) > 0.7)
    }

    /// Triads from the symbol alone, in two parts, the left hand a position behind, by tritones: C until it is learned, then G flat.
    @Test func triadsByTritones() throws {
        let own = try Sitting(.technique, by: #""materials":["M"],"tempo":60,"forms":["Outer notes, then the middle"],"keys":[7,1],"order":"Tritones","page":"The chord symbol or name","drill":{"octaves":1,"figure":2,"motion":"Left hand one position behind"}"#)
        #expect(own.names == ["C, outer notes, then the middle"])
        // Nothing of it stands there but the first notes.
        #expect(try #require(own.reader.passages.first { !$0.isPractice }).secret.isEmpty == false)
        #expect(try own.report("% right").hasPrefix("C major triad, outer notes, then the middle: 100% right"))
        try own.until { $0.names.last == "G♭, outer notes, then the middle" }
        #expect(Speeds.shared.climbs.values.filter(\.isLearned).map(\.key) == [7])
    }

    /// One form after the other, each until it is learned.
    @Test func formsOneAfterTheOther() throws {
        let own = try Sitting(.technique, by: #""materials":["M"],"tempo":60,"forms":["Broken against the direction","Without the middle note"],"keys":[8],"drill":{"octaves":1,"figure":2,"lengths":"Two short, one long"}"#)
        #expect(own.names == ["G major triad, without the middle note"])
        #expect(try own.report("% right").hasPrefix("G major triad, without the middle note: 100% right"))
        #expect(try own.report("against the direction").hasPrefix("G major triad, broken against the direction: 100% right"))
        #expect(own.names == ["G major triad, without the middle note", "G major triad, broken against the direction"])
    }

    /// The octave is struck on each beat while the notes inside it are held.
    @Test func octavesWithHeldNotesInside() throws {
        let own = try Sitting(.technique, by: #""materials":["major"],"tempo":60,"forms":["Octaves with held notes inside"],"keys":[7],"drill":{"figure":2}"#), name = "C major in octaves with held notes inside"
        #expect(own.names == [name])
        #expect(try own.report("% right").hasPrefix("\(name): 100% right"))
    }

    @Test func blockChordsKeyAfterKey() throws {
        let own = try Sitting(.technique, by: #""materials":["M"],"tempo":60,"forms":["Block chords"],"keys":[7,8],"drill":{"octaves":1,"figure":1}"#)
        #expect(try own.report("% right").hasPrefix("C major triad, block chords: 100% right"))
        try own.until { $0.names.last == "G major triad, block chords" }
        #expect(own.names == ["C major triad, block chords", "G major triad, block chords"])
    }

    struct Case: Sendable, CustomTestStringConvertible { let testDescription: String, technique: String, reports: [String] }

    /// Leaps: note to note, whole chords, mixed, a triad found from off the keys; one after the other, in the keys that are chosen.
    @Test(arguments: [
        Case(testDescription: "in two keys", technique: #""leaps":["1-1","4-4"],"reaches":[24],"keys":[1,9],"drill":{"figure":1}"#,
             reports: ["G♭ major: leaps, note to note, up to two octaves", "D major: leaps, note to note, up to two octaves", "G♭ major: leaps, whole chord to whole chord, up to two octaves", "D major: leaps, whole chord to whole chord, up to two octaves"]),
        Case(testDescription: "note by note", technique: #""leaps":["all"],"reaches":[24],"keys":[7,8],"oneByOne":true,"drill":{"figure":1}"#, reports: ["C major: leaps, notes and chords mixed, up to two octaves", "G major: leaps, notes and chords mixed, up to two octaves"]),
        Case(testDescription: "one hand after the other", technique: #""leaps":["f3","1-3"],"reaches":[12],"keys":[7],"drill":{"figure":1,"leap":{"kind":"1-1","reach":12,"isApart":true}}"#,
             reports: ["C major: leaps, note to triad, and back, up to an octave", "C major: find a triad from off the keys"]),
    ]) func leaps(_ own: Case) throws {
        let session = try Sitting(.technique, by: #""materials":["major"],"forms":["Leaps, without a look at the keys"],"tempo":60,"# + own.technique)
        for name in own.reports { #expect(try session.report("\(name)").hasPrefix("\(name): 100% right")) }
        #expect(session.names == own.reports)
    }

    /// The next note of a leap shows when the one before it was struck.
    @Test func leapsNoteByNote() throws {
        let own = try Sitting(.technique, by: #""materials":["major"],"forms":["Leaps, without a look at the keys"],"tempo":60,"leaps":["1-1"],"reaches":[12],"keys":[7],"oneByOne":true,"drill":{"figure":1}"#)
        #expect(own.reader.passages.allSatisfy { $0.isStepwise })
    }

    @Test func leapsByThemselves() throws {
        let own = try Sitting(.technique, #"{"autoTechnique":true,"technique":{"chosen":true,"materials":["major"],"forms":["Leaps, without a look at the keys"],"leaps":["1-1"],"reaches":[4],"keys":[7,8,9]}}"#)
        #expect(try own.report("% right").hasPrefix("C major: leaps, note to note, up to a third: 100% right"))
    }

    /// Double notes, trills, a held note, swing, and patterns of the left hand, the right hand louder and the pedal down: each named, and right as written.
    @Test(arguments: [
        ("major", "Thirds", #""figure":1,"loudness":"Right hand louder""#, "C major scale in thirds"),
        ("major", "Trills", #""figure":4,"hands":0"#, "C major, trills"),
        ("major", "One note held", #""figure":2,"motion":"Contrary""#, "C major, one note held"),
        ("major", "Scale or arpeggio", #""figure":2,"swing":67,"motion":"Left hand plays ii–V–I""#, "C major scale"),
        ("cadence", "Alberti bass", #""figure":4"#, "C major: I–IV–V7–I, alberti bass"),
        ("blues", "Walking bass", #""figure":2"#, "C major: 12-bar blues, walking bass"),
        ("sixthDiminished", "Locked hands", #""figure":1"#, "C major sixth-diminished, locked hands")
    ]) func forms(_ material: String, _ form: String, _ drill: String, _ title: String) throws {
        let own = try Sitting(.technique, #"{"autoTechnique":false,"push":{"firstTempo":120},"gap":2,"gapSame":2,"technique":{"materials":["\#(material)"],"forms":["\#(form)"],"tempo":120,"drill":{\#(drill),"octaves":1}}}"#)
        own.sings()
        #expect(own.names == [title])
        #expect(try own.report("% right").hasPrefix("\(title): 100% right"))
    }

    /// A finger pattern of one's own, as it is typed.
    @Test func ownPattern() throws {
        #expect(Pattern.named("p1325")?.name == "1 3 2 5")
        #expect(Pattern.named("p1") == nil && Pattern.named("p10") == nil)
        let own = try Sitting(.technique, #"{"autoTechnique":false,"push":{"firstTempo":120},"gap":2,"gapSame":2,"technique":{"materials":["major"],"forms":["Finger patterns"],"patterns":["p1325"],"tempo":90}}"#)
        #expect(own.names == ["C major, 1 3 2 5"])
        #expect(try own.report("% right").hasPrefix("C major, 1 3 2 5: 100% right"))
        let notes = own.reader.passages[0].piece.notes.filter { $0.staff == 0 && $0.key > 0 }.sorted { $0.start < $1.start }.prefix(4).map(\.key)
        #expect(notes.map { $0 - notes[0] } == [0, 4, 2, 7])
    }
}

/// The round before each exercise, and the speed: up while it is clean, back where it is not, today and on another day.
@MainActor struct PushTests {
    init() { begin() }

    /// The easiest first, one exercise in one key, and faster while it is clean, by 20 to its end at 120; then the next one.
    @Test func easiestFirstThenFaster() throws {
        let own = Sitting(.technique, with: .byGroups)
        #expect(own.names == ["C major, five fingers in one place"])
        func isFirst(_ passage: Passage) -> Bool { passage.caption?.hasPrefix("C major, five fingers in one place") == true }
        try own.until { !isFirst($0.reader.passages[$0.reader.playing]) }
        #expect(own.reader.accuracy == 1)
        #expect(own.reader.passages.filter { !$0.isPractice && isFirst($0) }.map(\.tempo) == [60, 80, 100, 120])
    }

    /// Five fingers in one place lead to the scale: in every kind of key they stand before it, however often the scale is found in music.
    @Test(arguments: ["major", "harmonic"]) func fiveFingersBeforeTheScale(_ material: String) throws {
        let order = Course(.technique, .byGroups, scratch.appending(path: UUID().uuidString)).exercises(in: "Scales").map(\.group)
        #expect(try #require(order.firstIndex(of: "\(material):five")) < #require(order.firstIndex(of: "\(material):run")), "\(order.prefix(6))")
    }

    /// A round in free tempo stays until it is said to be done, whatever is played or not; an exercise that is skipped gives its place to another one.
    @Test func doneAndSkip() throws {
        let own = try Sitting(.technique, #"{"waitForPedal":false}"#), reader = own.reader
        func name() -> String { reader.passages[reader.playing].caption?.components(separatedBy: "\n")[0] ?? "" }
        own.hand.change = { _, _, _, _ in [] }
        own.hand.ends = false
        own.hand.go(Clock.now + 60)
        #expect(reader.playing == 0 && reader.asksDone)
        reader.done()
        own.hand.go(Clock.now + 2)
        #expect(reader.report?.hasPrefix("Free tempo: ") == true && !reader.asksDone, "\(reader.report ?? "nothing")")
        let first = name()
        reader.skip()
        own.hand.skipped()
        own.hand.go(Clock.now + 20) { reader.asksDone }
        #expect(reader.asksDone && name() != first && !name().isEmpty, "\(first), then \(name())")
        reader.stop()
    }

    /// A new exercise: a round in free tempo that is not graded, then the first tempo.
    @Test(arguments: [Subject.technique, .rhythm, .harmony]) func practiceRoundFirst(_ subject: Subject) throws {
        let own = try Sitting(subject, #"{"waitForPedal":false,"harmony":{"isFree":false}}"#), first = own.reader.passages[0], next = own.reader.passages[1]
        #expect(first.isPractice && first.isFree)
        #expect(!next.isPractice && next.tempo == 60 && next.piece.notes.map(\.key) == first.piece.notes.map(\.key))
        #expect(try own.report("").hasPrefix("Free tempo: "))
        #expect(own.reader.accuracy == nil && first.score.count == 0)
        let graded = try own.report("")
        #expect(graded.contains("100% right") && graded.contains("clean at 60"))
        #expect(own.reader.accuracy == 1)
    }

    /// Whenever an exercise begins: taken up again on the same day, on the next one and a week later, by itself and by hand. Then the same notes are graded.
    @Test(arguments: [(Subject.technique, "{}"), (.rhythm, "{}"), (.harmony, #"{"harmony":{"isFree":false}}"#), (.technique, #"{"autoTechnique":false}"#), (.rhythm, #"{"autoRhythm":false}"#), (.harmony, #"{"autoHarmony":false,"harmony":{"isFree":false}}"#)])
    func practiceRoundOnEachDay(_ subject: Subject, _ saved: String) throws {
        let settings = try Settings(saved: Data(saved.utf8)), folder = scratch.appending(path: UUID().uuidString)
        for day in [1, 1, 2, 9] {
            let (reader, _, _, hand) = session(subject, settings, in: folder)
            Speeds.shared.today = { day }; reader.course.today = { day }
            reader.start(settings, waiting: false)
            // In the key of the day staccato follows legato: short as a hand plays it.
            hand.change = { number, tick, _, hit in isShort(reader.passages[number], hit.key, tick) ? [Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2)] : [hit] }
            let first = try #require(reader.passages.first), next = reader.passages[1]
            #expect(first.isPractice && first.isFree && !next.isPractice && !next.isFree, "day \(day)")
            #expect(next.piece.notes.map(\.key) == first.piece.notes.map(\.key) && next.piece.notes.map(\.start) == first.piece.notes.map(\.start))
            hand.go(Clock.now + 200) { reader.answered > 2 }
            #expect(reader.accuracy == 1, "day \(day)")
            reader.stop()
        }
    }

    /// The round before each exercise is set for each training by itself; the first tempo is that of all.
    @Test func practiceRoundOfEachTraining() throws {
        let saved = #"{"waitForPedal":false,"harmony":{"practice":"Off","isFree":false},"push":{"firstTempo":65}}"#
        let harmony = try Sitting(.harmony, saved), technique = try Sitting(.technique, saved)
        #expect(harmony.reader.passages.allSatisfy { !$0.isPractice } && harmony.reader.passages[0].tempo == 65)
        #expect(technique.reader.passages[0].isPractice && technique.reader.passages[1].tempo == 65)
        #expect(Settings()[practice: .harmony] == .free && Settings().push.firstTempo == 60)
    }

    /// Sixteenths at 140, pushed: uneven ones are named; four rounds in free tempo follow, then two thirds of the tempo. From there it goes on by 10, and after the next mistake by 5, up to the last tempo below it; then the exercise rests until tomorrow.
    @Test func unevenThenEven() throws {
        let own = try Sitting(.technique, push: "{}", keys: "7", tempo: 140)
        own.isUneven = true
        let first = try own.report("% right")
        #expect(first.contains("not clean at 140: bar 1 of ") && first.hasSuffix(" · 4 in free tempo, then 93"), "\(first)")
        #expect(first.contains("2nd of 4 late") && first.contains("3rd of 4 early"))
        // The third of each four and the second of them are marked, the others not.
        let graded = own.reader.passages[1], marks = Dictionary(grouping: graded.piece.notes.indices.filter { graded.piece.notes[$0].key > 0 && graded.piece.notes[$0].start < 3840 }) { graded.piece.notes[$0].start / 120 % 4 }
        #expect(marks[1, default: []].contains { graded.marks[$0] == .off } && marks[2, default: []].contains { graded.marks[$0] == .off })
        own.isUneven = false
        #expect(try own.report("% right").contains("clean at 93, now 103"))
        own.isUneven = true
        #expect(try own.report("% right").contains("in free tempo, then "))
        own.isUneven = false
        #expect(try own.report("% right").contains("clean at 93, now 98"))
        #expect(try own.report("% right").contains("clean at 98: rests until tomorrow"))
        #expect(own.reader.passages.filter(\.isFree).count == 1 + 4 + 4)
        // Nothing is left for today: the button to start is off, and no session begins.
        own.hand.go(Clock.now + 60) { own.reader.phase == .stopped }
        #expect(own.reader.phase == .stopped)
        #expect(own.settings.technique.exercises.allSatisfy { $0.climb(own.settings.technique, own.settings.push) == nil })
        own.reader.start(own.settings, waiting: false)
        #expect(own.reader.phase == .stopped)
        #expect(try #require(Speeds.shared.best["major:run:2o4:7"]).tempo == 98)
    }

    /// The day after it begins at 60 % of the limit, and climbs in the large steps again, whatever was clean before.
    @Test func theDayAfter() throws {
        UserDefaults.standard.set(Data(#"{"major:run:2o4:7":{"tempo":111,"limit":120,"isOver":true,"day":\#(Date.days(since: 2026) - 1)}}"#.utf8), forKey: "lastSpeeds")
        Speeds.shared = Speeds()
        let own = try Sitting(.technique, push: "{}", keys: "7", tempo: 140)
        #expect(try own.report("% right").contains("clean at 72, now 92"))
        #expect(try own.report("% right").contains("clean at 92, now 112"))
        #expect(try own.report("% right").contains("clean at 112, now 132"))
        own.isUneven = true
        #expect(try own.report("% right").contains("in free tempo, then "))
        // The tenth note of each hand was far too loud.
        let figures = try #require(own.reader.figures)
        #expect(figures.contains(" too loud") && figures.contains("time ± "), "\(figures)")
    }

    /// Two keys, one after the other: the first one to its limit, back to what was clean and up to just below it, and only then the second one.
    @Test func keyAfterKeyToItsLimit() throws {
        let own = try Sitting(.technique, push: "{}", keys: "8,9", tempo: 100)
        #expect(try own.report("% right").contains("clean at 100, now 120"))
        own.isUneven = true
        #expect(try own.report("% right").contains("not clean at 120"))
        own.isUneven = false
        #expect(try own.report("% right").contains("clean at 100, now 110"))
        #expect(own.names.count == 1)
        let first = own.names[0]
        #expect(try own.report("% right").contains("rests until tomorrow"))
        let second = try own.report("% right")
        #expect(second.hasPrefix(first == "D major scale" ? "G major scale: 100% right" : "D major scale: 100% right") && second.contains("clean at 100, now 120"))
    }
}

/// Loud and soft.
@MainActor struct LoudnessTests {
    init() { begin() }

    /// Growing and fading over each exercise: as loud as it is asked for it is right; all alike it is not louder at the crescendo.
    @Test func growingThenFading() throws {
        let own = try Sitting(.technique, shaded: #""technique":{"materials":["major"],"forms":["Scale or arpeggio"],"tempo":120,"keys":[7],"times":9,"drill":{"figure":4,"octaves":2,"loudness":"Growing, then fading","softest":1,"loudest":6}}"#)
        #expect(own.reader.passages.filter { !$0.isFree }.allSatisfy { $0.shade?.name == "from pp to ff and back" })
        own.shades()
        #expect(try own.report("% right").contains("dynamics 2 of 2"))
        own.hand.change = { _, _, _, hit in [Hit(key: hit.key, on: hit.on, off: hit.off, vel: 64)] }
        // What is struck half a second ahead belongs to the exercise that was played so far.
        #expect(try own.report("% right").contains("not louder at the crescendo"))
    }

    /// Another loudness with each exercise, and it is told of.
    @Test func anotherLoudnessEachTime() throws {
        let own = try Sitting(.technique, shaded: #""technique":{"materials":["major"],"forms":["Scale or arpeggio"],"tempo":120,"times":1,"changes":true,"drill":{"figure":4,"octaves":2}}"#)
        own.shades()
        #expect(try own.report("% right").contains("dynamics "))
        func shades() -> [[String?]] { own.reader.passages.filter { !$0.isFree }.reduce(into: [(key: MusicKey, all: [String?])]()) { if $0.last?.key == $1.piece.key { $0[$0.count - 1].all.append($1.shade?.id) } else { $0.append(($1.piece.key, [$1.shade?.id])) } }.map(\.all) }
        try own.until(2000) { _ in shades().count == 3 }
        // The same one while the speed goes up, another one in the next key.
        #expect(shades().allSatisfy { Set($0).count == 1 && $0[0] != nil } && Set(shades().map { $0[0] }).count == 3, "\(shades())")
    }

    /// What a piece of four bars asks for at its beginning, in its third bar and at its end, with these signs in the third bar; `shade`: the loudness that is set for it.
    private func asked(_ marks: [Sheet.Sign], _ shade: Shade?) -> [Int?] {
        let music = music(marks, shade)
        return [0, 3840, 7200].map { Expression.asked(music.signs, ticks: music.ticks)(0, $0).map { Int($0.rounded()) } }
    }
    private func music(_ marks: [Sheet.Sign], _ shade: Shade?) -> Piece {
        let work = Scores.piece(Scores.fourBars) { $0.sheet.bars[2].signs = marks }
        var settings = Settings()
        settings.playing.shade = shade
        let own = Sitting(.passages, with: settings, .init(id: work.id, bars: 0..<4, tempo: 60)), music = own.reader.passages[0].piece
        own.reader.stop()
        return music
    }
    private static let loud = [Sheet.Sign(name: "ff", staff: 0, tick: 0)]

    /// A loudness that is set for a piece takes the place of its own signs: it is as loud as if it had none.
    @Test func aLoudnessInPlaceOfThePiecesOwn() throws {
        let growing = Shade(shape: .growing, low: 2, high: 6), own = asked(Self.loud, growing), levels = try #require(own.count == 3 ? own.compactMap(\.self) : nil)
        #expect(own == asked([], growing))
        #expect(levels.count == 3 && levels == levels.sorted() && Set(levels).count == 3)
    }

    /// Its own signs do not stand on the page either: the "ff" of the third bar is gone.
    @Test(arguments: [(nil, 1), (Shade(shape: .growing, low: 2, high: 4), 0)] as [(Shade?, Int)]) func itsOwnSignsAreNotOnThePage(_ shade: Shade?, _ count: Int) {
        #expect(music(Self.loud, shade).lines.flatMap(\.glyphs).count { $0.code == 0xE52F } == count)
    }

    /// Without one the signs of the piece stay, and one without signs asks for nothing.
    @Test func theSignsOfThePieceStay() {
        #expect(asked(Self.loud, nil)[1] != nil && asked([], nil) == [nil, nil, nil])
    }

    /// How loud new music is to be played is chosen by what it has: what went wrong last comes with the first music that it suits. A player who does what is asked lets nothing else go wrong before that.
    @Test(arguments: [Shade(low: 2), Shade(shape: .growing, beats: 4)]) func whatWentWrongLastComesWithTheFirstMusicItSuits(_ shade: Shade) throws {
        let own = try reading(afterFailing: shade)
        defer { own.reader.stop() }
        func suits(_ own: Passage) -> Bool { own.shade != nil && shade.fits(own.piece.ticks, notesPerBeat: own.piece.density, hands: 1, chords: own.piece.hasChords) }
        try own.until(2000) { $0.reader.passages.contains(where: suits) }
        #expect(own.reader.passages.first(where: suits)?.shade == shade, "\(own.reader.passages.map { ($0.caption, $0.shade?.name, suits($0)) })")
    }
    /// The right hand louder than the left one is nothing for music with one hand, whenever it went wrong.
    @Test func nothingForTwoHandsWhereOnePlays() throws {
        let shade = Shade(shape: .right), own = try reading(afterFailing: shade)
        defer { own.reader.stop() }
        try own.until { $0.reader.playing == 6 }
        let found = own.reader.passages.compactMap(\.shade)
        #expect(!found.isEmpty && !found.contains(shade), "\(found.map(\.name))")
    }
    /// Sight reading for the right hand alone, where each piece without signs gets a loudness and this one went wrong last.
    private func reading(afterFailing shade: Shade) throws -> Sitting {
        Kept.set([shade.id: Shades.Mark()], "shades")
        Shades.shared = Shades()
        let own = try Sitting(.keys, shaded: #""autoKeys":false,"once":true,"options":{"dynamics":"Counts","shaded":100,"hands":0}"#)
        own.shades()
        return own
    }
    /// Forte and piano every two beats: while reading it would come too quickly, however much is played in that time.
    @Test func noQuickChangeWhileReading() throws {
        let shade = Shade(shape: .echo, beats: 2)
        Kept.set([shade.id: Shades.Mark()], "shades")
        Shades.shared = Shades()
        let own = try Sitting(.keys, #"{"autoKeys":false,"once":true,"gap":1,"gapSame":1,"options":{"dynamics":"Counts","shaded":100,"hands":0}}"#)
        defer { own.reader.stop() }
        try own.until { $0.reader.playing == 12 }
        let all = own.reader.passages.map(\.piece)
        try #require(all.contains { shade.fits($0.ticks, notesPerBeat: $0.density, hands: 1, chords: $0.hasChords) }, "\(all.map { ($0.ticks / 480, $0.density) })")
        #expect(!own.reader.passages.contains { $0.shade == shade }, "\(own.reader.passages.compactMap { $0.shade?.name })")
    }
    /// An exercise of Technique may change its loudness within two beats.
    @Test func aQuickChangeInTechnique() throws {
        let shade = Shade(shape: .arch, beats: 2)
        Kept.set([shade.id: Shades.Mark()], "shades")
        Shades.shared = Shades()
        let own = try Sitting(.technique, shaded: #""technique":{"materials":["major"],"forms":["Scale or arpeggio"],"tempo":120,"times":1,"changes":true,"drill":{"figure":4,"octaves":2}},"options":{"dynamics":"Counts","shaded":100}"#)
        #expect(own.reader.passages.last { !$0.isFree }?.shade == shade)
        own.reader.stop()
    }

    /// Music without a sign for loud and soft gets some from the app, and they count.
    @Test func signsWhereTheMusicHasNone() throws {
        let own = try Sitting(.keys, shaded: #""autoKeys":false,"technique":{"dynamics":"Shown"},"options":{"dynamics":"Counts","shaded":100}"#)
        own.shades()
        #expect(own.reader.passages.allSatisfy { !$0.piece.signs.isEmpty })
        let report = try own.report("dynamics ")
        #expect(!report.contains(" too loud") && !report.contains(" too soft"))
    }

    // MARK: Leaps on the page

    struct Leaps: Sendable, CustomTestStringConvertible {
        let testDescription: String, group: String, right: [String], left: [String]
    }
    nonisolated static let leaps = [
        Leaps(testDescription: "one hand after the other", group: "major:leap.1-1.12.a", right: ["nnnn", "nnnn", "", ""], left: ["", "", "nnnn", "nnnn"]),
        Leaps(testDescription: "from off the keys, one hand after the other", group: "major:leap.f1.0.a", right: ["n-n-", "n-n-", "", ""], left: ["", "", "n-n-", "n-n-"]),
        Leaps(testDescription: "both hands at once", group: "major:leap.1-1.12.t", right: ["nnnn", "nnnn", "nnnn", "nnnn"], left: ["nnnn", "nnnn", "nnnn", "nnnn"]),
    ]

    /// While one hand leaps the bars of the other are empty, and not four rests each. By its bars: n is a note, - a rest beside notes.
    @Test(arguments: leaps) func theHandThatWaitsHasEmptyBars(_ own: Leaps) throws {
        let sheet = Drill(own.group, speed: 60, hand: nil, variation: nil).sheet(in: MusicKey(rawValue: 7))
        func bars(_ hand: Int) -> [String] { sheet.bars.map { $0.voices[hand].events.filter { $0.length.type != 0 }.map { $0.pitches.isEmpty ? "-" : "n" }.joined() } }
        #expect(bars(0) == own.right)
        #expect(bars(1) == own.left)
    }
}

/// Studies out of books.
@MainActor struct StudyTests {
    init() { begin() }

    static let hasStudies = Bundle.main.url(forResource: "Studies", withExtension: "pieces") != nil

    /// Each is found by its title, opened, and played in free tempo: what is said of it is no share of right notes.
    @Test(.enabled(if: hasStudies, "this copy of the app has none"), arguments: ["51 Exercises, No. 24a", "Technical Exercises S. 146, No. 1 (C major, held notes, one finger repeats)", "L'arabesque, Op. 100 No. 2, 25 Easy Studies"])
    func studyInFreeTempo(_ title: String) throws {
        let shelf = try #require(Pieces.shared.shelves.first { $0.id == "Studies" }), entry = try #require(shelf.entries.first { $0.title == title })
        #expect(shelf.headings.contains("Hermann Berens"))
        let work = try Pieces.shared.open(entry, of: shelf)
        #expect(work.sheet.title == title && Pieces.shared[work.id] != nil)
        let own = Sitting(.passages, with: Settings(), .init(id: work.id, bars: 0..<work.sheet.bars.count, tempo: 60, isFree: true))
        #expect(own.reader.isFree)
        #expect(try own.report("Free tempo · ").hasPrefix("Free tempo · "))
        #expect(own.reader.accuracy == nil)
    }
}

/// A session with the settings as the app keeps them, a hand that plays what is written, and what was said.
@MainActor final class Sitting {
    let settings: Settings, reader: SightReader, player: Player, hand: Hand
    /// Of four notes the second one late and the third one early, and the tenth note far too loud.
    var isUneven = false
    private var answered = 0

    init(_ subject: Subject, with settings: Settings, _ part: SightReader.Part? = nil) {
        self.settings = settings
        (reader, player, _, hand) = session(subject, settings)
        reader.start(settings, waiting: false, part: part)
        hand.change = { [unowned self] number, tick, key, hit in isUneven ? [uneven(number, tick, hit)] : [hit] }
    }
    convenience init(_ subject: Subject, _ saved: String) throws { try self.init(subject, with: Settings(saved: Data(saved.utf8))) }

    /// By hand, four beats between two exercises.
    convenience init(_ subject: Subject, by technique: String) throws { try self.init(subject, #"{"autoTechnique":false,"gap":4,"gapSame":4,"technique":{\#(technique)}}"#) }
    /// With eight levels from ppp to fff, and one round before the first that counts.
    convenience init(_ subject: Subject, shaded: String) throws {
        try self.init(subject, #"{"autoTechnique":false,"gap":4,"gapSame":4,"levels":[22,32,44,56,68,82,96,110],"push":{"firstTempo":60,"freeRounds":1,"begins":60},\#(shaded)}"#)
    }
    convenience init(_ subject: Subject, push: String, keys: String, tempo: Int) throws {
        try self.init(subject, #"{"autoTechnique":false,"gap":4,"gapSame":4,"push":\#(push),"technique":{"materials":["major"],"forms":["Scale or arpeggio"],"tempo":\#(tempo),"pushes":true,"keys":[\#(keys)],"drill":{"figure":4,"octaves":2}}}"#)
    }

    private func uneven(_ number: Int, _ tick: Int, _ hit: Hit) -> Hit {
        let own = reader.passages[number], place = Set(own.piece.notes.filter { $0.key > 0 }.map(\.start)).sorted().firstIndex(of: tick)!, off = [0, 0.016, -0.014, 0][place % 4]
        return Hit(key: hit.key, on: hit.on + off, off: hit.off, vel: place == 9 ? 122 : 80)
    }

    /// The right hand louder than the left, and the right pedal down through each exercise.
    func sings() {
        hand.change = { [unowned self] number, tick, key, hit in
            let own = reader.passages[number], staff = own.piece.notes.first { $0.key + own.shift == key && $0.start == tick }?.staff ?? 0
            if number == reader.playing { reader.pedal(true, Clock.now) }
            return [Hit(key: key, on: hit.on, off: hit.off, vel: staff == 0 ? 96 : 64)]
        }
    }

    /// Repeated and short notes are let go in time, as a hand does it.
    func letsGo() {
        hand.change = { [unowned self] number, tick, _, hit in isShort(reader.passages[number], hit.key, tick) ? [Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2)] : [hit] }
    }

    /// As loud as the signs ask for.
    func shades() {
        hand.change = { [unowned self] number, tick, key, hit in
            let own = reader.passages[number], staff = own.piece.notes.first { $0.key + own.shift == key && $0.start == tick }?.staff ?? 0
            return [Hit(key: key, on: hit.on, off: hit.off, vel: Expression.asked(own.piece.signs, ticks: own.piece.ticks)(staff, tick).map { Int($0.rounded()) } ?? 64)]
        }
    }

    /// The names of the exercises that have stood on the page, each once.
    var names: [String] { reader.passages.compactMap { $0.caption?.components(separatedBy: "\n")[0] }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }

    /// The next thing that is said of an exercise, with this in it.
    func report(_ part: String, _ seconds: Double = 600, _ place: SourceLocation = #_sourceLocation) throws -> String {
        var found: String?
        hand.go(Clock.now + seconds) {
            guard reader.answered > answered || reader.phase == .stopped else { return false }
            answered = reader.answered
            if let own = reader.report, part.isEmpty || own.contains(part) { found = own }
            return found != nil || reader.phase == .stopped
        }
        return try #require(found, "not said: \(part); last: \(reader.report ?? "nothing")", sourceLocation: place)
    }

    func until(_ seconds: Double = 600, _ place: SourceLocation = #_sourceLocation, _ isSo: (Sitting) -> Bool) throws {
        hand.go(Clock.now + seconds) { isSo(self) }
        try #require(isSo(self), sourceLocation: place)
    }
}
