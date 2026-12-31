import Foundation
import Testing

/// The list of pieces and what the user has of it: a small list made here, its levels made up.
@MainActor struct RepertoireTests {
    init() { begin() }

    private let list = made(composers: [["name": "Beethoven", "given": "Ludwig van"], ["name": "Chopin", "given": "Frédéric"], ["name": "Hahn", "given": "Reynaldo", "m": "Hahn, Reynaldo"], ["name": "Godard", "given": "Benjamin", "m": "Godard, Benjamin"]], works: [
        ["id": "beethoven-op53-m3", "c": 0, "t": "Rondo", "of": "Piano Sonata No. 21, Waldstein"],
        ["id": "beethoven-op27-2", "c": 0, "t": "Piano Sonata No. 14, Moonlight", "n": "Op. 27 No. 2", "play": 8, "read": 7, "rank": 3, "lists": 9],
        ["id": "beethoven-op53", "c": 0, "t": "Piano Sonata No. 21, Waldstein", "n": "Op. 53", "play": 10, "read": 9, "rank": 9, "lists": 6],
        ["id": "beethoven-op53-m1", "c": 0, "t": "Allegro con brio", "of": "Piano Sonata No. 21, Waldstein"],
        ["id": "beethoven-op53-m2", "c": 0, "t": "Introduzione", "of": "Piano Sonata No. 21, Waldstein"],
        ["id": "chopin-op28-4", "c": 1, "t": "Prelude in E minor", "n": "Op. 28 No. 4", "of": "Preludes", "play": 4, "scores": [["typed", "x"]]],
        ["id": "chopin-op28-6", "c": 1, "t": "Prelude in B minor", "n": "Op. 28 No. 6", "of": "Preludes", "play": 4.5],
        ["id": "chopin-waltz", "c": 1, "t": "Waltz in A minor", "play": 3.5, "scores": [["own", "7"]]]
    ], titles: [[2, "Rêverie pour piano", 4, true], [3, "Au matin, Op.83", 3, true], [3, "Berceuse", 3]])

    /// With slips, by numbers and without the words between them; the movements of a sonata stand in their order.
    @Test func searchWithSlips() {
        #expect(list.search("moonlihgt").works.first?.id == "beethoven-op27-2")
        #expect(list.search("chopin op 28 no 4").works.map(\.id) == ["chopin-op28-4"])
        #expect(list.search("Schopin prelude e").works.first?.id == "chopin-op28-4")
        #expect(list.search("beethoven op 53").works.first?.id == "beethoven-op53")
        #expect(list.parts(of: "beethoven-op53").map(\.t) == ["Allegro con brio", "Introduzione", "Rondo"])
        #expect(list.parts(of: "chopin-op28-4").isEmpty)
        #expect(list["chopin-op28-4"]?.isTyped == true && list["chopin-op28-4"]?.mine == nil && list["chopin-waltz"]?.mine == "7" && list["chopin-op28-6"]?.isTyped == false)
        #expect(list.search("zwiefacher").works.isEmpty && list.search("zwiefacher").bare.isEmpty)
    }

    /// A piece that is known by its title alone has its page at IMSLP, also from the user's list after a new start.
    @Test func pageOfABareTitle() throws {
        let found = list.search("hahn reverie pour piano")
        #expect(found.works.isEmpty && found.bare.map(\.page) == ["Rêverie pour piano (Hahn, Reynaldo)"])
        #expect(list.search("godard au matin").bare.map(\.title) == ["Au matin, Op.83"])
        let one = try #require(found.bare.first), composer = list.name(one.c), root = scratch.appending(path: UUID().uuidString)
        Repertoire(root, list).put(OwnPiece(id: "own-1", title: one.title, composer: composer))
        let own = try #require(Repertoire(root, list).all.first)
        #expect(list.page(title: own.title, composer: own.composer) == "Rêverie pour piano (Hahn, Reynaldo)")
        #expect(list.page(title: "Au matin", composer: "Benjamin Godard") == "Au matin, Op.83 (Godard, Benjamin)")
        #expect(list.page(title: "Berceuse", composer: "Benjamin Godard") == nil)
    }

    /// A level that nobody gave shows how far it can be trusted. A better guess of a later list reaches the user's own pieces, too; what the user set stays, and so does a level that was taken away.
    @Test func guessedLevels() throws {
        func list(_ entry: Any...) -> PieceList { made(composers: [["name": "Godard", "given": "Benjamin"]], works: [], titles: [[0, "Berceuse"] + entry]) }
        let old = list(4.7), new = list(6.2, false, 5, 8), root = scratch.appending(path: UUID().uuidString), mine = Repertoire(root, old)
        #expect(old.bare.first?.guess?.text == "about 5" && new.bare.first?.guess?.text == "5 to 8" && new.bare.first?.page == nil)
        #expect(list(6.2, false, 6, 6).bare.first?.guess?.text == "about 6" && list(0, true).bare.first?.guess == nil)
        for id in ["guessed", "set", "none"] { mine.put(OwnPiece(id: id, title: "Berceuse", composer: "Benjamin Godard")) }
        #expect(mine["guessed"]?.level == 4.7 && mine["guessed"]?.isGuessed == true && mine["guessed"]?.playing == "about 5")
        for (id, level) in [("set", 3.0), ("none", nil)] { var own = try #require(mine[id]); (own.level, own.isGuessed, own.span) = (level, false, nil); mine.put(own) }
        let later = Repertoire(root, new)
        #expect(later["guessed"]?.level == 6.2 && later["guessed"]?.playing == "5 to 8" && later["set"]?.playing == "3.0" && later["none"]?.playing == nil)
    }

    /// Once the notes are there, a guess rests on them where few pieces of the composer are graded; another score is looked at anew.
    @Test func guessedFromTheNotes() throws {
        // Two trees: what the left hand strikes at once, and how many notes there are.
        let rule = try JSONDecoder().decode(LevelGuess.self, from: Data(#"{"start":4,"unknown":0,"words":{},"kinds":{},"small":[],"numbers":{},"notes":{"names":["left size","notes"],"start":5,"trees":[[[0,1.5,1,2],[-2],[2]],[[1,0,1,2],[-9],[0.5]]],"wide":1.2,"share":0.85}}"#.utf8))
        func sheet(_ left: Int) -> Sheet {
            var out = Sheet()
            out.bars = (0..<8).map { _ in
                Sheet.Bar(voices: (0...1).map { staff in Sheet.Voice(staff: staff, events: (0..<4).map { _ in Sheet.Event(pitches: (0..<(staff == 1 ? left : 1)).map { Sheet.Pitch(step: 21 + 14 * (1 - staff) + 2 * $0, alter: 0) }) }) })
            }
            return out
        }
        #expect(LevelNotes.counts(sheet(3))?["left size"] == 3 && LevelNotes.counts(sheet(3))?["right size"] == 1 && LevelNotes.counts(sheet(3))?["left three"] == 1 && LevelNotes.counts(Sheet()) == nil)
        let graded = (0..<10).map { ["id": "g\($0)", "c": 1, "t": "Piece \($0)", "play": 3, "sure": 1] as [String: Any] }
        let list = PieceList(packed(["composers": [["name": "Weaver", "given": "Ada"], ["name": "Known", "given": "Well"]], "works": graded, "titles": [[Any]]()]), rule: rule), root = scratch.appending(path: UUID().uuidString), mine = Repertoire(root, list)
        for (id, composer) in [("few", "Ada Weaver"), ("many", "Well Known"), ("without", "Ada Weaver")] {
            var own = OwnPiece(id: id, title: "Waltz", composer: composer)
            own.work = id == "without" ? nil : "three"
            mine.put(own)
        }
        #expect(mine.all.allSatisfy { $0.level == 4 && $0.isGuessed == true })
        mine.weigh { sheet($0 == "three" ? 3 : 1) }
        // 5 + 2 + 0.5 by the notes, 4 by the title.
        #expect(mine["few"]?.level == 7 && mine["few"]?.playing == "6 to 8" && mine["few"]?.byNotes == true)
        #expect(mine["many"]?.level == 4 && mine["many"]?.byNotes == false && mine["without"]?.byNotes == nil)
        #expect(Repertoire(root, list)["few"]?.level == 7)
        var own = try #require(mine["few"])
        own.work = "one"
        mine.put(own)
        mine.weigh { sheet($0 == "three" ? 3 : 1) }
        #expect(mine["few"]?.level == 3.6)
    }

    /// Guesses that are levels off do not move the next pieces once three played ones are graded.
    @Test func nextPiecesByGradedOnes() {
        func centre(_ graded: Int) -> Double {
            let own = (0..<graded).map { OwnPiece(id: "g\($0)", state: .can, title: "g", composer: "g", level: 4) } + (0..<4).map { OwnPiece(id: "x\($0)", state: .can, title: "x", composer: "x", level: 9, isGuessed: true) }
            return NextPieces(list: Self.many, own: own, unwanted: [], weak: [], reads: 3, day: 9000).centre
        }
        #expect(centre(3) == 4 * 0.62 && centre(2) == 9 * 0.62)
    }

    /// Put on the list, learned, kept ready: it comes back after a week, then after two, and all of it is there after a new start.
    @Test func keptReady() throws {
        let root = scratch.appending(path: UUID().uuidString), mine = Repertoire(root, list), work = try #require(list["chopin-op28-4"]), day = { Calendar.current.date(byAdding: .day, value: $0, to: .practice)! }
        #expect(mine.add(work).state == .want)
        mine.add(work, .can)
        var own = try #require(mine[work.id])
        #expect(mine.all.count == 1 && own.state == .can && own.learned != nil && own.title == "Prelude in E minor, Op. 28 No. 4" && own.composer == "Frédéric Chopin" && own.due == nil)
        own.pause = 7
        mine.put(own)
        mine.played(work.id)
        #expect(try Calendar.current.isDate(#require(mine[work.id]?.due), inSameDayAs: day(7)) && mine.due.isEmpty)
        // A week later.
        own = try #require(mine[work.id]); own.through = day(-7); own.played = [day(-7)]
        mine.put(own)
        #expect(mine.due.map(\.id) == [work.id])
        #expect(Repertoire(root, list).all == mine.all)
        mine.played(work.id)
        #expect(mine[work.id]?.pause == 14 && mine[work.id]?.played.count == 2 && mine.due.isEmpty)
        #expect(Repertoire(root, list).all == mine.all)
        mine.remove(work.id)
        #expect(Repertoire(root, list).all.isEmpty)
    }

    // MARK: Next pieces

    /// Ten composers of five periods with a piece of each level from 1 to 11, that train one thing each.
    private static let many = made(composers: (0..<10).map { ["name": "Composer \($0)"] }, works: (0..<10).flatMap { c in (1...11).map { level in
        ["id": "\(c)-\(level)", "c": c, "t": "Piece \(level)", "era": c % 5, "play": Double(level), "read": Double(level) * 0.8, "bars": 24, "trains": [["dynamics", "leaps", "runs", "chords"][(c + level) % 4]: 90], "scores": [["typed", "x"]]] as [String: Any]
    } })
    private func next(_ mine: Repertoire? = nil, within: Set<String>? = nil) -> NextPieces {
        NextPieces(list: Self.many, own: mine?.all ?? [], unwanted: mine?.unwanted ?? [], weak: [.dynamics, .leaps, .runs, .chords].map { .init(area: $0, share: nil, text: "\($0): hardly practised yet") }, reads: 4, day: 9000, within: within)
    }

    /// One for each weak area and one to read; one step harder they are harder; of two periods only those.
    @Test func harderAndOfTwoPeriods() {
        let usual = next().picks(), harder = next().picks(.init(shift: 1)), eras = next().picks(.init(eras: [0, 2]))
        func level(_ picks: [NextPieces.Pick]) -> Double { let own = picks.filter { $0.area != nil }.compactMap(\.work.play); return own.reduce(0, +) / Double(own.count) }
        #expect(usual.count == 5 && Set(usual.compactMap(\.area)) == [.dynamics, .leaps, .runs, .chords] && usual.last?.area == nil)
        #expect(usual.allSatisfy { $0.area == nil || $0.reason.contains("hardly practised yet") })
        #expect(level(harder) > level(usual), "\(level(usual)), one step harder \(level(harder))")
        #expect(eras.count > 2 && eras.filter { $0.area != nil }.allSatisfy { [.baroque, .romantic].contains($0.work.era) }, "\(eras.map(\.id))")
    }

    /// What is refused does not come back, nor what stands on the user's list; and with "Only from my books" nothing comes that is in none.
    @Test func refusedAndOnlyFromTheBooks() throws {
        let root = scratch.appending(path: UUID().uuidString), mine = Repertoire(root, Self.many)
        var was: Set<String> = []
        for _ in 0..<3 {
            let first = try #require(next(mine).picks().first).id
            #expect(!was.contains(first))
            mine.refuse(first)
            was.insert(first)
        }
        let again = Repertoire(root, Self.many)
        #expect(again.unwanted == was && was.isDisjoint(with: next(again).picks().map(\.id)))
        let own = try #require(next(again).picks().first)
        again.add(own.work)
        #expect(!next(again).picks().map(\.id).contains(own.id))
        let books: Set = ["1-4", "2-5", "3-6"], picks = next(within: books).picks()
        #expect(!picks.isEmpty && books.isSuperset(of: picks.map(\.id)), "\(picks.map(\.id))")
        #expect(next(within: []).picks().isEmpty)
    }
}

/// A list of pieces with these rows, packed as the app's own.
func made(composers: [[String: Any]], works: [[String: Any]], titles: [[Any]] = []) -> PieceList { PieceList(packed(["composers": composers, "works": works, "titles": titles])) }

func packed(_ rows: [String: Any]) -> URL {
    let file = scratch.appending(path: UUID().uuidString + ".list")
    do {
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        try ((JSONSerialization.data(withJSONObject: rows, options: .sortedKeys) as NSData).compressed(using: .lzma) as Data).write(to: file)
    } catch { Issue.record(error) }
    return file
}
