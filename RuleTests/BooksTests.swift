import Foundation
import Testing

/// The user's books: found by title and by number, what is in them, and what a new table changes. The list, the table and the answers of the catalogues are made here.
@MainActor struct BooksTests {
    init() { begin() }

    private let root = scratch.appending(path: UUID().uuidString)
    private let list = made(composers: [["name": "Chopin", "given": "Frédéric"], ["name": "Bach", "given": "Johann Sebastian"], ["name": "Beethoven", "given": "Ludwig van"]], works: [
        ["id": "chopin-op9-1", "c": 0, "t": "Nocturne in B-flat minor", "n": "Op. 9 No. 1", "of": "Nocturnes", "play": 7],
        ["id": "chopin-op9-2", "c": 0, "t": "Nocturne in E-flat major", "n": "Op. 9 No. 2", "of": "Nocturnes", "play": 6],
        ["id": "bach-bwv924", "c": 1, "t": "Prelude in C major", "n": "BWV 924", "play": 3],
        ["id": "bach-bwv925", "c": 1, "t": "Prelude in D major", "n": "BWV 925", "play": 3],
        ["id": "beethoven-op49", "c": 2, "t": "Two Easy Sonatas", "n": "Op. 49", "play": 4],
        ["id": "beethoven-op49-1", "c": 2, "t": "Sonata in G minor", "n": "Op. 49 No. 1", "play": 4],
        ["id": "beethoven-op49-1-m1", "c": 2, "t": "Andante", "n": "Op. 49 No. 1, mvt 1", "play": 4],
        ["id": "beethoven-op49-2", "c": 2, "t": "Sonata in G major", "n": "Op. 49 No. 2", "play": 4],
        ["id": "beethoven-woo59", "c": 2, "t": "Für Elise", "n": "WoO 59", "play": 4],
        ["id": "beethoven-woo59-arr-1", "c": 2, "t": "Für Elise for toy piano", "n": "WoO 59", "play": 2]
    ])
    private let silent = Catalogues { _ in throw URLError(.notConnectedToInternet) }, empty = Catalogues { _ in Data("<x/>".utf8) }

    private func table(_ books: [[String: Any]], given: [String] = []) -> BookTable { BookTable(packed(["publishers": ["Henle", "Kawai", "Alfred"], "books": books, "given": given])) }
    private let nocturnes: [String: Any] = ["n": ["9790201801858"], "p": 0, "e": "HN 185", "c": "Frédéric Chopin", "t": "Nocturnes", "l": ["Nocturne op. 9 no. 1", "Nocturne op. 9 no. 2", "A tune that no list has"]]

    /// Another shelf takes its place, as in the tests: the one that was there is gone at once, and does not read all its books on the main thread.
    @Test func aShelfThatWasReplacedReadsNothing() {
        var books: Books? = Books(root, list, table([nocturnes], given: ["9790201801858"]), silent)
        weak let old = books
        #expect(old != nil)
        books = nil
        #expect(old == nil)
    }

    /// By title and by number; a number that nobody has stands there by itself; all of them are there after a new start.
    @Test func byTitleAndByNumber() async throws {
        let table = table([nocturnes, ["n": ["9780739036877"], "p": 2, "c": "Bach", "t": "18 Short Preludes", "l": ["Prelude in C, BWV 924", "Prelude in D, BWV 925"]]]), books = Books(root, list, table, empty)
        let found = await books.search("chopin nocturnes henle")
        #expect(found.map(\.edition) == ["HN 185"])
        books.put(try #require(found.first))
        #expect(books.add(number: "ISBN 0-7390-3687-0") == nil, "a wrong digit")
        #expect(books.add(number: "9780739036877")?.title == "18 Short Preludes")
        let unknown = try #require(books.add(number: "9790999999997"))
        #expect(books.isOpen(unknown) && unknown.title.isEmpty && unknown.asked == nil)
        await go(60) { books[unknown.id]?.asked != nil }
        // The catalogues have answered, and have nothing.
        #expect(books[unknown.id]?.asked != nil && books.asked.isEmpty && books.all.count == 3)
        #expect(books.add(number: "9780739036877") != nil && books.all.count == 3)
        #expect(Books(root, list, table, silent).all == books.all)
    }

    /// A piece that is taken out goes with its arrangements, of which one would come in its place; it stays out whoever put it in, and by hand it comes back.
    @Test func takenOut() throws {
        let row: [String: Any] = ["n": ["9790201801858"], "p": 0, "c": "", "t": "Evenings", "l": ["Für Elise, Beethoven", "Nocturne op. 9 no. 1, Chopin", "Nocturne op. 9 no. 2, Chopin"]]
        let books = Books(root, list, table([row]), silent), id = try #require(books.add(number: "9790201801858")).id, elise = try #require(list["beethoven-woo59"])
        func there() throws -> [String] { let all = books.pieces(in: try #require(books[id])); return all.works.map(\.id) + all.others }
        #expect(try there() == ["beethoven-woo59", "chopin-op9-1", "chopin-op9-2"])
        books.takeOut(id, elise)
        #expect(try there() == ["chopin-op9-1", "chopin-op9-2"])
        books.change(id, elise)
        #expect(try there().contains("beethoven-woo59"))
        books.takeOut(id, elise)
        #expect(try there() == ["chopin-op9-1", "chopin-op9-2"])
        books.change(id, try #require(list["chopin-op9-2"]))
        books.takeOut(id, try #require(list["chopin-op9-2"]))
        #expect(try there() == ["chopin-op9-1"])
    }

    /// Of a set one number after the other is taken out: the others stay, and after the last one the set itself does not come.
    @Test func numbersOfASet() throws {
        let row: [String: Any] = ["n": ["9790201801858"], "p": 0, "c": "Beethoven", "t": "Evenings", "l": ["Sonatas op. 49"]]
        let books = Books(root, list, table([row]), silent), id = try #require(books.add(number: "9790201801858")).id
        func there() throws -> [String] { let all = books.pieces(in: try #require(books[id])); return all.works.map(\.id) + all.others }
        #expect(try there() == ["beethoven-op49-1", "beethoven-op49-2"])
        books.takeOut(id, try #require(list["beethoven-op49-1"]))
        #expect(try there() == ["beethoven-op49-2"])
        books.takeOut(id, try #require(list["beethoven-op49-2"]))
        #expect(try there() == [])
    }

    /// Without a connection a book stays as one that is still to be asked for.
    @Test func withoutAConnection() async throws {
        let books = Books(root, list, table([nocturnes]), silent), own = try #require(books.add(number: "9790999999997"))
        await go(60) { books.asked.isEmpty }
        #expect(books[own.id]?.asked == nil && books.isOpen(own))
    }

    /// The pieces of a book, with the lines that the list does not have; a piece that is put in by hand and taken out; the names of the books in which a piece is.
    @Test func piecesOfABook() async throws {
        let books = Books(root, list, table([nocturnes]), empty), own = try #require(books.add(number: "9790201801858")), all = books.pieces(in: own)
        #expect(all.works.map(\.id) == ["chopin-op9-1", "chopin-op9-2"] && all.others == ["A tune that no list has"] && all.count == 3, "\(all)")
        #expect(books.names(with: "chopin-op9-2") == "Nocturnes, HN 185" && books.names(with: "beethoven-woo59").isEmpty)
        #expect(books.pieces == ["chopin-op9-1", "chopin-op9-2"])
        let elise = try #require(list["beethoven-woo59"])
        books.change(own.id, elise)
        #expect(books.pieces.contains(elise.id) && books.names(with: elise.id) == "Nocturnes, HN 185")
        // Opened again, they are read beside the page.
        let again = Books(root, list, table([nocturnes]), silent)
        await comes { !again.pieces.isEmpty }
        #expect(again.pieces == books.pieces)
        books.change(own.id, elise)
        #expect(books.names(with: elise.id).isEmpty)
    }

    // MARK: What a line means

    /// The ids of the pieces in a book of this composer with these lines, and after them the lines that stand there as they are written.
    private func there(_ lines: [String], by composer: String, in list: PieceList) throws -> [String] {
        let books = Books(root, list, table([["n": ["9790201801858"], "p": 0, "c": composer, "t": "Evenings", "l": lines]]), silent), own = try #require(books.add(number: "9790201801858")), all = books.pieces(in: own)
        #expect(all.count == all.works.count + all.others.count)
        return all.works.map(\.id) + all.others
    }

    /// A number with a letter is another way to play the piece that stands there, too, before it or after it: the piece is there once. Only where the line calls it something else it is one of its own.
    @Test(arguments: [(["Prelude in C, BWV 924", "Prelude in C (ornamented), BWV 924a"], ["bach-bwv924"]), (["Prelude in C (ornamented), BWV 924a", "Prelude in C, BWV 924"], ["bach-bwv924"]), (["Prelude in C, BWV 924", "BWV 924a"], ["bach-bwv924"]),
                      (["Prelude in C, BWV 924", "Prelude in C, BWV 924a", "Prelude in C, BWV 924b"], ["bach-bwv924"]), (["Prelude in C, BWV 924a", "Prelude in C, BWV 924b"], ["bach-bwv924"]),
                      (["Prelude in C, BWV 924", "Fughetta in C, BWV 924a"], ["bach-bwv924", "Fughetta in C, BWV 924a"]), (["Prelude in C, BWV 924", "Prelude in D, BWV 925a"], ["bach-bwv924", "bach-bwv925"])] as [([String], [String])])
    func anotherWayToPlayAPiece(_ lines: [String], _ found: [String]) throws { #expect(try there(lines, by: "Bach", in: list) == found) }

    /// A piece that the line names without its number is that piece alone: neither its movement nor the other one of the same opus comes along.
    @Test func aPieceByItsNameIsItAlone() { #expect(BookReader(list).line("Sonata in G minor", 2).map(\.id) == ["beethoven-op49-1"]) }

    private static let sets = made(composers: [["name": "Beethoven", "given": "Ludwig van"], ["name": "Schumann", "given": "Robert"]], works: [
        ["id": "beethoven-op13", "c": 0, "t": "Sonata in C minor", "also": ["Pathétique"], "n": "Op. 13", "play": 8],
        ["id": "beethoven-op13-m1", "c": 0, "t": "Grave – Allegro di molto e con brio", "n": "Op. 13, mvt 1", "play": 8],
        ["id": "beethoven-op13-m2", "c": 0, "t": "Adagio cantabile", "n": "Op. 13, mvt 2", "play": 6],
        ["id": "beethoven-op13-m3", "c": 0, "t": "Rondo: Allegro", "n": "Op. 13, mvt 3", "play": 8],
        ["id": "schumann-op82", "c": 1, "t": "Waldszenen", "n": "Op. 82", "play": 8],
        ["id": "schumann-op82-1", "c": 1, "t": "Eintritt", "n": "Op. 82 No. 1", "play": 6],
        ["id": "schumann-op82-7", "c": 1, "t": "Vogel als Prophet", "n": "Op. 82 No. 7", "play": 7]
    ])

    /// By its title alone: a movement is not the sonata, a number not the set; the title of the whole means the sonata once, and of a set all numbers.
    @Test(arguments: [("Adagio cantabile", "Beethoven", ["beethoven-op13-m2"]), ("Pathétique", "Beethoven", ["beethoven-op13"]), ("Vogel als Prophet", "Schumann", ["schumann-op82-7"]), ("Waldszenen", "Schumann", ["schumann-op82-1", "schumann-op82-7"]), ("An unknown evening", "Schumann", ["An unknown evening"])] as [(String, String, [String])])
    func aTitleWithoutANumber(_ line: String, _ composer: String, _ found: [String]) throws { #expect(try there([line], by: composer, in: Self.sets) == found) }

    // MARK: A new table

    private let preludes: [String: Any] = ["n": ["9780739036877"], "p": 2, "c": "Bach", "t": "18 Short Preludes", "l": ["Prelude in C, BWV 924", "Prelude in D, BWV 925"]]
    private let refused: [String: Any] = ["n": ["817388", "KPSZ-0500"], "p": 1, "c": "Chopin", "t": "Nocturnes", "l": ["op. 9 no. 1"]]

    /// An old copy gets its contents and keeps what was put in by hand; what the table gives comes once, and what is taken away stays away until its number is typed.
    @Test func renewedOnce() throws {
        var bare = preludes; bare["l"] = nil
        let old = Books(root, list, table([bare]), silent)
        old.add(number: "9780739036877")
        old.change("9780739036877", try #require(list["beethoven-woo59"]))
        let new = table([preludes, refused], given: ["KPSZ-0500-R100", "9780739036877"]), books = Books(root, list, new, silent)
        books.renew(new)
        #expect(books["9780739036877"]?.lines.count == 2 && books["9780739036877"]?.byHand == ["beethoven-woo59"])
        #expect(books.all.map(\.id) == ["817388", "9780739036877"])
        books.remove("817388")
        let after = Books(root, list, new, silent)
        after.renew(new)
        #expect(after.all == books.all)
        let third = table([preludes, refused, nocturnes], given: ["817388"])
        after.renew(third)
        #expect(after.all.map(\.id) == ["9780739036877"])
        #expect(after.add(number: "KPSZ-0500")?.id == "817388" && after.add(number: "817388")?.id == "817388" && after.all.count == 2)
    }

    /// The table is compared beside the page: a book that gets a piece by hand or goes in the meantime stays as the user left it.
    @Test func changedWhileTheTableIsRead() throws {
        var bare = preludes; bare["l"] = nil
        let books = Books(root, list, table([bare]), silent), new = table([preludes, refused], given: ["817388"])
        books.add(number: "9780739036877")
        let found = Books.compared(books.all, new, BookReader(list, new), [])
        #expect(found.mine["9780739036877"]?.new.lines.count == 2 && found.given.map(\.book.id) == ["817388"])
        books.change("9780739036877", try #require(list["beethoven-woo59"]))
        books.renew(new, found)
        #expect(books["9780739036877"]?.byHand == ["beethoven-woo59"] && books["9780739036877"]?.lines.count == 2 && books.all.map(\.id) == ["817388", "9780739036877"])
        books.remove("9780739036877")
        #expect(books.all.map(\.id) == ["817388"])
    }

    /// A file with everything may be older than the table: the book that comes out of it gets its contents, though this table was compared before. What was put in by hand stays.
    @Test func booksOutOfAnOlderFile() async throws {
        let table = table([preludes, nocturnes]), books = Books(root, list, table, silent)
        books.renew(table)
        var old = Book(id: "9780739036877", title: "18 Short Preludes")
        (old.composer, old.byHand) = ("Bach", ["beethoven-woo59"])
        books.take([old])
        await Scores.until { books["9780739036877"]?.lines.isEmpty == false }
        #expect(books.all.map(\.id) == ["9780739036877"] && books.all[0].lines == ["Prelude in C, BWV 924", "Prelude in D, BWV 925"] && books.all[0].byHand == ["beethoven-woo59"])
    }

    /// What is here stays as it is; only what is not here comes out of the file.
    @Test func aBookThatIsHereStays() throws {
        let books = Books(root, list, table([preludes, nocturnes]), silent), here = try #require(books.add(number: "9780739036877"))
        books.take([Book(id: "9780739036877", title: "From an old file"), Book(id: "own-1", title: "My songs")])
        #expect(books["9780739036877"] == here && books.all.map(\.id) == ["own-1", "9780739036877"])
        books.take([])
        #expect(books.all.count == 2)
    }

    /// Which book it is, is not certain: another one takes its place, or "This is the book"; no later table undoes that.
    @Test func notCertain() throws {
        func rows(_ why: String?) -> [[String: Any]] { [("817387", "Inventions", 1), ("817388", "Sonatinas", 2)].map { number, title, lines in
            var row: [String: Any] = ["n": [number], "p": 1, "c": "Bach", "t": title, "l": Array(["Prelude in C, BWV 924", "Prelude in D, BWV 925"].prefix(lines))]
            row["g"] = why
            return row
        } }
        let first = table(rows("taken from the order of the numbers"), given: ["817387", "817388"]), books = Books(root, list, first, silent)
        books.renew(first)
        #expect(books.all.allSatisfy { $0.unsure == "taken from the order of the numbers" } && books.all.count == 2)
        let own = try #require(books["817387"])
        #expect(books.others(than: own).map(\.title) == ["Sonatinas"])
        books.fill(own.id, try #require(books.others(than: own).first))
        books.settle("817388")
        let second = table(rows("another reason") + [nocturnes]), again = Books(root, list, second, silent)
        #expect(again.all == books.all)
        again.renew(second)
        #expect(["817387", "817388"].allSatisfy { again[$0]?.title == "Sonatinas" && again[$0]?.lines.count == 2 && again[$0]?.unsure == nil }, "\(again.all.map { ($0.title, $0.unsure ?? "certain") })")
        // One that nobody has settled is certain once the table is.
        let other = Books(root.appending(path: "other"), list, first, silent)
        other.renew(first); other.renew(table(rows(nil)))
        #expect(other.all.allSatisfy { $0.unsure == nil } && other.all.map(\.title).sorted() == ["Inventions", "Sonatinas"])
    }
}
