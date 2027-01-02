import SwiftUI
import Testing
@testable import PianoTraining

extension Visit {
    /// From the first page into a training that begins by itself. Across no touch arrives: there its buttons are pressed as VoiceOver does it.
    static func at(_ subject: Subject, _ settings: String, _ size: CGSize = Drawn.upright) async throws -> Visit {
        let app = try await Visit(settings, size)
        if size == Drawn.upright { try await app.scroll(to: subject.title, .button) }
        try await app.press(subject.title)
        try await app.wait(5, "its page") { app.one("Automatic practice") == nil }
        if app.one("Start", .button) != nil { try await app.press("Start") }
        return app
    }

    func press(_ name: String, _ place: SourceLocation = #_sourceLocation) async throws {
        guard drawn.size.width > drawn.size.height else { return try await tap(name, .button, place) }
        try await wait(5, "\(name) is not there", place) { one(name, .button) != nil }
        // The bar's own buttons do nothing for VoiceOver's way from here: the page is turned for the finger, and back.
        if let bar = drawn.bar, let own = one(name, .button), bar.convert(bar.bounds, to: drawn.window).intersects(own.frame) {
            let size = drawn.size
            drawn.turn(to: CGSize(width: size.height, height: size.width))
            try await drawn.settle()
            try await tap(name, .button, place)
            drawn.turn(to: size)
            return try await drawn.settle()
        }
        try activate(name, place)
        try await drawn.settle()
    }

    /// What the page says in these words, all of it.
    func said(_ pattern: String) -> String? { all.compactMap(\.label).first { $0.range(of: "^(\(pattern))$", options: .regularExpression) != nil } }
    @discardableResult func says(_ pattern: String, within seconds: Double, _ place: SourceLocation = #_sourceLocation) async throws -> String {
        try await wait(seconds, pattern, place) { said(pattern) != nil }
        return said(pattern) ?? ""
    }

    /// Keys as a keyboard sends them, those of a chord together, one after the other. Each is down for a while, as a finger holds it: the page judges by its own clock.
    func strike(_ moments: [[Int]], every seconds: Double = 0.25) async throws {
        for keys in moments {
            for key in keys { Drawn.midi.onKey?(key, true, SightReader.now, 64) }
            try await Task.sleep(for: .seconds(0.4 * seconds))   // fixed wait: a finger holds the key
            for key in keys { Drawn.midi.onKey?(key, false, SightReader.now, 64) }
            try await Task.sleep(for: .seconds(0.6 * seconds))   // fixed wait: until the next key is struck
        }
    }

    /// Nothing covers another, and nothing hangs over the edge.
    func isClear(_ place: SourceLocation = #_sourceLocation) { #expect(drawn.faults.isEmpty, sourceLocation: place) }

    /// The points in a colour of the settings on what has this name.
    func points(_ mark: Mark, on name: String) -> Int {
        guard let area = one(name)?.frame.intersection(drawn.window.bounds), !area.isEmpty else { return 0 }
        let colour = mark == .right ? Store.shared.settings.rightColor : Store.shared.settings.wrongColor
        return drawn.picture.count(in: area) { r, g, b in zip([r, g, b], colour).allSatisfy { abs(Double($0) - 255 * $1) < 12 } }
    }
}

/// What is asked by ear, and on a passage of real music: each kind as it stands open, after a wrong answer, and once it is found. The keys are given as a keyboard sends them.
@MainActor @Suite(.serialized, .shown) struct AskedTests {
    /// The whole tunes with what is chosen of them.
    private struct Chosen: View {
        @State private var own = Quiz(.shift)
        var body: some View { WholeTunesPage(own: $own, kind: .memory) }
    }

    init() { Drawn.step("silent") }

    private struct Open { let key: MusicKey, heard: MusicKey?, answer: [[Int]] }
    /// The question that stands open: the app's log has its answer, the page must not.
    private func open(_ log: Told) throws -> Open {
        func key(_ name: Substring) -> MusicKey? { (0..<30).map(MusicKey.init).first { $0.name == name } }
        let lines = log.lines, line = try #require(lines.last { $0.contains("; the answer is ") }), asked = try #require(lines.last { $0.contains(" asked in ") })
        let keys = try #require(asked.firstMatch(of: #/asked in ([^,]+?)(?:, heard in ([^,]+?))?(?: new)?$/#)), answer = try #require(line.firstMatch(of: #/the answer is (\[\[.*\]\])/#))
        return Open(key: try #require(key(keys.1), "\(asked)"), heard: keys.2.flatMap(key), answer: try JSONDecoder().decode([[Int]].self, from: Data(answer.1.utf8)))
    }
    /// Words that name what is asked: chords by their symbols or numerals, among them those that are found one after the other, and what was lacking by its name.
    private func tells(_ app: Visit) -> [String] {
        app.all.compactMap(\.label).filter { word in
            word.contains("   ") && word.contains { !"· ".contains($0) } || [".*: .+ – .+", ".* without .*: [^0-9].*", ".*Without .*: [^0-9].*"].contains { word.range(of: "^(\($0))$", options: .regularExpression) != nil }
        }
    }

    // MARK: Transposing by ear

    /// A phrase, the beginning of a tune and a row of chords: both keys are named, and of what is asked nothing, neither while it is open nor after a wrong key. Then it is played where it was heard,
    /// and at last in the new key; now its name stands there. What was struck has the colour of right or wrong.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: [("phrase", "phrase:5", Drawn.upright), ("familiar", "", Drawn.across), ("row", "row:I-V-vi-IV", Drawn.upright), ("row", "row:I-V-vi-IV", Drawn.across)])
    func inAnotherKey(_ kind: String, _ item: String, _ size: CGSize) async throws {
        let log = Told(), chosen = item.isEmpty ? "" : #""chosen":["\#(item)"],"#
        let app = try await Visit.at(.shift, #"{"waitForPedal":false,"autoShift":false,"shifted":{"kinds":["\#(kind)"],\#(chosen)"spacing":1,"tempo":160}}"#, size)
        try await app.says("Heard in .+ (major|minor)\\. Play it in .+ (major|minor)\\.", within: 20)
        try await app.says("Play the [0-9]+ (notes|chords): 0 of [0-9]+", within: 30)
        app.isClear()
        let asked = try open(log), heard = try #require(asked.heard), off = Shift.distance(asked.key, heard)
        #expect(tells(app).isEmpty && asked.answer.count > 1 && asked.key != heard, "\(tells(app))")
        // The first one right, the second one wrong.
        try await app.strike([asked.answer[0]])
        try await app.says("Play the [0-9]+ (notes|chords): 1 of [0-9]+", within: 5)
        #expect(tells(app).isEmpty, "\(tells(app))")
        #expect(app.points(.right, on: "Sheet music") > 20 && app.points(.wrong, on: "Sheet music") == 0)
        let wrong = try #require((60...72).first { key in !asked.answer[1].contains { ($0 - key) % 12 == 0 } })
        try await app.strike([[wrong]])
        try await app.see("Incorrect")
        app.isClear()
        #expect(tells(app).isEmpty, "\(tells(app))")
        #expect(app.points(.wrong, on: "Sheet music") > 20)
        try await app.says("First in .+ (major|minor), as it was heard", within: 10)
        try await app.says("Play the [0-9]+ (notes|chords): 0 of [0-9]+", within: 30)
        #expect(tells(app).isEmpty, "\(tells(app))")
        try await app.strike(asked.answer.map { $0.map { $0 + off } })
        try await app.says("Now in .+ (major|minor)", within: 10)
        #expect(tells(app).isEmpty, "\(tells(app))")
        try await app.wait(30, "it is not open") { app.said("Play the [0-9]+ (notes|chords): 0 of [0-9]+") != nil }
        try await app.strike(asked.answer)
        try await app.see("Correct")
        app.isClear()
        // Only the first answer counts.
        #expect(app.says("Score 0 of 1"))
        if kind == "row" { #expect(!tells(app).isEmpty, "it is found, and has no name") }
        try await app.close()
    }

    /// What is played in one's own way: the keys, or how much higher or lower, and the part of the tune that is asked for; no staff has a note of it.
    @Test(.enabled(if: LeadBook.isThere && Library.isThere, "this copy of the app has no tunes or no pieces"), arguments: [("both", Drawn.upright), ("bassed", Drawn.across), ("chorded", Drawn.upright), ("memory", Drawn.across), ("song", Drawn.upright), ("song", Drawn.across)])
    func inOnesOwnWay(_ kind: String, _ size: CGSize) async throws {
        let app = try await Visit.at(.shift, #"{"waitForPedal":false,"autoShift":false,"shifted":{"kinds":["\#(kind)"],"first":"Never","spacing":1,"tempo":160}}"#, size)
        try await app.says(kind == "song" ? "Heard in .+ (major|minor)\\. Play it an? .+ (higher|lower).*\\." : "(Heard|Known) in .+ (major|minor)\\. Play it in .+ (major|minor)\\.", within: 30)
        if kind != "both" { try await app.says("(The whole tune|Phrase 1 of [0-9]+)(: its (bass notes|chords))?", within: 5) }
        app.isClear()
        #expect(app.one("Sheet music") == nil && (kind != "both" || app.one("Empty staff") == nil))
        let named = app.all.compactMap(\.label).filter { $0.contains("Four chords") }
        #expect(named.isEmpty, "\(named)")
        // All of it is heard first; who knows it goes on with a key.
        if ["bassed", "memory", "song"].contains(kind) {
            try await app.see("Listen to all of it, or play a key when that is enough")
            try await app.strike([[60]])
            try await app.says("Phrase 1 of [0-9]+(: its bass notes)?", within: 10)
            app.isClear()
            #expect(app.one("Sheet music") == nil)
        }
        try await app.close()
    }

    /// The tune is right and its chords are missing: how many of them lacked something is said, and not which chords they are.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes")) func aTuneWithoutItsChords() async throws {
        let json = #"{"waitForPedal":false,"autoShift":false,"shifted":{"kinds":["chorded"],"chosen":["ITEM"],"spacing":4,"tempo":200}}"#, course = Courses.shared[.shift], log = Told()
        let item = try #require(Shift.items.first { $0.hasPrefix("chorded:") })
        // Its chords one after the other are done: the first phrase comes in one's own way.
        course.walk(item, .init(key: 7, step: 1)); defer { course.walk(item, .init(key: 7)) }
        let app = try await Visit.at(.shift, json.replacing("ITEM", with: item))
        try await app.says("Play it with both hands, in your own way", within: 40)
        #expect(tells(app).isEmpty, "\(tells(app))")
        let line = try open(log).answer
        try await app.strike(line)
        try await app.see("Incorrect", within: 10)
        try await app.says("The tune is there\\..*", within: 5)
        app.isClear()
        #expect(tells(app).isEmpty, "\(tells(app))")
        try await app.close()
    }

    /// The page on which it is chosen, and the whole tunes: all of them come where none is chosen, and one that is ticked alone.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes")) func whatToPlayBack() async throws {
        let app = try await Visit(#"{"waitForPedal":true,"autoShift":false,"shifted":{"kinds":["phrase"],"chosen":["phrase:5"]}}"#)
        try await app.tap(Subject.shift.title)
        try await app.scroll(to: "Choose", .button)
        try await app.tap("Choose")
        try await app.wait(5, "What to play back") { app.bar == "What to play back" }
        try await app.drawn.through { screen in #expect(app.drawn.faults.isEmpty, "screen \(screen)") }
        try await app.tap("Done")
        try await app.wait(5, "it does not close") { app.drawn.window.rootViewController?.presentedViewController == nil }
        try await app.close()
        let all = Shift.items.filter { $0.hasPrefix("memory:") }, title = try #require(Shift.tune(all[1])?.title)
        for size in [Drawn.upright, Drawn.across] {
            let page = try await Visit(on: NavigationStack { Chosen() }, size)
            #expect(page.said("\(all.count) tunes, the easy ones first") != nil && page.one("Choose none, so that all come") == nil)
            page.isClear()
            if size == Drawn.upright {
                try await page.tap(title, begins: true)
                #expect(page.one(title, .selected, begins: true) != nil)
                try await page.tap("Choose none, so that all come")
                #expect(page.one(title, .selected, begins: true) == nil && page.one("Choose none, so that all come") == nil)
                try await page.search(title)
                #expect(page.said("[1-9][0-9]? tunes?, the easy ones first") != nil)
            }
            try await page.close()
        }
    }

    // MARK: Several notes at once

    nonisolated static let rows: [(item: String, task: String)] = [("p:third:3", "Play the 3 pairs"), ("m:chord:3", "Play notes and chords"), ("b:12:2", "Play with both hands")] + (Library.isThere ? [("r:1", "Play the bar with both hands")] : [])
    /// Everything of Notes and chords by ear is known but this: so it comes next.
    private func course(_ item: String, _ settings: Settings) throws -> Course {
        let folder = emptyFolder(), known: [String: Any] = ["stage": "known", "steps": 7, "due": 99999, "gap": 8, "shown": true]
        var items = (48..<84).map { "\($0)" } + (2...8).map { "x\($0)" }
        for kind in ["third", "octave", "sixth", "mixed"] { items += (2...4).map { "p:\(kind):\($0)" } }
        for kind in ["pair", "chord"] { items += (3...6).map { "m:\(kind):\($0)" } }
        for kind in [12, 13, 22, 23, 33] { items += (1...3).map { "b:\(kind):\($0)" } }
        items += [1, 2, 4].map { "r:\($0)" }
        let saved: [String: Any] = ["version": 3, "items": Dictionary(uniqueKeysWithValues: items.filter { $0 != item }.map { ($0, known) }), "asked": 4000, "times": [Int](), "seen": [String](), "isPlaced": true, "ladder": 3]
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: saved).write(to: folder.appending(path: "notes.json"))
        return Course(.notes, settings, folder)
    }

    /// Pairs, notes and chords, both hands and a bar of a piece: how many notes there are is said, and not which, also after a wrong answer; where a bar is from is said once it is played.
    @Test(arguments: rows, [Drawn.upright, Drawn.across]) func severalAtOnce(_ own: (item: String, task: String), _ size: CGSize) async throws {
        let json = #"{"waitForPedal":false,"spacing":1.2,"noteRule":{"fresh":0},"heard":{"limited":true,"kinds":[]}}"#, settings = try Settings(saved: Data(json.utf8)), log = Told(), course = try course(own.item, settings)
        let app = try await Visit(on: NavigationStack { EarTrainingView(Drawn.player, Drawn.statistics, course) }, size, settings)
        let asked = own.task + "(, the first note stands there)?: 0 of [0-9]+ notes"
        try await app.says(asked, within: 40)
        app.isClear()
        #expect(tells(app).isEmpty, "\(tells(app))")
        let line = try #require(log.lines.last { $0.contains("heard ") && $0.contains(" last=") }), heard = try #require(line.firstMatch(of: #/heard ([0-9+ ]+) last=/#))
        let answer = heard.1.split(separator: " ").map { $0.split(separator: "+").map { Int($0)! } }
        #expect(answer.contains { $0.count > 1 }, "\(answer)")
        try await app.strike(answer.map { $0.map { $0 + 1 } }, every: 0.4)
        try await app.see("Incorrect")
        app.isClear()
        #expect(tells(app).isEmpty && app.said(".+: .+, bars? [0-9].*") == nil, "\(tells(app))")
        #expect(app.points(.wrong, on: "Sheet music") > 20)
        // Under a bar of a piece it goes on saying how much was right, until the next key.
        try await app.says(own.item.hasPrefix("r:") ? "[0-9]+% of the notes; 85% are enough" : asked, within: 20)
        try await app.wait(20, "it is not heard again") { log.lines.count { $0.contains("heard ") && $0.contains(" last=") } > 1 }
        try await app.strike(answer, every: 0.4)
        try await app.see("Correct")
        app.isClear()
        #expect(app.says("Score 0 of 1") && app.points(.right, on: "Sheet music") > 20)
        if own.item.hasPrefix("r:") { try await app.says(".+: .+, bars? [0-9].*", within: 5) }
        try await app.close()
    }

    // MARK: Passages of Theory

    /// What is asked, and what is said of it once it is right.
    nonisolated static let passages: [(item: String, asks: String, says: String)] = [
        ("made:major:V7", "Which chord is coloured\\? The key is .* major", "V7 in .* major: .*7"),
        ("leads:major:V7/V", "Which chord comes next\\?", "V7/V leads to V in .* major: .*"),
        ("home:minor", "Which key is this in\\? Play its tonic", ".* minor"),
        ("ending:half", "How does it end where the notes are coloured\\?", "Half cadence in .*"),
        ("foreign:suspension", "The coloured note is not in its chord. What does it do\\?", "Suspension"),
        ("moved:major:V", "It begins in .* major. In which key does it end\\? Play the tonic", ".* major, the key of V")]
    /// On tunes with chord symbols, on whole tunes, and on what the hand has to do.
    nonisolated static let songs: [(item: String, asks: String, says: String)] = [
        ("chart:major:V7", "(Which chord is coloured\\?|In which bar is V7\\?) The key is .* major", "V7 in .* major: .*7"),
        ("suits:major:V7/ii", ".* is V7/ii in .* major. Play a scale that goes with it, from .* to .*", "Over .*: .*"),
        ("onward:major:2", "The tune stops after the coloured chord. Go on with .* in .* major", ".* – .*"),
        ("returns:first", "The coloured part is the first one. In which line does it come back\\?", "The first part comes back in line ."),
        ("built:AABA", "How is this tune built\\?.*", "A A B A"),
        ("repeats:back", "The coloured bar is played for the .* time. Play the note with which the next bar begins", "Back to where the repeat begins: .*"),
        ("goes:major:leading", "The coloured note wants to go on. Play the note that it leads to", ".*, the leading note of .*, goes up to .*"),
        ("ornament:rolled", "Play the coloured chord as its sign asks, one note after the other", "Rolled chord: .*"),
        ("sign:8va", "Play the coloured note in the octave in which it sounds", "8va: an octave higher than it stands"),
        ("word:rit.", "What does “.*” ask for\\?", ".*: gradually slower")]

    /// On whole pieces: how the harmony goes on over a longer stretch, where it leads, and how a movement is built.
    nonisolated static let pieces: [(item: String, asks: String, says: String)] = [
        ("chain:fifths", "How do the roots of the coloured chords move\\?", ".* – .*: down by fifths"),
        ("carry:fifths", "The roots of the coloured chords move down by fifths, in the key of the signature. Play the root of the next chord", ".* – .*"),
        ("carry:down1", "The coloured bars come again a step lower. Go on: play the next (three|four) notes at the top", "[A-G].*"),
        ("moved:major:♭VI", "It begins in .* major. In which key does it end\\? Play the tonic", ".* major, the key of ♭VI"),
        ("modal:dorian", "Which scale does the passage keep to\\? Its tonic is .*", ".* dorian"),
        ("swap:tritone", "What does the coloured chord do here\\?", ".* before .*: in place of the dominant, a tritone away"),
        ("long:sonata:recapitulation", "The first line is how the movement begins. What begins below it, from later on\\?", "The first theme again, in its own key, from bar .*"),
        ("long:varied:minor", "The first line is the theme, and below it a variation begins. What has changed most\\?", "It is in minor, from bar .*"),
        ("modern:wholetone", "What are the coloured notes made of\\?", "The whole-tone scale"),
        ("subject:fifth-up", "With the coloured note a second voice brings the tune of the first one. Where does it begin\\?", "A fifth higher")]

    @Test(.enabled(if: ExampleBook.isThere, "this copy of the app has no passages"), arguments: pieces, [Drawn.upright, Drawn.across]) func aPiece(_ own: (item: String, asks: String, says: String), _ size: CGSize) async throws { try await passage(own, size) }
    @Test(.enabled(if: ExampleBook.isThere, "this copy of the app has no passages"), arguments: passages, [Drawn.upright, Drawn.across]) func aPassage(_ own: (item: String, asks: String, says: String), _ size: CGSize) async throws { try await passage(own, size) }
    @Test(.enabled(if: ExampleBook.hasSongs, "this copy of the app has no passages of songs"), arguments: songs, [Drawn.upright, Drawn.across]) func aSong(_ own: (item: String, asks: String, says: String), _ size: CGSize) async throws { try await passage(own, size) }

    /// The music goes over most of the page, and what it is comes with the answer: a key, or upright a tap where there is a choice.
    private func passage(_ own: (item: String, asks: String, says: String), _ size: CGSize) async throws {
        let kind = own.item.prefix { $0 != ":" }, log = Told()
        let app = try await Visit.at(.theory, #"{"waitForPedal":false,"autoTheory":false,"theory":{"isTheory":true,"kinds":["\#(kind)"],"chosen":["\#(own.item)"],"spacing":4}}"#, size)
        try await app.says(own.asks, within: 40)
        try await app.wait(10, "no music") { app.one("Line 1, bars 1 to", begins: true) != nil }
        try await app.drawn.settle()
        app.isClear()
        let line = try #require(app.one("Line 1, bars 1 to", begins: true))
        if line.frame.width <= 600 { Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "narrow \(own.item) \(Int(size.width)).png") }
        #expect(line.frame.width > 600, "\(line.label ?? ""): \(line.frame)")
        #expect(app.one("Play again") != nil && app.one("Correct") == nil)
        let before = Set(app.all.compactMap(\.label)), answer = try open(log).answer
        let letter = Question.keys.firstIndex(of: answer[0][0]).map { ["C", "D", "E", "F", "G"][$0] }, choice = app.all.first { $0.traits.contains(.button) && letter != nil && $0.label!.hasSuffix(", \(letter!)") }
        if let choice, size == Drawn.upright { try await app.touch(CGPoint(x: choice.frame.midX, y: choice.frame.midY)) } else { try await app.strike(answer, every: 0.4) }
        try await app.see("Correct")
        try await app.wait(5, "\(own.says) is not said, or was before") { app.all.contains { !before.contains($0.label!) && $0.label!.range(of: "^(\(own.says))$", options: .regularExpression) != nil } }
        app.isClear()
        #expect(app.says("Score 1 of 1"))
        try await app.close()
    }
}
