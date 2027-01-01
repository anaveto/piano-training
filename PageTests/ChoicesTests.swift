import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// What the player chooses on a page: a number that is typed, an exercise once more or left out, a training that is skipped, and what is played though it rests today.
@MainActor @Suite(.serialized) struct ChoicesTests {
    private let sign = "Press the play button in the top right (or the middle pedal) to start. Press it again to pause."

    init() { Drawn.step("silent") }

    // MARK: Before the start

    /// A tap on the number above a spinner opens a field for it. What is out of its range is refused, and with nothing typed the number stays.
    @Test func aTypedNumber() async throws {
        let app = try await Visit(#"{"autoTransposing":false}"#)
        func open(_ tempo: Int) async throws {
            let row = "\(tempo) quarter notes a minute, Tempo"
            try await app.scroll(to: row)
            try await app.tap(row)
            try await app.see("From 20 to 240")
        }
        func close() async throws {
            try await app.touch(CGPoint(x: 20, y: 400))
            try await app.wait(5, "the field stays") { !app.says(" 20 to 240") }
        }
        try await app.tap("Transposing at sight")
        try await open(60)
        try await app.write("61", in: "Tempo")
        try await app.tap("Done")
        try await app.wait(5, "61 is not taken") { Store.shared.settings.transposing.tempo == 61 }
        try await open(61)
        try await app.write("900", in: "Tempo")
        try await app.see("Only from 20 to 240")
        #expect(app.one("Done", .button)?.traits.contains(.notEnabled) == true)
        try await close()
        #expect(Store.shared.settings.transposing.tempo == 61)
        try await open(61)
        try await close()
        #expect(Store.shared.settings.transposing.tempo == 61)
        try await app.jump("61 quarter notes a minute, Tempo", up: true)
        #expect(Store.shared.settings.transposing.tempo == 71)
        try await app.close()
    }

    /// In real pieces the other hand has its own notes: there the beat is no choice for it.
    @Test(arguments: [("Any key", true), ("In real pieces", false)]) func theBeatInTheOtherHand(_ on: String, _ isThere: Bool) async throws {
        let app = try await Visit(#"{"autoRhythm":false,"rhythm":{"on":"\#(on)"}}"#)
        try await app.tap("Rhythm")
        try await app.scroll(to: "Hands", .button, begins: true)
        let row = try #require(app.one("Hands", .button, begins: true)).frame
        let menu = try #require(app.drawn.views(UIButton.self).map { $0.convert($0.bounds, to: app.drawn.window) }.first { row.contains(CGPoint(x: $0.midX, y: $0.midY)) })
        try await app.touch(CGPoint(x: menu.midX, y: menu.midY))
        try await app.see("Left")
        #expect((app.one("Right, beat in the left") != nil) == isThere)
        try await app.tap("Left", [])
        #expect(Store.shared.settings.rhythm.hands == .left)
        try await app.close()
    }

    /// A style shows its composers after a tap on its row.
    @Test(.enabled(if: !Library.shared.works.isEmpty, "this copy of the app has no pieces")) func theComposersOfAStyle() async throws {
        let style = try #require(Library.shared.works.map(\.style).min()), composer = try #require(Library.shared.works.filter { $0.style == style }.map(\.composer).min())
        let app = try await Visit(#"{"autoKeys":false}"#)
        func row() -> ElementSnapshot? { app.all.first { $0.label == style && ["collapsed", "expanded"].contains($0.value) } }
        try await app.tap("Sight reading")
        try await app.scroll(to: "What to read", .button, begins: true)
        try await app.tap("What to read", begins: true)
        try await app.scroll(to: "Only \(style)", .button)
        #expect(row()?.value == "collapsed" && !app.everything.contains { $0.label == "Only \(composer)" })
        let frame = try #require(row()).frame
        try await app.touch(CGPoint(x: frame.midX, y: frame.midY))
        try await app.wait(5, "the style does not open") { row()?.value == "expanded" }
        #expect(app.everything.contains { $0.label == "Only \(composer)" })
        try await app.close()
    }

    /// Each row of a first page that leads to a page of its own opens it, and the way back leads to where the row stands.
    @Test(arguments: [("Lead sheets", "Tunes", "Tunes"), ("Sight reading", "What to read", "What to read"), ("Learn a piece", "Options while playing", "Options"), ("Repertoire", "What is this piece?", "What is this piece?"), ("Repertoire", "Most listed pieces", "Most listed pieces")]
        .filter { row in row.0 == "Repertoire" ? PieceList.isThere && PieceSearch.isThere : row.0 != "Lead sheets" || LeadBook.isThere })
    func aRowOpensItsPage(_ training: String, _ row: String, _ title: String) async throws {
        // The options stand there once there is a piece to play.
        let piece = training == "Learn a piece" ? Made.piece(4) : nil
        defer { if let piece { Pieces.shared.delete(piece.id) } }
        let app = try await Visit()
        try await app.tap(training)
        try await app.scroll(to: row, .button, begins: true)
        try await app.tap(row, begins: true)
        try await app.wait(5, "\(row) opens nothing") { app.bar == title }
        try await app.back()
        try await app.wait(5, "no way back to \(training)") { app.bar == training }
        try await app.close()
    }

    /// What had its turn today says so and cannot be started, but "Play it anyway" begins it; afterwards it rests as before.
    @Test func whatRestsIsPlayedAnyway() async throws {
        Kept.set(["major:run:2o4:7": Speeds.Last(tempo: 111, day: Date.days(since: 2026), isOver: true, limit: 120)], "lastSpeeds")
        Speeds.shared = Speeds()
        defer {
            UserDefaults.standard.removeObject(forKey: "lastSpeeds")
            Speeds.shared = Speeds()
        }
        let app = try await Visit(#"{"autoTechnique":false,"technique":{"materials":["major"],"forms":["Scale or arpeggio"],"tempo":72,"pushes":true,"keys":[7],"drill":{"figure":4,"octaves":2}}}"#), rests = "Everything rests until tomorrow."
        try await app.tap("Scales and exercises")
        try await app.see(rests)
        #expect(app.one("Start", .button)?.traits.contains(.notEnabled) == true)
        try await app.tap("Play it anyway")
        try await app.tap("Begin")
        try await app.see("Pause")
        try await app.wait(15, "no music") { app.one("Line 1, ", begins: true) != nil }
        try await app.back()
        try await app.see(rests)
        #expect(app.one("Play it anyway", .button)?.traits.contains(.notEnabled) == false)
        #expect(Speeds.shared.last["major:run:2o4:7"]?.tempo == 111)
        try await app.close()
    }

    /// A learned piece comes back after a week: its hard spots stand first, the next one is marked, and after them the whole piece.
    @Test func aPieceComesBack() async throws {
        let today = Date.days(since: 2026)
        var work = Made.piece(8)
        defer { Pieces.shared.delete(work.id) }
        work.way = Way(readings: Array(repeating: .init(day: today - 20, share: 1, slow: 0), count: 2), wholes: [.init(day: today - 7, share: 1, slow: 0)])
        func plays(_ shares: Double..., day: Int) -> [Work.Play] { shares.map { .init(share: $0, day: day) } }
        work.plays = Dictionary(uniqueKeysWithValues: (0..<8).map { ($0, plays([1, 2, 5].contains($0) ? 0 : 1, 1, 1, day: today - 7)) })
        // The first of the spots was played today.
        for bar in 1...2 { work.plays[bar]! += plays(1, day: today) }
        Pieces.shared.save(work)
        let app = try await Visit()
        try await app.tap("Learn a piece")
        try await app.scroll(to: "Little tune", begins: true)
        try await app.tap("Little tune", begins: true)
        try await app.tap("Step by step")
        try await app.see("It comes back today")
        func row(_ name: String) -> ElementSnapshot? { app.all.filter { $0.traits.contains(.button) && $0.label!.hasPrefix(name) }.min { $0.frame.minY < $1.frame.minY } }
        #expect(row("Bars 2 to 3")?.label?.contains("Played today") == true && row("Bars 2 to 3")?.traits.contains(.selected) == false)
        #expect(row("Bar 6")?.label?.contains("Once right, or three tries") == true && row("Bar 6")?.traits.contains(.selected) == true)
        #expect(row("The whole piece with the metronome")?.traits.contains(.selected) == false)
        for _ in 0..<3 { Pieces.shared[work.id].map { var own = $0; own.plays[5]! += plays(0, day: today); Pieces.shared.save(own) } }
        try await app.wait(5, "the whole piece is not next") { row("The whole piece with the metronome")?.traits.contains(.selected) == true }
        try await app.close()
    }

    /// A switch of names changes the value that it stands for by then, not the one that it was made with, and has as many names as there are.
    @Test func namesForAnotherValue() async throws {
        struct Swapped: View {
            @State private var isOther = false
            @State private var one = 0
            @State private var other = 0
            var body: some View {
                VStack(spacing: 20) {
                    Button("Swap") { isOther = true }
                    Names(names: isOther ? ["High", "Low", "Both"] : ["High", "Low"], chosen: isOther ? $other : $one)
                    Text("one \(one), other \(other)")
                }
            }
        }
        let app = try await Visit(on: Swapped())
        try await app.tap("Swap")
        try await app.tap("Low")
        try await app.see("one 0, other 1")
        try await app.tap("Both")
        try await app.see("one 0, other 2")
        try await app.close()
    }

    // MARK: In a pause

    /// "Once more" and "Skip" wait for the pedal; where nothing waits for it, they begin at once.
    @Test(arguments: [("Scales and exercises", true), ("Scales and exercises", false), ("Improvisation", true), ("Improvisation", false)]) func onceMoreAndSkip(_ title: String, _ waits: Bool) async throws {
        let app = try await Visit(#"{"waitForPedal":\#(waits),"solo":{"first":200,"most":300}}"#)
        func isFree() -> Bool { app.one("Done", .button)?.isHittable == true }
        try await app.tap(title)
        try await app.tap("Start")
        if waits { try await app.tap("Begin") }
        for name in ["Once more", "Skip"] {
            // Only what was begun can be played once more: a key was heard in the round without a beat, or the app has played before the player's bars.
            if title == "Improvisation" { try await app.wait(20, "the player's turn does not come") { app.one("Your turn in ", begins: true) != nil || app.one("Play") != nil } } else {
                try await app.wait(20, "it does not begin") { isFree() }
                try await strike(60, app)
            }
            try await app.tap("Pause")
            try await app.see("Continue")
            try await app.wait(5, "\(name) is not there") { app.one("Once more", .button, begins: true) != nil && app.one("Skip", .button) != nil }
            try await app.tap(name, begins: true)
            if waits {
                try await app.see(sign)
                #expect(app.one("Pause") == nil)
                try await app.tap("Continue")
            }
            try await app.see("Pause")
            #expect(app.one(sign) == nil && app.one("Once more", .button, begins: true) == nil)
            try await app.wait(20, "\(name): nothing comes") { isFree() || app.one("Listen") != nil }
        }
        try await app.close()
    }

    /// By ear it sounds once more before it is looked for once more.
    @Test func onceMoreByEar() async throws {
        for step in ["leave", "loud"] { Drawn.step(step) }
        defer { Drawn.step("silent") }
        let app = try await Visit(#"{"waitForPedal":false,"autoByEar":false,"heard":{},"byEar":{"kinds":["melody"],"chosen":["melody:1"]}}"#)
        try await app.scroll(to: "Playing by ear", .button)
        try await app.tap("Playing by ear")
        try await app.tap("Start")
        func isFound() -> Bool { app.all.contains { $0.label!.hasPrefix("Line ") && $0.value?.hasPrefix("green ") == true && $0.value?.hasPrefix("green 0") == false } }
        try await app.wait(60, "no melody is found") { isFound() }
        try await app.tap("Pause")
        try await app.see("Continue")
        try await app.wait(5, "Once more is not there") { app.one("Once more", .button) != nil }
        try await app.tap("Once more")
        try await app.see("Pause")
        try await app.wait(5, "it does not sound") { app.one("Listen") != nil }
        try await app.wait(20, "the player's turn does not come") { app.one("Play") != nil }
        try await app.close()
    }

    /// Strikes a key of the piano and waits until the page has heard it go up again.
    private func strike(_ key: Int, _ app: Visit) async throws {
        let own = Drawn.midi.onKey
        var isOver = false
        Drawn.midi.onKey = { key, down, time, velocity in
            own?(key, down, time, velocity)
            if !down { isOver = true }
        }
        defer { Drawn.midi.onKey = own }
        Drawn.step("keys \(key)")
        try await app.wait(5, "the key \(key) is not heard") { isOver }
    }

    /// "I don’t know" is one miss: neither right nor wrong is said, by ear no note is named, and the next question comes.
    @Test(arguments: ["Notes and chords by ear", "Chord notation", "Keys, intervals, analysis"]) func iDoNotKnow(_ title: String) async throws {
        let app = try await Visit(#"{"waitForPedal":false,"showNew":false,"heard":{"showNew":false}}"#)
        try await app.tap(title)
        func isOpen() -> Bool { app.one("I don’t know", .button)?.isHittable == true && app.one("I don’t know", .button)?.traits.contains(.notEnabled) == false }
        for number in 1...2 {
            try await app.wait(20, "question \(number)") { isOpen() }
            try await app.tap("I don’t know")
            try await app.see("Score 0 of \(number), 0%")
            #expect(app.one("Correct") == nil && app.one("Incorrect") == nil)
            guard title == "Notes and chords by ear" else { continue }
            #expect(!app.all.contains { $0.label!.contains(/^[A-G][♯♭]?[0-9]/) }, "\(app.all.compactMap(\.label))")
        }
        try await app.close()
    }

    /// A question that the new settings no longer ask for gives its place to another one, and the page says which it was until a key is struck.
    @Test(arguments: [("Notes and chords by ear", #""keys":[6],"asksNotes":true"#), ("Chord notation", #""roots":[6],"chords":["dim"]"#), ("Keys, intervals, analysis", #""theory":{"isTheory":true,"kinds":["foreign"],"chosen":["foreign:suspension"]}"#)])
    func aQuestionThatGoes(_ title: String, _ byHand: String) async throws {
        let app = try await Visit(#"{"waitForPedal":false,"showNew":false,"heard":{"showNew":false},\#(byHand)}"#), words = "is gone: the new settings ask for something else."
        try await app.tap(title)
        try await app.wait(20, "the first question") { app.one("I don’t know", .button)?.isHittable == true && app.one("I don’t know", .button)?.traits.contains(.notEnabled) == false }
        #expect(!app.says(words))
        try await app.turn("Automatic")
        try await app.wait(10, "nothing is said of the question that went: \(app.all.compactMap(\.label))") { app.says(words) }
        try await app.wait(20, "the next question") { app.one("I don’t know", .button)?.traits.contains(.notEnabled) == false }
        #expect(app.says(words))
        try await strike(60, app)
        try await app.wait(5, "it is still said after a key") { !app.says(words) }
        try await app.close()
    }

    /// In Improvisation, too, where the round that stood open began anew without a word until the player's own bars.
    @Test func aRoundThatGoes() async throws {
        let app = try await Visit(#"{"waitForPedal":false,"solo":{"first":60,"most":60}}"#), words = "is gone: the new settings ask for another key or another tempo"
        try await app.tap("Improvisation")
        try await app.tap("Start")
        try await app.see("Pause", within: 20)
        #expect(!app.says(words))
        try await app.tap("Settings")
        try await app.wait(5, "the menu") { app.one("Done", .button)?.isHittable == true && app.one("Automatic") != nil }
        try await app.turn("Automatic")
        try await app.tap("Done")
        try await app.wait(10, "nothing is said of the round that went") { app.says(words) }
        try await strike(60, app)
        try await app.wait(5, "it is still said after a key") { !app.says(words) }
        try await app.close()
    }

    /// A keyboard with few keys is taken while a whole tune stands open, and nothing of what is chosen lies on it: the page says so, and goes on saying it after a key. With more keys it asks again by itself.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: [Subject.byEar, .shift, .solo]) func nothingOfItLiesThere(_ subject: Subject) async throws {
        var own = Settings()
        (own.solo.progressions, own.solo.ways) = ([], [.chorus])
        let small = Room(keys: 25), all = subject == .solo ? own.solo.list : own[quiz: subject].path.filter(Quiz.isWhole), item = try #require(all.first { !small.takes($0, of: subject) }), kind = Quiz.kind(item)?.rawValue ?? ""
        let chosen = switch subject {
        case .solo: #""autoSolo":false,"solo":{"progressions":[],"ways":["chorus"],"songs":["\#(Songs.split(item)!.song.id)"]}"#
        case .shift: #""autoShift":false,"shifted":{"kinds":["\#(kind)"],"chosen":["\#(item)"]}"#
        default: #""autoByEar":false,"heard":{},"byEar":{"kinds":["\#(kind)"],"chosen":["\#(item)"]}"#
        }
        let app = try await Visit("{\"waitForPedal\":false,\(chosen)}"), words = "Nothing of what is chosen can be"
        /// The app plays, or the player has a turn; in Improvisation an exercise stands there.
        func asks() -> Bool { subject == .solo ? app.one("Skip", .button) != nil : [Turn.listen, .play].contains { app.says($0.words) } || app.one("I don’t know", .button)?.traits.contains(.notEnabled) == false }
        try await app.tap(subject.title)
        if subject != .shift { try await app.tap("Start") }
        try await app.wait(20, "\(item) is not asked: \(app.all.compactMap(\.label))") { asks() }
        #expect(!app.says(words))
        Store.shared.settings.keyCount = 25
        try await app.wait(10, "nothing is said: \(app.all.compactMap(\.label))") { app.says(words) }
        #expect(!asks())
        app.isClear()
        try await strike(60, app)
        try await app.drawn.settle()
        #expect(app.says(words), "a key takes the words away")
        Store.shared.settings.keyCount = 88
        try await app.wait(20, "it does not ask again: \(app.all.compactMap(\.label))") { asks() }
        #expect(!app.says(words))
        try await app.close()
    }

    // MARK: Automatic practice

    /// A check-up that is skipped leaves its training there; a training that is skipped gives its place to the other one, and comes first the next time.
    @Test func skippedInAutomaticPractice() async throws {
        UserDefaults.standard.set(true, forKey: "checkUp"); defer { UserDefaults.standard.removeObject(forKey: "checkUp") }
        let others = Subject.allCases.filter { ![.theory, .chords].contains($0) }.map { "\"\($0.rawValue)\"" }.joined(separator: ",")
        let app = try await Visit(#"{"practiceWithout":[\#(others)],"practiceCard":1}"#)
        /// On the page of a training, not in the list of them.
        func title() -> String? {
            guard app.one("Next training", .button)?.isHittable == true else { return nil }
            return app.all.compactMap(\.label).lazy.compactMap { label in ["Keys, intervals, analysis", "Chord notation"].first { label.hasPrefix($0) } }.first
        }
        try await app.tap("Automatic practice")
        for number in 1...2 {
            try await app.wait(15, "no check-up \(number)") { app.one("Skip the check-up", .button)?.isHittable == true }
            try await app.tap("Skip the check-up")
        }
        try await app.wait(15, "the training does not come") { title() != nil }
        #expect(app.one("Check-up", begins: true) == nil)
        let first = title()
        try await app.tap("Next training")
        try await app.wait(15, "no other training") { title() != nil && title() != first }
        try await app.tap("End")
        try await app.tap("Done")
        try await app.tap("Automatic practice")
        try await app.wait(15, "the same training again") { title() == first }
        try await app.close()
    }
}
