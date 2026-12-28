// Checks the list of pieces: search, the user's own list and its files, and the choice of next pieces.
//   check-repertoire LIST FOLDER     LIST: Repertoire.list; FOLDER: empty.
import Foundation
import os

let log = Logger(subsystem: "check", category: "check")
var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}

@MainActor func go() throws {
    let list = PieceList(URL(fileURLWithPath: CommandLine.arguments[1])), folder = URL(fileURLWithPath: CommandLine.arguments[2])
    print(list.works.count, "works,", list.bare.count, "titles,", list.composers.count, "composers")
    check(PieceList.split("Chopin, Op.9/2 – Nocturne; K331; Dvořák ♭") == ["chopin", "9", "2", "nocturne", "k", "331", "dvorak", "flat"], "split")
    check(PieceList.slips(Array("moonlihgt".utf8), Array("moonlight".utf8), most: 2) == 1, "two letters in the wrong order are one slip")
    check(PieceList.slips(Array("bach".utf8), Array("brahms".utf8), most: 2) > 2, "too many slips")
    check(PieceList.sound("schostakowitsch") == PieceList.sound("shostakovich") && PieceList.sound("tschaikowsky") == PieceList.sound("tchaikovsky") && PieceList.sound("rachmaninow") == PieceList.sound("rachmaninoff"), "names as they sound")
    func first(_ text: String) -> String { list.search(text).works.first.map { "\(list.composer($0)): \($0.title)" } ?? "nothing" }
    // What is asked, and what the first piece has to have in its name.
    for (asked, has) in [("moonlihgt", ["Beethoven"]), ("chopin noctrune", ["Chopin", "Nocturne"]), ("bwv 846", ["Bach", "846"]), ("schostakowitsch", ["Shostakovich"]), ("chopin op 9/2", ["Chopin", "Nocturne", "9", "2"]),
                         ("chopin op28 no4", ["Chopin", "Prelude", "28", "4"]), ("clair de lune", ["Debussy"]), ("fur elise", ["Beethoven"]), ("k 545", ["Mozart", "545"]), ("khachaturian toccata", ["Khachaturian", "Toccata"]),
                         ("tschaikowsky", ["Tchaikovsky"]), ("rachmaninow prelude cis", ["Rachmaninoff"]), ("scarlatti k 95", ["Scarlatti", "95"]), ("gnossienne", ["Satie"]), ("the entertainer", ["Joplin"]), ("chop", ["Chopin"])] {
        let start = Date(), found = first(asked), time = Int(Date().timeIntervalSince(start) * 1000)
        check(has.allSatisfy { found.localizedCaseInsensitiveContains($0) }, "“\(asked)” finds \(found) in \(time) ms")
    }
    check(list.search("").works.isEmpty && list.search("  ,").works.isEmpty, "nothing asked, nothing found")
    check(list.search("xqzwvut").works.isEmpty, "no such word")
    // Every level from the easiest to the hardest.
    let levels = list.works.compactMap(\.play)
    check(levels.min()! >= 0 && levels.max()! <= 12, "levels from \(levels.min()!) to \(levels.max()!)")

    Repertoire.shared = Repertoire(folder, list)
    let mine = Repertoire.shared
    let text = "Chopin Prelude op 28 no 4\nDebussy Clair de lune\nNobody Knows This Piece At All\n"
    let taken = mine.take(Data(text.utf8))
    check(taken.count + taken.unclear.count == 3 && taken.unclear.contains { $0.line.hasPrefix("Nobody") }, "a list of lines: \(taken.count) in, unclear: \(taken.unclear.map(\.line))")
    var hand = OwnPiece(id: "own-1", title: "A “piece”, with a comma", composer: "Me, myself")
    hand.note = "two\nlines"
    mine.move(&hand, .learning)
    mine.put(hand)
    let before = mine.all, table = mine.table(), whole = try mine.whole()
    let rows = Repertoire.rows(table)
    check(rows.count == before.count + 1 && rows.last?.dropFirst().first == hand.title && rows.last?[9] == hand.note, "the table reads back, with commas, quotation marks and line ends")
    let other = Repertoire(folder.appending(path: "other"), list)
    check(other.take(whole).count == before.count && other.all == before, "the whole file reads back")
    let third = Repertoire(folder.appending(path: "third"), list), again = third.take(Data(table.utf8))
    check(again.count == before.count - 1 && again.unclear.count == 1 && Set(third.all.map(\.id)) == Set(before.map(\.id)).subtracting([hand.id]), "the table reads back into the list")
    check(Repertoire(folder, list).all == before, "it is there after a new start")

    // What stays ready comes back later each time, without an end.
    if let work = list.works.first(where: { $0.play != nil }) {
        var own = mine.add(work, .can)
        own.pause = 7
        own.learned = Calendar.current.date(byAdding: .day, value: -8, to: .practice)
        mine.put(own)
        check(mine.due.contains { $0.id == work.id }, "due after its pause")
        mine.played(work.id)
        check(mine[work.id]?.pause == 14 && !mine.due.contains { $0.id == work.id }, "played: comes back after 14 days")
        // Played in Pieces: a part of it is a day, the whole makes it one that can be played.
        if var own = mine[work.id] {
            (own.work, own.state, own.played, own.through, own.pause) = ("a work", .learning, [], nil, nil)
            mine.put(own)
            mine.worked(on: "a work", isWhole: false)
            check(mine[work.id]?.played.count == 1 && mine[work.id]?.state == .learning && mine[work.id]?.through == nil, "a part played in Pieces: the day is kept, no more")
            mine.worked(on: "a work", isWhole: true)
            check(mine[work.id]?.played.count == 1 && mine[work.id]?.state == .can && mine[work.id]?.learned != nil && mine[work.id]?.through != nil, "played from beginning to end: can play")
            mine.worked(on: "another", isWhole: true)
        }
        mine.remove(work.id)
    }

    // The app changes the status by itself, says from what, and it can be undone; then it stays as the user has it.
    if let work = list.works.first(where: { $0.play != nil }) {
        let root = folder.appending(path: "moved"), kept = Repertoire(root, list)
        kept.begin(work, in: "a score")
        check(kept[work.id]?.state == .learning && kept[work.id]?.moved?.from == nil && kept[work.id]?.moved != nil && kept[work.id]?.begun != nil, "worked on: learning, and it says so")
        kept.undoMove(work.id)
        check(kept.all.isEmpty, "undone: it is not on the list, as before")
        kept.begin(work, in: "a score")
        kept.worked(on: "a score", isWhole: false)
        kept.undoMove(work.id)
        check(kept[work.id]?.state == .want && kept[work.id]?.work == "a score" && kept[work.id]?.begun == nil && kept[work.id]?.played.count == 1, "undone after a day of work: the day and the score are kept")
        kept.begin(work, in: "a score")
        check(kept[work.id]?.state == .want, "undone, the app leaves the status alone")
        kept.add(work, .learning)
        check(kept[work.id]?.moved == nil, "set by the user: nothing to undo")
        kept.worked(on: "a score", isWhole: true)
        check(Repertoire(root, list)[work.id]?.state == .can && kept[work.id]?.moved?.from == .learning && kept[work.id]?.learned != nil, "played from beginning to end: can play, and it says so")
        kept.undoMove(work.id)
        check(kept[work.id]?.state == .learning && kept[work.id]?.learned == nil && kept[work.id]?.played.count == 1, "undone: learning, the day is kept")
        kept.worked(on: "a score", isWhole: true)
        check(kept[work.id]?.state == .learning, "played once more, it stays so")
    }

    // The days until a piece comes back are the user's, for every status.
    if let work = list.works.first(where: { $0.play != nil }) {
        let kept = Repertoire(folder.appending(path: "ready"), list)
        for (state, pause, isSteady) in [(OwnPiece.State.want, 1, true), (.learning, 3, false), (.once, 45, true), (.can, 400, false)] {
            let last = Calendar.current.date(byAdding: .day, value: -pause, to: .practice)!
            kept.put({ var own = kept.add(work, state); (own.pause, own.isSteady, own.played, own.through, own.before) = (pause, isSteady ? true : nil, [last], state == .can ? last : nil, nil); return own }())
            let isDue = kept.due.map(\.id) == [work.id]
            kept.played(work.id)
            check(isDue && kept.due.isEmpty && kept[work.id]?.pause == (isSteady ? pause : 2 * pause), "\(state.rawValue): back after \(pause) days, then after \(kept[work.id]?.pause ?? 0)")
        }
        let new = OwnPiece(id: "x", title: "x", composer: "", added: Calendar.current.date(byAdding: .day, value: -8, to: .practice)!, pause: 7)
        check(new.due.map { $0 <= .practice } ?? false && OwnPiece(id: "x", title: "x", composer: "").due == nil, "never played: from the day on which it was added; without days it does not come back")
    }

    // The days: taken back, entered afterwards, also from before the app was there.
    if let work = list.works.first(where: { $0.play != nil }) {
        let kept = Repertoire(folder.appending(path: "days"), list), years = Calendar.current.date(from: DateComponents(year: 2011, month: 3, day: 5))!
        func day(_ back: Int) -> Date { Calendar.current.date(byAdding: .day, value: -back, to: Calendar.current.startOfDay(for: .practice))! }
        var own = kept.add(work, .can)
        (own.pause, own.learned) = (7, day(9))
        kept.put(own)
        kept.played(work.id)
        check(kept[work.id]?.pause == 14 && kept[work.id]?.isPlayed(on: .practice) ?? false, "played today")
        kept.takeBack(work.id, .practice)
        check(kept[work.id]?.pause == 7 && kept[work.id]?.played == [] && kept[work.id]?.through == nil && kept.due.count == 1, "taken back: no day, and it is due as before")
        kept.played(work.id, on: day(1))
        kept.played(work.id, on: years)
        check(kept[work.id]?.played.count == 2 && kept[work.id]?.through == day(1), "two days entered: the later one counts for when it comes back")
        kept.takeBack(work.id, day(1))
        check(kept[work.id]?.through == years && Repertoire(folder.appending(path: "days"), list)[work.id]?.played == [years], "the later one deleted: the one from 2011 is left, also after a new start")
        // Three pieces learned in a week each: the suggestions get harder by the same, in 2011 as today.
        func centre(_ end: Date) -> Double {
            let own = (0..<3).map { number in
                var one = OwnPiece(id: "x\(number)", state: .can, title: "x", composer: "x", level: 6)
                (one.begun, one.learned) = (Calendar.current.date(byAdding: .day, value: -7, to: end), end)
                return one
            }
            return NextPieces(list: list, own: own, unwanted: [], weak: [], reads: 3, day: 9000).centre
        }
        check(centre(years) == centre(.practice) && centre(years) > 6 * 0.62 + 0.8, "learned in 2011 or now, the level is the same: \(centre(years))")
        var old = OwnPiece(id: "y", state: .can, title: "y", composer: "y", level: 6)
        check(NextPieces(list: list, own: [old], unwanted: [], weak: [], reads: 3, day: 9000).centre == { old.learned = years; return NextPieces(list: list, own: [old], unwanted: [], weak: [], reads: 3, day: 9000).centre }(), "the level of a piece counts with any date and without one")
    }

    // Suggestions for someone at every level, from who has played nothing to the hardest pieces.
    let weak: [NextPieces.Weak] = [.init(area: .dynamics, share: nil, text: "Dynamic control: hardly practised yet"), .init(area: .leaps, share: 0.2, text: "Leaps: 20 % right"),
                                   .init(area: .syncopation, share: 0.31, text: "Syncopation: 31 % right"), .init(area: .cross, share: 0.59, text: "Cross rhythms: 59 % right")]
    for level in [0, 1, 3, 5, 7, 8.5, 10, 11.5] {
        let own: [OwnPiece] = level == 0 ? [] : [OwnPiece(id: "x", state: .can, title: "x", composer: "x", level: level)]
        for shift in [-3, 0, 3] {
            let reads = level == 0 ? 0 : level * 0.55, next = NextPieces(list: list, own: own, unwanted: [], weak: weak, reads: reads, day: 9000), picks = next.picks(.init(shift: shift))
            check(picks.allSatisfy { ($0.area == nil ? $0.work.read! - max(0, reads + 0.5 * Double(shift)) : $0.work.play! - max(0.3, next.centre + 0.9 * Double(shift))) <= 1.75 }, "nothing far too hard for \(level), shift \(shift)")
            check(picks.count >= 3 && Set(picks.map { $0.work.c }).count == picks.count, "plays \(level), shift \(shift): " + picks.map { "\(list.composers[$0.work.c].name) \($0.work.n ?? $0.work.t) \($0.work.play ?? -1) [\($0.area?.rawValue ?? "sight")]" }.joined(separator: " · "))
        }
    }
    let next = NextPieces(list: list, own: [], unwanted: [], weak: weak, reads: 4, day: 9000)
    for stay in NextPieces.Stay.allCases {
        let picks = next.picks(.init(stay: stay)).filter { $0.area != nil }
        check(!picks.isEmpty && picks.allSatisfy { $0.work.bars.map(stay.bars.contains) ?? (stay == .weeks) }, "to learn in \(stay.rawValue): " + picks.map { "\($0.work.title), \($0.work.bars ?? 0) bars" }.joined(separator: " · "))
    }
    // More of them: no piece twice, the first ones stay, and all of the weak areas have their turn.
    do {
        let all = Trained.allCases.map { NextPieces.Weak(area: $0, share: nil, text: $0.name) }, many = NextPieces(list: list, own: [], unwanted: [], weak: all, reads: 4, day: 9000)
        for wish in [NextPieces.Wish(), .init(focus: [.octaves]), .init(aims: [PieceAim.sight.id])] {
            let first = many.picks(wish), more = many.picks(wish, turns: 4)
            check(more.picks.prefix(first.count).map(\.id) == first.map(\.id) && more.picks.count >= 3 * first.count && Set(more.picks.map(\.id)).count == more.picks.count && !more.isAll, "more pieces: \(first.count), then \(more.picks.count)")
        }
        check(Set(many.picks(.init(), turns: 4).picks.compactMap(\.area)) == Set(Trained.allCases), "in four turns every area")
        var few = next
        few.within = Set(next.picks().map(\.id))
        check(few.picks(.init(), turns: 9).isAll, "nothing more fits")
    }
    // The level as a number of the user's own stands over what the pieces say.
    for level in [0.5, 4, 8.5, 11.5] {
        for stay in NextPieces.Stay.allCases {
            var wish = NextPieces.Wish(stay: stay)
            wish.level = level
            let picks = next.picks(wish).filter { !$0.isSight }
            // Hardly any beginner's piece is long enough for months: then nothing comes, not something else.
            let isThere = list.works.contains { $0.trains != nil && $0.play.map { abs($0 - level) <= 1.7 } ?? false && $0.bars.map(stay.bars.contains) ?? (stay == .weeks) }
            check(wish.aim(next.centre) == level && picks.isEmpty != isThere && picks.allSatisfy { abs($0.work.play! - level) <= 3 }, "level \(level), \(stay.rawValue): " + picks.map { "\($0.work.title) \($0.work.play ?? 0)" }.joined(separator: " · "))
        }
    }
    check(NextPieces.Wish(shift: 1).aim(5) == 5.9 && NextPieces.Wish(stay: .months).aim(5) == 6.5, "without a number of the user's it goes by the pieces")
    // Pieces of which it is not known what they train come when they are asked for, beside the others.
    for stay in NextPieces.Stay.allCases {
        for focus in [Set<Trained>(), [.leaps]] {
            var wish = NextPieces.Wish(focus: focus, stay: stay)
            let before = next.picks(wish)
            wish.unknown = true
            let picks = next.picks(wish), new = picks.filter { $0.work.trains == nil }
            check(before.allSatisfy { $0.isSight || $0.work.trains != nil } && !new.isEmpty && picks.contains { $0.area != nil } && new.allSatisfy { $0.isSight || $0.reason == "What it trains is not known" }, "\(stay.rawValue), \(focus.isEmpty ? "weakest areas" : "leaps"), also not known: " + new.map { "\($0.work.title) \($0.work.play ?? 0)" }.joined(separator: " · "))
        }
    }
    // A level for pieces that nobody has graded, where the list brings it.
    if list.bare.contains(where: { $0.level != nil }) {
        check(list.bare.allSatisfy { $0.level.map { (0...11).contains($0) } ?? false }, "every bare title has a level")
        for (title, composer, range) in [("Transcendental Étude no. 13", "Franz Liszt", 8.0...11.0), ("Little Waltz for Children", "Unknown Person", 0.0...4.5), ("chopin nocturne in c", "", 5.0...8.5)] {
            let level = list.guess(title, by: composer)
            check(level.map(range.contains) ?? false, "\(title), \(composer): about \(level.map { String(format: "%.1f", $0) } ?? "none")")
        }
    }
    // What a piece took corrects its level for the user.
    do {
        let even = OwnLevels(tries: ["a": (3, 8), "b": (5, 16), "c": (4, 11.3), "d": (6, 22.6)])
        check(even.shift.isEmpty, "pieces that took what their level says: nothing changes")
        let one = OwnLevels(tries: ["a": (3, 8), "b": (5, 16), "c": (4, 11.3), "d": (6, 22.6), "e": (4, 34), "f": (5, 6)])
        check(one.shift.keys.sorted() == ["e", "f"] && one.shift["e"]! > 0.9 && one.shift["f"]! < -0.9, "three times the practice: a level harder; a third of it: a level easier \(one.shift)")
        check(OwnLevels(tries: ["a": (3, 8), "e": (4, 34), "f": (5, 6)]).shift.isEmpty, "three pieces are too few to compare")
    }
    // Sorted and filtered, by the search as in the own list; what is not known comes last or by itself.
    do {
        let kept = Repertoire(folder.appending(path: "sorted"), list), found = list.search("chopin", most: .max).works, bare = list.search("chopin", most: .max).bare
        func sorted(_ order: PieceOrder) -> [ListedPiece] { order.arranged(found, kept.facts) }
        check(sorted(.init()).map(\.id) == found.map(\.id) && found.count > 60, "as found: \(found.count) pieces")
        for (sort, isRight) in [(PieceOrder.Sort.easiest, { $0.play ?? 99 <= $1.play ?? 99 }), (.hardest, { $0.play ?? -1 >= $1.play ?? -1 }), (.shortest, { $0.bars ?? 9999 <= $1.bars ?? 9999 }), (.longest, { $0.bars ?? -1 >= $1.bars ?? -1 }), (.oldest, { $0.era?.rawValue ?? 9 <= $1.era?.rawValue ?? 9 }), (.newest, { $0.era?.rawValue ?? -1 >= $1.era?.rawValue ?? -1 }), (.title, { $0.title.lowercased() <= $1.title.lowercased() })] as [(PieceOrder.Sort, (ListedPiece, ListedPiece) -> Bool)] {
            let all = sorted(.init(sort: sort))
            check(Set(all) == Set(found) && all.count == found.count && zip(all, all.dropFirst()).allSatisfy(isRight), "\(sort.rawValue): \(all.first?.title ?? "") to \(all.last?.title ?? "")")
        }
        let some = sorted(.init(levels: [0, 4], eras: [ListedPiece.Era.romantic.rawValue], sizes: [0]))
        check(!some.isEmpty && some.allSatisfy { [0, 4].contains(Int($0.play!)) && $0.era == .romantic && $0.bars! <= 40 }, "level 0 to 1 and 4 to 5, romantic, up to 40 bars: \(some.count)")
        let parts = [0, 1, 2, PieceOrder.unknown].map { sorted(.init(sizes: [$0])).count }
        check(parts.reduce(0, +) == found.count && parts.allSatisfy { $0 > 0 }, "every piece has a length or it is not known: \(parts)")
        check(PieceOrder(levels: [6]).arranged(bare, kept.facts).allSatisfy { $0.level.map { Int($0) == 6 } ?? false } && PieceOrder(levels: [11]).takes(.init(level: 12)), "titles that nobody has graded go by their estimate; 12 belongs to 11")
        kept.add(found[0], .can)
        kept.put(OwnPiece(id: "own-2", title: "By hand", composer: "Somebody", level: 0.5))
        check(PieceOrder(sort: .easiest).arranged(kept.all, kept.facts).first?.id == "own-2" && PieceOrder(eras: [PieceOrder.unknown]).arranged(kept.all, kept.facts).map(\.id) == ["own-2"], "the own list, with a piece by hand")
        check(PieceOrder(sort: .hardest, levels: [4, 5], eras: [2, -1]).said == "Hardest first · level 4 to 5, 5 to 6 · Romantic, not known", PieceOrder(sort: .hardest, levels: [4, 5], eras: [2, -1]).said ?? "")
    }
    // The user's words over the list's: kept, used by the suggestions, and put back.
    do {
        let root = folder.appending(path: "corrected"), kept = Repertoire(root, list)
        var now = next
        func picks(_ shift: Int, _ wish: NextPieces.Wish = .init()) -> [NextPieces.Pick] { var wish = wish; wish.shift = shift; now.corrections = kept.corrections; return now.picks(wish) }
        let one = picks(0)[0].work, bare = list.works.first { $0.trains == nil && abs(($0.play ?? 0) - next.centre) < 0.3 && $0.sure ?? 0 < 3 && $0.bars == nil }!
        kept.correct(one.id) { ($0.title, $0.play) = ("My own title", 10) }
        kept.correct(bare.id) { $0.trains = [Trained.octaves.rawValue, Trained.leaps.rawValue] }
        check(kept.work(one.id)?.title == "My own title" && kept.work(one.id)?.playing == "10.0" && kept.corrected(matching: "my own tit").map(\.id) == [one.id], "title and level by the user, found by that title")
        check(!picks(0).contains { $0.id == one.id }, "a piece set to level 10 is no longer suggested at \(next.centre)")
        check(kept.work(bare.id)?.trained == [.octaves, .leaps] && picks(0, .init(focus: [.octaves])).contains { $0.id == bare.id }, "what it trains was not known: said by the user, it is suggested for that (\(bare.title))")
        let own = kept.add(kept.work(one.id)!, .can)
        check(own.title == one.title && kept.title(own) == "My own title" && kept.level(own) == 10, "on the list with the user's words, and the list's are not lost")
        var plays = next
        (plays.own, plays.corrections) = ([own], kept.corrections)
        check(abs(plays.centre - 6.2) < 0.01, "the user's level of a piece that can be played moves the suggestions: \(plays.centre)")
        let whole = try kept.whole(), other = Repertoire(folder.appending(path: "corrected-2"), list)
        _ = other.take(whole)
        check(Repertoire(root, list).corrections == kept.corrections && other.corrections == kept.corrections, "there after a new start, and out of a file")
        for id in [one.id, bare.id] { kept.correct(id) { $0 = Correction() } }
        check(kept.corrections.isEmpty && kept.work(one.id)?.title == one.title && kept.work(one.id)?.play == one.play, "as in the list again")
        kept.correct("own-1") { $0.trains = [Trained.runs.rawValue] }
        kept.put(OwnPiece(id: "own-1", title: "By hand", composer: ""))
        kept.remove("own-1")
        check(kept.corrections.isEmpty, "a piece by hand takes them with it")
    }
    // What version 35 wrote is read, and what is written now has all that 35 reads, in its form.
    do {
        struct Then: Decodable {
            struct Piece: Decodable { let id: String, state: OwnPiece.State, title: String, composer: String, level: Double?, isGuessed: Bool?, added: Date, begun: Date?, learned: Date?, played: [Date], book: String, note: String, pause: Int?, work: String?, through: Date? }
            let version: Int, pieces: [Piece], unwanted: Set<String>, seen: Set<String>?, ratings: [String: Rating]?, taste: Taste?
        }
        let root = folder.appending(path: "then"), text = "{\"version\":1,\"unwanted\":[\"chopin-op28-7\"],\"seen\":[],\"pieces\":[{\"id\":\"chopin-op28-4\",\"state\":\"Can play\",\"title\":\"Prelude\",\"composer\":\"Chopin\",\"level\":4.5,\"added\":788000000,\"learned\":788100000,\"played\":[788100000],\"book\":\"HN 73\",\"note\":\"slowly\",\"pause\":28,\"through\":788100000}]}"
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: root.appending(path: "repertoire.json"))
        let kept = Repertoire(root, list)
        check(kept.all.count == 1 && kept.all[0].pause == 28 && kept.all[0].note == "slowly" && kept.unwanted == ["chopin-op28-7"], "the file of version 35 opens")
        kept.correct("chopin-op28-4") { $0.play = 5 }
        kept.played("chopin-op28-4")
        let then = try JSONDecoder().decode(Then.self, from: Data(contentsOf: root.appending(path: "repertoire.json")))
        check(then.pieces.count == 1 && then.pieces[0].book == "HN 73" && then.pieces[0].level == 4.5 && then.pieces[0].played.count == 2, "version 35 opens the file of now")
    }
    // The most listed pieces, level by level.
    for level in [PieceList.Most.own] + Array(0...11) {
        var most = PieceList.Most()
        most.level = level
        let found = list.most(most, centre: 4.5, without: [])
        check(!found.isEmpty && zip(found, found.dropFirst()).allSatisfy { $0.lists! >= $1.lists! }, "most listed, level \(level): " + found.prefix(4).map { "\(list.composer($0)) \($0.title) \($0.lists!)" }.joined(separator: " · "))
    }
    do {
        let all = (0...11).map { level in
            var most = PieceList.Most()
            most.level = level
            return Set(list.most(most, centre: nil, without: []).map(\.id))
        }
        check(all.reduce(0) { $0 + $1.count } == all.reduce(Set()) { $0.union($1) }.count, "no piece stands at two levels")
    }
    // Everything else that can be worked on: the manners, sight reading, and each kind.
    for aim in [PieceAim.rubato, .cantabile] + list.kinds.map(PieceAim.kind) {
        var wish = NextPieces.Wish()
        wish.aims = [aim.id]
        let picks = next.picks(wish)
        check(!picks.isEmpty && picks.allSatisfy { aim.holds($0.work) }, "\(aim.name): " + picks.map { "\(list.composers[$0.work.c].name) \($0.work.title) \($0.work.play ?? 0)" }.joined(separator: " · "))
    }
    do {
        var wish = NextPieces.Wish()
        wish.aims = [PieceAim.sight.id]
        let picks = next.picks(wish)
        check(picks.count == 5 && picks.allSatisfy(\.isSight) && Set(picks.map(\.work.id)).count == 5, "sight reading alone: " + picks.map { "\($0.work.title) \($0.work.read ?? 0)" }.joined(separator: " · "))
        wish.aims = [PieceAim.kind("jazz").id, PieceAim.sight.id]
        wish.focus = [.octaves]
        let mixed = next.picks(wish)
        check(mixed.contains { $0.isSight } && mixed.contains { $0.area == .octaves } && mixed.contains { PieceAim.kind("jazz").holds($0.work) }, "jazz, octaves and sight reading together")
    }
    // Ratings: without one nothing changes; what needs work leads with them, too; a tag can be left out.
    do {
        let plain = next.picks(), waltz = PieceTag(.kind, "waltz"), study = PieceTag(.kind, "study")
        var none = next
        none.liking = Liking(values: Taste().values([:]))
        check(none.picks().map(\.work.id) == plain.map(\.work.id), "no rating: the suggestions are the same")
        let waltzes = list.works.filter { $0.tags?.contains("waltz") ?? false }.prefix(3), studies = list.works.filter { $0.tags?.contains("study") ?? false }.prefix(2)
        var ratings: [String: Rating] = [:]
        for work in waltzes { ratings[work.id] = Rating(stars: 5, reasons: [waltz.id: 1]) }
        for work in studies { ratings[work.id] = Rating(stars: 1, reasons: [study.id: -1]) }
        let learned = Taste.learned(ratings, list), values = Taste().values(learned)
        check(values[waltz]! >= Taste.clear && values[study]! <= -Taste.clear, "three waltzes liked, two studies not: \(values[waltz]!), \(values[study]!)")
        var liked = next, waltzesBefore = 0, waltzesNow = 0, studiesBefore = 0, studiesNow = 0, areas = true
        liked.liking = Liking(values: values, weight: Taste.Weight.much.points)
        for shift in -2...3 {
            let before = next.picks(.init(shift: shift)), now = liked.picks(.init(shift: shift))
            areas = areas && before.filter { $0.area != nil }.count == now.filter { $0.area != nil }.count && Set(before.compactMap(\.area)) == Set(now.compactMap(\.area))
            func count(_ picks: [NextPieces.Pick], _ tag: PieceTag) -> Int { picks.filter { list.tags(of: $0.work).contains(tag) }.count }
            (waltzesBefore, waltzesNow, studiesBefore, studiesNow) = (waltzesBefore + count(before, waltz), waltzesNow + count(now, waltz), studiesBefore + count(before, study), studiesNow + count(now, study))
        }
        check(areas, "with ratings the same areas that need work come")
        check(waltzesNow >= waltzesBefore && studiesNow <= studiesBefore && (waltzesNow > waltzesBefore || studiesNow < studiesBefore), "waltzes \(waltzesBefore) before, \(waltzesNow) now; studies \(studiesBefore) before, \(studiesNow) now")
        var out = Taste()
        out.isOn = false
        out.choices = [study.id: .never, waltz.id: .paused, "Kind:rag": .like]
        check(out.hidden == [study, waltz] && out.values(learned).isEmpty, "left out for good and for now, also with the ratings switched off")
        var without = next
        without.liking = Liking(hidden: out.hidden)
        check((-2...3).allSatisfy { shift in without.picks(.init(shift: shift)).allSatisfy { !list.tags(of: $0.work).contains(study) && !list.tags(of: $0.work).contains(waltz) } }, "none of a tag that is left out")
        without.liking = Liking(hidden: [PieceTag(.trains, weak[0].area.rawValue)])
        check(without.picks().allSatisfy { $0.area != weak[0].area } && without.picks().count >= 4, "an area that is left out: another one comes in its place")
        if let one = list.works.first(where: { ($0.tags ?? []).contains("waltz") && $0.era != nil }) {
            let marks = liked.liking.marks(one, list)
            check(marks.contains { $0.tag == waltz && $0.likes }, "its tag is marked as liked")
        }
        let kept = Repertoire(folder.appending(path: "taste"), list)
        kept.rate("chopin-op28-7", Rating(stars: 4, reasons: [waltz.id: 1]))
        kept.taste.choices[study.id] = .never
        let later = Repertoire(folder.appending(path: "taste"), list)
        check(later.ratings["chopin-op28-7"]?.stars == 4 && later.taste.choices[study.id] == .never, "kept after a new start")
        later.rate("chopin-op28-7", nil)
        check(later.ratings.isEmpty, "a rating taken away")
    }
    for area in Trained.allCases {
        let picks = next.picks(.init(focus: [area]))
        check((1...4).contains(picks.count) && picks.allSatisfy { $0.work.strength(area) >= 25 }, "focus \(area.name): " + picks.map { "\(list.composer($0.work)): \($0.work.title), \($0.work.levels)" }.joined())
    }
    // Swiped away, and brought back.
    do {
        let root = folder.appending(path: "swiped"), kept = Repertoire(root, list), one = next.picks()[0].id
        func picks(_ mine: Repertoire) -> [String] { var now = next; (now.unwanted, now.seen) = (mine.unwanted, mine.seen); return now.picks().map(\.id) }
        kept.refuse(one)
        kept.readAtSight("chopin-op28-7")
        check(Repertoire(root, list).unwanted == [one] && !picks(kept).contains(one), "swiped away: not suggested, and named")
        kept.bringBack(one)
        kept.bringBack("chopin-op28-7")
        let later = Repertoire(root, list)
        check(later.unwanted.isEmpty && later.seen.isEmpty && picks(later).contains(one), "brought back: suggested again, also after a new start")
    }
    if let first = next.picks()[safe: 4]?.work.id {
        var after = next
        after.seen = [first]
        check(after.picks()[safe: 4].map { $0.work.id != first && $0.area == nil } ?? false, "read at sight: another one comes on the same day")
    }
    check(next.picks()[safe: 4]?.work.id != NextPieces(list: list, own: [], unwanted: [], weak: weak, reads: 4, day: 9001).picks()[safe: 4]?.work.id, "another piece to read the next day")
    let sonatina = list.search("beethoven sonatina in g").works.filter { $0.title.contains("Anh. 5") && $0.of == nil }
    check(sonatina.map(\.id) == ["beethoven-anh5-1"] && list["beethoven-moderato-m1-2"]?.id == "beethoven-anh5-1-m1", "the Sonatina in G stands once, and an old id finds it: \(sonatina.map(\.title))")
    for (id, count) in [("beethoven-anh5-1", 2), ("beethoven-op53", 3), ("schumann-op15", 13), ("bach-bwv847", 1)] {
        let parts = list.parts(of: id)
        check(parts.count >= count && (id == "beethoven-anh5-1" || parts.contains(where: \.isTyped)), "\(id), its parts: " + parts.map { $0.title + ($0.isTyped ? "" : " (no score)") }.joined(separator: " · "))
    }
    if let one = list.search("chopin op 28 no 4").works.first { for way in -1...1 {
            let all = list.like(one, way)
            check(!all.isEmpty && all.allSatisfy { way == 0 || Double(way) * ($0.play! - one.play!) >= 0.5 }, "\(["easier", "alike", "harder"][way + 1]): " + all.map { "\(list.composers[$0.c].name) \($0.title) \($0.play!)" }.joined(separator: " · "))
        } }
    print(failed == 0 ? "all right" : "\(failed) BAD")
    exit(failed == 0 ? 0 : 1)
}
extension Array { subscript(safe place: Int) -> Element? { indices.contains(place) ? self[place] : nil } }
try MainActor.assumeIsolated { try go() }
