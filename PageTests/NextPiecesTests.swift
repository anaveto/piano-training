import SwiftUI
import Testing
@testable import PianoTraining

/// The repertoire beyond the app's own list: what the libraries know, what was rated and why, what is left out, and what the next pieces are to train. The list and the libraries' answers are made up.
@MainActor @Suite(.serialized, .enabled(if: PieceList.isThere)) struct NextPiecesTests {
    private func list() -> PieceList {
        let areas = ["dynamics", "voicing", "leaps", "octaves", "chords"], kinds = ["dance", "nocturne", "study", "nocturne"]
        func piece(_ c: Int, _ level: Int) -> [String: Any] {
            ["id": "\(c)-\(level)", "c": c, "t": "Piece \(level) of \(c)", "era": c, "play": Double(level), "read": Double(level), "bars": 24, "lists": c + level, "rank": level, "tags": [kinds[level - 1]], "trains": [areas[(c + level) % 5]: 90]]
        }
        let prelude: [String: Any] = ["id": "prelude", "c": 5, "t": "Prelude in A major", "n": "Op. 3 No. 7", "era": 2, "play": 3, "read": 3, "bars": 16, "lists": 12, "rank": 1, "trains": ["chords": 90]]
        let works: [[String: Any]] = (0..<5).flatMap { c in (1...4).map { piece(c, $0) } } + [prelude]
        let composers: [[String: Any]] = (0..<5).map { ["name": "Composer \($0)"] } + [["name": "Weaver", "given": "Ada", "born": 1901]]
        return PieceList(Made.packed(["composers": composers, "works": works, "titles": [Any]()]))
    }
    private func open() async throws -> Visit {
        Made.begin(list())
        let app = try await Visit()
        try await app.tap("Repertoire")
        try await app.see("Next pieces", within: 10)
        return app
    }
    private func has(_ app: Visit, _ part: String) -> Bool { app.all.contains { $0.label!.contains(part) } }
    private func top(_ app: Visit) async throws {
        if let list = app.drawn.views(UIScrollView.self).first { list.setContentOffset(CGPoint(x: 0, y: -list.adjustedContentInset.top), animated: false) }
        try await app.drawn.settle()
    }

    /// Only what the list does not hold is looked up, and the page says where. "Add" puts it on the user's list with a level about right; what nobody has, and no answer, are told apart.
    @Test func foundOnline() async throws {
        func answer(_ records: String) -> Data { Data("<searchRetrieveResponse><records>\(records)</records></searchRetrieveResponse>".utf8) }
        let sheet = #"<record><recordData><record><datafield tag="100" ind1="1" ind2=" "><subfield code="a">Weaver, Ada</subfield></datafield><datafield tag="245" ind1="1" ind2="0"><subfield code="a">The lantern on the pond :</subfield><subfield code="b">for piano</subfield></datafield></record></recordData></record>"#
        // A guess says from where to where: "to play 3 to 6", and "about 5" where that is one level.
        let app = try await open(), guessed = /to play (about \d|\d+ to \d)/
        Web.answers = [("slsp", answer(sheet)), ("obvsg", answer("")), ("harvard", Data("<results><items></items></results>".utf8))]
        try await app.search("prelude in a major")
        try await app.see("Prelude in A major, Op. 3 No. 7", begins: true)
        try await Task.sleep(for: .seconds(1))   // fixed wait: as long as it takes to ask, and nobody may be asked
        #expect(app.one("Found online") == nil && app.one("Looking online …") == nil)
        try await app.search("lantern pond")
        try await app.see("Found online", within: 10)
        #expect(app.all.contains { $0.label!.contains("Ada Weaver") && $0.label!.contains(guessed) && $0.label!.contains("swisscovery") }, "\(app.all.compactMap(\.label))")
        #expect(has(app, "The words of your search went to Harvard Library, swisscovery"))
        try await app.tap("Add")
        try await app.wait(5, "what the tap did") { has(app, "is in your repertoire: Want to play") }
        let own = try #require(Repertoire.shared.all.first)
        #expect(own.title == "The lantern on the pond" && own.composer == "Ada Weaver" && own.level != nil && own.isGuessed == true, "\(own)")
        try await app.scroll(to: "The lantern on the pond", begins: true)
        #expect(app.all.contains { $0.label!.contains(guessed) })
        try await top(app)
        try await app.search("xqzwv kjhgf")
        try await app.see("Nothing found, here or online.", within: 10)
        // The keyboard begins with a capital.
        try await app.see("Add “Xqzwv kjhgf” by hand")
        Web.answers = []
        try await app.search("xqzwv kjhgf bdfgh")
        try await app.wait(10, "no library answers") { has(app, "No library answered") }
        try await app.close()
    }

    /// Stars, and what they were for: once for it, twice against it. The suggestions show the same, and "Your taste" lists it.
    @Test func ratedWithReasons() async throws {
        let app = try await open()
        try await app.search("prelude in a major")
        try await app.tap("Prelude in A major, Op. 3 No. 7", [], begins: true)
        try await app.scroll(to: "5 stars")
        #expect(app.one("Romantic", .button) == nil, "reasons before there are stars")
        try await app.tap("5 stars")
        for tag in ["Romantic", "Short", "Chords"] {
            try await app.scroll(to: tag, .button)
            try await app.tap(tag)
            try await app.see(tag + ", liked")
        }
        try await app.tap("Major")
        try await app.tap("Major, liked")
        try await app.see("Major, not liked")
        #expect(Repertoire.shared.ratings["prelude"]?.stars == 5 && Repertoire.shared.ratings["prelude"]?.reasons == ["Period:Romantic": 1, "Length:short": 1, "What it trains:chords": 1, "Key:major": -1], "\(Repertoire.shared.ratings)")
        try await app.back()
        try await app.tap("Clear text")
        try await app.wait(10, "the suggestions carry the marks") { has(app, "Piece ") && has(app, ", liked") }
        try await app.scroll(to: "Your taste", begins: true)
        try await app.tap("Your taste", begins: true)
        try await app.wait(5, "its page") { app.bar == "Your taste" }
        try await app.scroll(to: "Rated pieces")
        #expect(app.everything.contains { $0.label!.contains("Prelude in A major") })
        try await app.close()
    }

    /// A word that is not for now, and one for never: what needs work is said all the same, and both are brought back on the page.
    @Test func leftOutAndBroughtBack() async throws {
        let app = try await open()
        try await app.wait(10, "what comes next") { has(app, "Piece ") }
        try await app.scroll(to: "Your taste", begins: true)
        try await app.tap("Your taste", begins: true)
        try await app.tap("Set another word")
        try await app.wait(5, "the words") { app.bar == "Words" }
        for (name, choice) in [("Dance", "Not for now"), ("Leaps", "Never")] {
            try await app.scroll(to: "\(name): By your ratings")
            try await app.tap("\(name): By your ratings")
            try await app.tap(choice)
            try await app.see("\(name): \(choice)")
        }
        try await app.tap("Done")
        try await app.back()
        try await top(app)
        try await app.scroll(to: "Leaps needs work, but you left it out.")
        #expect(!has(app, "Piece 1 of"), "a dance is suggested")
        try await app.scroll(to: "Bring back Dance")
        try await app.tap("Bring back Dance")
        try await app.gone("Bring back Dance")
        try await app.tap("Bring it back")
        try await app.gone("Leaps needs work, but you left it out.")
        #expect(Repertoire.shared.taste.choices.isEmpty)
        try await app.close()
    }

    /// Everything can be worked on, not only what is counted in the notes: what is chosen stands in the row, and such pieces come.
    @Test func whatToWorkOn() async throws {
        let app = try await open()
        try await app.wait(10, "what comes next") { has(app, "Piece ") }
        try await app.scroll(to: "Work on", begins: true)
        try await app.tap("Your weakest areas")
        try await app.tap("Sight reading", [])
        try await app.tap("In the playing", [])
        try await app.tap("Rubato", [])
        // Beside the rows: a touch on one of them opens it.
        for _ in 0..<2 { try await app.touch(CGPoint(x: 6, y: 1150)) }
        #expect(Wishes.shared.wish.aims == ["sight", "rubato"])
        try await app.wait(5, "the row says it") { has(app, "Rubato, Sight reading") }
        try await top(app)
        // Of a time and a kind that live from it.
        try await app.wait(10, "no piece for it") { app.all.contains { $0.label!.contains("Rubato") && ($0.label!.contains("Piece 2 of") || $0.label!.contains("Piece 4 of")) } }
        try await app.close()
    }

    /// The pieces that most lists name, the first ones first.
    @Test func mostListed() async throws {
        let app = try await open()
        try await app.scroll(to: "Most listed pieces", begins: true)
        try await app.tap("Most listed pieces", begins: true)
        try await app.wait(5, "its page") { app.bar == "Most listed pieces" }
        try await app.wait(10, "its pieces") { has(app, " lists") }
        func counts() -> [Int] { app.all.sorted { $0.frame.minY < $1.frame.minY }.compactMap { $0.label!.firstMatch(of: #/in (\d+) lists?/#).flatMap { Int($0.1) } } }
        #expect(counts().first == 12 && counts() == counts().sorted(by: >), "\(counts())")
        try await app.close()
    }
}
