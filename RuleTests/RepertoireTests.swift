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

    /// Beside the many: two pieces that live from rubato, by composers of their own, and a waltz of the classical time, which does not.
    private static let singing = made(composers: (0..<13).map { ["name": "Composer \($0)"] }, works: (0..<10).flatMap { c in (1...11).map { level in
        ["id": "\(c)-\(level)", "c": c, "t": "Piece \(level)", "era": c % 5, "play": Double(level), "read": Double(level) * 0.8, "bars": 24, "trains": [["dynamics", "leaps", "runs", "chords"][(c + level) % 4]: 90], "scores": [["typed", "x"]]] as [String: Any]
    } } + [["id": "nocturne", "c": 10, "t": "Nocturne", "era": 2, "play": 5.0, "bars": 30, "tags": ["nocturne"]], ["id": "mazurka", "c": 11, "t": "Mazurka", "era": 2, "play": 5.0, "bars": 30, "tags": ["mazurka"]], ["id": "minuet", "c": 12, "t": "Waltz", "era": 1, "play": 5.0, "bars": 30, "tags": ["waltz"]]])
    private func chosen(_ wish: NextPieces.Wish) -> [NextPieces.Pick] { NextPieces(list: Self.singing, own: [], unwanted: [], weak: [.dynamics, .leaps, .runs, .chords].map { .init(area: $0, share: nil, text: "\($0): hardly practised yet") }, reads: 4, day: 9000).picks(wish) }

    /// One area that the user chose: several pieces for it, each by another composer, and none to read at sight.
    @Test func whatTheUserChoseToWorkOn() {
        let picks = chosen(.init(focus: [.leaps]))
        #expect(picks.count == 4 && Set(picks.map(\.work.c)).count == 4, "\(picks.map(\.id))")
        #expect(picks.allSatisfy { $0.area == .leaps && !$0.isSight && $0.reason == "Leaps" && $0.work.strength(.leaps) == 90 }, "\(picks.map(\.reason))")
    }
    /// Rubato stands in no score: pieces of a time and a kind that live from it.
    @Test func whatIsChosenBesideTheAreas() {
        let picks = chosen(.init(aims: ["rubato"]))
        #expect(Set(picks.map(\.id)) == ["nocturne", "mazurka"] && picks.allSatisfy { $0.reason == "Rubato" && $0.area == nil && !$0.isSight }, "\(picks.map(\.id))")
    }
    /// With reading chosen, too, one to read comes last.
    @Test func readingIsChosenBesideAnAim() {
        let picks = chosen(.init(aims: ["rubato", "sight"]))
        #expect(picks.dropLast().allSatisfy { $0.reason == "Rubato" } && picks.count == 3 && picks.last?.isSight == true, "\(picks.map(\.reason))")
    }
    /// Reading alone: five to choose from, by five composers, none longer than 40 bars.
    @Test func readingAloneIsChosen() {
        let picks = chosen(.init(aims: ["sight"]))
        #expect(picks.count == 5 && Set(picks.map(\.work.c)).count == 5 && picks.allSatisfy { $0.isSight && $0.area == nil && $0.work.bars! <= 40 }, "\(picks.map(\.id))")
    }

    /// Well below the hardest that were played, so that each is learned in a short time; before any was played, a step above what is read.
    @Test func howHardTheNextOnesAre() {
        func centre(_ levels: [Double], days: [Int] = [], reads: Double? = nil) -> Double {
            let own = levels.enumerated().map { index, level in
                var one = OwnPiece(id: "own-\(index)", title: "A", composer: "B")
                (one.state, one.level) = (.can, level)
                if days.indices.contains(index) { (one.begun, one.learned) = (Date(timeIntervalSinceReferenceDate: 0), Date(timeIntervalSinceReferenceDate: 86400 * Double(days[index]))) }
                return one
            }
            return NextPieces(list: Self.many, own: own, unwanted: [], weak: [], reads: reads, day: 9000).centre
        }
        #expect(centre([], reads: 4) == 5 && centre([]) == 3 && centre([], reads: 11) == 8)
        #expect((5.0...6.5).contains(centre([2, 5, 9])), "\(centre([2, 5, 9])), of 9 at most")
        #expect(centre([1]) == 1)
        // The last two took a few days each: a little harder. Two months each: a little easier.
        #expect(centre([8, 9], days: [5, 5]) > centre([8, 9], days: [20, 20]) && centre([8, 9], days: [60, 60]) < centre([8, 9], days: [20, 20]))
        #expect(centre([8, 9], days: [20, 20]) == centre([8, 9]))
    }

    // MARK: The most listed pieces

    private static let named = made(composers: [["name": "A"]], works: [
        ["id": "three", "c": 0, "t": "T", "era": 2, "play": 5.5, "lists": 3, "tags": ["waltz"]], ["id": "nine", "c": 0, "t": "T", "era": 0, "play": 5.0, "lists": 9, "rank": 7], ["id": "nineToo", "c": 0, "t": "T", "era": 2, "play": 5.2, "lists": 9, "rank": 2, "tags": ["nocturne", "waltz"]],
        ["id": "nineUnranked", "c": 0, "t": "T", "play": 5.9, "lists": 9], ["id": "none", "c": 0, "t": "T", "play": 5.0], ["id": "whole", "c": 0, "t": "T", "play": 5.0, "lists": 20, "tags": ["set"]], ["id": "six", "c": 0, "t": "T", "play": 6.0, "lists": 12], ["id": "unknown", "c": 0, "t": "T", "lists": 30],
    ])
    private func most(_ filter: PieceList.Most, centre: Double? = nil, without own: Set<String> = []) -> [String] { Self.named.most(filter, centre: centre, without: own).map(\.id) }

    /// Those in the most lists first; of the same number the one with the better place. A whole set is no piece to learn.
    @Test func theMostListedStandFirst() {
        #expect(most(.init(level: 5)) == ["nineToo", "nine", "nineUnranked", "three"])
        #expect(most(.init(level: 6)) == ["six"], "a piece at the edge belongs to the level that begins there")
        #expect(most(.init()).first == "six" && most(.init()).count == 5)
        #expect(Self.named.levels == [5, 6])
    }
    /// About the user's own level: one below and one above.
    @Test(arguments: [(5.0, ["nineToo", "nine", "nineUnranked", "three"]), (6.5, ["six", "nineUnranked", "three"]), (7, ["six"])] as [(Double, [String])]) func aboutTheUsersOwnLevel(_ centre: Double, _ ids: [String]) { #expect(most(.init(), centre: centre) == ids) }
    @Test func someOfThemAlone() {
        #expect(most(.init(level: 5, eras: [2])) == ["nineToo", "three"])
        #expect(most(.init(level: 5, kinds: ["nocturne", "fugue"])) == ["nineToo"])
        #expect(most(.init(level: 5), without: ["nineToo"]) == ["nine", "nineUnranked", "three"])
    }

    // MARK: Why a piece is liked

    /// The reasons that stand below the stars: its kind, what it trains most of all, its time, whether it is short or long, its key, its composer.
    @Test(arguments: [
        ("Nocturne in E minor", 30, ["nocturne", "chords", "set"], ["leaps": 80, "voicing": 95, "runs": 74], ["Nocturne", "Voicing", "Leaps", "Romantic", "Short", "Minor", "Chopin"]),
        ("Polonaise in A♭ major", 150, ["polonaise"], [:], ["Polonaise", "Romantic", "Long", "Major", "Chopin"]), ("Berceuse", 41, [], ["pedal": 75], ["Pedal", "Romantic", "Chopin"]),
    ] as [(String, Int, [String], [String: Int], [String])]) func theReasonsOfAPiece(_ title: String, _ bars: Int, _ tags: [String], _ trains: [String: Int], _ names: [String]) throws {
        let list = made(composers: [["name": "Chopin"]], works: [["id": "one", "c": 0, "t": title, "era": 2, "bars": bars, "tags": tags, "trains": trains]])
        #expect(list.tags(of: try #require(list["one"])).map(\.name) == names)
    }
    /// At most five things that it trains.
    @Test func notMoreThanFiveThingsThatItTrains() throws {
        let list = made(composers: [["name": "Chopin"]], works: [["id": "one", "c": 0, "t": "T", "trains": ["leaps": 76, "voicing": 77, "runs": 78, "chords": 79, "octaves": 80, "pedal": 81]]])
        #expect(list.tags(of: try #require(list["one"])).filter { $0.group == .trains }.map(\.value) == ["pedal", "octaves", "chords", "runs", "voicing"])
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
