import Foundation
import Testing

/// What the user likes: stars and reasons on the page of a piece, and the page "Your taste".
@MainActor struct TasteDeskTests {
    private static let list = made(composers: [["name": "Chopin", "given": "Frédéric"], ["name": "Hahn", "given": "Reynaldo"]], works: [
        ["id": "waltz", "c": 0, "t": "Waltz in A minor", "era": 2, "bars": 30, "tags": ["waltz"]], ["id": "song", "c": 1, "t": "Little song", "tags": ["song"]], ["id": "other", "c": 1, "t": "Another", "tags": ["dance"]]
    ])
    private let mine = Repertoire(scratch.appending(path: UUID().uuidString), Self.list), desk: TasteDesk, waltz = Self.list["waltz"]!, song = Self.list["song"]!
    private let minor = PieceTag(.mode, "minor"), dance = PieceTag(.kind, "waltz")
    init() {
        begin()
        desk = TasteDesk(mine)
    }

    // MARK: Stars and reasons

    /// Another star changes the rating and keeps its reasons; the same one again takes it away.
    @Test func starsAreGivenChangedAndTakenAway() {
        mine.rate(waltz, stars: 4)
        #expect(mine.ratings["waltz"]?.stars == 4 && mine.ratings["waltz"]?.reasons == [:] && mine.ratings.count == 1)
        mine.turn(minor, of: waltz)
        mine.rate(waltz, stars: 2)
        #expect(mine.ratings["waltz"]?.stars == 2 && mine.ratings["waltz"]?.reasons == [minor.id: 1])
        mine.rate(waltz, stars: 2)
        #expect(mine.ratings.isEmpty)
    }

    /// Once for the one, twice for the other, a third time takes it away: from three stars on the first is that it was liked.
    @Test(arguments: [(1, -1), (2, -1), (3, 1), (5, 1)]) func aReasonIsTurned(_ stars: Int, _ first: Int) {
        mine.rate(waltz, stars: stars)
        var seen: [Int?] = []
        for _ in 0..<4 {
            mine.turn(minor, of: waltz)
            seen.append(mine.ratings["waltz"]?.reasons[minor.id])
        }
        #expect(seen == [first, -first, nil, first])
    }

    @Test func aReasonNeedsStars() {
        mine.turn(minor, of: waltz)
        #expect(mine.ratings.isEmpty)
    }

    /// What was touched last counts as the newest, by its stars or by its reasons.
    @Test(arguments: [true, false]) func aChangeMakesItTheNewest(_ byStars: Bool) {
        mine.rate("waltz", Rating(stars: 4, day: Date(timeIntervalSinceNow: -900)))
        mine.rate("song", Rating(stars: 5, day: Date(timeIntervalSinceNow: -60)))
        #expect(desk.rated.map(\.id) == ["song", "waltz"])
        if byStars { mine.rate(waltz, stars: 3) } else { mine.turn(minor, of: waltz) }
        #expect(desk.rated.map(\.id) == ["waltz", "song"])
    }

    // MARK: Your taste

    @Test func withoutRatingsThereAreNoWords() {
        desk.learn()
        #expect(desk.words.isEmpty && desk.rated.isEmpty)
    }

    /// One rating with its reasons is clear about them; what nobody said anything about is not there.
    @Test func theRatingsSayWhatIsLiked() {
        mine.rate("waltz", Rating(stars: 5, reasons: [minor.id: 1, dance.id: -1]))
        desk.learn()
        #expect(desk.words == [minor, dance] && desk.likes(minor) == true && desk.likes(dance) == false && desk.likes(PieceTag(.kind, "song")) == nil)
        #expect(desk.said(minor) == "By your ratings")
    }

    /// Two that say the contrary, and one without a reason, are not clear enough.
    @Test func whatIsNotClearIsNotThere() {
        mine.rate("waltz", Rating(stars: 5, reasons: [minor.id: 1]))
        mine.rate("other", Rating(stars: 1, reasons: [minor.id: -1]))
        mine.rate("song", Rating(stars: 5))
        desk.learn()
        #expect(desk.words.isEmpty && desk.likes(minor) == nil && desk.likes(PieceTag(.kind, "song")) == nil)
    }

    /// Set by hand it counts before the ratings; left out it is neither liked nor not.
    nonisolated static let byHand: [(Taste.Choice, Bool?, String)] = [(.like, true, "Like"), (.dislike, false, "Dislike"), (.paused, nil, "Not for now"), (.never, nil, "Never")]
    @Test(arguments: byHand) func aWordThatIsSetByHand(_ choice: Taste.Choice, _ likes: Bool?, _ said: String) {
        mine.rate("waltz", Rating(stars: 5, reasons: [dance.id: choice == .like ? -1 : 1]))
        desk.learn()
        desk.set(dance, choice)
        #expect(desk.words == [dance] && desk.likes(dance) == likes && desk.said(dance) == said)
        desk.set(dance, nil)
        #expect(desk.likes(dance) == (choice != .like) && desk.said(dance) == "By your ratings" && mine.taste.choices.isEmpty)
    }

    /// By their kind, then by name; a word that the ratings say nothing of is there once it is set.
    @Test func theOrderOfTheWords() {
        for tag in [PieceTag(.kind, "waltz"), PieceTag(.composer, "Frédéric Chopin"), PieceTag(.kind, "dance"), PieceTag(.trains, "leaps")] { desk.set(tag, .like) }
        #expect(desk.words.map(\.name) == ["Frédéric Chopin", "Dance", "Waltz", "Leaps"])
    }

    /// The last one first, by its title wherever it is known from.
    @Test func thePiecesThatWereRated() {
        mine.put(OwnPiece(id: "own-1", title: "My tune", composer: ""))
        for (id, stars, ago) in [("waltz", 5, 300.0), ("own-1", 2, 200), ("gone", 1, 100)] { mine.rate(id, Rating(stars: stars, day: Date(timeIntervalSinceNow: -ago))) }
        #expect(desk.rated.map(\.title) == ["gone", "My tune", "Waltz in A minor"] && desk.rated.map(\.stars) == [1, 2, 5])
    }

    /// The rating is taken away, and what it had said goes with it.
    @Test func aRatingIsForgotten() {
        mine.rate("waltz", Rating(stars: 5, reasons: [dance.id: 1]))
        desk.learn()
        desk.forget("waltz")
        #expect(mine.ratings.isEmpty && desk.words.isEmpty && desk.rated.isEmpty)
    }

    /// All words by their kind; of the composers only those of the user's pieces, by the list or by a rating, each once.
    @Test func everyWord() {
        #expect(desk.all.map(\.group) == [.kind, .trains, .era, .length, .mode] && desk.all[0].tags.map(\.name) == ["Dance", "Song", "Waltz"])
        mine.add(song)
        mine.put(OwnPiece(id: "own-1", title: "My tune", composer: ""))
        mine.put(OwnPiece(id: "own-2", title: "Another", composer: "Reynaldo Hahn"))
        mine.rate("waltz", Rating(stars: 4))
        #expect(desk.all.last?.group == .composer && desk.all.last?.tags.map(\.name) == ["Frédéric Chopin", "Reynaldo Hahn"])
    }

    @Test func aWordIsSpokenWithItsColour() { #expect([true, false, nil].map { TasteDesk.spoken("Waltz", $0) } == ["Waltz, liked", "Waltz, not liked", "Waltz"]) }
}
