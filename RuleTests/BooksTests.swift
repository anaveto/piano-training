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
        for _ in 0..<500 where again.pieces.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(again.pieces == books.pieces)
        books.change(own.id, elise)
        #expect(books.names(with: elise.id).isEmpty)
    }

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
