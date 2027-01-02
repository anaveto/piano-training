import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// The page of the repertoire and the page of a piece of it, with a small list made here; its levels are made up.
@MainActor @Suite(.serialized, .shown, .enabled(if: PieceList.isThere)) struct RepertoirePageTests {
    /// Five composers with pieces for each area, a sonata with its movements, one that only scans hold, and a title without a level.
    private func list() -> PieceList {
        let many = (0..<5).flatMap { c in (1...4).map { level in
            ["id": "\(c)-\(level)", "c": c, "t": "Piece \(level) of \(c)", "era": c, "play": Double(level), "read": Double(level), "bars": 24, "trains": [["dynamics", "leaps", "runs", "chords", "octaves"][(c + level) % 5]: 90]] as [String: Any]
        } }
        let works = many + [["id": "sonata", "c": 5, "t": "Moonlight Sonata", "n": "Op. 27 No. 2", "era": 1, "play": 8, "read": 7], ["id": "sonata-m1", "c": 5, "t": "Adagio sostenuto", "of": "Moonlight Sonata", "play": 5, "scores": [["typed", "x"]]],
                            ["id": "scan", "c": 5, "t": "Rondo in C major", "n": "Op. 51 No. 1", "era": 1, "play": 6, "scores": [["imslp", "Rondo in C major, Op.51 No.1 (Beethoven, Ludwig van)"]]]]
        return PieceList(Made.packed(["composers": (0..<5).map { ["name": "Composer \($0)"] } + [["name": "Beethoven", "given": "Ludwig van"], ["name": "Hahn", "given": "Reynaldo", "m": "Hahn, Reynaldo"]], "works": works, "titles": [[6, "Rêverie pour piano", 4, true]]]))
    }
    private func open(_ list: PieceList, _ place: SourceLocation = #_sourceLocation) async throws -> Visit {
        Made.begin(list)
        let app = try await Visit()
        try await app.tap("Repertoire", .button, place)
        try await app.see("Next pieces", within: 10, place)
        return app
    }
    private func has(_ app: Visit, _ part: String) -> Bool { app.all.contains { $0.label!.contains(part) } }
    /// The plus at the end of a row that is found.
    private func add(_ app: Visit, _ title: String, _ place: SourceLocation = #_sourceLocation) async throws {
        try await app.tap(title, [], at: 0.96, begins: true, place)
        try await app.wait(5, "\(title) is on the list", place) { app.all.contains { $0.label!.hasPrefix(title) && $0.label!.contains("Want to play") } }
    }
    /// Out of a menu that stays open, with a touch beside the rows: on one of them it opens that, too.
    private func leaveMenu(_ app: Visit) async throws { try await app.touch(CGPoint(x: 6, y: 1150)) }

    /// Found with slips, added with one tap, followed on its page: can play, kept ready, played today; the list has it after a new start.
    @Test func addedAndKeptReady() async throws {
        let app = try await open(list())
        try await app.search("moonlihgt")
        try await add(app, "Moonlight Sonata, Op. 27 No. 2")
        try await app.tap("Moonlight Sonata, Op. 27 No. 2", [], begins: true)
        try await app.see("Level to play", begins: true)
        #expect(has(app, "Adagio sostenuto") && has(app, "score in the app"), "its movements")
        // What is chosen opens the menu.
        let status = try #require(app.one("Want to play")?.frame)
        try await app.touch(CGPoint(x: status.midX, y: status.midY))
        try await app.tap("Can play")
        try await app.wait(5, "it can be played") { Repertoire.shared["sonata"]?.state == .can }
        try await app.turn("Keep it ready")
        try await app.scroll(to: "Played today")
        try await app.tap("Played today")
        try await app.see("Comes back", begins: true)
        #expect(Repertoire.shared["sonata"]?.pause == 7 && Repertoire.shared["sonata"]?.played.count == 1)
        try await app.close()
        let again = try await Visit()
        try await again.tap("Repertoire")
        try await again.see("Next pieces", within: 10)
        try await again.scroll(to: "Moonlight Sonata, Op. 27 No. 2", begins: true)
        #expect(has(again, "Can play") && has(again, "played "))
        try await again.close()
    }

    /// One step harder, and two periods in one menu: other pieces come.
    @Test func harderAndOfTwoPeriods() async throws {
        let app = try await open(list())
        func picks() -> [String] { app.all.compactMap { one in one.label!.firstMatch(of: #/Piece \d of \d/#).map { String($0.output) } } }
        try await app.wait(5, "what comes next") { has(app, "hardly practised yet") }
        let usual = picks()
        try await app.step("Easier or harder", up: true)
        try await app.wait(5, "1 step harder") { has(app, "1 step harder") }
        try await app.wait(5, "harder pieces") { picks() != usual }
        try await app.scroll(to: "Period", begins: true)
        // What is chosen is the button of the menu.
        try await app.tap("All")
        try await app.tap("Baroque")
        try await app.tap("Romantic")
        try await leaveMenu(app)
        try await app.wait(5, "both are chosen") { has(app, "Baroque, Romantic") }
        #expect(Wishes.shared.wish.eras == [0, 2])
        app.drawn.views(UIScrollView.self).first?.setContentOffset(.zero, animated: false)
        try await app.wait(5, "only of these two") { let now = picks(); return !now.isEmpty && now.allSatisfy { ["0", "2"].contains($0.suffix(1)) } }
        try await app.close()
    }

    /// A piece that no list knows is added by hand; the page says so and leads to it, with every way to a score; a remark stands above the keyboard while it is written.
    @Test func byHand() async throws {
        let app = try await open(list())
        try await app.search("Zwiefacher vom Quittenhof")
        try await app.tap("Add “Zwiefacher vom Quittenhof” by hand")
        try await app.wait(5, "what the tap did") { has(app, "is in your repertoire: Want to play") }
        try await app.tap("Open")
        try await app.see("Status", begins: true)
        var keyboard = CGRect.null
        let watch = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { keyboard = $0.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect ?? .null }
        defer { NotificationCenter.default.removeObserver(watch) }
        try await app.write("Slow", in: "Remarks")
        try await app.wait(5, "it is kept") { Repertoire.shared.all.first?.note == "Slow" }
        if !keyboard.isNull { #expect(try #require(app.all.first { $0.value == "Slow" }).frame.maxY <= keyboard.minY, "\(keyboard)") }
        for name in ["IMSLP", "MuseScore", "Internet Archive", "Other places", "Open a file", "Choose pictures of the pages"] { try await app.scroll(to: name, begins: true) }
        try await app.close()
    }

    /// Only scans hold it: nothing to work on, and its page at IMSLP is the app's pick. A title without a level has its page as well, from the user's own list.
    @Test func itsPageAtIMSLP() async throws {
        let app = try await open(list())
        try await app.search("beethoven op 51")
        try await app.tap("Rondo in C major, Op. 51 No. 1", [], begins: true)
        try await app.wait(5, "the app's pick") { has(app, "The app's pick is IMSLP") || app.drawn.goOn() && has(app, "The app's pick is IMSLP") }
        #expect(app.one("Work on it") == nil)
        try await app.back()
        try await app.search("hahn reverie pour piano")
        try await add(app, "Rêverie pour piano")
        try await app.close()
        let again = try await Visit()
        try await again.tap("Repertoire")
        try await again.scroll(to: "Rêverie pour piano", begins: true)
        try await again.tap("Rêverie pour piano", [], begins: true)
        try await again.scroll(to: "IMSLP", begins: true)
        #expect(has(again, "Its page there"))
        try await again.tap("IMSLP", begins: true)
        try await again.wait(5, "its page is loaded") { !Web.asked.isEmpty }
        #expect(Web.asked.first == FinderDesk.address("Rêverie pour piano (Hahn, Reynaldo)"))
        try await again.close()
    }

    /// A level that nobody gave says from where to where, in the search, on its page and on the user's list, until the user sets one.
    @Test func guessedLevel() async throws {
        let app = try await open(PieceList(Made.packed(["composers": [["name": "Weaver", "given": "Ada"]], "works": [[String: Any]](), "titles": [[0, "The lantern on the pond", 4.7, false, 3, 6]]])))
        try await app.search("lantern pond")
        try await app.see("Not graded by anyone")
        #expect(has(app, "Ada Weaver · to play 3 to 6") && has(app, "The levels are guessed. Two of three pieces lie within what is shown."))
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "search.png")
        try await app.tap("The lantern on the pond", [], begins: true)
        try await app.see("Level to play, guessed", begins: true)
        #expect(has(app, "3 to 6") && !has(app, "4.7"))
        try await app.back()
        try await add(app, "The lantern on the pond")
        try await app.tap("The lantern on the pond", [], begins: true)
        try await app.scroll(to: "The app’s guess", begins: true)
        #expect(has(app, "3 to 6") && !has(app, "4.7"))
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "page.png")
        try await app.step("Level to play", up: true)
        try await app.wait(5, "the user's own level") { Repertoire.shared.all.first?.isGuessed == false && has(app, "5.2") && !has(app, "The app’s guess") }
        try await app.close()
    }

    /// A score that the app has, found in the app's own list: it is printed, worked on and learned step by step. The two pictures are those of the release page (tools/release-page.sh).
    @Test(.enabled(if: Bundle.main.url(forResource: "Studies", withExtension: "pieces") != nil)) func aScoreInTheApp() async throws {
        func keep(_ app: Visit, _ name: String) { Attachment.record([UInt8](app.drawn.picture.pngData()!), named: name + ".png") }
        let app = try await open(.shared)
        try await app.search("chopin op 28 no 4")
        try await app.tap("Prelude in E minor", [], begins: true)
        try await app.see("Level to play", begins: true)
        try await app.scroll(to: "Work on it")
        #expect(has(app, "first edition"), "where it is from")
        try await app.tap("Print the app's version")
        try await app.see("Page 1", within: 30)
        try await app.drawn.settle()
        keep(app, "print")
        try await app.tap("Close")
        try await app.tap("Work on it")
        try await app.see("Line 1, ", begins: true, within: 20)
        #expect(Repertoire.shared.all.map(\.state) == [.learning])
        try await app.tap("Step by step")
        try await app.see("The whole piece in free tempo", begins: true)
        #expect(has(app, "Bars 1 to"))
        try await app.back()
        try await app.see("Step by step")
        try await app.back()
        if let list = app.drawn.views(UIScrollView.self).first { list.setContentOffset(CGPoint(x: 0, y: -list.adjustedContentInset.top), animated: false) }
        try await app.see("Level to play", begins: true)
        try await app.drawn.settle()
        keep(app, "learning")
        try await app.close()
    }

    // MARK: Rows that are swiped away

    /// The next ones move up, and each stands drawn where the list has it. The movement is the subject: here it is not left out.
    private func away(_ app: Visit, _ button: String, _ rows: () -> [ElementSnapshot], _ times: Int, others: Bool = false, asks: Bool = false, _ place: SourceLocation = #_sourceLocation) async throws {
        UIView.setAnimationsEnabled(true); defer { UIView.setAnimationsEnabled(false) }
        func seen() -> [ElementSnapshot] { rows().filter { $0.frame.minY > 130 && $0.frame.maxY < 1140 }.sorted { $0.frame.minY < $1.frame.minY } }
        app.drawn.views(UIScrollView.self).first?.setContentOffset(.zero, animated: false)
        for _ in 0..<20 { if seen().count > 1 { break }; guard app.drawn.goOn() else { break }; try await app.drawn.settle() }
        for _ in 0..<times {
            let row = try #require(seen().first, "\(rows().map(\.frame))", sourceLocation: place), name = row.label
            try await app.draw([CGPoint(x: 640, y: row.frame.midY), CGPoint(x: 460, y: row.frame.midY)])
            let high = try #require(app.drawn.views(UICollectionView.self).first).contentSize.height
            let least = try await app.lowest {
                try await app.tap(button, .button, place)
                // What cannot be brought back is asked about, and its row stays until then.
                if asks {
                    try await app.see("\(button) “", begins: true, place)
                    #expect(rows().contains { $0.label == name }, sourceLocation: place)
                    try await app.tap(button, .button, place)
                }
                try await app.wait(5, "\(name!) goes", place) { !rows().contains { $0.label == name } }
                try await app.drawn.settle()
            }
            // Where another one comes, both happen at once.
            if others { #expect(least > high - row.frame.height / 2, "the list was \(high) high, and \(least)", sourceLocation: place) }
            let picture = app.drawn.picture, now = seen()
            let bare = now.filter { ink(picture, $0.frame) < 40 }.compactMap { $0.label }
            #expect(!now.isEmpty && bare.isEmpty, "a hole in the list: \(bare)", sourceLocation: place)
        }
    }
    /// So many dark points are there.
    private func ink(_ picture: UIImage, _ frame: CGRect) -> Int {
        let scale = picture.scale, area = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale)
        guard let part = picture.cgImage?.cropping(to: area) else { return 0 }
        var points = [UInt8](repeating: 255, count: part.width * part.height)
        CGContext(data: &points, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: part.width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
        return points.count { $0 < 110 }
    }

    /// Suggestions, the user's own pieces and books. In the app's own list the next suggestion takes its time, and comes while the row before it still goes.
    @Test func swipedAway() async throws {
        let own = PieceList.shared.works.filter { $0.play != nil && $0.of == nil }.prefix(4)
        Made.begin(.shared)
        for work in own { Repertoire.shared.add(work) }
        for title in ["First book", "Second book", "Third book", "Fourth book"] { Books.shared.put(Book(id: "own-" + title, title: title, lines: ["A tune"])) }
        let app = try await Visit()
        try await app.tap("Repertoire")
        try await app.wait(10, "what comes next") { has(app, "hardly practised yet") }
        try await away(app, "Not this one", { app.all.filter { $0.label!.contains("hardly practised yet") } }, 3, others: true)
        #expect(Repertoire.shared.unwanted.count == 3)
        try await away(app, "Remove", { app.all.filter { one in one.label!.contains(" · to play ") && !one.label!.contains("practised") && own.contains { one.label!.hasPrefix($0.title) } } }, 2, asks: true)
        #expect(Repertoire.shared.all.count == 2)
        try await app.tap("My books")
        try await app.see("4 books")
        try await away(app, "Remove", { app.all.filter { $0.label!.contains(" book") && $0.label!.contains("1 piece") } }, 2, asks: true)
        #expect(Books.shared.all.count == 2)
        try await app.see("2 books")
        try await app.close()
    }
}
