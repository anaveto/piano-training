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

    /// What the hands have to do in four bars, counted by hand: a quarter lasts 0.6 s, whatever tempo is written. Of notes in a time each counts itself and those after it.
    @Test func whatIsCountedInTheNotes() throws {
        var music = sheet([(0, "D5+F#5+A5:4 A4:4 D5:4 D5:4 | E5:4 F#5:8 G5:8 r:4 C5:4 | D5+D6:2 A5:2 | E5:8t D5:8t C#5:8t D5:2."), (1, "D3:4 A3:4 F#3:4 A3:4 | A2:1 | D3:2 A3:2 | D2+D3:1"), (1, " | E3:2 G3:2 | | ")], sharps: 2)
        music.tempo = 63
        music.bars[2].sharps = -1
        music.bars[2].voices[0].events[1].marks = ["trill"]
        let counts = try #require(LevelNotes.counts(music))
        let hands: [(name: String, right: Double, left: Double)] = [
            ("size", 17 / 14, 11 / 9), ("three", 1 / 14, 0), ("span", 12, 12), ("octaves", 1 / 14, 1 / 9), ("move", 87 / 26, 53 / 8), ("move90", 8, 13), ("speed90", 40 / 3, 85 / 6), ("leaps", 2 / 13, 1 / 4),
            ("strokes50", 2, 1), ("strokes90", 2, 2), ("notes90", 2, 1.5), ("repeats", 1 / 13, 0), ("range", 17, 19), ("keys", 9, 7), ("held", 0, 1 / 11)
        ]
        for (name, right, left) in hands {
            #expect([right, left, max(right, left), min(right, left)].elementsEqual(["right ", "left ", "most ", "least "].map { counts[$0 + name] ?? -1 }) { abs($0 - $1) < 0.001 }, "\(name): \(["right ", "left "].map { counts[$0 + name] ?? -1 })")
        }
        // 28 notes, struck at 15 moments; C natural in D major and C sharp in F major are not in the key.
        let whole: [(name: String, value: Double)] = [
            ("notes", 3.3322), ("dense90", 4.5), ("together", 23 / 15), ("left share", 11 / 28), ("black", 4 / 28), ("signs", 1.5), ("keys used", 2.3354), ("keys", 16), ("high", 86), ("low", 38), ("rhythm", 1.7783),
            ("tuplets", 3 / 24), ("ornaments", 1 / 24), ("strange", 2 / 28)
        ]
        for (name, own) in whole { #expect(abs((counts[name] ?? -1) - own) < 0.001, "\(name): \(counts[name] ?? -1)") }
        // 16 quarters; the last note may be let go a little early.
        let seconds = exp(counts["seconds"] ?? 0)
        #expect((9.2...9.61).contains(seconds) && abs((counts["density"] ?? 0) - 28 / seconds) < 0.001)
    }

    /// The trees add up to a level of the scale, whatever they say; a file that counts something else than the app is not used.
    @Test(arguments: [("notes", 2.0, 7.0), ("notes", 20, 11), ("notes", -20, 0.1), ("a later count", 2, nil)] as [(String, Double, Double?)]) func aLevelFromTheNotes(_ name: String, _ adds: Double, _ level: Double?) throws {
        let notes = try JSONDecoder().decode(LevelNotes.self, from: Data(#"{"names":["\#(name)"],"start":5,"trees":[[[0,3,1,2],[-9],[\#(adds)]]],"wide":1.5,"share":0.5}"#.utf8))
        let bar = "C4:4 D4:4 E4:4 F4:4", music = sheet([(0, Array(repeating: bar, count: 8).joined(separator: " | "))])
        #expect(notes.level(music) == level)
        // Half of it by the title, which says 4; it is shown from 0 to 12 at most.
        let guess = notes.guess(music, beside: Guess(level: 4, span: nil))
        #expect(guess?.level == level.map { ($0 + 4) / 2 } && guess?.span == [7: [4, 7], 11: [6, 9], 0.1: [1, 4]][level ?? 0])
        #expect(notes.guess(music, beside: Guess(level: 12, span: nil))?.span?.last == [7: 11, 11: 12, 0.1: 8][level ?? 0])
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
