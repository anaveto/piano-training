import CoreGraphics
import Foundation
import Observation

/// A printed book, and what its sources say of it.
struct Book: Codable, Identifiable, Equatable {
    /// The number under its barcode, 13 digits, or the publisher's own; "own-" and letters where none is known.
    var id: String
    var title = "", composer = "", publisher = ""
    /// The publisher's own number, as HN 185.
    var edition = ""
    /// A line for each piece; none where the title says it all.
    var lines: [String] = []
    /// Pieces of the list that the user put in.
    var byHand: [String] = []
    /// Pieces that a source or a picture named, and the user took out.
    var without: [String]?
    var added = Date()
    /// When all catalogues answered last.
    var asked: Date?
    /// Why it is not certain that this is the book with that number.
    var unsure: String?
    /// The user has said which book it is: no table changes that.
    var isChosen: Bool?
    /// The book itself, where it came as a PDF: its number among the scores that came in (Originals.swift).
    var file: String?
    /// The pieces of that file; nothing until they were looked for.
    var parts: [Part]?

    /// A piece with its first page in the file, counted from 0, and how many pages it has.
    struct Part: Codable, Equatable, Hashable { var title: String, page: Int, count: Int }

    var name: String { title.isEmpty ? BookNumber.written(id) : title }
    var by: String { composer.split(separator: ",").reversed().map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " ") }
    var detail: String { [by, publisher, edition].filter { !$0.isEmpty }.joined(separator: " · ") }
}

/// ISBN and ISMN, as they stand on a book and under its barcode.
enum BookNumber {
    /// The 13 digits, from any way to write them: with lines, ten digits, or M for music. Nothing if a digit is wrong.
    static func read(_ text: String) -> String? {
        var signs = text.uppercased().filter { $0.isASCII && ($0.isNumber || $0 == "X" || $0 == "M") }
        if signs.first == "M", signs.count == 10 { signs = "9790" + signs.dropFirst() }
        if signs.count == 10, signs.dropLast().allSatisfy(\.isNumber) {
            let sum = signs.enumerated().reduce(0) { $0 + (10 - $1.offset) * ($1.element == "X" ? 10 : $1.element.wholeNumberValue ?? 0) }
            guard sum % 11 == 0 else { return nil }
            let start = "978" + signs.dropLast()
            return start + last(start)
        }
        guard signs.count == 13, signs.allSatisfy(\.isNumber), signs.hasPrefix("978") || signs.hasPrefix("979"), String(signs.last!) == last(String(signs.dropLast())) else { return nil }
        return signs
    }

    /// Any number as it is compared: letters and digits, without a revision behind it ("817388-R100") and without the zero before a shop's twelve digits.
    static func plain(_ text: String) -> String {
        if let number = read(text) { return number }
        let own = text.uppercased().replacingOccurrences(of: "\\s*-\\s*R\\s?\\d{2,3}\\s*$", with: "", options: .regularExpression).filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        return own.count == 13 && own.hasPrefix("0") && own.allSatisfy(\.isNumber) ? String(own.dropFirst()) : own
    }

    static func last(_ twelve: String) -> String { String((10 - twelve.enumerated().reduce(0) { $0 + ($1.offset % 2 == 0 ? 1 : 3) * ($1.element.wholeNumberValue ?? 0) } % 10) % 10) }

    static func written(_ number: String) -> String { number.hasPrefix("9790") ? "ISMN 979-0-\(number.dropFirst(4))" : number.hasPrefix("97") ? "ISBN \(number.prefix(3))-\(number.dropFirst(3))" : number }

    /// Henle's numbers hold its own: 979-0-2018-0185-8 is HN 185.
    static func edition(_ number: String) -> String? { number.hasPrefix("97902018") ? Int(number.dropFirst(8).prefix(4)).map { "HN \($0)" } : nil }
}

/// The books that the app knows by itself.
final class BookTable: Sendable {
    private struct File: Decodable {
        struct Row: Decodable { let n: [String]?, p: Int, e: String?, c: String?, t: String, l: [String]?, g: String? }
        let publishers: [String], books: [Row], given: [String]?, namesakes: [String]?
    }
    static let own = Bundle.main.url(forResource: "Books", withExtension: "list")
    static let shared = BookTable(own)

    let books: [Book]
    /// Numbers of books that go into "My books" once.
    let given: [String]
    /// Another one for each state of the table.
    let mark: String
    /// Titles of the list that a better known work of somebody else has, too: "Easy Living", "Ebb Tide".
    let namesakes: Set<Set<String>>
    private let numbers: [String: Int], editions: [String: Int], words: [[String]]

    init(_ file: URL?) {
        var own = File(publishers: [], books: [], given: nil, namesakes: nil)
        if let file {
            do { own = try JSONDecoder().decode(File.self, from: (Data(contentsOf: file) as NSData).decompressed(using: .lzma) as Data) } catch { log.error("the table of books: \(error, privacy: .public)") }
        }
        var books: [Book] = [], numbers: [String: Int] = [:], editions: [String: Int] = [:]
        for (place, row) in own.books.enumerated() {
            books.append(Book(id: row.n?.first { BookNumber.read($0) != nil } ?? row.n?.first ?? "own-\(own.publishers[row.p]) \(row.e ?? "") \(row.t)", title: row.t, composer: row.c ?? "", publisher: own.publishers[row.p], edition: row.e ?? "", lines: row.l ?? [], unsure: row.g))
            for number in (row.n ?? []).map(BookNumber.plain) where numbers[number] == nil { numbers[number] = place }
            if let edition = row.e.map(Self.plain), editions[edition] == nil { editions[edition] = place }
        }
        (self.books, self.numbers, self.editions, given, mark) = (books, numbers, editions, own.given ?? [], Self.mark(file))
        namesakes = Set((own.namesakes ?? []).map(BookReader.bareWords))
        words = books.map { PieceList.split([$0.composer, $0.title, $0.publisher, $0.edition].joined(separator: " ")) }
    }

    /// Its length and its last bytes, which hold its check sum: so it need not be read to see that it is the same.
    static func mark(_ file: URL?) -> String {
        guard let file, let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return "" }
        return "\(data.count) \(data.suffix(28).base64EncodedString())"
    }

    private static func plain(_ edition: String) -> String { edition.uppercased().filter { $0.isLetter || $0.isNumber } }

    /// By the number under the barcode, or any other that stands on it; the book takes over an ISBN or ISMN.
    subscript(_ text: String) -> Book? {
        let number = BookNumber.plain(text)
        guard var book = (numbers[number] ?? BookNumber.edition(number).flatMap { editions[Self.plain($0)] }).map({ books[$0] }) else { return nil }
        if BookNumber.read(number) != nil { book.id = number }
        return book
    }

    /// Books in which every word stands, or begins one; those with the shortest names first.
    func search(_ text: String, most: Int = 40) -> [Book] {
        if BookNumber.read(text) != nil || numbers[BookNumber.plain(text)] != nil { return self[text].map { [$0] } ?? [] }
        let asked = PieceList.split(text)
        guard !asked.isEmpty else { return [] }
        let exact = editions[Self.plain(text)]
        let found = words.indices.filter { place in place != exact && asked.allSatisfy { word in words[place].contains { word.first!.isNumber ? $0 == word : $0.hasPrefix(word) } } }
        return ([exact].compactMap { $0 } + found.sorted { (words[$0].count, books[$0].edition.count, $0) < (words[$1].count, books[$1].edition.count, $1) }.prefix(most)).map { books[$0] }
    }

    /// What else the book may be: the publisher's others, first those that are not certain either.
    func others(than book: Book) -> [Book] {
        let all = books.filter { $0.publisher == book.publisher && $0.title != book.title && !$0.title.isEmpty }, open = all.filter { $0.unsure != nil }
        return Array((open + all.filter { $0.unsure == nil && open.count < 2 }).prefix(60))
    }

    /// The same book under another number: composer, publisher and all words of the title agree.
    func like(_ book: Book) -> Book? {
        let publisher = Set(PieceList.split(book.publisher)), title = Set(PieceList.split(book.title)).subtracting(publisher), composer = Set(PieceList.split(book.composer).filter { $0.count > 3 })
        guard title.count > 1 || !composer.isEmpty, !publisher.isEmpty else { return nil }
        /// In whatever order the name is written.
        func isBy(_ name: String) -> Bool { let own = PieceList.split(name).filter { $0.count > 3 }; return own.isEmpty ? composer.isEmpty : !composer.isDisjoint(with: own) }
        return books.indices.first { place in
            let own = books[place]
            return !own.lines.isEmpty && !publisher.isDisjoint(with: PieceList.split(own.publisher)) && isBy(own.composer) && Set(PieceList.split(own.title)).subtracting(publisher) == title
        }.map { books[$0] }
    }
}

/// Finds the pieces of the list that a line of contents or the title of a book names.
final class BookReader {
    /// A number of a catalogue of works, or several of them: op. 9 to 62, Hob. XVI:34, op. 9 no. 2.
    struct Number: Equatable {
        var kind: String, group = "", low: Int, high: Int
        var parts: [ClosedRange<Int>] = []
        /// "9,2" may be two numbers or a part: the list decides.
        var isOpen = false
        /// K. 15mm: one of those that the list counts as parts, and does not say which.
        var hasLetter = false
    }
    struct Line { let text: String, works: [ListedPiece] }

    private struct Entry { let work: ListedPiece, numbers: [Number], names: [Set<String>], key: String?, set: Set<String>, movement: Int?; var isMovement: Bool { movement != nil } }
    let list: PieceList
    private var byComposer: [Int: [Int]] = [:], entries: [Int: [Entry]] = [:]
    /// The composers by the sound of their names.
    private var named: [String: [Int]] = [:]
    /// Who has a piece with this title, or with this number: for lines without a composer.
    private lazy var titled: (names: [Set<String>: Set<Int>], numbers: [String: Set<Int>]) = {
        var names: [Set<String>: Set<Int>] = [:], numbers: [String: Set<Int>] = [:]
        for work in list.works {
            for title in [work.t] + (work.also ?? []) { names[Self.bareWords(title), default: []].insert(work.c) }
            for number in Self.numbers(in: work.n ?? "") where work.lists ?? 0 > 1 { numbers["\(number.kind) \(number.group) \(number.low)", default: []].insert(work.c) }
        }
        return (names, numbers)
    }()
    /// The same names by how they begin, and what was asked before: a page is read in several ways.
    private lazy var begins = Dictionary(grouping: named.keys.map { ($0, Array($0.utf8)) }) { $0.1.prefix(3) }
    private var known: [String: [Int]] = [:], nearly: [String: Int?] = [:]

    /// Read at the first title without a composer only.
    private let table: BookTable?

    init(_ list: PieceList, _ table: BookTable? = nil) {
        (self.list, self.table) = (list, table)
        for (place, work) in list.works.enumerated() { byComposer[work.c, default: []].append(place) }
        // "Folk song" and "Old French" stand in the list as if they were composers.
        let words = Self.asWords.union(Self.common)
        for (place, one) in list.composers.enumerated() where byComposer[place] != nil && !Set(PieceList.split(list.name(place))).isSubset(of: words) {
            for name in Set(([one.name] + (one.also ?? [])).compactMap { PieceList.split($0).last }) where name.count > 1 { named[PieceList.sound(name), default: []].append(place) }
        }
    }

    // MARK: A book

    func read(_ book: Book) -> [Line] {
        let out = Set(book.without ?? [])
        /// With a sonata its movements go too.
        func isOut(_ work: ListedPiece) -> Bool { out.contains(work.id) || work.id.lastIndex(of: "-").map { out.contains(String(work.id[..<$0])) } ?? false }
        // A line of which nothing is left goes, or it would stand there as one that the list does not have.
        let lines = out.isEmpty ? contents(book) : contents(book).compactMap { line in
            let left = line.works.filter { !isOut($0) }
            return left.isEmpty && !line.works.isEmpty ? nil : Line(text: line.text, works: left)
        }
        return lines + (book.byHand.isEmpty ? [] : [Line(text: "", works: book.byHand.compactMap { list[$0] })])
    }

    private func contents(_ book: Book) -> [Line] {
        // "Clementi -- Six Sonatinas", under the name of its editor; a composer that the list does not have stays unknown.
        let composer = composer(book.composer) ?? (book.title.firstRange(of: " -- ").flatMap { self.composer(in: String(book.title[..<$0.lowerBound])) })
        // "Louis Köhler: Sonatina Album": he put it together, and most lines name their own composer.
        let isMixed = composer != nil && book.lines.count { isNamed($0) } * 2 > book.lines.count
        // By somebody whom the list does not have: a title or a number alone would be another's piece.
        let isForeign = composer == nil && Self.isPerson(book.composer) && !book.lines.contains(where: isNamed)
        let lines = book.lines.map { text in
            let own = line(text, isMixed ? nil : composer, isAlone: !isForeign)
            // "Sonata / C.P.E. Bach" in his father's notebook.
            return Line(text: text, works: own.isEmpty && composer != nil && !isMixed && isNamed(text) ? line(text, isAlone: false) : own)
        }, byLine = Set(lines.flatMap { $0.works.map(\.id) })
        guard !isMixed, lines.isEmpty || !Self.numbers(in: book.title).isEmpty, let one = composer ?? (book.composer.isEmpty ? self.composer(in: book.title) : nil) else { return lines }
        let works = whole(book.title, one), hasNames = book.lines.allSatisfy { Self.numbers(in: $0).isEmpty }
        // "Studies op. 100", with the names of the studies or one number wrong: the title knows more than the lines.
        return !works.isEmpty && Self.units(works).count >= book.lines.count { !Self.isHeading($0, book) } - 1 && (hasNames ? works.count * 2 >= byLine.count : byLine.count * 5 >= works.count * 4 && byLine.isSubset(of: works.map(\.id))) ? [Line(text: "", works: works)] : lines
    }

    /// Catalogues name a firm, too, or nobody: "Hal Leonard Corp", "Various".
    private static func isPerson(_ name: String) -> Bool { !name.isEmpty && firms.isDisjoint(with: PieceList.split(name)) }
    private static let firms: Set<String> = ["various", "varios", "divers", "diverse", "anonymous", "collection", "corp", "corporation", "hal", "abrsm", "trinity", "college", "association", "associated", "publishing", "publishers", "press"]

    /// The line has its composer: "Clementi: Sonatina", "Für Elise / Beethoven", "Arietta (Grieg)".
    private func isNamed(_ line: String) -> Bool {
        let parts = [line.firstRange(of: ":").map { String(line[..<$0.lowerBound]) }, line.range(of: " / ", options: .backwards).map { String(line[$0.upperBound...]) }, line.hasSuffix(")") ? line.lastIndex(of: "(").map { String(line[$0...].dropFirst().dropLast()) } : nil]
        return parts.contains { part in part.map { part in composers(in: part)?.contains { isName(part, $0) } ?? false } ?? false }
    }

    /// The pieces of a book as they stand in it: those of the list, the other lines, and how many they are together.
    func pieces(_ book: Book, _ lines: [Line]) -> (works: [ListedPiece], others: [String], count: Int) {
        let own = Self.pieces(book, lines, isOneEach: false)
        // "17 well-known original pieces": the title has counted them. Then "op. 82" is one of its pieces and not all nine; or the list does not have all of "21 Hungarian Dances".
        guard own.count > 0, book.byHand.isEmpty, let told = Self.told(book.title), told != own.count else { return own }
        let single = Self.pieces(book, lines, isOneEach: true)
        if abs(single.count - told) <= max(2, told / 10), single.count < own.count { return single }
        return (own.works, own.others, book.lines.isEmpty && told > own.count ? told : own.count)
    }

    private static func pieces(_ book: Book, _ lines: [Line], isOneEach: Bool) -> (works: [ListedPiece], others: [String], count: Int) {
        var works: [ListedPiece] = [], others: [String] = []
        // A piece put in by hand that a line has, too, is there once.
        let last = book.byHand.isEmpty ? nil : lines.indices.last, there = Set(lines.dropLast(last == nil ? 0 : 1).flatMap { $0.works.map(\.id) })
        let units = lines.indices.map { at in units(at == last ? lines[at].works.filter { !there.contains($0.id) } : lines[at].works) }, each = Set(units.filter { $0.count == 1 }.map { $0[0].key })
        /// What a line says beside its number.
        func said(_ line: String) -> Set<String> { words(line).0.subtracting(plain).filter { $0.count > 2 && Int($0) == nil && catalogues[$0] == nil } }
        var known: [String: [Set<String>]] = [:], inSets: Set<String> = []
        for (line, own) in zip(lines, units) where own.count == 1 && !hasLetter(line.text) { known[own[0].key, default: []].append(said(line.text)) }
        for (line, own) in zip(lines, units) {
            if own.isEmpty {
                guard !line.text.isEmpty, !isHeading(line.text, book) else { continue }
                // "Etudes: f minor ; A flat major" are two.
                let parts = line.text.components(separatedBy: " ; "), head = parts.count > 1 ? parts[0].range(of: ": ", options: .backwards).map { String(parts[0][..<$0.upperBound]) } ?? "" : ""
                others += parts.enumerated().map { $0.offset == 0 ? $0.element : head + $0.element }
                continue
            }
            // "Op. 68" above its numbers, "Sonatas K. 279-284" above the sonatas.
            if own.count > 1, own.count(where: { each.contains($0.key) }) * 2 >= own.count, !line.text.isEmpty { continue }
            if own.count == 1, hasLetter(line.text) {
                // "WoO 6,1b" and "Invention 1 (Triplets) BWV 772a" are other ways to play a number that stands there, too; "Prelude BWV 902a" is not the Prelude and Fughetta.
                let name = said(line.text), others = known[own[0].key]
                known[own[0].key, default: []].append(name)
                if let others, line.text.contains("(") || name.isEmpty || others.contains(name) { continue }
            }
            if own.count > 1, isOneEach || !isSet(line) { works.append(whole(line.works) ?? own[0].work); continue }
            // Two lines for one piece of the list: the second one stands there as it is written.
            for one in own {
                if !works.contains(where: { $0.id == one.work.id }) { works.append(one.work) } else if own.count == 1, !line.text.isEmpty, !inSets.contains(one.work.id) { others.append(line.text) }
                if own.count > 1 { inSets.insert(one.work.id) }
            }
        }
        let count = works.count + others.count
        return (works, others, count)
    }

    /// What goes out of these lines with a piece, or would come in its place: its arrangements, and the set of which it was the last number.
    static func gone(with work: ListedPiece, _ lines: [Line]) -> [String] {
        let works = lines.filter { $0.works.contains { $0.id == work.id } }.flatMap(\.works), key = units([work]).first?.key, there = Set(units(works).map(\.key))
        let own = Set(works.filter { units([$0]).first?.key == key }.map(\.id)), new = units(works.filter { !own.contains($0.id) }).filter { !there.contains($0.key) }
        return (own.union(new.map(\.work.id))).sorted()
    }

    /// What of these is one piece in print: a sonata with its movements, a number with its arrangements and under each of its names; a set gives way to its numbers.
    private static func units(_ works: [ListedPiece]) -> [(key: String, work: ListedPiece)] {
        let numbers = Dictionary(uniqueKeysWithValues: once(works).map { ($0.id, number($0)) })
        /// The sets of which numbers are here: "op 82".
        let sets = Set(numbers.values.compactMap { $0 }.filter { $0.part != nil }.map(\.whole))
        var order: [String] = [], best: [String: ListedPiece] = [:]
        for work in once(works) {
            let own = numbers[work.id]!
            if let own, own.part == nil, sets.contains(own.whole) || own.high > own.low && numbers.values.contains(where: { $0.map { $0.high == $0.low && $0.low >= own.low && $0.low <= own.high } ?? false }) { continue }
            let key = own.map { $0.part.map { part in "\(own!.whole) no \(part)" } ?? $0.whole } ?? work.id
            guard let other = best[key] else { best[key] = work; order.append(key); continue }
            func worth(_ one: ListedPiece) -> (Int, Int, Int) { (one.id.contains("-arr-") ? 0 : 1, (one.n ?? "").contains("mvt") ? 0 : 1, one.lists ?? 0) }
            if worth(other) < worth(work) { best[key] = work }
        }
        let found = order.map { (key: $0, work: best[$0]!) }, places = found.map { numbers[$0.work.id]! }
        // By their numbers, not by their letters: no. 2 before no. 10.
        guard places.allSatisfy({ $0 != nil }) else { return found }
        return zip(found, places).sorted { ($0.1!.low, $0.1!.part ?? 0) < ($1.1!.low, $1.1!.part ?? 0) }.map(\.0)
    }
    /// "BWV 787–801 No. 1" is BWV 787. Bach's and Mozart's numbers have no numbers within them.
    private static func number(_ work: ListedPiece) -> (whole: String, low: Int, high: Int, part: Int?)? {
        // "D 780, Op. 94 No. 1": the part belongs to both.
        let all = numbers(in: (work.n ?? "").components(separatedBy: ", mvt")[0])
        guard let own = all.first else { return nil }
        let part = (own.parts.first ?? all.last?.parts.first).flatMap { $0.lowerBound > 0 ? $0.lowerBound : nil }, low = own.high > own.low ? part.map { own.low + $0 - 1 } ?? own.low : own.low
        let isRange = own.high > own.low && part == nil
        return ("\(own.kind) \(own.group) \(low)" + (isRange ? "-\(own.high)" : ""), low, isRange ? own.high : low, own.high > own.low || ["bwv", "k", "hob"].contains(own.kind) ? nil : part)
    }
    private static func whole(_ works: [ListedPiece]) -> ListedPiece? { works.first { work in number(work).map { $0.part == nil && !(work.n ?? "").contains("mvt") } ?? false } }
    private static func hasLetter(_ line: String) -> Bool { line.firstMatch(of: #/\d[a-z]$/#) != nil }
    /// "Appendix: Ornamented versions", "fragments", or the title once more; but not "Appendix: first version of KV 284".
    private static func isHeading(_ line: String, _ book: Book) -> Bool {
        let words = PieceList.split(line), first = words.first ?? "", rest = words.dropFirst()
        if ["appendix", "anhang", "supplement", "fragments", "fragmente", "contents", "inhalt"].contains(first) { return rest.isEmpty || rest.contains { ["versions", "fassungen", "variants", "varianten", "facsimiles"].contains($0) } }
        return !words.isEmpty && Set(words).isSubset(of: PieceList.split(book.title)) && words.contains(where: isMany)
    }
    private static let many: Set<String> = ["pieces", "stucke", "klavierstucke", "morceaux", "exercises", "ubungen", "fingerubungen", "etudes", "etuden", "etiudy", "studies", "studien", "preludes", "praludien", "nocturnes", "mazurkas", "mazurken", "waltzes", "valses", "polonaises", "ballades", "balladen", "scherzos", "scherzi", "impromptus", "sonatas", "sonaten", "sonates", "sonatinas", "sonatinen", "inventions", "inventionen", "sinfonias", "sinfonien", "bagatelles", "bagatellen", "fugues", "fugen", "fughettas", "fughetten", "songs", "lieder", "dances", "danses", "tanze", "tales", "miniatures", "rags", "duets", "tunes", "melodies", "marches", "marsche", "minuets", "menuets", "menuette", "ecossaises", "ecossaisen", "scenes", "szenen"]
    /// The line means a set with all its numbers: "Etudes op. 10", "BWV 846-869", "op. 82", "Waldszenen op. 82"; but not "Vogel als Prophet op. 82".
    private static func isSet(_ line: Line) -> Bool {
        let numbers = numbers(in: line.text), said = words(line.text).0
        // "1st and 2nd movement: K. 533; 3rd movement: K. 494" is one sonata.
        guard !said.contains("movement") else { return false }
        let named = said.subtracting(plain).filter { Int($0) == nil && $0.count > 1 && catalogues[$0] == nil }
        if named.isEmpty || numbers.count > 1 && Set(numbers.map(\.kind)).count == 1 || numbers.contains(where: { $0.high > $0.low || $0.parts.count > 1 || $0.parts.contains { $0.count > 1 } }) || PieceList.split(line.text).contains(where: isMany) { return true }
        return whole(line.works).map { set in ([set.t] + (set.also ?? [])).contains { let own = bareWords($0); return !own.isEmpty && own.isSubset(of: said) } } ?? false
    }
    private static func isMany(_ word: String) -> Bool { many.contains(word) || ["stucke", "tanze", "etuden", "lieder", "ubungen", "sonaten", "sonatinen", "walzer"].contains(where: word.hasSuffix) }
    /// How many the title says there are: "51 Exercises", but not "op. 25" nor "35 Sonatas, Volume 2".
    private static func told(_ title: String) -> Int? {
        let words = tokens(title).map(\.text).filter { $0.first!.isLetter || $0.first!.isNumber }
        guard ["volume", "vol", "band", "book", "books", "heft", "part", "teil"].allSatisfy({ !words.contains($0) }), numbers(in: title).allSatisfy({ $0.low == $0.high }) else { return nil }
        let found = words.indices.filter { at in Int(words[at]).map { $0 > 1 && $0 < 400 } ?? false && (at == 0 || !(catalogues[words[at - 1]] != nil || ["no", "nr", "anh", "hn", "grade", "level"].contains(words[at - 1]))) && words[(at + 1)...].prefix(4).prefix { Int($0) == nil }.contains(where: isMany) }
        return found.count == 1 ? Int(words[found[0]]) : nil
    }

    private static let part: Set<String> = ["volume", "vol", "volumes", "band", "bd", "bande", "book", "books", "heft", "hefte", "teil", "livre", "cahier", "tome", "part", "album", "auswahl", "ausgewahlte", "selected", "selection", "selections", "choix", "favorite", "favourite", "easy", "easier", "easiest", "leichte", "leichtere", "leichteste", "best", "popular", "beliebte", "first", "erste", "meine", "various", "excerpts", "extraits", "schonsten", "famous", "beginners", "introduction", "ii", "iii", "iv", "vi", "vii", "viii"]
    private static let plain: Set<String> = ["fur", "klavier", "piano", "pour", "le", "la", "les", "complete", "samtliche", "all", "urtext", "solo", "edition", "with", "of", "de", "du", "der", "die", "das", "and", "und", "et", "ou", "or", "a", "an", "to", "to", "zu", "clavier", "keyboard", "pianoforte", "fortepiano", "one", "i", "works", "werke", "klavierwerke", "oeuvres", "von", "by", "op", "na", "fortepian", "per", "pianoforte", "composer", "library", "national", "movement", "st", "nd", "rd", "th"]

    /// A title alone: by its numbers, as all pieces of a kind ("Nocturnes"), or as one work and its parts.
    private func whole(_ title: String, _ composer: Int) -> [ListedPiece] {
        let own = entries(composer), isPart = !Self.part.isDisjoint(with: PieceList.split(title)), numbers = Self.numbers(in: title)
        let words = Self.words(title).0, kinds = words.intersection(Self.kinds), solo = Set(own.filter { $0.names[0].union($0.set).isDisjoint(with: Self.others) }.map(\.work.id))
        /// Of that kind, by its own title or its set's.
        func isOne(_ entry: Entry) -> Bool { !kinds.isDisjoint(with: entry.names[0]) || !kinds.isDisjoint(with: entry.set) }
        if !numbers.isEmpty {
            // Sonatas op. 2 to 28 are not all works from op. 2 to 28.
            let ofKind = Set(own.filter(isOne).map(\.work.id))
            return Self.once(numbers.flatMap { number in works(number, own).filter { solo.contains($0.id) && (number.low == number.high || kinds.isEmpty || ofKind.contains($0.id)) } })
        }
        guard !isPart else { return [] }
        let named = words.subtracting(Self.plain).subtracting(PieceList.split(list.name(composer))).filter { Int($0) == nil }
        guard !named.isEmpty else { return [] }
        guard named.isSubset(of: Self.kinds) else { return line(title, composer) }
        let all = own.filter { isOne($0) && solo.contains($0.work.id) }, count = words.compactMap { Int($0) }.max()
        // "Three sonatas" of a composer who wrote thirty: which ones, the title does not say.
        if let count, Set(all.compactMap { $0.numbers.first.map { "\($0.kind)\($0.group) \($0.low) \($0.parts)" } }).count > max(count + 4, count * 3 / 2) { return [] }
        return all.map(\.work)
    }

    // MARK: Names

    /// A book as it is called in print: what comes from catalogues and shops has other names, capitals and advertisements in it. What the user typed stays.
    func tidy(_ book: Book) -> Book {
        guard !(book.publisher.isEmpty && book.edition.isEmpty && book.composer.isEmpty) else { return book }
        var own = book
        // "<Smyrne.>" is no mark of the web.
        let title = book.title.contains("&") ? Catalogues.plain(book.title) : book.title
        own.title = Self.tidy(title: title)
        own.lines = book.lines.map { $0.contains("&") ? Catalogues.plain($0) : $0 }
        // "Polka [Pyotr Il'yich Tchaikovsky]" at each line: he is the composer of the book.
        let ends = Set(own.lines.map { line in line.hasSuffix("]") ? line.lastIndex(of: "[").map { String(line[$0...]) } ?? "" : "" })
        if own.lines.count > 1, ends.count == 1, let end = ends.first, !end.isEmpty, composer(in: end) != nil {
            own.lines = own.lines.map { $0.dropLast(end.count).trimmingCharacters(in: .whitespaces) }
            if own.composer.isEmpty { own.composer = String(end.dropFirst().dropLast()) }
        }
        let name = own.composer.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let by = Self.small(Book(id: "", composer: name).by), words = PieceList.split(by)
        // Who edited it did not write it.
        if Self.editors.contains(words.joined(separator: " ")) { own.composer = "" } else if ["various", "varios", "divers"].contains(words.first ?? "") { own.composer = "Various" } else {
            let place = composers(in: name)?.filter { isHe(name, $0) }.max { byComposer[$0]?.count ?? 0 < byComposer[$1]?.count ?? 0 } ?? composer(name).flatMap { proves(own, $0) ? $0 : nil }
            // The list has some with a first letter only: then the longer name stays.
            own.composer = place.flatMap { place in (list.composers[place].given ?? "").contains { $0.isLowercase } && (Set(PieceList.split(list.name(place))) != Set(words) || name == name.uppercased()) ? list.name(place) : nil } ?? by
        }
        // Not "Sixth Edition" nor "Christmas Music", which stand in the list as if they were composers.
        let known = own.composer.isEmpty ? (composers(in: own.title) ?? []).filter { place in list.composers[place].born != nil && Self.plain.union(Self.part).isDisjoint(with: PieceList.split(list.composers[place].name)) && (byComposer[place]?.count ?? 0 > 40 && list.composers[place].died ?? 3000 < 1980 || !Set(PieceList.split(list.composers[place].given ?? "").filter { $0.count > 2 }).isDisjoint(with: PieceList.split(own.title))) } : []
        if let place = known.first, Set(known.map { PieceList.sound(list.composers[$0].name) }).count == 1 { own.composer = list.name(place) }
        if own.composer.isEmpty, own.lines.count > 9 { own.composer = "Various" }
        if isOnlyName(own) { own.title = Self.small(title) }
        guard let place = composer(own.composer) else { return own }
        // "Burgmüller -- 25 Progressive Pieces", "Tchaikovsky Album for the Young": his name stands beside the title already.
        let surname = PieceList.split(list.composers[place].name).map(PieceList.sound), parts = own.title.split(separator: " ")
        if parts.count > 2, let first = parts.first, PieceList.split(String(first)).map(PieceList.sound) == surname {
            // Not "Chopin - Liszt - Hiller", nor "Bach and his sons".
            if parts[1] == "--" || first.last == ":" || !["-", "–", "&", "and", "und", "et", "|", "/"].contains(String(parts[1])) && first.last?.isLetter ?? false {
                let rest = parts.dropFirst(["--", ":"].contains(String(parts[1])) ? 2 : 1).joined(separator: " ")
                own.title = rest.prefix(1).uppercased() + rest.dropFirst()
            }
        }
        return own
    }
    /// The title says no more than who wrote it.
    func isOnlyName(_ book: Book) -> Bool {
        let own = PieceList.split(book.title).map(PieceList.sound)
        return !own.isEmpty && Set(own).isSubset(of: PieceList.split(book.composer).map(PieceList.sound))
    }
    /// The surname is his, and the given names are not against him: "Prokofiev, Sergey", "BEETHOVEN  LUDWIG VA", but not "Bach, Johann Christian" nor "Lang, Lang".
    private func isHe(_ name: String, _ place: Int) -> Bool {
        let one = list.composers[place], given = PieceList.split(one.given ?? ""), surnames = ([one.name] + (one.also ?? [])).compactMap { PieceList.split($0).last }.map(PieceList.sound)
        var words = PieceList.split(name).map { (Self.spelled[$0] ?? $0).filter { $0 != "ʹ" } }.filter { $0.count > 2 || name.contains(".") }
        if name.contains(where: { "'’".contains($0) }) { words = PieceList.split(name.filter { !"'’ʹ".contains($0) }).filter { $0.count > 2 } }
        guard let at = name.contains(",") ? words.indices.first(where: { surnames.contains(PieceList.sound(words[$0])) && $0 < PieceList.split(name.components(separatedBy: ",")[0]).count }) : words.indices.last(where: { surnames.contains(PieceList.sound(words[$0])) && ($0 == words.count - 1 || name == name.uppercased()) }) else { return false }
        words.remove(at: at)
        words.removeAll { surnames.contains(PieceList.sound($0)) || PieceList.split(one.name).contains($0) }
        let isKnown = byComposer[place]?.count ?? 0 > 50
        // "Chopin" alone is the one of whom everybody knows.
        let short = PieceList.split(name).filter { $0.count < 3 && !["de", "da", "di", "du", "la", "le", "va", "jr", "dr"].contains($0) }
        guard !words.isEmpty else { return isKnown && short.allSatisfy { word in given.contains { $0.first == word.first } } }
        return words.enumerated().allSatisfy { at, word in given.enumerated().contains { place, own in
            let slips = own.count < 3 ? 9 : PieceList.slips(Array(own.utf8), Array(word.utf8), most: 2)
            // "Smyth, Ethel" is not Howard E. Smith.
            return slips < 2 || isKnown && slips == 2 || own.first == word.first && (isKnown || (word.count < 3 || own.count < 3) && at == place)
        } }
    }
    /// Its pieces are his: "Johann Burgmuller" of op. 100 is Friedrich.
    private func proves(_ book: Book, _ place: Int) -> Bool {
        var asked = book
        asked.composer = list.name(place)
        let works = contents(asked).flatMap(\.works)
        return works.count > 4 && works.allSatisfy { $0.c == place }
    }
    private static let editors: Set<String> = ["howard ferguson", "maurice hinson", "willard palmer", "willard a palmer", "jane magrath", "barry cooper", "donald francis tovey", "donald tovey", "harold craxton", "margery halford", "joseph banowetz", "lynn freeman olson", "jan ekier", "carl mikuli", "gayle kowalchyk", "e l lancaster", "dale tucker", "richard jones", "hans von bulow", "giuseppe buonamici", "maxwell eckstein", "denes agay", "keith snell", "nancy bachus", "murray baylor", "stewart gordon", "hal leonard corp", "hal leonard corporation", "abrsm", "abrsm publishing", "trinity college london", "trinity college london press", "piano music collection"]

    /// Without who edited it, its series, what is sold with it, and capitals throughout.
    private static func tidy(title: String) -> String {
        var own = small(title.replacingOccurrences(of: "[®™]", with: "", options: .regularExpression).split(whereSeparator: \.isWhitespace).joined(separator: " "))
        let sold = "librar(?:y|ies)\\b|piano (?:technique|method|solo|solos|duet|collection)\\b|media online|online audio|audio online|book only|book/online|spiral|softcover|paperback|hardcover|sheet music|with (?:cd|online|audio)|masterworks? edition|for the piano$|hal leonard|piano adventures"
        for (pattern, with) in [(" / (?:hrsg|herausg|edited|ed\\.|eds\\.|rev|arr|by |von |par |nach |finger|compiled by|selected by).*$", ""), ("(?<=\\b(\\d))\\s*\\((?:v|vol|bk)\\. ?\\1\\)", ""), ("\\s*\\((?:[^()]*\\b(?:s\\.|ser\\.|series|\(sold))[^()]*)\\)", ""), (" [-–] (?=[^():]*(?:\(sold))(?!.* [-–] )[^:]*$", ""), (" [-–] [^-–:]*(?:\(sold))[^:]*$", ""), (",? with (?:media|online|cd|audio)\\b.*$", "")] {
            let cut = own.replacingOccurrences(of: pattern, with: with, options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
            // What names a work stays: "Schumen - miniatures op. 29, piano solo".
            if cut.count > 3, numbers(in: cut).count == numbers(in: own).count { own = cut }
        }
        return own
    }
    /// "LUDWIG VAN BEETHOVEN" and "BEETHOVEN  LUDWIG" in small letters; "BWV" stays.
    private static func small(_ text: String) -> String {
        guard text.contains(where: \.isLetter), text == text.uppercased(), text.filter(\.isLetter).count > 5 else { return text }
        return text.split(separator: " ").enumerated().map { at, word in
            let low = word.lowercased()
            return low == "opus" ? "Opus" : ["op.", "no.", "nr."].contains(low) || at > 0 && ["of", "the", "and", "for", "in", "von", "van", "der", "die", "das", "de", "la", "le", "et", "und", "to", "a"].contains(low) ? low : catalogues[low] != nil || low.allSatisfy({ "ivx".contains($0) }) ? String(word) : word.prefix(1).uppercased() + String(low.dropFirst())
        }.joined(separator: " ")
    }

    /// Made once: a pattern in a function is built anew at each call.
    private enum Pattern {
        nonisolated(unsafe) static let numbered = #/(?i)\bno\.? ?(\d{1,2})(?: in [^,(]{1,20})?,? (?:from|aus|of) /#
        nonisolated(unsafe) static let movement = #/\(([IV]{1,3})[:)]/#
        nonisolated(unsafe) static let asides = #/\(.*?\)|\[.*?\]|,?\s*\b(?:H|L|B|P|F|W|R|Wq|Kk|Falck)\.?\s*\d+[a-z]?(?:\/\d+)?/#
        nonisolated(unsafe) static let from = #/(?i)\bfrom\b/#
        nonisolated(unsafe) static let fromOther = #/(?i)\b(?:from|aus)\b/#
        nonisolated(unsafe) static let key = #/\b[Ii]n ([A-G])(?:[ \-]?([Ff]lat|[Ss]harp|♭|♯))?(?![\w♭♯'’])(?![ \-]*(?i:major|minor|flat|sharp|dur|moll|maj|min))/#
    }

    // MARK: A line

    /// What a piece for piano alone does not have in its title.
    private static let others: Set<String> = ["violin", "violoncello", "cello", "flute", "horn", "trio", "quartet", "quintet", "concerto", "orchestra", "symphony"]
    private static let some: Set<String> = ["from", "aus", "extrait", "extract", "excerpt", "excerpts", "movement", "mvt", "movt", "satz", "auswahl", "selections", "theme", "1st", "2nd", "3rd"]
    private static let tempos: Set<String> = ["adagio", "allegro", "andante", "allegretto", "andantino", "moderato", "presto", "vivace", "largo", "lento", "larghetto", "grave", "finale", "rondo", "minuet", "trio", "scherzo", "gigue", "sarabande", "courante", "allemande", "gavotte", "bourree", "theme", "air", "aria"]
    /// Words that say the kind of a piece and not which one.
    private static let bare = kinds.union(common).union(tempos)
    private static let ordinals: [[String]] = [["1", "first", "erster", "premier"], ["2", "second", "zweiter"], ["3", "third", "dritter"], ["4", "fourth", "vierter"]]

    /// The pieces that a line names, whatever its order: "Chopin: Nocturne op. 9,2", "Für Elise (Beethoven)".
    func line(_ text: String, _ composer: Int? = nil, isAlone: Bool = true) -> [ListedPiece] {
        var numbers = Self.numbers(in: text), isNumbered = false
        // "No. 10 from Album for the young, op. 68"
        if numbers.count == 1, numbers[0].parts.isEmpty, numbers[0].low == numbers[0].high, let part = text.firstMatch(of: Pattern.numbered).flatMap({ Int($0.1) }) { (numbers[0].parts, isNumbered) = ([part...part], true) }
        // "Op. 9 No. 12 (D. 365)": the part belongs to both.
        if let parts = numbers.first(where: { !$0.parts.isEmpty }), numbers.count == 2 { for at in numbers.indices where numbers[at].parts.isEmpty && numbers[at].kind != parts.kind { numbers[at].parts = parts.parts } }
        let named = composer == nil ? composers(in: text) ?? [] : [], namesakes = Set(named.filter { isNamesake(text, $0) })
        let found = composer.map { [$0] } ?? named.filter { !namesakes.contains($0) } + numbers.compactMap { Self.owners[$0.kind] }.compactMap { self.composer($0) }
        if found.isEmpty, namesakes.isEmpty { return isAlone ? unnamed(text, numbers) : [] }
        for composer in found {
            let own = entries(composer), name = Set(PieceList.split(list.name(composer))), (words, key) = Self.words(text)
            let byNumber = numbers.flatMap { works($0, own) }
            if !byNumber.isEmpty {
                // "Prelude in G minor, op. 28": the key says which.
                if let key, numbers.allSatisfy(\.parts.isEmpty) {
                    let same = own.filter { entry in !entry.isMovement && entry.key == key && entry.numbers.contains { !$0.parts.isEmpty } && byNumber.contains(entry.work) }
                    if !same.isEmpty { return Self.once(same.map(\.work)) }
                }
                // "Morning prayer (Album for children, op. 39)": its name does.
                if byNumber.count > 3, numbers.allSatisfy({ $0.parts.isEmpty && $0.low == $0.high }) {
                    let same = own.filter { entry in !entry.isMovement && entry.numbers.contains { !$0.parts.isEmpty } && byNumber.contains(entry.work) && entry.names.contains { name in
                        let own = name.subtracting(Self.plain).subtracting(entry.set).filter { Int($0) == nil }
                        return !own.isEmpty && own.isSubset(of: words)
                    } }
                    // Not "Four Marches op. 76", where one is called March.
                    if same.count == 1 || same.count == 2 && !same.allSatisfy({ $0.names[0].isSubset(of: Self.kinds.union(Self.plain)) }), !PieceList.split(text).contains(where: Self.isMany) { return Self.once(same.map(\.work)) }
                }
                // "Sonata in C major, K. 330 (I)", "(III: Rondo alla Turca)"
                if let part = text.firstMatch(of: Pattern.movement).flatMap({ Self.roman(String($0.1).lowercased()) }), byNumber.contains(where: { ($0.n ?? "").contains("mvt") }) { return Self.once(own.filter { entry in entry.movement == part && byNumber.contains(entry.work) }.map(\.work)) }
                if isNumbered { return Self.once(byNumber.filter { !($0.n ?? "").contains("mvt") }) }
                guard !Self.some.isDisjoint(with: Self.all(text)), !words.contains("variation") else { return Self.once(byNumber) }
                // "Scenes from Childhood op. 15" is called so.
                if text.firstMatch(of: #/^[A-Z][a-z]+s from /#) != nil || own.contains(where: { entry in !entry.isMovement && byNumber.contains(entry.work) && entry.names.contains { !Self.some.isDisjoint(with: $0) && $0.subtracting(Self.plain).isSubset(of: words) } }) { return Self.once(byNumber) }
                // Only a part of it stands in the book: the one whose name is in the line.
                let said = Self.all(text), movement = said.firstIndex { ["movement", "mvt", "movt", "satz"].contains($0) }.flatMap { at in at == 0 ? nil : Self.ordinals.firstIndex { $0.contains(said[at - 1] == "st" || said[at - 1] == "nd" || said[at - 1] == "rd" ? said[max(0, at - 2)] : said[at - 1]) } }
                if let movement { return Self.once(own.filter { entry in entry.movement == movement + 1 && byNumber.contains(entry.work) }.map(\.work)) }
                let part = own.filter { entry in byNumber.contains(entry.work) && (entry.isMovement || entry.numbers.contains { !$0.parts.isEmpty }) && !entry.names[0].isEmpty && entry.names[0].isSubset(of: words) && entry.names[0].allSatisfy { Int($0) == nil } && (entry.key == nil || key == nil || entry.isMovement || entry.key == key) }
                let whole = part.contains { !$0.isMovement } && !words.contains("movement") ? part.filter { !$0.isMovement } : part
                // "Arabesque from 25 studies, op. 100 no. 2" is the piece itself; "Adagio from the sonata op. 2 no. 1" is not the sonata.
                if whole.isEmpty, !words.contains("movement"), Self.tempos.isDisjoint(with: Self.words(text.components(separatedBy: " from ")[0]).0), !Self.all(text).contains("auswahl"), byNumber.count { !($0.n ?? "").contains("mvt") } < 8 { return Self.once(byNumber.filter { !($0.n ?? "").contains("mvt") }) }
                // Several of one name: which of them, the line does not say.
                return whole.count > 1 && Set(whole.map { $0.names[0] }).count == 1 ? [] : Self.once(whole.map(\.work))
            }
            // A number that the list does not have: the piece is not in it.
            guard !numbers.contains(where: { number in own.contains { $0.numbers.contains { $0.kind == number.kind } } }) || numbers.allSatisfy({ $0.kind == "b" || $0.kind == "h" || $0.kind == "l" }) else { continue }
            // The whole line, and its title alone: without the composer before a colon, without what stands in brackets or after "from".
            var title = Substring(text)
            if let colon = title.firstIndex(of: ":"), !name.isDisjoint(with: PieceList.split(String(title[..<colon]))) { title = title[title.index(after: colon)...] } else if let line = title.range(of: " / ", options: .backwards) { title = title[..<line.lowerBound] }
            // "H. 220" where the list counts by another catalogue.
            let short = title.replacing(Pattern.asides, with: " ").split(separator: Pattern.from).first.map(String.init) ?? ""
            let asked = Set([words, Self.words(short).0].map { $0.subtracting(Self.plain).subtracting(name) }).filter { !$0.isEmpty }
            var best = 0.0, hits: [Entry] = []
            for entry in own where key == nil || entry.key == nil || key == entry.key {
                for (name, named) in entry.names.flatMap({ one in asked.map { (one, $0) } }) {
                    let name = name.subtracting(Self.plain), both = name.intersection(named).count
                    guard both > 0 else { continue }
                    let worth = Double(both) / Double(max(name.count, named.count)) + (key != nil && key == entry.key ? 0.3 : 0)
                    if worth > best + 0.001 { (best, hits) = (worth, [entry]) } else if abs(worth - best) <= 0.001, hits.last?.work != entry.work { hits.append(entry) }
                }
            }
            // "Blue in Green" is not "Blue and Green Day", nor "Sweet Georgia Bright" "Sweet Georgia Brown": two words in common are not enough where the rest says something of its own.
            if numbers.isEmpty, best < 0.99 {
                hits = hits.filter { hit in ([hit.work.t] + (hit.work.also ?? [])).contains { isSaid($0, in: String(title), asked, name) } }
                guard !hits.isEmpty else { continue }
            }
            // One piece may stand in the list under several names, but not many pieces under one: "Hungarian dance" is one of them.
            guard best >= 0.66, hits.count <= 3 || Self.kinds.isDisjoint(with: Self.all(text)) && Set(hits.compactMap { $0.numbers.first.map { "\($0.kind)\($0.group) \($0.low)" } }).count <= 1 else { continue }
            // "Bourrée" by Handel, "Tarantelle" by Heller: he wrote several, and the line does not say which.
            if numbers.isEmpty, asked.contains(where: { $0.isSubset(of: Self.bare) }) {
                let alike = own.filter { entry in (key == nil || entry.key == key) && entry.names.contains { name in asked.contains { $0.isSubset(of: Self.bare) && $0.isSubset(of: name) } } }
                guard Set(alike.map { entry in entry.numbers.first.map { "\($0.kind)\($0.group) \($0.low) \($0.parts)" } ?? entry.work.id }).count < (key == nil ? 3 : 4) else { continue }
                // "Aria from Toccata seconda": the other work has to be there, too.
                let from = title.split(separator: Pattern.fromOther).dropFirst().map(String.init).joined(separator: " "), rest = Self.words(from).0.subtracting(Self.plain).subtracting(Self.bare)
                guard rest.isEmpty || hits.contains(where: { hit in !hit.set.union(hit.names.joined()).isDisjoint(with: rest) }) else { continue }
            }
            let sets = hits.flatMap { hit in hit.numbers.first.map { number in hit.isMovement || !number.parts.isEmpty ? [] : works(number, own) } ?? [] }
            return Self.once(hits.map(\.work) + sets)
        }
        return namesakes.isEmpty ? [] : sameTitle(text, namesakes.sorted())
    }

    /// The line has this title, or a part of it in one piece ("Over the Rainbow"), in two languages or with something in brackets; or the two differ in words that say nothing.
    private func isSaid(_ title: String, in line: String, _ asked: Set<Set<String>>, _ composer: Set<String>) -> Bool {
        // With its small words: "in" is not "and".
        func phrase(_ text: some StringProtocol) -> String { " " + Self.tokens(String(text)).map(\.text).filter { $0.contains { $0.isLetter || $0.isNumber } }.joined(separator: " ") + " " }
        let own = phrase(title), parts = [phrase(line)] + line.split(whereSeparator: "/()[]".contains).map { phrase($0) }
        /// More than "dance" or "in G".
        func hasName(_ text: String) -> Bool { !Self.bareWords(text).filter { $0.count > 2 && Int($0) == nil }.isSubset(of: Self.bare) }
        if parts.contains(where: { hasName($0) && own.contains($0) || hasName(own) && $0.contains(own) }) { return true }
        let words = Self.bareWords(title).subtracting(composer)
        return asked.contains { asked in
            let rest = words.symmetricDifference(asked)
            return words.intersection(asked).count > 2 || rest.allSatisfy { word in
                word.count < 3 || Int(word) != nil || Self.roman(word) != nil || Self.bare.contains(word) || Self.some.contains(word) || Self.empty.contains(word)
                    // "Les vents en courroux", with one letter less.
                    || word.count > 5 && rest.contains { $0 != word && abs($0.count - word.count) < 2 && PieceList.slips(Array($0.utf8), Array(word.utf8), most: 1) <= 1 }
            }
        }
    }
    private static let empty: Set<String> = ["arrangement", "arranged", "arr", "book", "version", "easy", "opening", "main", "opus", "posth", "posthumous", "anhang", "anh", "appendix", "saint"]

    /// "Arabesque, op. 100 no. 2", "A giddy girl": without a composer a title counts where it fits the pieces of one alone.
    private func unnamed(_ text: String, _ numbers: [Number]) -> [ListedPiece] {
        let words = Self.bareWords(text).filter { Int($0) == nil }, hasNumber = !numbers.isEmpty
        guard hasNumber ? !words.isEmpty : words.count > 1 && !words.isSubset(of: Self.kinds.union(Self.common)) else { return [] }
        // Two composers with a piece of this name: whose it is, the line does not say.
        guard hasNumber || Set((titled.names[words] ?? []).map { list.composers[$0].name }).count == 1 && !(table ?? .shared).namesakes.contains(words) else { return [] }
        var fits: [[ListedPiece]] = []
        for one in hasNumber ? Set(numbers.flatMap { titled.numbers["\($0.kind) \($0.group) \($0.low)"] ?? [] }) : titled.names[words] ?? [] {
            let own = line(text, one)
            // The number alone is no proof: most composers have an op. 10. And one that stands in a single list may be any piece of that name (work: books.md, "Without a composer").
            if own.contains(where: { $0.lists ?? 0 > 1 }), own.contains(where: { work in ([work.t] + (work.also ?? [])).contains { hasNumber ? !Self.words($0).0.isDisjoint(with: words) : Self.bareWords($0) == words } }) { fits.append(own) }
        }
        return fits.count == 1 ? fits[0] : []
    }
    /// Words that many titles have.
    private static let common: Set<String> = ["piece", "song", "suite", "theme", "air", "aria", "adagio", "allegro", "andante", "allegretto", "andantino", "moderato", "presto", "vivace", "largo", "lento", "little", "small", "petite", "petit", "kleine", "kleiner", "kleines", "old", "new", "major", "minor", "movement", "one", "two", "three", "first", "second", "third", "album", "leaf", "lullaby", "berceuse", "romance", "serenade", "german", "french", "english", "spanish", "russian", "hungarian", "country", "folk", "without", "word", "lyric", "gavotte", "bourree", "musette", "sarabande", "gigue", "allemande", "courante", "burlesque", "humoresque", "elegy", "melody", "tempo", "con", "ma", "non", "moto", "grazioso", "di", "in", "extract"]

    private static func once(_ works: [ListedPiece]) -> [ListedPiece] {
        var seen: Set<String> = []
        return works.filter { seen.insert($0.id).inserted }
    }

    private func works(_ number: Number, _ own: [Entry]) -> [ListedPiece] {
        let same = own.compactMap { entry in entry.numbers.first { $0.kind == number.kind && $0.group == number.group && number.low <= $0.low && $0.high <= number.high }.map { (entry.work, $0.parts.first?.lowerBound) } }
        guard !number.parts.isEmpty else { return number.hasLetter && (same.count > 10 || same.contains { $0.1 != nil }) ? [] : same.map(\.0) }
        let parts = same.filter { one in one.1.map { part in number.parts.contains { $0.contains(part) } } ?? false }.map(\.0)
        guard parts.isEmpty, number.isOpen else { return parts }
        return same.map(\.0) + number.parts.flatMap { part in works(Number(kind: number.kind, group: number.group, low: part.lowerBound, high: part.upperBound), own) }
    }

    private func entries(_ composer: Int) -> [Entry] {
        if let own = entries[composer] { return own }
        let own = (byComposer[composer] ?? []).map { place in
            let work = list.works[place], (words, key) = Self.words(work.t), number = work.n ?? ""
            var numbers = Self.numbers(in: number)
            // "D 145, Op. 18 No. 6": the part belongs to both.
            if let parts = numbers.last?.parts, !parts.isEmpty { for at in numbers.indices where numbers[at].parts.isEmpty { numbers[at].parts = parts } }
            // "BWV 772–786 No. 8" is BWV 779.
            for at in numbers.indices where numbers[at].high > numbers[at].low {
                if let part = numbers[at].parts.first?.lowerBound, numbers[at].low + part - 1 <= numbers[at].high { numbers[at] = Number(kind: numbers[at].kind, group: numbers[at].group, low: numbers[at].low + part - 1, high: numbers[at].low + part - 1) }
            }
            return Entry(work: work, numbers: numbers, names: [words] + (work.also ?? []).map { Self.words($0).0 }, key: key, set: Self.words(work.of ?? "").0, movement: number.range(of: "mvt ").map { Int(number[$0.upperBound...].prefix(while: \.isNumber)) ?? 0 })
        }
        entries[composer] = own
        return own
    }

    // MARK: Composers

    /// Catalogues of one composer's works.
    private static let owners = ["bwv": "Bach, Johann Sebastian", "bwv anh": "Bach, Johann Sebastian", "hwv": "Handel, George Frideric", "hob": "Haydn, Joseph", "buxwv": "Buxtehude"]

    /// As catalogues write a name: "Chopin, Frédéric", "J. Friedrich Burgmüller".
    func composer(_ name: String) -> Int? { name.isEmpty ? nil : composer(in: name) }
    private func composer(in text: String) -> Int? { composers(in: text)?.first }

    /// Those whose name stands in a text, the likeliest first: with the given name or its first letters, then the one with the most works.
    func composers(in text: String) -> [Int]? {
        if let own = known[text] { return own.isEmpty ? nil : own }
        let own = search(text)
        known[text] = own ?? []
        return own
    }
    private func search(_ text: String) -> [Int]? {
        let words = Self.all(text).map { Self.spelled[$0] ?? $0 }
        var found: [(place: Int, worth: Int)] = []
        for (at, word) in words.enumerated() where word.count > 1 {
            for place in named[PieceList.sound(word)] ?? [] where !found.contains(where: { $0.place == place }) {
                let one = list.composers[place], surname = PieceList.split(one.name), given = PieceList.split(one.given ?? "")
                guard surname.count < 2 || Set(surname.dropLast()).isSubset(of: words) || surname.count > 2 else { continue }
                var letters = "", back = at - surname.count
                while back >= 0, words[back].count == 1 { letters = words[back] + letters; back -= 1 }
                let full = given.filter { $0.count > 1 && words.contains($0) }.count, isShort = !letters.isEmpty && letters == String(given.compactMap(\.first))
                // A name that is also a word needs its given name.
                if Self.asWords.contains(word), full == 0 { continue }
                found.append((place, (full * 2 + (isShort ? 3 : 0)) * 10000 + min(9999, byComposer[place]?.count ?? 0)))
            }
        }
        return found.isEmpty ? nil : found.sorted { ($1.worth, $0.place) < ($0.worth, $1.place) }.map(\.place)
    }
    /// Names that catalogues spell otherwise, and not by sound alone: "Skrâbin, Aleksandr", "Prokofʹev, Sergej".
    private static let spelled = ["skrabin": "scriabin", "prokofʹev": "prokofiev", "rahmaninov": "rachmaninoff", "musorgskij": "mussorgsky", "metner": "medtner", "ladov": "lyadov", "bortkevic": "bortkiewicz", "glier": "gliere", "kui": "cui", "snitke": "schnittke", "roslavec": "roslavets", "hacaturan": "khachaturian", "khatchatourian": "khachaturian", "chostakovitch": "shostakovich", "rimski": "rimsky", "haendel": "handel"]
    /// "Miles Davis: Blue in Green" is not Charles Davis's: the line names somebody of his surname with other given names.
    private func isNamesake(_ text: String, _ place: Int) -> Bool {
        let given = PieceList.split(list.composers[place].given ?? ""), surname = Set(PieceList.split(list.composers[place].name).map(PieceList.sound))
        guard !given.isEmpty, let colon = text.firstRange(of: ": "), Set(given.filter { $0.count > 2 }).isDisjoint(with: PieceList.split(String(text[..<colon.lowerBound]))) else { return false }
        let others = text[..<colon.lowerBound].split(whereSeparator: "&/,;+".contains).compactMap { one -> [String]? in
            // "attrib. Beethoven": a name begins with a capital.
            let words = one.split { !$0.isLetter && $0 != "ʹ" }.map { (word: PieceList.split(String($0)).first.map { Self.spelled[$0] ?? $0 } ?? "", isLarge: $0.first!.isUppercase) }
            guard let at = words.lastIndex(where: { surname.contains(PieceList.sound($0.word)) }) else { return nil }
            return words[..<at].filter { $0.isLarge && $0.word.count > 2 && !surname.contains(PieceList.sound($0.word)) }.map(\.word)
        }
        // "Miles" is neither Charles nor Milton; "Frederic" is Frédéric, and Peter Tchaikovsky Pyotr, as there is one whom everybody knows.
        let isKnown = byComposer[place]?.count ?? 0 > 50
        return !others.isEmpty && others.allSatisfy { names in !names.isEmpty && !names.contains { name in given.contains { own in own.first == name.first && (own.count < 3 || isKnown || PieceList.slips(Array(own.utf8), Array(name.utf8), most: 3) <= max(2, name.count / 3) || name.count < 4 && own.hasPrefix(name.prefix(2))) } } }
    }
    /// The list has some works under another of that surname, who arranged them: "Freddie Freeloader". Its whole title has to stand in the line.
    private func sameTitle(_ text: String, _ composers: [Int]) -> [ListedPiece] {
        let said = Self.bareWords(text)
        return Self.once(composers.flatMap { entries($0) }.filter { entry in !entry.isMovement && entry.names.contains { name in
            let own = name.subtracting(Self.plain).subtracting(["arrangement", "arr"])
            return own.count > 1 && !own.isSubset(of: Self.bare) && own.isSubset(of: said)
        } }.map(\.work))
    }
    /// One of his given names stands there in full.
    func hasGiven(_ text: String, _ place: Int) -> Bool { !Set(PieceList.split(list.composers[place].given ?? "").filter { $0.count > 2 }).isDisjoint(with: PieceList.split(text)) }
    /// Nothing but the name of this composer, his years and the first letters of his names.
    func isName(_ text: String, _ place: Int) -> Bool {
        let one = list.composers[place], own = Set((PieceList.split(list.name(place)) + (one.also ?? []).flatMap(PieceList.split)).map(PieceList.sound))
        return PieceList.split(text).map { Self.spelled[$0] ?? $0 }.allSatisfy { $0.count == 1 || Int($0).map { $0 > 1400 } ?? own.contains(PieceList.sound($0)) }
    }
    /// The composer whose name differs by one letter, as in a badly printed line: "Lisst", "Scriabine, A."; the text has nothing else in it.
    func near(_ text: String) -> Int? {
        if let own = nearly[text] { return own }
        let own = nearest(text)
        nearly[text] = .some(own)
        return own
    }
    private func nearest(_ text: String) -> Int? {
        let words = PieceList.split(text)
        guard words.count < 5 else { return nil }
        for word in words where word.count > 4 && !Self.asWords.contains(word) && !Self.tempos.contains(word) && !Self.common.contains(word) {
            let own = Array(PieceList.sound(word).utf8), rest = words.filter { $0 != word }.joined(separator: " ")
            let found = (begins[own.prefix(3)] ?? []).filter { PieceList.slips(own, $0.1, most: 1) <= 1 }.flatMap { named[$0.0]! }
            /// "Turini, F." is not Joaquín Turina.
            func fits(_ place: Int) -> Bool {
                let first = Set(PieceList.split(list.composers[place].given ?? "").compactMap(\.first))
                return isName(rest, place) && words.allSatisfy { $0.count > 1 || first.isEmpty || first.contains($0.first!) }
            }
            if let best = found.filter(fits).max(by: { byComposer[$0]?.count ?? 0 < byComposer[$1]?.count ?? 0 }), byComposer[best]?.count ?? 0 > 2 { return best }
        }
        return nil
    }
    private static let asWords: Set<String> = ["woo", "page", "march", "field", "bridge", "bull", "piece", "short", "song", "rose", "king", "english", "french", "russian", "traditional", "german", "book", "major", "minor", "etude", "dance", "waltz", "morning", "evening", "land", "winter", "summer", "young", "little", "big", "black", "white", "green", "brown", "wood", "stone", "bell", "bells", "fox", "wolf", "love", "day", "may", "moon", "star", "sea", "real", "classical", "piano", "grade", "level", "solo", "prelude", "variation", "sonata", "sonatina", "minuet", "mazurka", "nocturne", "scherzo", "ballad", "fugue", "rondo", "toccata", "polonaise", "contents", "page", "album", "volume", "music", "index", "compositions"]

    // MARK: Words

    /// The words that tell one title from another.
    static func bareWords(_ text: String) -> Set<String> { words(text).0.subtracting(plain) }

    /// The words of a title in one language and in the singular, and its key.
    static func words(_ text: String) -> (Set<String>, key: String?) {
        // "Minuet in G", "Nocturne in B flat": major, as it is not said.
        if text.contains("n "), let hit = text.firstMatch(of: Pattern.key) {
            let sign = hit.2.map { "sS♯".contains($0.first!) ? " sharp" : " flat" } ?? ""
            return words(text.replacingCharacters(in: hit.range, with: "in \(hit.1)\(sign) major"))
        }
        var words = all(text).map { same[$0] ?? $0 }, key: String?
        if let at = words.indices.dropFirst().first(where: { words[$0] == "major" || words[$0] == "minor" }) {
            var tone = words[at - 1], from = at - 1
            if at > 1, tone == "sharp" || tone == "flat" { (tone, from) = (words[at - 2] + (tone == "sharp" ? "#" : "b"), at - 2) } else if let german = tones[tone] { tone = german } else if tone == "b", text.lowercased().contains("dur") || text.lowercased().contains("moll") { tone = "bb" }
            if tone.first.map({ "abcdefg".contains($0) }) ?? false, tone.count <= 2 { key = tone + (words[at] == "major" ? "" : "m"); words.removeSubrange(from...at) }
        }
        return (Set(words), key)
    }
    private static let tones = ["cis": "c#", "dis": "d#", "fis": "f#", "gis": "g#", "ais": "a#", "des": "db", "es": "eb", "ges": "gb", "as": "ab", "h": "b"]

    /// Unlike PieceList.split with "from", which says that only a part is meant.
    private static func all(_ text: String) -> [String] { PieceList.split(text.replacingOccurrences(of: "from", with: "extract", options: [.caseInsensitive])) }

    private static let kinds: Set<String> = ["nocturne", "waltz", "prelude", "etude", "polonaise", "mazurka", "ballade", "scherzo", "impromptu", "sonata", "sonatina", "variation", "rondo", "fantasy", "rhapsody", "intermezzo", "bagatelle", "invention", "sinfonia", "partita", "toccata", "ecossaise", "dance", "march", "minuet", "barcarolle", "novelette", "fugue", "capriccio", "arabesque"]
    private static let same: [String: String] = {
        let all = ["nocturne": "nocturnes nokturn nokturny notturno notturni nocturnen", "waltz": "waltzes walzer valse valses walc walce valzer", "prelude": "preludes praludium praludien preludio preludi preludium preludia", "etude": "etudes etuden etiudy studies study studie studien studi estudios",
                   "polonaise": "polonaises polonaisen polonezy polonez", "mazurka": "mazurkas mazurken mazurek mazurki", "ballade": "ballades balladen ballady", "scherzo": "scherzos scherzi scherza", "impromptu": "impromptus", "sonata": "sonatas sonate sonaten sonates klaviersonate klaviersonaten sonaty",
                   "sonatina": "sonatinas sonatine sonatinen sonatines", "variation": "variations variationen variazioni wariacje", "rondo": "rondos rondi rondeau rondeaux", "fantasy": "fantasie fantasien fantasia fantasias fantaisie fantaisies phantasie phantasien fantasies", "rhapsody": "rhapsodies rhapsodie rhapsodien rapsodie",
                   "intermezzo": "intermezzi intermezzos", "bagatelle": "bagatelles bagatellen", "invention": "inventions inventionen", "sinfonia": "sinfonias sinfonien", "partita": "partitas partiten", "toccata": "toccatas toccaten", "ecossaise": "ecossaises ecossaisen", "dance": "dances danse danses tanz tanze",
                   "march": "marches marsch marsche marche", "minuet": "minuets menuet menuett menuette menuetto menuets", "barcarolle": "barcarole barcarolles", "novelette": "novelettes noveletten novellette novelletten", "fugue": "fugues fuge fugen fuga", "capriccio": "capriccios caprice caprices capricci", "arabesque": "arabesques arabeske arabesken",
                   "major": "dur majeur maj", "minor": "moll mineur min", "piece": "pieces stuck stucke klavierstuck klavierstucke stykker", "lyric": "lyrische lyriske", "suite": "suites suiten", "movement": "movements satz mvt", "song": "songs lied lieder", "without": "ohne sans", "word": "words worte paroles", "children": "kinder childrens enfants"]
        return Dictionary(all.flatMap { one, others in others.split(separator: " ").map { (String($0), one) } }) { first, _ in first }
    }()

    // MARK: Numbers

    private struct Token { let text: String, number: Int?, isApart: Bool, isLarge: Bool }
    private static func tokens(_ text: String) -> [Token] {
        let plain = text.replacingOccurrences(of: "œ", with: "oe").replacingOccurrences(of: "Œ", with: "Oe").folding(options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en"))
        var out: [Token] = [], now = "", isApart = true
        func end() {
            if !now.isEmpty { out.append(Token(text: now.lowercased(), number: Int(now), isApart: isApart, isLarge: now.first!.isUppercase)); isApart = false }
            now = ""
        }
        for sign in plain {
            if sign.isLetter || sign.isNumber {
                if let last = now.last, last.isNumber != sign.isNumber { end() }
                now.append(sign)
            } else {
                end()
                if sign.isWhitespace { isApart = true } else { out.append(Token(text: ["–", "—", "‑"].contains(sign) ? "-" : String(sign), number: nil, isApart: isApart, isLarge: false)); isApart = false }
            }
        }
        end()
        return out
    }

    private static let catalogues = ["op": "op", "opus": "op", "oeuvre": "op", "woo": "woo", "bwv": "bwv", "hwv": "hwv", "kv": "k", "k": "k", "d": "d", "hob": "hob", "s": "s", "wq": "wq", "l": "l", "sz": "sz", "bb": "bb", "b": "b", "z": "z", "rct": "rct", "twv": "twv", "buxwv": "buxwv", "h": "h", "jw": "jw", "m": "m", "anh": "anh"]

    static func numbers(in text: String) -> [Number] {
        let all = tokens(text)
        var out: [Number] = [], at = 0
        func word(_ place: Int, _ words: String...) -> Bool { place < all.count && words.contains(all[place].text) }
        func number(_ place: Int) -> Int? { place < all.count ? all[place].number : nil }
        while at < all.count {
            let start = at
            at += 1
            guard var kind = catalogues[all[start].text] else { continue }
            if kind.count == 1, !all[start].isLarge || start > 0 && ["in", "no", "nr"].contains(all[start - 1].text) { continue }
            var next = at, group = ""
            // Not "op. posth. no. 2", which is no number of an opus.
            while word(next, ".", "posth", "post", "posthumous", ":") || word(next, "nr", "no") && !all[at..<next].contains(where: { $0.text.hasPrefix("post") }) { next += 1 }
            if word(next, "anh", "anhang", "app", "appendix") { (kind, next) = (kind + " anh", next + 1); while word(next, ".") { next += 1 } }
            // "H. XVI No. 7"
            if kind == "h", next < all.count, roman(all[next].text) != nil { kind = "hob" }
            if kind == "hob" || kind == "twv" {
                guard next < all.count else { break }
                let first = all[next]
                group = first.number.map(String.init) ?? roman(first.text).map(String.init) ?? first.text
                next += 1
                // XVIIa:1, XVI:es2
                if next < all.count, all[next].number == nil, all[next].text.count == 1, all[next].text.first!.isLetter, !all[next].isApart { group += all[next].text; next += 1 }
                guard word(next, ":", "/", ",", ".", "no", "nr") else { continue }
                while word(next, ":", "/", ",", ".", "no", "nr") { next += 1 }
                if next < all.count, all[next].number == nil, all[next].text.count <= 2, number(next + 1) != nil { group += all[next].text; next += 1 }
            }
            guard number(next) != nil else { continue }
            var isPart = false
            while let low = number(next) {
                var high = low
                next += 1
                // 300e, and the other number in brackets
                let hasLetter = next < all.count && all[next].number == nil && !all[next].isApart && all[next].text.count <= 2 && all[next].text.first!.isLetter
                if hasLetter { next += 1 }
                if word(next, "("), number(next + 1) != nil, let end = all[next...].firstIndex(where: { $0.text == ")" }), end - next < 5 { next = end + 1 }
                // "BWV 846-869", "BWV 846-BWV 869"
                let end = next + (next + 1 < all.count && catalogues[all[next + 1].text] == kind ? 2 : 1)
                if word(next, "-", "bis", "to", "through"), let last = number(end) {
                    let size = Int(pow(10, Double(String(last).count))), full = last > low ? last : low / size * size + last
                    if full > low, full - low < 700 { (high, next) = (full, end + 1) }
                }
                if isPart { out[out.count - 1].parts.append(low...high) } else {
                    out.append(Number(kind: kind, group: group, low: low, high: high, hasLetter: hasLetter))
                    if word(next, "vol", "book", "heft", "band"), !word(next + 1, "."), word(next + 2, "no", "nr") { next += 2 } else if word(next, "vol"), word(next + 1, "."), word(next + 3, "no") { next += 3 }
                    let from = word(next, ",", ".") ? next + 1 : next
                    if word(from, "no", "nr", "nos", "num", "numero", "n", "number") {
                        var place = from + 1
                        while word(place, ".", "°", "º", "s") { place += 1 }
                        if number(place) != nil { (isPart, next) = (true, place); continue }
                    }
                    // K. 394/383a are two numbers of one work.
                    if kind == "k", word(next, "/"), number(next + 1) != nil { next += 2; if next < all.count, !all[next].isApart, all[next].text.count == 1, all[next].text.first!.isLetter { next += 1 } }
                    if word(next, "/"), number(next + 1) != nil { (isPart, next) = (true, next + 1); continue }
                    if word(next, ","), number(next + 1) != nil, !all[next + 1].isApart { (isPart, next) = (true, next + 1); out[out.count - 1].isOpen = true; continue }
                }
                // Another one after a comma, but not "op. 118, 6 pieces".
                guard word(next, ",", ";", "&", "+", "und", "and", "et", "u", "e", "y", "i"), number(next + 1) != nil else { break }
                let after = next + 2 < all.count ? all[next + 2] : nil
                // "KV 533 ; 3. Satz: KV 494": the third movement, not KV 3.
                if word(next + 2, "."), word(next + 3, "satz", "mvt", "movt", "movement", "und", "u") { break }
                if let after, after.number == nil, after.text.first!.isLetter, after.text.count > 1, !["und", "and", "et", "bis", "to", "for", "fur", "pour", "nr", "no", "op", "opus", "posth", "bwv", "kv"].contains(after.text) { break }
                next += 1
            }
            at = max(at, next)
        }
        return out
    }

    private static func roman(_ text: String) -> Int? {
        let worth: [Character: Int] = ["i": 1, "v": 5, "x": 10, "l": 50]
        guard !text.isEmpty, text.allSatisfy({ worth[$0] != nil }) else { return nil }
        let all = text.map { worth[$0]! }
        return all.indices.reduce(0) { $0 + ($1 + 1 < all.count && all[$1] < all[$1 + 1] ? -all[$1] : all[$1]) }
    }
}

/// What the camera sees of one book after the other, until it is clear which number is the book's.
struct BookScan {
    enum Found: Equatable {
        /// An ISBN, an ISMN, or a number that the table has; and the shop's barcode beside it, if that one went in before.
        case book(String, instead: String?)
        /// What the barcode holds; nobody knows it.
        case unknown(String)
    }
    /// The book that the table has under this number.
    let known: (String) -> String?
    /// A barcode that is no book's number: since when it is seen, when last, and how often the print around it was read.
    private var code: (text: String, since: Date, last: Date, reads: Int, isTaken: Bool)?
    /// Shops' barcodes that stood beside the number of a book.
    private var beside: [String: String] = [:]
    /// A number in print without a barcode counts once it was read twice; between two readings the print is tried on its side.
    private var printed: (text: String, at: Date)?

    init(_ known: @escaping (String) -> String?) { self.known = known }

    /// The barcodes of one picture.
    mutating func see(codes: [String], _ now: Date = .now) -> Found? {
        if let number = codes.first(where: { BookNumber.read($0) != nil }) ?? codes.first(where: { known($0) != nil }) ?? codes.compactMap({ beside[$0] }).first {
            for other in codes where other != number { beside[other] = number }
            return found(number, now)
        }
        guard let other = codes.first(where: { BookNumber.plain($0).count > 3 }) else { return nil }
        if code?.text == other, now.timeIntervalSince(code!.last) < 3 { code!.last = now } else { code = (other, now, now, 0, false) }
        return nil
    }

    /// The print of one picture, line by line.
    mutating func see(print lines: [String], _ now: Date = .now) -> Found? {
        let isBeside = code.map { now.timeIntervalSince($0.last) < 1.5 } ?? false, numbers = Set(lines.flatMap(Self.numbers))
        if numbers.count == 1, let number = numbers.first { return isBeside || isAgain(number, now) ? found(number, now) : nil }
        // The publisher's own number, as a line by itself: "817391", "KPSZ-0503-R100" are one book. Several books stand there in an advertisement.
        let own = lines.filter { $0.filter(\.isNumber).count > 3 && known($0) != nil }, books = Set(own.compactMap(known))
        if numbers.isEmpty, books.count == 1, let number = own.first, isBeside || isAgain(books.first!, now) { return found(number, now) }
        guard isBeside, !code!.isTaken else { return nil }
        code!.reads += 1
        guard code!.reads > 3, now.timeIntervalSince(code!.since) > 1.5 else { return nil }
        code!.isTaken = true
        return .unknown(code!.text)
    }
    private mutating func isAgain(_ number: String, _ now: Date) -> Bool {
        defer { printed = (number, now) }
        return printed.map { $0.text == number && now.timeIntervalSince($0.at) < 4 } ?? false
    }
    /// The number beside the barcode is being looked for.
    var isReading: Bool { code.map { !$0.isTaken } ?? false }

    private mutating func found(_ number: String, _ now: Date) -> Found {
        defer { (code, printed) = (nil, nil) }
        guard let code, now.timeIntervalSince(code.last) < 1.5 else { return .book(number, instead: nil) }
        beside[code.text] = number
        return .book(number, instead: code.isTaken ? code.text : nil)
    }

    /// ISBN and ISMN in a line of print: "ISBN 0-7390-2212-1", "M-2018-0185-8", "979-0-2018-0185-8".
    static func numbers(_ line: String) -> [String] {
        let line = line.uppercased().replacingOccurrences(of: "[–—‐]", with: "-", options: .regularExpression)
        // The digits below the bars: "9 780739 022122", with the price behind them or not.
        if let digits = Catalogues.matches("^\\s*(9\\s*7[89][0-9 >]{10,16}?)(?:\\s+[0-9]{2}|\\s+[0-9]{5})?\\s*>?\\s*$", line).first, let number = BookNumber.read(digits[1]) { return [number] }
        return Catalogues.matches("(?:IS[BM]N[-: ]*(?:1[03])?[-: ]*)((?:97[89][- ]?)?[0-9M][0-9OIL -]{7,14}[0-9X])(?![0-9])|(?<![0-9])(97[89][- ]?[0-9][0-9 -]{8,12}[0-9])(?![0-9])|(?<![A-Z0-9])(M[- ]?[0-9][0-9 -]{7,10}[0-9])(?![0-9])", line).compactMap { hit in
            // In print, O and 0 look alike.
            BookNumber.read((hit[1] + hit[2] + hit[3]).replacingOccurrences(of: "O", with: "0").replacingOccurrences(of: "[IL]", with: "1", options: .regularExpression))
        }
    }
}

/// Asks open catalogues for a book that the table does not hold. A request holds its number or its title, nothing else.
struct Catalogues: Sendable {
    /// The checks give answers of their own.
    var load: @Sendable (URL) async throws -> Data = { url in
        let (data, answer) = try await session.data(from: url)
        guard (answer as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
    private static let session: URLSession = {
        let own = URLSessionConfiguration.ephemeral
        (own.timeoutIntervalForRequest, own.timeoutIntervalForResource, own.httpShouldSetCookies) = (12, 20, false)
        own.httpAdditionalHeaders = ["User-Agent": "book-lookup/1.0", "Accept-Language": "en"]
        return URLSession(configuration: own)
    }()

    /// What each catalogue says of the number, and whether all of them answered; nothing at all where none could be reached.
    func books(number: String) async -> (books: [Book], isWhole: Bool)? {
        let music = number.hasPrefix("9790"), old = music ? "M" + number.dropFirst(4) : nil
        var asks: [@Sendable () async throws -> [Book]] = []
        for base in ["https://swisscovery.slsp.ch/view/sru/41SLSP_NETWORK", "https://obv-at-obvsg.alma.exlibrisgroup.com/view/sru/43ACC_NETWORK"] {
            asks.append {
                let found = try await library(base, "alma.\(music ? "standard_number" : "isbn")=\(number)")
                if found.isEmpty, let old { return try await library(base, "alma.standard_number=\(old)") }
                return found
            }
        }
        asks.append { Self.harvard(try await load(Self.url("https://api.lib.harvard.edu/v2/items", ["limit": "5", "identifier": number]))) }
        if !music {
            asks.append { Self.shop(try await load(Self.url("https://www.halleonard.com/search/search.action", ["keywords": number])), number).map { [$0] } ?? [] }
            asks.append { try await board(number) }
            asks.append { Self.open(try await load(Self.url("https://openlibrary.org/search.json", ["q": "isbn:\(number)", "fields": "title,subtitle,author_name,publisher,isbn", "limit": "3"]))) }
        }
        return await all(asks).map { ($0.books.map { var book = $0; book.id = number; return book }, $0.isWhole) }
    }

    /// Books with these words in the title, or in the name of the composer; only those with a number.
    func books(title: String) async -> [Book]? {
        let words = PieceList.split(title).filter { $0.count > 1 || $0.first!.isNumber }
        guard !words.isEmpty else { return [] }
        return await all([
            { try await library("https://swisscovery.slsp.ch/view/sru/41SLSP_NETWORK", (words.map { "alma.all_for_ui=\($0)" } + ["alma.all_for_ui=ismn"]).joined(separator: " and ")) },
            { Self.open(try await load(Self.url("https://openlibrary.org/search.json", ["q": title + " piano", "fields": "title,subtitle,author_name,publisher,isbn", "limit": "12"]))) }
        ])?.books.filter { $0.id.hasPrefix("97") }
    }

    /// Side by side; the slow and the silent ones are left out, and then the answer is not whole.
    private func all(_ asks: [@Sendable () async throws -> [Book]]) async -> (books: [Book], isWhole: Bool)? {
        await withTaskGroup(of: [Book]?.self) { group in
            for ask in asks { group.addTask { do { return try await ask() } catch { log.notice("a catalogue did not answer: \((error as? URLError)?.failingURL?.host() ?? "", privacy: .public) \(error, privacy: .public)"); return nil } } }
            var out: [Book]?, silent = 0
            for await found in group { if let found { out = (out ?? []) + found } else { silent += 1 } }
            return out.map { ($0, silent == 0) }
        }
    }

    static func url(_ base: String, _ items: [String: String]) -> URL {
        var parts = URLComponents(string: base)!
        parts.queryItems = items.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return parts.url!
    }

    static func matches(_ pattern: String, _ text: String) -> [[String]] {
        guard let search = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return [] }
        return search.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { hit in (0..<hit.numberOfRanges).map { Range(hit.range(at: $0), in: text).map { String(text[$0]) } ?? "" } }
    }

    /// Text out of a page: without marks, with its signs in place.
    static func plain(_ text: String) -> String {
        var out = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        // "Nanny&#8217;s Story"
        for hit in Set(matches("&#(x?)([0-9a-f]+);", out)) { if let sign = UInt32(hit[2], radix: hit[1].isEmpty ? 10 : 16).flatMap(Unicode.Scalar.init) { out = out.replacingOccurrences(of: hit[0], with: String(sign)) } }
        for (from, to) in [("&lt;&lt;", ""), ("&gt;&gt;", ""), ("&nbsp;", " "), ("&#39;", "'"), ("&#039;", "'"), ("&rsquo;", "’"), ("&lsquo;", "‘"), ("&ldquo;", "“"), ("&rdquo;", "”"), ("&ndash;", "–"), ("&bull;", "•"), ("&eacute;", "é"), ("&egrave;", "è"), ("&uuml;", "ü"), ("&ouml;", "ö"), ("&auml;", "ä"), ("&quot;", "\""), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")] { out = out.replacingOccurrences(of: from, with: to) }
        return out.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    private static func clean(_ text: String) -> String { plain(text.replacingOccurrences(of: "[\\[\\]]|<<|>>", with: "", options: .regularExpression)).trimmingCharacters(in: CharacterSet(charactersIn: " /:;,.=")) }

    // MARK: Libraries

    private func library(_ base: String, _ query: String) async throws -> [Book] {
        Self.marc(try await load(Self.url(base, ["version": "1.2", "operation": "searchRetrieve", "recordSchema": "marcxml", "maximumRecords": "10", "query": query])))
    }

    static func marc(_ data: Data) -> [Book] {
        // A record of all volumes together names the numbers of each: it counts only where no other is found.
        var isSet: [Bool] = []
        let all: [Book] = String(decoding: data, as: UTF8.self).components(separatedBy: "<recordData>").dropFirst().compactMap { record in
            var fields: [String: [[(String, String)]]] = [:]
            for field in matches("<datafield[^>]*tag=\"(\\d+)\"[^>]*>(.*?)</datafield>", record) { fields[field[1], default: []].append(matches("<subfield code=\"(.)\">([^<]*)", field[2]).map { ($0[1], plain($0[2])) }) }
            func all(_ tag: String, _ codes: String) -> [String] { (fields[tag] ?? []).flatMap { $0.filter { codes.contains($0.0) }.map(\.1) } }
            let first = all("245", "a").joined(separator: " ").components(separatedBy: " = ")[0], second = all("245", "b").joined(separator: " "), numbers = (all("024", "a") + all("020", "a")).compactMap(BookNumber.read)
            guard !first.isEmpty else { return nil }
            var title = ([first] + all("245", "np")).joined(separator: " "), lines: [String] = []
            if BookReader.numbers(in: title).isEmpty { title += (!BookReader.numbers(in: second).isEmpty ? [second.components(separatedBy: " = ")[0]] : all("383", "b").isEmpty ? all("240", "n").prefix(1).map { $0 } : [all("383", "b").joined(separator: ", ")]).map { ", " + $0 }.joined() }
            for field in fields["505"] ?? [] {
                let titles = field.filter { $0.0 == "t" }.map(\.1)
                lines += titles.isEmpty ? field.filter { "ag".contains($0.0) }.flatMap { $0.1.replacingOccurrences(of: " -- ", with: " ; ").replacingOccurrences(of: ". - ", with: " ; ").components(separatedBy: " ; ") } : titles
            }
            isSet.append(Set(numbers.map { $0.prefix(4) }).count < Set(numbers).count)
            return Book(id: numbers.first ?? "", title: clean(title), composer: clean(all("100", "a").first ?? ""), publisher: clean((all("264", "b") + all("260", "b")).first ?? ""), edition: clean(all("028", "a").first { $0.first?.isLetter ?? false } ?? ""), lines: lines.map(clean).filter { $0.count > 1 })
        }
        let single = zip(all, isSet).filter { !$1 }.map(\.0)
        return single.isEmpty ? all : single
    }

    static func harvard(_ data: Data) -> [Book] {
        String(decoding: data, as: UTF8.self).components(separatedBy: "<mods:mods").dropFirst().compactMap { record in
            func one(_ pattern: String) -> String { matches(pattern, record).first.map { plain($0[1]) } ?? "" }
            let title = one("<mods:title>(.*?)</mods:title>"), more = one("<mods:subTitle>(.*?)</mods:subTitle>")
            guard !title.isEmpty else { return nil }
            let lines = matches("<mods:tableOfContents[^>]*>([^<]*)", record).flatMap { plain($0[1]).replacingOccurrences(of: " -- ", with: " ; ").components(separatedBy: " ; ") }
            return Book(id: matches("<mods:identifier type=\"is[bm]n\"[^>]*>([^<]*)", record).compactMap { BookNumber.read($0[1]) }.first ?? "", title: clean(BookReader.numbers(in: title).isEmpty && !BookReader.numbers(in: more).isEmpty ? "\(title), \(more)" : title),
                        composer: clean(one("<mods:name[^>]*usage=\"primary\"[^>]*>.*?<mods:namePart>([^<]*)")), publisher: clean(one("<mods:publisher>([^<]*)")), lines: lines.map(clean).filter { $0.count > 1 })
        }
    }

    // MARK: Shops

    /// Hal Leonard's page of one book; its page of results, where there is none, names no number.
    static func shop(_ data: Data, _ number: String) -> Book? {
        let page = String(decoding: data, as: UTF8.self)
        guard matches("ISBN:</label>\\s*(\\d{13})", page).contains(where: { $0[1] == number }), let title = matches("<title>(.*?)</title>", page).first.map({ plain($0[1]) }) else { return nil }
        let songs = matches("song-list-container.*?</div>", page).first.map { matches("<li>(.*?)</li>", $0[0]).map { plain($0[1]) } } ?? [], composer = matches("Composer:\\s*</label>(.*?)</", page).first.map { plain($0[1]) } ?? ""
        // The contents as text name the composers, which the list of songs may leave out.
        var named: [String] = [], who = ""
        for part in matches("Contents:(.*?)<", page).first.map({ plain($0[1]).components(separatedBy: " • ") }) ?? [] {
            if let head = matches("^\\s*([^:a-z]{3,30}):\\s*(.*)", part).first(where: { $0[1] == $0[1].uppercased() }) { who = head[1].capitalized; named.append("\(who): \(head[2])") } else { named.append(who.isEmpty ? part : "\(who): \(part)") }
        }
        let isOne = !composer.isEmpty && composer != "Various"
        return Book(id: number, title: clean(title.replacingOccurrences(of: "\\s*\\((Sheet Music|\\d+)\\).*| by Hal Leonard$", with: "", options: .regularExpression)), composer: isOne ? composer : "",
                    publisher: matches("Publisher:\\s*</label>(.*?)</", page).first.map { plain($0[1]) } ?? "Hal Leonard", lines: isOne || who.isEmpty || songs.contains { $0.contains("(") && $0.hasSuffix(")") } && named.count < songs.count ? (songs.isEmpty ? named : songs) : named)
    }

    /// The shop of ABRSM: its search gives the address, the page the pieces.
    private func board(_ number: String) async throws -> [Book] {
        struct Found: Decodable { struct Resources: Decodable { struct Results: Decodable { struct Product: Decodable { let title: String, url: String }; let products: [Product] }; let results: Results }; let resources: Resources }
        let found = try JSONDecoder().decode(Found.self, from: await load(Self.url("https://shop.abrsm.org/search/suggest.json", ["q": number, "resources[type]": "product", "resources[limit]": "1"])))
        guard let one = found.resources.results.products.first, let url = URL(string: "https://shop.abrsm.org" + one.url.prefix { $0 != "?" }) else { return [] }
        let page = String(decoding: try await load(url), as: UTF8.self)
        guard page.contains(number) else { return [] }
        return [Book(id: number, title: one.title, publisher: "ABRSM", lines: Self.pieces(page))]
    }
    /// Its lines end with the composer in brackets.
    static func pieces(_ page: String) -> [String] { matches(">([^<>]{3,160}\\[[^\\]<>]{3,60}\\])\\s*<", page).map { plain($0[1]) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }

    static func open(_ data: Data) -> [Book] {
        struct Found: Decodable { struct Doc: Decodable { let title: String, subtitle: String?, author_name: [String]?, publisher: [String]?, isbn: [String]? }; let docs: [Doc] }
        let docs: [Found.Doc]
        do { docs = try JSONDecoder().decode(Found.self, from: data).docs } catch {
            log.notice("the answer of Open Library was not read, \(data.count) bytes: \(error, privacy: .public)")
            docs = []
        }
        return docs.map { Book(id: $0.isbn?.compactMap(BookNumber.read).first ?? "", title: [$0.title, $0.subtitle ?? ""].filter { !$0.isEmpty }.joined(separator: ": "), composer: $0.author_name?.first ?? "", publisher: $0.publisher?.first ?? "") }
    }
}

/// The user's books, one file.
@MainActor @Observable
final class Books {
    /// The checks set another folder.
    static var shared = Books()

    private(set) var all: [Book] = []
    /// What stands in them, by the ids of the list.
    private(set) var pieces: Set<String> = []
    /// Those that are being looked up.
    var asked: Set<String> = []
    /// The books in the app's folder that are being taken in.
    @ObservationIgnored var incoming: Task<Void, Never>?
    @ObservationIgnored private var read: [String: [BookReader.Line]] = [:] { didSet { counted = [:] } }
    /// Counted once for the list of books.
    @ObservationIgnored private var counted: [String: (works: [ListedPiece], others: [String], count: Int)] = [:]
    @ObservationIgnored private let file: URL
    @ObservationIgnored private let given: BookTable?
    /// Read at the first search or scan only.
    var table: BookTable { given ?? .shared }
    @ObservationIgnored private let reader: BookReader
    @ObservationIgnored private let catalogues: Catalogues
    /// Which table the books were compared with last, and the books that it gave: what the user takes away does not come back.
    private struct Seen: Codable { var table = "", given: [String] = [] }
    @ObservationIgnored private var seen = Seen()
    @ObservationIgnored private let seenFile: URL

    init(_ root: URL = .applicationSupportDirectory, _ list: PieceList = .shared, _ table: BookTable? = nil, _ catalogues: Catalogues = Catalogues()) {
        (file, seenFile, given, reader, self.catalogues) = (root.appending(path: "books.json"), root.appending(path: "books-seen.json"), table, BookReader(list, table), catalogues)
        all = Kept.read([Book].self, file, "your books") ?? []
        seen = Kept.read(Seen.self, seenFile, "which books were given") ?? Seen()
        compare()
        guard !all.isEmpty else { return }
        isReading = true
        // A shelf of books takes a second or more: beside the page.
        let books = all, isRead = Task.detached(priority: .userInitiated) { let reader = BookReader(list, table); return books.map { ($0.id, reader.read($0)) } }
        reading = Task {
            for (id, lines) in await isRead.value where read[id] == nil && self[id] != nil { read[id] = lines }
            isReading = false
            gather()
        }
    }

    /// With a new table, once: beside the page, as the table takes half a second to read and the books another one. A shelf that is gone by then reads nothing any more.
    private func compare() {
        let mark = given?.mark ?? BookTable.mark(BookTable.own)
        guard !mark.isEmpty, mark != seen.table else { return }
        let books = all, had = Set(seen.given), list = reader.list
        Task { [weak self, given] in
            guard self != nil else { return }
            let (table, new) = await Task.detached {
                let table = given ?? .shared
                return (table, Self.compared(books, table, BookReader(list, given), had))
            }.value
            self?.renew(table, new)
        }
    }

    /// What a table says of books: what each of them becomes, and those that it gives, with what stands in them.
    struct Compared {
        var mine: [String: (was: Book, new: Book, lines: [BookReader.Line])] = [:], given: [(numbers: Set<String>, book: Book, lines: [BookReader.Line])] = []
    }
    /// `had`: the numbers of books that a table gave before.
    nonisolated static func compared(_ books: [Book], _ table: BookTable, _ reader: BookReader, _ had: Set<String>) -> Compared {
        var out = Compared()
        for own in books { out.mine[own.id] = better(own, table, reader) }
        for text in table.given.reversed() {
            // A book may have several numbers: it is given once, by whichever.
            let book = table[text].map(reader.tidy) ?? Book(id: BookNumber.plain(text)), numbers = Set([book.id, BookNumber.plain(text)])
            out.given.append((numbers, book, numbers.isDisjoint(with: had) ? reader.read(book) : []))
        }
        return out
    }

    nonisolated private static func better(_ own: Book, _ table: BookTable, _ reader: BookReader) -> (was: Book, new: Book, lines: [BookReader.Line])? {
        var book = own
        if let entry = table[own.id].map(reader.tidy) {
            // What the user has said stays; the same book may get its contents.
            guard own.isChosen != true || entry.title == own.title else { return nil }
            if own.isChosen != true { book.unsure = entry.unsure }
            (book.title, book.composer, book.publisher, book.edition) = (entry.title, entry.composer, entry.publisher, entry.edition)
            if !entry.lines.isEmpty { book.lines = entry.lines }
        } else { book = reader.tidy(own) }
        return book == own ? nil : (own, book, reader.read(book))
    }

    /// What the table knows better than an old copy takes its place, and the books that it gives come in. Pieces put in by hand stay.
    func renew(_ table: BookTable, _ new: Compared? = nil) {
        guard table.mark != seen.table else { return }
        let new = new ?? Self.compared(all, table, reader, Set(seen.given))
        var renewed: [String] = []
        for place in all.indices {
            let own = all[place]
            // One that the user has changed meanwhile is looked at as it is now.
            guard let (_, book, lines) = new.mine[own.id].flatMap({ $0.was == own ? $0 : Self.better(own, table, reader) }) else { continue }
            (all[place], read[own.id]) = (book, lines)
            renewed.append("\(own.id) “\(own.title)”, \(own.lines.count) lines: “\(book.title)”, \(book.lines.count) lines")
        }
        var came: [String] = []
        for (numbers, book, lines) in new.given {
            let isSeen = !numbers.isDisjoint(with: seen.given)
            seen.given += numbers.subtracting(seen.given).sorted()
            guard !isSeen, self[book.id] == nil else { continue }
            read[book.id] = lines
            all.insert(book, at: 0)
            came.append("\(book.id) “\(book.title)”")
        }
        seen.table = table.mark
        log.notice("a new table of \(table.books.count) books: \(renewed.count) of mine renewed \(renewed, privacy: .public), \(came.count) given \(came, privacy: .public)")
        // First the books: what is noted as given has to be there.
        save()
        do { try Kept.write(JSONEncoder().encode(seen), to: seenFile) } catch { log.error("what the table gave is not written: \(error, privacy: .public)") }
    }
    /// The books of the file are being read.
    private(set) var isReading = false
    @ObservationIgnored private var reading: Task<Void, Never>?
    func ready() async { await reading?.value }

    private func gather() { pieces = Set(read.values.flatMap { $0.flatMap { $0.works.map(\.id) } }) }

    private func save() {
        gather()
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Kept.write(JSONEncoder().encode(all), to: file)
        } catch { log.error("books not written: \(error, privacy: .public)") }
    }

    subscript(_ id: String) -> Book? { all.first { $0.id == id } }
    func contents(_ book: Book) -> [BookReader.Line] { read[book.id] ?? (isReading && self[book.id] != nil ? [] : reader.read(book)) }
    func books(with id: String) -> [Book] { pieces.contains(id) ? all.filter { read[$0.id]?.contains { $0.works.contains { $0.id == id } } ?? false } : [] }
    func names(with id: String) -> String { books(with: id).map { [$0.name, $0.edition].filter { !$0.isEmpty }.joined(separator: ", ") }.joined(separator: " · ") }
    /// What is shown of a book, and how many pieces are in it.
    func pieces(in book: Book) -> (works: [ListedPiece], others: [String], count: Int) {
        guard self[book.id] == book else { return reader.pieces(book, contents(book)) }
        if let own = counted[book.id] { return own }
        let own = reader.pieces(book, contents(book))
        counted[book.id] = own
        return own
    }
    /// No source has said what is in it.
    func isOpen(_ book: Book) -> Bool { book.file == nil && !(isReading && read[book.id] == nil) && book.lines.isEmpty && !contents(book).contains { !$0.works.isEmpty && $0.works.map(\.id) != book.byHand } }

    func put(_ book: Book) {
        read[book.id] = reader.read(book)
        if let place = all.firstIndex(where: { $0.id == book.id }) { all[place] = book } else { all.insert(book, at: 0) }
        save()
    }

    func remove(_ id: String) {
        all.removeAll { $0.id == id }
        read[id] = nil
        save()
    }

    /// Puts a piece into the book, or takes it out again.
    func change(_ id: String, _ work: ListedPiece) {
        guard var book = self[id] else { return }
        if book.byHand.contains(work.id) { book.byHand.removeAll { $0 == work.id } } else { book.byHand.append(work.id) }
        put(book)
    }

    /// Takes a piece out, whoever put it in.
    func takeOut(_ id: String, _ work: ListedPiece) {
        guard var book = self[id] else { return }
        // What was put in by hand is the last line.
        let all = BookReader.gone(with: work, Array(contents(book).dropLast(book.byHand.isEmpty ? 0 : 1)))
        if book.byHand.contains(work.id) { book.byHand.removeAll { $0 == work.id } } else if all.isEmpty { book.without = (book.without ?? []) + [work.id] }
        if !all.isEmpty { book.without = (book.without ?? []) + all }
        put(book)
    }
    /// Takes out a line that names no piece of the list.
    func takeOut(_ id: String, line: String) {
        guard var book = self[id] else { return }
        book.lines.removeAll { $0 == line }
        put(book)
    }

    /// Reads pictures of the contents pages, in their order, and adds their entries to the book. Gives back how many were new.
    func read(_ id: String, _ pages: [CGImage]) async -> Int {
        guard let book = self[id] else { return 0 }
        let list = reader.list, table = given, began = Date()
        let lines = await Task.detached(priority: .userInitiated) {
            let reader = BookReader(list, table)
            // An editor is no composer, and one who put pieces of others together shows in the page itself.
            return ContentsPage(reader: reader, composer: reader.composer(book.composer).map(list.name) ?? "").lines(pages.map { page in
                do { return try ContentsPage.words(in: page) } catch { log.error("contents page not read: \(error, privacy: .public)"); return [] }
            })
        }.value
        guard var now = self[id] else { return 0 }
        let new = lines.filter { !now.lines.contains($0) }
        now.lines += new
        put(now)
        log.notice("book \(id, privacy: .public): \(pages.count) contents pages read in \(Int(1000 * Date().timeIntervalSince(began))) ms, \(new.count) lines, \(self.contents(now).filter { !$0.works.isEmpty }.count) with a piece")
        return new.count
    }

    /// The number stays, and what is known of another edition or of a typed title comes to it.
    func fill(_ id: String, _ other: Book) {
        guard let own = self[id] else { return }
        var book = other
        (book.id, book.byHand, book.added, book.asked, book.unsure, book.isChosen) = (own.id, own.byHand, own.added, own.asked, nil, true)
        put(book)
    }

    /// It is this book.
    func settle(_ id: String) {
        guard var book = self[id] else { return }
        (book.unsure, book.isChosen) = (nil, true)
        put(book)
    }
    /// What else it may be, by the table.
    func others(than book: Book) -> [Book] { table.others(than: book).map(reader.tidy) }

    /// The number under a barcode, or a typed one: the book of the table, or its number alone until the catalogues have answered. Another number than ISBN or ISMN counts if the table has it, or with `isAny`.
    @discardableResult func add(number text: String, isAny: Bool = false) -> Book? {
        let found = table[text]
        guard let number = found?.id ?? BookNumber.read(text) ?? (isAny ? BookNumber.plain(text) : nil), !number.isEmpty else { return nil }
        if let own = self[number] { return own }
        let book = found.map(reader.tidy) ?? Book(id: number)
        put(book)
        if isOpen(book), BookNumber.read(number) != nil {
            asked.insert(number)
            Task { await ask(number) }
        }
        return self[number]
    }

    /// Asks the catalogues for the books of which nothing is known, each time that the books are looked at.
    func lookUp() async {
        await ready()
        for book in all where isOpen(book) && BookNumber.read(book.id) != nil { await lookUp(book.id) }
    }

    func lookUp(_ number: String) async {
        guard !asked.contains(number) else { return }
        asked.insert(number)
        await ask(number)
    }

    private func ask(_ number: String) async {
        defer { asked.remove(number) }
        let began = Date()
        guard let answer = await catalogues.books(number: number), let own = self[number] else { return log.notice("book \(number, privacy: .public): no catalogue answered") }
        defer { log.notice("book \(number, privacy: .public): \(answer.books.count) answers\(answer.isWhole ? "" : ", not from all") in \(Int(1000 * Date().timeIntervalSince(began))) ms; “\(self[number]?.title ?? "", privacy: .public)”, \(self[number].map { self.contents($0).count } ?? 0) lines") }
        // An answer that names the composer only counts where no other is.
        let answers = answer.books.map(reader.tidy), named = answers.filter { !reader.isOnlyName($0) }
        var found = named.isEmpty ? answers : named
        // The table may hold it under another number.
        found += found.compactMap { table.like($0) }.map { var book = reader.tidy($0); book.id = number; return book }
        func worth(_ book: Book) -> (Int, Int, Int) { (reader.read(book).filter { !$0.works.isEmpty }.flatMap(\.works).count, book.lines.count, book.composer.isEmpty ? 0 : 1) }
        var best = found.max { worth($0) < worth($1) } ?? own
        // A name that is there stays, unless an answer knows more of the pieces.
        if !own.title.isEmpty, !reader.isOnlyName(own) || reader.isOnlyName(best), (worth(best).0, worth(best).1) <= (worth(own).0, worth(own).1) { best = own }
        for other in found {
            if best.composer.isEmpty, best.lines.isEmpty { best.composer = other.composer }
            if best.publisher.isEmpty { best.publisher = other.publisher }
            if best.edition.isEmpty { best.edition = other.edition }
        }
        // A title that the user typed stays.
        if best.title.isEmpty { best = own }
        log.notice("book \(number, privacy: .public): \(found.map { "\($0.publisher) “\($0.title)”, \($0.lines.count) lines" }, privacy: .public)\(answer.isWhole ? "" : ", not every catalogue answered", privacy: .public); taken “\(best.title, privacy: .public)”, \(self.reader.read(best).flatMap(\.works).count) pieces")
        (best.byHand, best.added, best.asked, best.isChosen) = (own.byHand, own.added, answer.isWhole ? .now : own.asked, own.isChosen)
        put(best)
    }

    /// Typed words: the table first; the catalogues only where it has nothing, or for `further` editions.
    func search(_ text: String, further: Bool = false) async -> [Book] {
        let own = table.search(text).map(reader.tidy)
        guard own.isEmpty || further, BookNumber.read(text) == nil, text.count > 3 else { return own }
        var seen: Set<String> = []
        return (await catalogues.books(title: text) ?? []).map(reader.tidy).filter { !$0.title.isEmpty && seen.insert($0.id).inserted }
    }

    /// Out of a file with everything; what is here stays.
    func take(_ books: [Book]) {
        for book in books where self[book.id] == nil { put(book) }
        // An older file may hold older copies.
        seen.table = ""
        compare()
    }
}
