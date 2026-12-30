import SwiftUI
import Testing
@testable import PianoTraining

/// "What is this piece?" with keys that are given at their times: what the page says of what was found. That the right piece is found is in tools/check-identify.swift.
@MainActor @Suite(.serialized, .enabled(if: PieceSearch.isThere, "this copy of the app has no collection to search in")) struct IdentifyTests {
    /// Für Elise from its beginning, one step after the other.
    static let elise = "76 75 76 75 76 71 74 72 69+45 52 57 60 64 69 71+40 52 56 64 68 71 72+45 52 57 64 76 75 76 75 76 71 74 72 69+45 52 57 60 64 69 71+40 52 56 64 72 71 69+45 52 57"
    /// Keys that no piece has in this order.
    static let nothing = "60 61 73 42 90 55 37 81 66 102 48 59 71 33 64 87 45 78 52 69 94 40 75 57 83 36 62 99 50 74 43 88 65 54 79 47 91 58 70 39"
    init() {
        Repertoire.shared = Repertoire(emptyFolder())
        try? FileManager.default.removeItem(at: .applicationSupportDirectory.appending(path: "known.json"))
    }

    private func open() async throws -> Visit { try await Visit(on: NavigationStack { IdentifyView(player: Drawn.player, statistics: Drawn.statistics, courses: .shared) }) }
    /// Plays the keys while it records, and waits for what was found.
    private func play(_ keys: String, _ button: String, in app: Visit, _ place: SourceLocation = #_sourceLocation) async throws {
        try await app.tap(button, .button, place)
        try await app.see("Recording", place)
        for (step, chord) in keys.split(separator: " ").enumerated() { for key in chord.split(separator: "+") { for (isDown, time) in [(true, 0.0), (false, 0.15)] { Drawn.midi.onKey?(Int(key)!, isDown, 100 + 0.4 * Double(step) + time, 70) } } }
        try await app.tap("Stop", .button, place)
        try await app.wait(30, "the search", place) { app.one("Recording") == nil && app.one("Searching") == nil }
        try await app.drawn.settle()
    }

    /// The row of a piece is one element: what its two buttons do stands in its actions. They are tapped where they lie, at its two ends.
    private func actions(_ app: Visit) -> [String] {
        func find(_ one: NSObject) -> NSObject? { one.accessibilityLabel?.hasPrefix("Für Elise") == true ? one : Drawn.children(one).lazy.compactMap(find).first }
        return find(app.drawn.window)?.accessibilityCustomActions?.map(\.name) ?? []
    }

    /// Found: it is heard, comes on the user's list and off it again, and the results stay while its page is looked at.
    @Test func aPieceThatIsFound() async throws {
        let app = try await open()
        #expect(app.one("Record more") == nil)
        try await play(Self.elise, "Record", in: app)
        try await app.see("Likely", begins: true)
        #expect(app.one("Für Elise", begins: true) != nil && app.one("Not certain, the best first") == nil)
        #expect(actions(app) == ["Play", "Add"])
        for isOn in [true, false] {
            try await app.tap("Für Elise", [], at: 0.04, begins: true)
            #expect(actions(app).first == (isOn ? "Stop" : "Play"))
        }
        try await app.tap("Für Elise", [], at: 0.92, begins: true)
        try await app.wait(5, "it is on the list") { app.all.contains { $0.label!.contains("is in your repertoire: Want to play") } && Repertoire.shared.all.count == 1 }
        try await app.tap("Undo")
        try await app.wait(5, "it is off the list") { Repertoire.shared.all.isEmpty && !app.all.contains { $0.label!.contains("is in your repertoire") } }
        try await app.tap("Für Elise", [], at: 0.92, begins: true)
        try await app.tap("Open")
        try await app.see("Level to play", begins: true)
        // While the page still slides in, a tap on its way back is lost.
        try await app.drawn.settle()
        try await app.back()
        try await app.see("Record more")
        #expect(app.one("Für Elise", begins: true) != nil)
        try await app.close()
    }

    /// Nine keys are too few; with more of it, recorded after them, it is found.
    @Test func moreOfItIsAdded() async throws {
        let told = Told(), app = try await open(), keys = Self.elise.split(separator: " ")
        try await play(keys.prefix(9).joined(separator: " "), "Record", in: app)
        #expect(app.one("Likely", begins: true) == nil)
        try await play(keys.dropFirst(9).joined(separator: " "), "Record more", in: app)
        #expect(told.lines.contains { $0.contains("what is this piece: \(keys.flatMap { $0.split(separator: "+") }.count) notes played") }, "the second part alone was looked for")
        #expect(app.one("Likely", begins: true) != nil && app.one("Für Elise", begins: true) != nil)
        try await app.close()
    }

    /// Not found: it says so, and what the user calls it is kept for the next search.
    @Test func aPieceThatGetsAName() async throws {
        let app = try await open()
        try await play(Self.nothing, "Record", in: app)
        #expect(app.one("Not certain, the best first") != nil && app.one("Likely", begins: true) == nil)
        try await app.tap("It is another piece")
        _ = try await app.field("Title")
        try await app.type("Mine")
        try await app.tap("Add “Mine” as it is written")
        try await app.wait(5, "its name is kept") { Known.read().map(\.title) == ["Mine"] && Repertoire.shared.all.map(\.title) == ["Mine"] }
        try await app.close()
    }

    @Test func aPieceThatHasANameAlready() async throws {
        try Known.write([Known(id: "own/mine", title: "Mine", composer: "", Self.nothing.split(separator: " ").enumerated().map { .init(time: 0.4 * Double($0.offset), key: Int($0.element)!, length: 0.15) })])
        let app = try await open()
        try await play(Self.nothing, "Record", in: app)
        #expect(app.one("Likely") != nil && app.one("Mine", begins: true) != nil)
        try await app.close()
    }

    @Test func nothingWasPlayed() async throws {
        let app = try await open()
        try await play("", "Record", in: app)
        #expect(app.one("Too few notes to search with.") != nil && app.one("It is another piece") == nil)
        try await app.close()
    }

    /// A picture whose heading can be read and whose music cannot: the words say which piece it is, and that the music did not.
    @Test func aHeadingInAPicture() async throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 1400), format: format).image { page in
            UIColor.white.setFill(); page.fill(CGRect(x: 0, y: 0, width: 1000, height: 1400))
            for (text, place, size) in [("Sonate", CGPoint(x: 400, y: 60), 60.0), ("Opus 27 Nr. 2", CGPoint(x: 400, y: 150), 34), ("L. van Beethoven", CGPoint(x: 640, y: 210), 34)] { (text as NSString).draw(at: place, withAttributes: [.font: UIFont(name: "TimesNewRomanPSMT", size: size)!]) }
        }
        let search = PieceSearch()
        search.look(at: picture)
        #expect(search.phase == .reading(0))
        for _ in 0..<600 { if search.phase == .done { break }; try await Task.sleep(for: .milliseconds(100)) }
        #expect(search.named?.work.id == "beethoven-op27-2" && search.named?.fits == false && search.matches.isEmpty)
        #expect(search.problem == "No music was found in the picture.")
        search.leave()
    }
}
