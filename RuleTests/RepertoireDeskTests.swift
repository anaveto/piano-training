import Foundation
import os
import SwiftUI
import Testing

/// Another thread has its part in it: waits until it is so, and no longer than it takes to see that it never comes.
@MainActor func comes(_ isSo: () -> Bool) async -> Bool {
    let end = ContinuousClock.now + .seconds(20)
    while !isSo(), ContinuousClock.now < end { await Task.yield() }
    return isSo()
}

/// Lets time go by until it is over.
@MainActor func over(_ work: @escaping @MainActor () async -> Void) async {
    var isOver = false
    Task { await work(); isOver = true }
    while !isOver { await go(1) }
}

/// The user's list, books, scores and wishes, with nothing in them: what a test puts there is gone for the next one.
@MainActor func emptied(_ list: PieceList = PieceList(nil)) {
    let folder = scratch.appending(path: UUID().uuidString)
    Repertoire.shared = Repertoire(folder, list)
    Books.shared = Books(folder, list, BookTable(nil), Catalogues { _ in Data("<x/>".utf8) })
    Pieces.shared = Pieces(folder.appending(path: "pieces"))
    (Pieces.shared.shelves, Pieces.shared.scores) = ([], nil)
    Returning.shared = Returning(isKept: false)
    Wishes.shared.wish = NextPieces.Wish()
}

/// The page Repertoire: what comes next, what the search finds, the user's own pieces, and the files.
@MainActor struct RepertoireDeskTests {
    /// Ten composers of five periods with a piece of each level from 1 to 11, that train one thing each; then what is looked for by name.
    private static let list: PieceList = {
        var works: [[String: Any]] = [["id": "chopin-waltz", "c": 10, "t": "Waltz in A minor", "play": 3.5, "of": "Waltzes"]]
        let areas = ["dynamics", "leaps", "voicing", "octaves"]
        for c in 0..<10 { for level in 1...11 {
            works.append(["id": "\(c)-\(level)", "c": c, "t": "Piece \(level)", "era": c % 5, "play": Double(level), "read": Double(level) * 0.8, "bars": 24, "trains": [areas[(c + level) % 4]: 90], "tags": [c < 5 ? "dance" : "jazz"], "scores": [["typed", "x"]]])
        } }
        // By its name alone each other piece is guessed as 4.6.
        let rule = try! JSONDecoder().decode(LevelGuess.self, from: Data(#"{"start":4.6,"unknown":0,"words":{},"kinds":{},"small":[],"numbers":{},"spans":{"few":[[0,2],[0,3],[1,4],[1,5],[2,6],[3,7],[4,8]]}}"#.utf8))
        return PieceList(packed(["composers": (0..<10).map { ["name": "Composer \($0)"] } + [["name": "Chopin", "given": "Frédéric"], ["name": "Hahn", "given": "Reynaldo"]], "works": works, "titles": [[11, "Rêverie pour piano", 4, true, 3, 6], [11, "Berceuse sans nom"]] as [[Any]]]), rule: rule)
    }()
    private let mine: Repertoire, desk: RepertoireDesk, courses: Courses
    init() {
        begin()
        emptied(Self.list)
        mine = .shared
        desk = RepertoireDesk(hasList: true, Self.library([]))
        courses = Courses(Settings(), scratch.appending(path: UUID().uuidString))
    }
    /// A library that has these titles, or gives no answer.
    nonisolated static func library(_ titles: [(title: String, composer: String, book: String)]?) -> PieceLookup {
        PieceLookup(load: { _ in if titles == nil { throw CocoaError(.fileNoSuchFile) }; return Data() }, libraries: [PieceLookup.Library(name: "The library", address: { _ in URL(string: "https://example.org")! }, records: { _ in
            (titles ?? []).map { PieceLookup.Record(title: $0.book.isEmpty ? $0.title : $0.book, composer: $0.composer, lines: $0.book.isEmpty ? [] : [$0.title], about: "piano") }
        })])
    }
    private func chosen() async {
        desk.choose(courses)
        await desk.choosing?.value
    }
    private func own(_ id: String, _ state: OwnPiece.State, _ title: String = "Piece", _ composer: String = "Nobody", change: (inout OwnPiece) -> Void = { _ in }) {
        var own = OwnPiece(id: id, state: state, title: title, composer: composer)
        change(&own)
        mine.put(own)
    }
    private func day(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: .practice)! }

    // MARK: Next pieces

    /// One for each of the four areas that need the most work, and one to read at sight.
    @Test func theNextPiecesAreChosen() async {
        #expect(desk.without == "Looking…")
        await chosen()
        #expect(desk.picks.count == 5 && desk.isChosen && desk.without == nil && desk.centre == 3, "\(desk.picks.map(\.id))")
        #expect(desk.line(desk.picks[0]).hasPrefix("Composer ") && desk.line(desk.picks[0]).contains(" · to play "))
    }

    @Test func withoutTheListNothingIsChosen() {
        let desk = RepertoireDesk(hasList: false)
        desk.choose(courses)
        #expect(desk.choosing == nil && desk.picks.isEmpty)
    }

    /// Harder ones come after a wish for them, and what the user has is not suggested.
    @Test func theyFollowTheWishAndTheList() async {
        await chosen()
        let first = desk.picks.map(\.id), levels = desk.picks.compactMap(\.work.play)
        mine.add(desk.picks[0].work)
        Wishes.shared.wish.shift = 3
        await chosen()
        #expect(!desk.picks.map(\.id).contains(first[0]))
        #expect(desk.picks.prefix(4).compactMap(\.work.play).min()! > levels.prefix(4).max()! - 1 && desk.picks.map(\.id) != first)
    }

    /// What was wished for is there after the next start, and so is that it was taken back.
    @Test func aWishIsKept() {
        let wishes = Wishes()
        (wishes.wish.shift, wishes.wish.stay, wishes.wish.eras) = (2, .days, [0])
        #expect(Wishes().wish == wishes.wish)
        wishes.wish = NextPieces.Wish()
        #expect(Wishes().wish == NextPieces.Wish())
    }

    /// Chosen again at once: the first choice says nothing any more, however late it is ready.
    @Test func onlyTheLastChoiceCounts() async {
        desk.choose(courses)
        let old = desk.choosing
        Wishes.shared.wish.eras = [0]
        desk.choose(courses)
        #expect(old?.isCancelled == true)
        await desk.choosing?.value
        await old?.value
        #expect(!desk.picks.isEmpty && desk.picks.filter { $0.area != nil }.allSatisfy { $0.work.era == .baroque })
    }

    /// Each of these makes other pieces come: they are chosen anew.
    @Test(arguments: ["wish", "taste", "books"]) func whatTheyAreChosenAnewFor(_ what: String) {
        let before = desk.basis
        #expect(desk.basis == before)
        switch what {
        case "wish": Wishes.shared.wish.stay = .days
        case "taste": mine.taste.isOn = false
        default: Books.shared.put(Book(id: "own-1", title: "Waltzes", byHand: ["chopin-waltz"]))
        }
        #expect(desk.basis != before)
        emptied()
    }

    @Test func anotherPieceOnTheListChangesNothingUntilThePageOpens() {
        let before = desk.basis
        own("own-1", .want)
        #expect(desk.basis == before)
    }

    /// Swiped away it does not come back, and another one is there.
    @Test func aPieceThatIsNotWanted() async throws {
        await chosen()
        let pick = try #require(desk.picks.first)
        desk.refuse(pick, courses)
        await desk.choosing?.value
        #expect(!desk.picks.map(\.id).contains(pick.id) && desk.picks.count == 5 && mine.unwanted == [pick.id])
    }

    /// Only from the books: one of them, with its name; without any book the switch has no effect.
    @Test func onlyFromTheBooks() async {
        defer { emptied() }
        Wishes.shared.wish.fromBooks = true
        await chosen()
        #expect(desk.picks.count == 5)
        Books.shared.put(Book(id: "own-1", title: "Ten dances", byHand: ["1-3"]))
        await chosen()
        #expect(desk.picks.map(\.id).contains("1-3") && desk.picks.allSatisfy { $0.id == "1-3" } && desk.line(desk.picks[0]).hasSuffix("Ten dances"))
        Wishes.shared.wish.fromBooks = false
        await chosen()
        #expect(desk.picks.count == 5)
    }

    @Test(arguments: [(true, "Nothing in your books fits what is chosen here."), (false, "Nothing fits what is chosen here."), (nil, "Nothing fits what is chosen here.")]) func nothingFits(_ fromBooks: Bool?, _ says: String) async {
        defer { emptied() }
        Books.shared.put(Book(id: "own-1", title: "A book"))
        Wishes.shared.wish.fromBooks = fromBooks
        mine.taste.choices = ["Kind:dance": .never, "Kind:jazz": .never]
        await chosen()
        #expect(desk.picks.isEmpty && desk.without == says)
    }

    /// A weak area that was left out is told, as long as nothing else was chosen to work on, and brought back by a tap.
    @Test func aWeakAreaThatIsLeftOut() async {
        let id = PieceTag(.trains, "leaps").id
        mine.taste.choices[id] = .never
        await chosen()
        #expect(desk.leftOut == [.leaps] && desk.paused.isEmpty)
        Wishes.shared.wish.focus = [.voicing]
        await chosen()
        #expect(desk.leftOut.isEmpty)
        Wishes.shared.wish = NextPieces.Wish()
        Wishes.shared.wish.aims = ["sight"]
        await chosen()
        #expect(desk.leftOut.isEmpty)
        Wishes.shared.wish.aims = nil
        desk.bringBack(.leaps)
        await chosen()
        #expect(desk.leftOut.isEmpty && mine.taste.choices.isEmpty)
    }

    /// "Not for now" is offered back by name, each once; "Never" is quiet.
    @Test func whatIsLeftOutForNow() async {
        mine.taste.choices = ["Kind:waltz": .paused, "Kind:dance": .paused, "Kind:jazz": .never, "Key:minor": .dislike, PieceTag(.trains, "leaps").id: .paused, "Kind:leaps": .paused]
        await chosen()
        #expect(desk.leftOut == [.leaps] && desk.paused.map(\.name) == ["Dance", "Leaps", "Waltz"] && desk.paused[1].group == .kind)
        desk.bringBack(desk.paused[0])
        #expect(desk.paused.map(\.name) == ["Leaps", "Waltz"] && mine.taste.choices.count == 5)
    }

    /// What is liked stands at the piece, five words at most, and as it was when the pieces were chosen.
    @Test func whatIsLikedStandsAtThePiece() async throws {
        mine.taste.choices = ["Kind:dance": .like, "Kind:jazz": .dislike]
        await chosen()
        let pick = try #require(desk.picks.first), marks = desk.marks(pick)
        #expect(marks.map(\.tag.value) == (pick.work.c < 5 ? ["dance"] : ["jazz"]) && marks.first?.likes == (pick.work.c < 5))
        mine.taste.choices = [:]
        #expect(desk.marks(pick).count == 1)
        for tag in Self.list.tags(of: pick.work) + [PieceTag(.length, "short")] { mine.taste.choices[tag.id] = .like }
        await chosen()
        #expect(desk.marks(pick).count <= 5)
    }

    // MARK: What is set for them

    @Test func whatIsWorkedOn() {
        var wish = NextPieces.Wish()
        #expect(wish.chosen == "Your weakest areas" && !wish[.leaps] && !wish[.sight])
        wish[.leaps] = true
        wish[Trained.dynamics] = true
        wish[PieceAim.rubato] = true
        wish[PieceAim.kind("jazz")] = true
        #expect(wish[.leaps] && wish[PieceAim.rubato] && !wish[PieceAim.cantabile] && wish.chosen == "Dynamic control, Leaps, Jazz, Rubato")
        wish[.leaps] = false
        wish[PieceAim.kind("jazz")] = false
        #expect(wish.chosen == "Dynamic control, Rubato")
        wish[PieceAim.rubato] = false
        #expect(wish.aims == nil && wish.focus == [.dynamics], "the last aim is gone: nothing is chosen there")
        wish[PieceAim.sight] = true
        wish.takeWeakest()
        #expect(wish == NextPieces.Wish())
    }

    @Test func stylesAndKinds() { #expect(Self.list.styles == ["jazz"] && Self.list.otherKinds == ["dance"]) }

    /// Several periods: each is switched by itself, and the row says them in their order.
    @Test func severalOfAFew() {
        var eras: Set<Int> = []
        let row = Chosen("Period", nil, [0, 1, 2], Binding { eras } set: { eras = $0 }, none: "All") { ["Baroque", "Classical", "Romantic"][$0] }
        #expect(row.says == "All" && !row.isOn(2).wrappedValue)
        for era in [2, 0] { row.isOn(era).wrappedValue = true }
        #expect(eras == [0, 2] && row.says == "Baroque, Romantic" && row.isOn(2).wrappedValue)
        row.isOn(0).wrappedValue = false
        #expect(eras == [2])
    }

    // MARK: The user's pieces

    @Test func theyStandByStateThenByComposer() {
        #expect(desk.isNew && desk.groups.isEmpty && desk.back == nil)
        own("a", .once, "Old")
        own("b", .want, "B", "Bach")
        own("c", .want, "A", "Bach")
        own("d", .want, "Z", "Albéniz")
        own("e", .learning, "Now")
        #expect(!desk.isNew && desk.groups.map(\.state) == [.learning, .want, .once] && desk.groups[1].pieces.map(\.title) == ["Z", "A", "B"])
        desk.remove(mine["e"]!)
        #expect(desk.groups.map(\.state) == [.want, .once])
    }

    /// One that comes back at a time, the longest overdue; the others are counted.
    @Test(arguments: [(1, nil), (2, "1 more piece after that, as far as the day's share goes."), (4, "3 more pieces after that, as far as the day's share goes.")]) func whatComesBack(_ count: Int, _ rest: String?) {
        for number in 0..<count { own("own-\(number)", .can, "Piece \(number)") { ($0.pause, $0.through) = (7, day(-8 - number)) } }
        #expect(desk.back?.now.map(\.id) == ["own-\(count - 1)"] && desk.back?.rest == rest)
    }

    /// The day has had its share of old things: none of them, and the page says why.
    @Test(arguments: [(1, "1 piece kept ready can wait: what comes back has had its share of today."), (3, "3 pieces kept ready can wait: what comes back has had its share of today.")]) func whatComesBackCanWait(_ count: Int, _ rest: String) {
        defer { emptied() }
        Returning.shared.practised(600, day: "today")
        Returning.shared.count(isBack: true)
        for number in 0..<count { own("own-\(number)", .can) { ($0.pause, $0.through) = (7, day(-8)) } }
        #expect(desk.back?.now.isEmpty == true && desk.back?.rest == rest)
    }

    /// Composer, level, when it was last played, and the book; what is not known is left out.
    @Test func theLineOfAPiece() {
        own("chopin-waltz", .can, "Waltz", "Frédéric Chopin") { ($0.played, $0.book) = ([day(-3), day(-9)], "Waltzes") }
        own("x", .want, "X", "")
        own("y", .want, "Y", "Somebody") { ($0.level, $0.isGuessed) = (4.6, false) }
        own("z", .want, "Z", "") { ($0.level, $0.isGuessed) = (nil, false) }
        let when = day(-3).formatted(date: .abbreviated, time: .omitted)
        #expect(["chopin-waltz", "x", "y", "z"].map { desk.line(mine[$0]!) } == ["Frédéric Chopin · to play 3.5 · played \(when) · Waltzes", "to play 3 to 7", "Somebody · to play 4.6", ""])
    }

    // MARK: The search

    private func search(_ text: String, _ desk: RepertoireDesk) async {
        desk.text = text
        await over { await desk.search() }
    }

    @Test func aPieceOfTheListIsFound() async {
        await search("chopin waltz", desk)
        #expect(desk.found.works.map(\.id) == ["chopin-waltz"] && desk.nothing == nil && desk.online == nil && !desk.isAsking)
        #expect(desk.line(desk.found.works[0]) == "Frédéric Chopin · Waltzes · to play 3.5" && desk.state("chopin-waltz") == nil)
        desk.add(desk.found.works[0])
        #expect(desk.state("chopin-waltz") == "Want to play" && mine.all.map(\.id) == ["chopin-waltz"])
    }

    /// Nobody has graded it: an estimate, or nothing. It is added under the number that its name always has.
    @Test func aBareTitleIsFound() async throws {
        await search("reverie pour piano", desk)
        let one = try #require(desk.found.bare.first), own = desk.piece(one)
        #expect(desk.found.works.isEmpty && desk.nothing == nil && desk.line(one) == "Reynaldo Hahn · to play 3 to 6" && desk.guessed == "The levels are guessed. Two of three pieces lie within what is shown.")
        #expect(own.id == OwnPiece.id("Rêverie pour piano", "Reynaldo Hahn") && own.level == 4 && own.isGuessed == true && own.span == [3, 6])
        desk.add(one)
        #expect(desk.state(own.id) == "Want to play")
        await search("berceuse sans nom", desk)
        let other = try #require(desk.found.bare.first)
        #expect(desk.guessed == nil && desk.line(other) == "Reynaldo Hahn" && desk.piece(other).level == nil && desk.piece(other).isGuessed == nil)
    }

    /// The search shows the level that the piece has on the user's list, not the guess that it had before.
    @Test func aLevelThatTheUserSetIsFoundAgain() async throws {
        own(OwnPiece.id("Rêverie pour piano", "Reynaldo Hahn"), .want, "Rêverie pour piano", "Reynaldo Hahn") { ($0.level, $0.isGuessed) = (7, false) }
        await search("reverie pour piano", desk)
        #expect(desk.line(try #require(desk.found.bare.first)) == "Reynaldo Hahn · to play 7.0")
    }

    /// Nothing is looked for while letters still come fast.
    @Test func whileTypingFastNothingIsLookedFor() async {
        desk.text = "waltz"
        let typing = Task { await desk.search() }
        await go(0.1)
        typing.cancel()
        await typing.value
        #expect(desk.found.works.isEmpty)
    }

    /// The next letter comes while the list is being looked through: once before each piece of that work, until the waltz was there before the letter.
    @Test func whatIsFoundForWordsThatAreGoneIsNotShown() async {
        var stood: [Bool] = []
        while stood.last != true, stood.count < 20 {
            let desk = RepertoireDesk(hasList: true, Self.library([]))
            desk.text = "chopin waltz"
            let task = Task { await desk.search() }
            await Waiting.shared.others()
            Clock.now += 0.12
            Waiting.shared.wake()
            var left = stood.count
            _ = await Gate.hold { left -= 1; return left < 0 }
            stood.append(!desk.found.works.isEmpty)
            task.cancel()
            Gate.open()
            await task.value
            #expect(desk.found.works.isEmpty == !stood.last!, "the letter came after \(stood.count - 1) pieces of the work")
        }
        #expect(stood.count > 1 && stood.last == true, "\(stood)")
    }

    /// Only where the list has no piece with all the words, and after a moment.
    @Test func theLibrariesAreAskedAfterAMoment() async {
        let desk = RepertoireDesk(hasList: true, Self.library([("The lantern on the pond", "Weaver, Ada", "")]))
        desk.text = "lantern pond"
        let task = Task { await desk.search() }
        await go(0.12)
        #expect(await comes { desk.isAsking })
        #expect(desk.nothing?.says == nil && desk.nothing?.text == "lantern pond", "it says nothing yet, and the piece can be added by hand")
        await go(0.6)
        #expect(desk.isAsking && desk.online == nil)
        await go(0.2)
        await task.value
        #expect(!desk.isAsking && desk.online?.pieces.map(\.title) == ["The lantern on the pond"] && desk.nothing?.says == nil)
    }

    /// Other words: the libraries are not asked for the old ones, and what they had said is gone.
    @Test func otherWordsEndTheQuestion() async {
        let desk = RepertoireDesk(hasList: true, Self.library([("The lantern on the pond", "Weaver, Ada", "")]))
        desk.text = "lantern pond"
        let task = Task { await desk.search() }
        await go(0.12)
        #expect(await comes { desk.isAsking })
        task.cancel()
        await task.value
        #expect(desk.online == nil)
        await search("lantern pond", desk)
        #expect(desk.online != nil)
        await search("chopin waltz", desk)
        #expect(desk.online == nil && !desk.isAsking)
    }

    /// The next letter comes before the libraries are asked, or while they look: no question goes out, and no answer to the old words is shown.
    @Test(arguments: [(0.5, 0), (0.7, 1)]) func thereIsNoAnswerToWordsThatAreGone(_ seconds: Double, _ count: Int) async {
        let asked = OSAllocatedUnfairLock(initialState: 0), answer = AsyncStream.makeStream(of: Void.self)
        let lookup = PieceLookup(load: { _ in
            asked.withLock { $0 += 1 }
            // It ends when the question is broken off.
            for await _ in answer.stream {}
            return Data()
        }, libraries: Self.library([("The lantern on the pond", "Weaver, Ada", "")]).libraries)
        let desk = RepertoireDesk(hasList: true, lookup)
        desk.text = "lantern pond"
        let task = Task { await desk.search() }
        await go(0.12)
        #expect(await comes { desk.isAsking })
        await go(seconds)
        #expect(await comes { asked.withLock { $0 } == count })
        task.cancel()
        await task.value
        #expect(asked.withLock { $0 } == count)
        #expect(desk.online == nil)
    }

    /// Too few words to ask for, or all of them in the list.
    @Test(arguments: ["xqzwv", "chopin waltz", ""]) func nobodyIsAsked(_ text: String) async {
        let desk = RepertoireDesk(hasList: true, Self.library([("The lantern on the pond", "Weaver, Ada", "")]))
        await search(text, desk)
        #expect(desk.online == nil && !desk.isAsking)
    }

    @Test(arguments: [(false, "xqzwv kjhgf", "Nothing found, here or online."), (true, "xqzwv kjhgf", "Nothing found here. No library answered: is the iPad online?"), (false, "xqzwv", "Nothing found.")]) func nothingIsFound(_ isSilent: Bool, _ text: String, _ says: String) async {
        let desk = RepertoireDesk(hasList: true, Self.library(isSilent ? nil : []))
        await search(text, desk)
        #expect(desk.nothing?.says == says && desk.nothing?.text == text)
    }

    /// Found online: who, about how hard, in which book, and who has it; the tap puts it on the list and ends the search.
    @Test func aPieceThatWasFoundOnlineIsAdded() async throws {
        let desk = RepertoireDesk(hasList: true, Self.library([("The lantern on the pond", "Weaver, Ada", "Evening pieces")]))
        await search("lantern pond", desk)
        let one = try #require(desk.online?.pieces.first)
        #expect(desk.line(one) == "Ada Weaver · to play 3 to 7 · in “Evening pieces” · The library")
        desk.add(one)
        #expect(mine.all.map(\.title) == ["The lantern on the pond"] && mine.all[0].composer == "Ada Weaver" && mine.all[0].level == 4.6 && mine.all[0].isGuessed == true && mine.all[0].playing == "3 to 7")
        #expect(desk.text.isEmpty && desk.told?.title == "The lantern on the pond")
    }

    /// The line at the top says it until the search goes on; "Undo" takes it off the list, "Open" shows its page once.
    @Test func addedByHand() {
        desk.text = "My tune"
        desk.hand("My tune", "")
        #expect(desk.text.isEmpty && desk.told?.title == "My tune")
        desk.text = "x"
        #expect(desk.told == nil)
        desk.text = ""
        desk.undo()
        #expect(mine.all.isEmpty && desk.told == nil)
        desk.undo()
        desk.hand("My tune", "")
        desk.open()
        #expect(desk.opened == OwnPiece.id("My tune", "") && desk.told == nil && mine.all.count == 1)
    }

    /// Undone is undone: the line does not come back when the piece comes on the list another way.
    @Test func afterUndoTheLineStaysAway() {
        desk.hand("My tune", "")
        desk.undo()
        own(OwnPiece.id("My tune", ""), .want, "My tune", "")
        #expect(desk.told == nil && mine.all.count == 1)
    }

    // MARK: Files

    private func file(_ text: String) throws -> URL {
        let file = scratch.appending(path: UUID().uuidString + ".csv")
        try Data(text.utf8).write(to: file)
        return file
    }

    /// Everything as a file that the app takes in again, and a table that other programs open with its letters.
    @Test func whatGoesOut() throws {
        own("own-1", .can, "Élégie", "Somebody")
        desk.give(whole: true)
        #expect(desk.gives?.type == .json && desk.message == nil)
        let other = Repertoire(scratch.appending(path: UUID().uuidString), Self.list)
        #expect(other.take(try #require(desk.gives?.data)).count == 1 && other.all.map(\.title) == ["Élégie"])
        desk.give(whole: false)
        let table = String(decoding: try #require(desk.gives?.data), as: UTF8.self)
        #expect(desk.gives?.type == .commaSeparatedText && table.hasPrefix("\u{FEFF}Composer,Title,") && table.contains("Somebody,Élégie,Can play"))
    }

    @Test func aFileThatIsNotSavedIsTold() {
        desk.given(.success(URL(fileURLWithPath: "/x")))
        #expect(desk.message == nil)
        desk.given(.failure(CocoaError(.fileWriteOutOfSpace)))
        #expect(desk.message == "Not saved: " + CocoaError(.fileWriteOutOfSpace).localizedDescription)
    }

    /// What is clear comes in and is counted, what is not is asked, and the next pieces know of it.
    @Test func aFileComesIn() async throws {
        Notices.shared.dismiss()
        defer { Notices.shared.dismiss() }
        desk.take(.success(try file("Title,Composer,Status\nWaltz in A minor,Chopin,Can play\nNo such thing,Xqz,\n")), courses)
        #expect(mine.all.map(\.id) == ["chopin-waltz"] && mine.all[0].state == .can && desk.message == nil)
        #expect(desk.unclear.map(\.line) == ["Xqz No such thing"] && Notices.shared.open?.text == "1 piece imported")
        #expect(desk.choosing != nil)
    }

    @Test func twoPiecesComeIn() throws {
        Notices.shared.dismiss()
        defer { Notices.shared.dismiss() }
        desk.take(.success(try file("Chopin waltz\nHahn\nComposer 3 Piece 11\n")), courses)
        #expect(Notices.shared.open?.text == "2 pieces imported" && mine.all.allSatisfy { $0.state == .once })
    }

    @Test func aFileWithNothingInIt() throws {
        Notices.shared.dismiss()
        desk.take(.success(try file("")), courses)
        #expect(desk.message == "No piece was found in the file." && desk.unclear.isEmpty && Notices.shared.open == nil)
    }

    /// Lines that are asked about are an answer: nobody says that nothing was found.
    @Test func aFileThatIsOnlyUnclear() throws {
        desk.take(.success(try file("xqzwv kjhgf\n")), courses)
        #expect(desk.message == nil && desk.unclear.count == 1)
    }

    @Test(arguments: [true, false]) func aFileThatCannotBeOpened(_ isGone: Bool) {
        desk.take(isGone ? .success(scratch.appending(path: "gone.csv")) : .failure(CocoaError(.userCancelled)), courses)
        #expect(desk.message?.hasPrefix("The file was not opened: ") == true && mine.all.isEmpty && desk.choosing == nil)
    }

    /// Which piece a line means: one of the list, as it is written, or none; each answer takes its line away.
    @Test func theLinesThatAreAskedAbout() throws {
        let lines: [(String, OwnPiece.State?)] = [("One", .can), ("Two", nil), ("Three", .learning), ("Four", nil), ("Five", nil), ("Six", nil)]
        desk.unclear = lines.map { .init(line: $0.0, state: $0.1, found: []) }
        desk.settle(desk.unclear[0], try #require(Self.list["chopin-waltz"]))
        desk.settle(desk.unclear[0], try #require(Self.list["1-3"]))
        #expect(mine.all.map(\.id) == ["chopin-waltz", "1-3"] && mine.all.map(\.state) == [.can, .once])
        desk.settle(desk.unclear[0], nil)
        desk.settle(desk.unclear[0], nil)
        #expect(mine.all.suffix(2).map(\.title) == ["Three", "Four"] && mine.all.suffix(2).map(\.state) == [.learning, .once] && mine.all[2].id.hasPrefix("own-"))
        #expect(desk.unclear.map(\.line) == ["Five", "Six"] && desk.asksToLeave == "Leave out the other 2 lines?")
        desk.leaveOut(desk.unclear[0])
        #expect(desk.asksToLeave == "Leave out the other line?" && mine.all.count == 4)
        desk.leaveOutAll()
        #expect(desk.unclear.isEmpty)
    }
}
