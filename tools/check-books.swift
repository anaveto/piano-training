// Checks the user's books: numbers, what a title or a line of contents names, the table, the catalogues' answers, and the choice from the books only.
//   check-books LIST BOOKS FOLDER [net]     LIST: Repertoire.list; BOOKS: Books.list; FOLDER: empty; net: asks the real catalogues too.
import Foundation
import os

let log = Logger(subsystem: "check", category: "check")
var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}

@MainActor func go() async throws {
    let arguments = CommandLine.arguments, folder = URL(fileURLWithPath: arguments[3])
    // Numbers: as they stand on books, and what is none.
    for (text, has) in [("979-0-2018-0185-8", "9790201801858"), ("M-2018-0185-8", "9790201801858"), ("0-7935-2556-X", "9780793525560"), ("ISBN 978 0 7935 2556 0", "9780793525560"), ("080442957X", "9780804429573")] { check(BookNumber.read(text) == has, "\(text) is \(BookNumber.read(text) ?? "none")") }
    for text in ["", "9790201801859", "0793525566", "884088924034", "0073999830590", "123", "HN 185", "nocturnes", "97902018018581"] { check(BookNumber.read(text) == nil, "“\(text)” is no number of a book") }
    check(BookNumber.edition("9790201800011") == "HN 1" && BookNumber.edition("9790201813479") == "HN 1347" && BookNumber.edition("9790006466962") == nil, "Henle's numbers hold its own")

    // Numbers of works in a line.
    for (text, has) in [("op. 9,2", "op 9-9 [2-2]?"), ("Op. 10, 25", "op 10-10, op 25-25"), ("op. 2-28", "op 2-28"), ("KV 279-84, 309", "k 279-284, k 309-309"), ("Hob. XVI:34", "hob 16 34-34"), ("Hob 16,34", "hob 16 34-34"), ("Op. 28 Nr. 4, 6 und 7", "op 28-28 [4-4 6-6 7-7]"), ("BWV Anh. 114", "bwv anh 114-114"),
                        ("op. 118, 6 Klavierstücke", "op 118-118"), ("K. 279 (189d)", "k 279-279"), ("K. 394/383a", "k 394-394"), ("D 899/1-4", "d 899-899 [1-4]"), ("Prelude in D 4", ""), ("op. post. 66", "op 66-66"), ("Opus", ""), ("Opus posth. Nr. 2, D 506", "d 506-506"), ("op. 9 and op. 27 no. 1", "op 9-9, op 27-27 [1-1]")] {
        let found = BookReader.numbers(in: text).map { "\($0.kind) \($0.group.isEmpty ? "" : $0.group + " ")\($0.low)-\($0.high)" + ($0.parts.isEmpty ? "" : " [\($0.parts.map { "\($0.lowerBound)-\($0.upperBound)" }.joined(separator: " "))]" + ($0.isOpen ? "?" : "")) }.joined(separator: ", ")
        check(found == has, "“\(text)” reads as \(found)")
    }

    var start = Date()
    let list = PieceList(URL(fileURLWithPath: arguments[1])); print(list.works.count, "works in \(Int(Date().timeIntervalSince(start) * 1000)) ms"); start = Date()
    let table = BookTable(URL(fileURLWithPath: arguments[2])); print(table.books.count, "books in \(Int(Date().timeIntervalSince(start) * 1000)) ms")
    let reader = BookReader(list)
    func ids(_ composer: String, _ title: String, _ lines: [String] = []) -> Set<String> { Set(reader.read(Book(id: "x", title: title, composer: composer, lines: lines)).flatMap { $0.works.map(\.id) }) }

    // Rules at their first and last number, and one before and after.
    for (composer, title, has, not) in [("Bach, Johann Sebastian", "Das wohltemperierte Klavier 1, BWV 846-869", ["bach-bwv846", "bach-bwv869"], ["bach-bwv845", "bach-bwv870"]), ("Chopin, Frédéric", "Nocturnes op. 9 to 62", ["chopin-op9-1", "chopin-op62-2"], ["chopin-op72-1", "chopin-op10-1", "chopin-op28-4"]),
                                        ("Mozart, Wolfgang Amadeus", "Klaviersonaten KV 279-284, 309-311", ["mozart-k279", "mozart-k284", "mozart-k309", "mozart-k311"], ["mozart-k312", "mozart-k330"]), ("Beethoven, Ludwig van", "Klaviersonaten, Opus 2-28", ["beethoven-op2-1", "beethoven-op28"], ["beethoven-op12-1", "beethoven-op31-1"]),
                                        ("Chopin", "Nocturnes", ["chopin-op9-2", "chopin-op72-1"], ["chopin-op28-4"]), ("J. Friedrich Burgmüller", "Twenty-Five Easy and Progressive Studies for the Piano, Op. 100", ["burgmuller-op100-1", "burgmuller-op100-25"], ["burgmuller-op109-1"])] {
        let found = ids(composer, title)
        check(has.allSatisfy(found.contains) && not.allSatisfy { !found.contains($0) }, "\(title): \(found.count), with \(has.joined(separator: ", ")), without \(not.joined(separator: ", "))")
    }
    for (composer, title) in [("Mozart", "Klaviersonaten, Band 2"), ("Scarlatti, Domenico", "150 Sonaten"), ("Beethoven", "Selected sonatas"), ("", "The young pianist"), ("", ""), ("Nobody", "Nocturnes"), ("Schmidinger, Helmut", "After Mozart, KV 312")] { check(ids(composer, title).isEmpty, "“\(composer): \(title)” does not say which pieces") }
    for (line, has) in [("Für Elise (Beethoven)", ["beethoven-woo59"]), ("BRAHMS: Intermezzo in A Major, Op. 118, No. 2", ["brahms-op118-2"]), ("Adagio cantabile from Piano Sonata in c minor, “Pathétique,” Op. 13 (Beethoven)", ["beethoven-op13-m2"]), ("Fröhlicher Landmann (no. 10 from Album für die Jugend, op. 68) / Robert Schumann", ["schumann-op68-10"]),
                        ("Clementi: Spiritoso (1st movt from Sonatina in C, Op. 36 No. 3)", ["clementi-op36-3-m1"]), ("Clair de lune (Debussy)", ["debussy-l75-3"]), ("TCHAIKOVSKY: Morning Prayer (Album for Children, Op. 39)", ["tchaikovsky-op39-1"]), ("Prelude in G minor op. 28 / Fryderyk Chopin", ["chopin-op28-22"]), ("Chopin: Mazurka in F Major, Op. 68. No. 3 (Posthumous)", ["chopin-op68-3"]), ("Schubert: Waltz in A-flat Major, Op. 9, No. 12 (D.365)", ["schubert-d365-12"]),
                        ("Anonymous: Minuet in G Major, BWV Appendix 116", ["bach-bwvanh116"])] {
        let found = Set(reader.line(line).map(\.id))
        check(has.allSatisfy(found.contains) && found.count <= 3, "“\(line)”: \(found.sorted().joined(separator: " "))")
    }
    check(ids("Bach", "Inventions", ["BWV 779"]).count <= 2 && !ids("Bach", "Inventions", ["BWV 779"]).isEmpty && ids("Bach", "Inventionen und Sinfonien BWV 772-801").count >= 30, "one invention, and all: \(ids("Bach", "Inventions", ["BWV 779"])), \(ids("Bach", "Inventionen und Sinfonien BWV 772-801").count)")
    check(ids("Somebody", "Clementi -- Six Sonatinas, Op. 36").contains("clementi-op36-1"), "the composer in the title, under the name of an editor")
    for line in ["Autumn Leaves", "Brahms, J.: Hungarian dance", "Mozart: Minuet in B-flat Major, K. 15pp", "Beethoven: Sonata"] { check(reader.line(line).isEmpty, "“\(line)” does not say which piece") }

    // The twenty books of the first test, by their barcodes.
    Books.shared = Books(folder, list, table, Catalogues { _ in throw URLError(.notConnectedToInternet) })
    let books = Books.shared
    for (number, least) in [("9790201800011", 9), ("9790201801858", 19), ("9790201800325", 15), ("9790006466962", 24), ("9790500573579", 14), ("9788389003775", 8), ("9780634091254", 12), ("9780793525560", 25), ("9780793525690", 6), ("9780486240527", 48), ("9790014107406", 50),
                             ("9780634060380", 0), ("9781554407118", 20), ("9781554407125", 18), ("9781786016102", 4), ("9781786013088", 14), ("9781554409372", 20), ("9780857369192", 7), ("9780739002537", 0), ("9780849760082", 0)] {
        start = Date()
        guard let book = books.add(number: number) else { check(false, number); continue }
        let lines = books.contents(book), count = books.pieces(in: book).works.count
        check(count >= least, "\(number) \(book.name) | \(book.detail): \(count) pieces, \(lines.filter { $0.works.isEmpty }.count) of \(lines.count) lines without one, \(Int(Date().timeIntervalSince(start) * 1000)) ms")
    }
    check(books.contents(books["9780634060380"]!).count >= 390, "the Real Book has its titles: \(books.contents(books["9780634060380"]!).count)")
    if let one = table.search("HN 371").first { books.put(one); check(books.pieces(in: one).count == 1, "a book with one piece: \(one.name)") }
    check(books.add(number: "nothing") == nil && books.add(number: "0073999830590") == nil, "no number, no book")
    check(table.search("hn 185").first?.edition == "HN 185" && !table.search("chopin noct").isEmpty && table.search("").isEmpty && table.search("xqzwv").isEmpty, "typed: a number, words begun, nothing")
    for id in ["chopin-op9-2", "beethoven-op2-1"] { check(!books.books(with: id).isEmpty, "\(id) stands in \(books.names(with: id))") }

    // How many pieces are in a book: those in print, not the works of the list.
    for (composer, title, lines, count) in [("Bach", "Das wohltemperierte Klavier II, BWV 870 - 893", [], 24), ("Bach", "Inventionen und Sinfonien, BWV 772-801", [], 30), ("Bach", "BWV 870-BWV 893. Das Wohltemperierte Klavier 2", [], 24), ("Chopin, Frédéric", "Etiudy, op. 10, 25", ["Etudes op. 10", "Etudes op. 25", "Etudes for the \"Méthode des Méthodes\" Dbop. 36: f-Moll ; As-Dur ; Des-Dur"], 27),
                                             ("Mozart", "Klaviersonaten", ["Sonate in C, KV 279 (189d)", "Fantasie in c, KV 475", "Sonate in F : 1. und 2. Satz: KV 533 ; 3. Satz: KV 494"], 3), ("Mozart", "Sonaten", ["Sonate in C, KV 279 (189d)", "Sonate in F, KV 280 (189e)", "Sonaten KV 279-280"], 2), ("Schubert, Franz", "D 780 (Op. 94), D 899 (Op. 90). Impromptus, Moments musicaux", [], 10),
                                             ("Robert Schumann", "At the Piano - 6 well-known original pieces", ["op. 15,1", "op. 15,7", "op. 12 Heft 1", "op. 82", "op. 18", "op. 2"], 6), ("Robert Schumann", "Piano works", ["op. 15,1", "op. 82"], 10), ("Brahms", "51 Exercises for Piano", ["51 Exercises for Piano", "WoO 6,1a", "WoO 6,1b", "WoO 6,2"], 51), ("Bach", "Sinfonias", ["BWV 787", "BWV 791", "Sinfonia 5 (ornamented) E flat major BWV 791a", "Appendix: Ornamented versions (Sinfonias 4, 7)"], 2),
                                             ("Grieg", "Pieces", ["op. 46,1", "op. 65,6"], 2), ("Brahms", "21 ungarische Tänze, WoO 1", [], 21), ("", "The Real Book", ["Tune up", "Tune down"], 2)] {
        let book = Book(id: "x", title: title, composer: composer, lines: lines), own = reader.pieces(book, reader.read(book))
        check(own.count == count, "\(composer): \(title), \(lines.count) lines: \(own.count) pieces, \(count) in the book")
    }
    let sonata = Book(id: "x", title: "Sonate", composer: "Mozart", lines: ["Sonate in C KV 545"], byHand: ["mozart-k545-m1", "chopin-op28-4"]), order = reader.pieces(Book(id: "x", title: "Préludes op. 28", composer: "Chopin"), reader.read(Book(id: "x", title: "Préludes op. 28", composer: "Chopin"))).works.map(\.id)
    check(reader.pieces(sonata, reader.read(sonata)).count == 2, "a sonata, one movement of it by hand, and another piece: 2")
    check(order == (1...24).map { "chopin-op28-\($0)" }, "in the order of their numbers: \(order.prefix(12).joined(separator: " "))")

    // Any number that stands on a book.
    for (text, has) in [("817388", "817388"), ("KPSZ-0500-R100", "KPSZ0500"), ("815737-R100", "815737"), ("818189- R100", "818189"), ("0038081032634", "038081032634"), ("0 38081 03263 4", "038081032634"), ("0-7390-2212-1", "9780739022122"), ("kpsz 0087", "KPSZ0087"), ("", "")] { check(BookNumber.plain(text) == has, "“\(text)” is compared as “\(BookNumber.plain(text))”") }
    for (line, has) in [("ISBN 0-7390-2212-1", ["9780739022122"]), ("ISBN-13: 978-0-7390-2212-2", ["9780739022122"]), ("ISBN 0-7390-22I2-1", ["9780739022122"]), ("ISMN 979-0-2018-0185-8", ["9790201801858"]), ("M-2018-0185-8", ["9790201801858"]), ("979-0-2018-0185-8", ["9790201801858"]), ("ISBN 0-7390-2212-2", []), ("38081 03263", []), ("$30.99 in USA", []), ("KPSZ-0500-R100", []), ("Tel. 0 7390 2212 1", [])] { check(BookScan.numbers(line) == has, "in print “\(line)”: \(BookScan.numbers(line))") }
    // What the iPad saw of the books that were refused on 28 December: the barcode, the print around it, and what comes of it.
    func scan(_ codes: [String], _ print: [String], _ known: Set<String> = [], from start: Double = 0) -> [BookScan.Found] {
        var scan = BookScan { known.contains(BookNumber.plain($0)) }, out: [BookScan.Found] = []
        for step in 0..<8 { let now = Date(timeIntervalSince1970: start + Double(step) * 0.7); out += [codes.isEmpty ? nil : scan.see(codes: codes, now), scan.see(print: print, now)].compactMap { $0 } }
        return out
    }
    let kawai = ["817388", "KPSZ-0500-R100", "Printed in Indonesia", "Not for Sale"], alfred = ["MOZART", "rly Advanced", "Imer) (1707)", "630", "$30.99 in USA", "38081 03263", "ISBN 0-7390-2212-1"]
    check(scan(["817388"], kawai, ["817388"]).first == .book("817388", instead: nil), "Kawai's barcode, in the table")
    check(scan(["815737-R100"], ["KPSZ-0139", "815737-R100"], ["815737"]).first == .book("815737-R100", instead: nil), "with a revision behind it")
    check(scan(["999999"], kawai, ["KPSZ0500"]).first == .book("KPSZ-0500-R100", instead: nil), "by the number in print")
    check(scan(["817388"], kawai) == [.unknown("817388")], "nobody knows it: its number, once: \(scan(["817388"], kawai))")
    check(scan(["0038081032634"], alfred).first == .book("9780739022122", instead: nil), "a shop's barcode, the ISBN in print below it")
    check(scan(["0038081032634"], alfred, ["038081032634"]).first == .book("0038081032634", instead: nil), "a shop's barcode that the table has")
    check(scan(["0073999830590", "9780793525560"], []).first == .book("9780793525560", instead: nil), "two barcodes: the book's")
    check(scan([], ["Verlag", "ISMN 979-0-2018-0185-8"]).first == .book("9790201801858", instead: nil), "no barcode, a number in print")
    check(scan([], ["ISBN 0-7390-2212-1", "ISBN 0-7935-2556-X"]).isEmpty && scan([], kawai, ["817388"]).isEmpty, "several numbers in print, or a publisher's own without its barcode: nothing")
    var late = BookScan { _ in false }
    for step in 0..<5 { _ = late.see(codes: ["0073999830590"], Date(timeIntervalSince1970: Double(step) * 0.7)); _ = late.see(print: [], Date(timeIntervalSince1970: Double(step) * 0.7)) }
    check(late.see(codes: ["9780793525560"], Date(timeIntervalSince1970: 3.5)) == .book("9780793525560", instead: "0073999830590") && late.see(codes: ["0073999830590"], Date(timeIntervalSince1970: 9)) == .book("9780793525560", instead: nil), "the shop's barcode went in first: the book takes its place, and it is known from then on")

    // A new table: what it knows better takes the place of old copies, and what it gives comes in once.
    func made(_ rows: String, given: String = "") throws -> BookTable {
        let file = folder.appending(path: "table-\(rows.hashValue)-\(given.count)"), text = "{\"publishers\":[\"Kawai\",\"Alfred\"],\"books\":[\(rows)],\"given\":[\(given)]}"
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try ((Data(text.utf8) as NSData).compressed(using: .lzma) as Data).write(to: file)
        return BookTable(file)
    }
    let old = "{\"n\":[\"9780739036877\"],\"p\":1,\"c\":\"Bach\",\"t\":\"18 Short Preludes\"}", new = "{\"n\":[\"9780739036877\"],\"p\":1,\"c\":\"Bach\",\"t\":\"18 Short Preludes\",\"l\":[\"Prelude in C, BWV 924\",\"Prelude in D, BWV 925\"]}"
    let gifts = "{\"n\":[\"817388\",\"KPSZ-0500\"],\"p\":0,\"t\":\"Burgmüller 25\",\"c\":\"Burgmüller\",\"l\":[\"op. 100 no. 1\"]},{\"n\":[\"038081032634\",\"9780739022122\"],\"p\":1,\"c\":\"Liszt\",\"t\":\"Technical Exercises\"}", root = folder.appending(path: "renewed"), silent = Catalogues { _ in throw URLError(.notConnectedToInternet) }
    let shelf1 = try Books(root, list, made(old), silent)
    shelf1.add(number: "9780739036877"); shelf1.put(Book(id: "own-1", title: "Mine", lines: ["A tune"])); shelf1.change("9780739036877", list["chopin-op28-4"]!)
    let table2 = try made(new + "," + gifts, given: "\"KPSZ-0500-R100\",\"0038081032634\",\"9780739036877\"")
    let shelf2 = Books(root, list, table2, silent)
    shelf2.renew(table2)
    check(shelf2["9780739036877"]?.lines.count == 2 && shelf2["9780739036877"]?.byHand == ["chopin-op28-4"] && shelf2["own-1"]?.lines == ["A tune"], "an old copy gets its contents; pieces by hand and books by hand stay")
    check(shelf2.all.map(\.id) == ["817388", "9780739022122", "own-1", "9780739036877"], "the refused books are there: \(shelf2.all.map(\.name))")
    shelf2.remove("817388")
    let shelf3 = Books(root, list, table2, silent), table3 = try made(new + "," + gifts + "," + old.replacingOccurrences(of: "9780739036877", with: "9780793525560"), given: "\"817388\",\"KPSZ-0500\",\"038081032634\"")
    shelf3.renew(table2)
    check(shelf3.all == shelf2.all, "the same table a second time changes nothing")
    shelf3.renew(table3)
    check(shelf3["817388"] == nil || shelf3.all.count { $0.id == "817388" } == 0, "what was taken away does not come back")
    check(shelf3.add(number: "817388")?.name == "Burgmüller 25" && shelf3.add(number: "KPSZ-0500")?.id == "817388" && shelf3.all.count { $0.id == "817388" } == 1, "scanned again it is there, once, by either number")
    check(shelf3.add(number: "4711-A") == nil && shelf3.add(number: "4711-A", isAny: true)?.id == "4711A" && shelf3.isOpen(shelf3["4711A"]!), "a number that nobody knows")
    check(shelf3.table.search("kpsz-0500").first?.id == "817388" && shelf3.table.search("817388").count == 1, "typed: a publisher's own number")

    // No connection, then an answer that knows nothing, then pieces by hand.
    let unknown = "9790999999997"
    if let own = books.add(number: unknown) {
        try await Task.sleep(for: .milliseconds(300))
        check(books.isOpen(own) && books[unknown]?.asked == nil && books.asked.isEmpty, "no connection: the book stands there, and is asked for again")
        let empty = Books(folder, list, table, Catalogues { _ in Data("<x/>".utf8) })
        await empty.lookUp()
        check(empty[unknown]?.asked != nil && empty.isOpen(empty[unknown]!) && empty[unknown]?.title == "", "asked and not known")
        let half = Books(folder.appending(path: "half"), list, table, Catalogues { url in if url.host()!.contains("harvard") { throw URLError(.timedOut) }; return Data("<x/>".utf8) })
        half.add(number: unknown)
        for _ in 0..<50 where !half.asked.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        check(half[unknown] != nil && half[unknown]?.asked == nil, "one catalogue timed out: not taken as asked")
        let work = list["chopin-op28-4"]!, count = empty.pieces.count
        empty.change(unknown, work)
        check(empty.books(with: work.id).contains { $0.id == unknown } && empty.pieces.count >= count && empty.isOpen(empty[unknown]!), "a piece by hand")
        check(Books(folder, list, table).all == empty.all, "it is there after a new start")
        empty.change(unknown, work)
        check(!empty.books(with: work.id).contains { $0.id == unknown }, "taken out again")
        empty.fill(unknown, table.search("HN 185")[0])
        check(empty[unknown]?.edition == "HN 185" && empty.books(with: "chopin-op9-2").contains { $0.id == unknown }, "filled by a typed title; its number stays")
        let answer = """
            <recordData><record><datafield ind1="2" tag="024"><subfield code="a">9790999999997</subfield></datafield><datafield tag="100"><subfield code="a">Chopin, Frédéric</subfield></datafield><datafield tag="245"><subfield code="a">Walzer</subfield><subfield code="b">opus 18 &amp; 42 = Waltzes</subfield></datafield><datafield tag="264"><subfield code="b">Some house</subfield></datafield></record></recordData>
            """
        let again = Books(folder.appending(path: "again"), list, table, Catalogues { _ in Data("<x/>".utf8) })
        again.add(number: unknown)
        for _ in 0..<100 where again[unknown]?.asked == nil { try await Task.sleep(for: .milliseconds(20)) }
        let later = Books(folder.appending(path: "again"), list, table, Catalogues { _ in Data(answer.utf8) })
        await later.lookUp()
        check(!later.isOpen(later[unknown]!), "not found once: looked up again the next time, without a pause")
        let other = Books(folder.appending(path: "other"), list, table, Catalogues { _ in Data(answer.utf8) })
        other.add(number: unknown)
        for _ in 0..<100 where other[unknown]?.asked == nil { try await Task.sleep(for: .milliseconds(20)) }
        check(other.pieces.isSuperset(of: ["chopin-op18", "chopin-op42"]) && other.pieces.allSatisfy { $0.hasPrefix("chopin-op18") || $0.hasPrefix("chopin-op42") }, "a catalogue's answer: \(other[unknown]?.title ?? ""), \(other.pieces.sorted())")
    }

    // Everything in one file, and back.
    Repertoire.shared = Repertoire(folder, list)
    let whole = try Repertoire.shared.whole(), before = Books.shared.all
    Books.shared = Books(folder.appending(path: "third"), list, table)
    _ = Repertoire(folder.appending(path: "third"), list).take(whole)
    check(Set(Books.shared.all.map(\.id)) == Set(before.map(\.id)), "saved with everything and taken in again: \(Books.shared.all.count) books")

    // Next pieces from the books only.
    let weak: [NextPieces.Weak] = [.init(area: .dynamics, share: nil, text: "Dynamic control"), .init(area: .leaps, share: 0.2, text: "Leaps"), .init(area: .syncopation, share: 0.3, text: "Syncopation")]
    for level in [1.0, 5, 11] {
        let picks = NextPieces(list: list, own: [OwnPiece(id: "x", state: .can, title: "x", composer: "x", level: level)], unwanted: [], weak: weak, reads: level / 2, day: 9000, within: Books.shared.pieces).picks()
        check(picks.allSatisfy { Books.shared.pieces.contains($0.id) }, "plays \(level): " + picks.map { "\(list.composers[$0.work.c].name) \($0.work.n ?? $0.work.t) \($0.work.play ?? -1) in \(Books.shared.names(with: $0.id))" }.joined(separator: " · "))
    }
    check(NextPieces(list: list, own: [], unwanted: [], weak: weak, reads: 4, day: 9000, within: []).picks().isEmpty, "books without a known piece give none")
    // The books of the page test, for somebody who has played nothing yet.
    let shelf = Set(["9790201801858", "9790201800325", "9780634060380", "9781554407125"].flatMap { number in books.contents(table[number]!).flatMap { $0.works.map(\.id) } })
    let easy = Set(books.contents(table["9781554407125"]!).flatMap { $0.works.map(\.id) }), first = NextPieces(list: list, own: [], unwanted: [], weak: NextPieces.weak([]), reads: nil, day: 9000, within: shelf).picks()
    check(!first.isEmpty && first.contains { easy.contains($0.id) }, "nothing played, two volumes of Henle, the Real Book and RCM's Piano Repertoire 4: " + first.map { "\(list.composers[$0.work.c].name) \($0.work.n ?? $0.work.t) \($0.work.play ?? -1)\(easy.contains($0.id) ? "" : " (Henle)")" }.joined(separator: " · "))

    if arguments.contains("net") {
        for number in ["9790500570011", "9783850557368", "9781554409372", "9780793525560", unknown] {
            start = Date()
            let found = await Catalogues().books(number: number)?.books
            print("net ", number, found.map { "\($0.count) answers: " + ($0.max { $0.lines.count < $1.lines.count }.map { "\($0.title) | \($0.detail) | \($0.lines.count) lines" } ?? "not known") } ?? "no connection", "\(Int(Date().timeIntervalSince(start) * 1000)) ms")
        }
    }
    print(failed == 0 ? "all right" : "\(failed) BAD")
    exit(failed == 0 ? 0 : 1)
}
Task { @MainActor in do { try await go() } catch { print("BAD ", error); exit(1) } }
dispatchMain()
