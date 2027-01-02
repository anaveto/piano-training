import PDFKit
import Vision

/// What a book that came as a PDF says of itself: its title, and its pieces with their pages. From the marks of the file, from its contents pages, read from the
/// picture where the file is a scan, and from the numbers that are printed on the pages.
struct BookFile {
    /// A line of print; places in shares of the page, from its upper left corner.
    struct Line { var text: String, box: CGRect }

    let document: PDFDocument
    private var read: [Int: [Line]] = [:]

    /// `read`: lines of pages that are known already.
    init(_ document: PDFDocument, read: [Int: [Line]] = [:]) { (self.document, self.read) = (document, read) }

    // MARK: Print

    /// The lines of a page, from top to bottom.
    mutating func lines(_ number: Int) -> [Line] {
        if let own = read[number] { return own }
        guard let page = document.page(at: number) else { return [] }
        let box = page.bounds(for: .cropBox)
        var out = isPicture(page) ? [] : (page.selection(for: box)?.selectionsByLine() ?? []).compactMap { line -> Line? in
            let place = line.bounds(for: page)
            guard let text = line.string?.replacingOccurrences(of: "\u{a0}", with: " ").trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
            return Line(text: text, box: CGRect(x: (place.minX - box.minX) / box.width, y: (box.maxY - place.maxY) / box.height, width: place.width / box.width, height: place.height / box.height))
        }
        if out.reduce(0, { $0 + $1.text.count }) < 4 { out = Self.seen(page) }
        out.sort { ($0.box.minY, $0.box.minX) < ($1.box.minY, $1.box.minX) }
        read[number] = out
        return out
    }

    /// The page is one picture. Text that lies on it came from a program that read the picture, and handwriting it reads wrongly.
    private func isPicture(_ page: PDFPage) -> Bool {
        guard let own = page.pageRef, let all = own.dictionary else { return false }
        let box = own.getBoxRect(.mediaBox)
        var resources: CGPDFDictionaryRef?, objects: CGPDFDictionaryRef?, isFound = false
        guard box.width > 0, box.height > 0, CGPDFDictionaryGetDictionary(all, "Resources", &resources), let resources, CGPDFDictionaryGetDictionary(resources, "XObject", &objects), let objects else { return false }
        CGPDFDictionaryApplyBlock(objects, { _, object, _ in
            var stream: CGPDFStreamRef?, width = 0, height = 0
            if CGPDFObjectGetValue(object, .stream, &stream), let stream, let about = CGPDFStreamGetDictionary(stream), CGPDFDictionaryGetInteger(about, "Width", &width), CGPDFDictionaryGetInteger(about, "Height", &height), min(width, height) > 800 {
                isFound = abs(Double(width) / Double(height) / (box.width / box.height) - 1) < 0.03
            }
            return !isFound
        }, nil)
        return isFound
    }

    /// The print of a scanned page.
    private static func seen(_ page: PDFPage) -> [Line] {
        let box = page.bounds(for: .cropBox), scale = 2000 / max(box.width, box.height, 1)
        return autoreleasepool {
            guard let picture = page.thumbnail(of: CGSize(width: box.width * scale, height: box.height * scale), for: .cropBox).drawn else { return [] }
            let words = VNRecognizeTextRequest()
            words.usesLanguageCorrection = false   // no fault: of 336 printed lines Vision reads 3 otherwise with it, by a letter or two
            do { try VNImageRequestHandler(cgImage: picture).perform([words]) } catch { log.error("the print of a page is not read: \(error)"); return [] }
            return (words.results ?? []).compactMap { one in
                one.topCandidates(1).first.map { Line(text: $0.string, box: CGRect(x: one.boundingBox.minX, y: 1 - one.boundingBox.maxY, width: one.boundingBox.width, height: one.boundingBox.height)) }
            }
        }
    }

    /// Lines beside each other are one row where the second one begins with the dots or is the number of the page. Two columns come one after the other.
    private mutating func rows(_ number: Int) -> [String] {
        func isEnd(_ line: Line) -> Bool { line.text.first.map { ".·…_".contains($0) } ?? false || Int(line.text) != nil && line.text.count < 4 }
        func isNumbered(_ line: Line) -> Bool { line.text.last?.isNumber ?? false }
        // Without the specks of a scan.
        let all = lines(number).filter { $0.text.contains { $0.isLetter || $0.isNumber } || isEnd($0) }, ends = all.filter(isEnd)
        var out = all.filter { !isEnd($0) }
        // The dots may stand a little higher than the title. The nearest ones first, as the title of a number in the other column may not have been read.
        let pairs = ends.indices.flatMap { end in out.indices.map { (end: end, title: $0, far: ends[end].box.minX - out[$0].box.maxX) } }
            .filter { $0.far >= -0.02 && abs(out[$0.title].box.midY - ends[$0.end].box.midY) < 0.6 * max(ends[$0.end].box.height, 0.008) }.sorted { $0.far < $1.far }
        var left = Set(ends.indices)
        for pair in pairs where left.contains(pair.end) && !isNumbered(out[pair.title]) {
            out[pair.title].text += " " + ends[pair.end].text
            out[pair.title].box = out[pair.title].box.union(ends[pair.end].box)
            left.remove(pair.end)
        }
        out += left.map { ends[$0] }
        // The space between two columns: rows with numbers stand on both sides of it, and hardly any crosses it.
        let ways = stride(from: 0.3, through: 0.7, by: 0.01).map { x in (x: x, across: out.count { $0.box.minX < x && $0.box.maxX > x }, sides: [out.count { $0.box.maxX <= x && isNumbered($0) }, out.count { $0.box.minX >= x && isNumbered($0) }].min()!) }
        let middle = ways.filter { $0.sides > 4 && $0.across * 10 < out.count }.min { ($0.across, -$0.sides) < ($1.across, -$1.sides) }?.x
        let columns = middle.map { x in [out.filter { $0.box.midX < x }, out.filter { $0.box.midX >= x }] } ?? [out]
        return columns.flatMap { column -> [String] in
            var column = column.sorted { ($0.box.minY, $0.box.minX) < ($1.box.minY, $1.box.minX) }
            // A long title goes on in a second line, further in than most titles, and has its number there.
            let edges = column.filter { isNumbered($0) && !isEnd($0) }.map(\.box.minX).sorted(), edge = edges.isEmpty ? 0 : edges[edges.count / 2]
            for place in column.indices.dropLast().reversed() {
                let one = column[place], next = column[place + 1]
                guard !isNumbered(one), isNumbered(next), !isEnd(next), next.box.minX > edge + 0.015, abs(one.box.minX - edge) < 0.01 || abs(one.box.minX - next.box.minX) < 0.01, next.box.midY - one.box.midY < 1.9 * one.box.height else { continue }
                column[place] = Line(text: one.text + " " + next.text, box: one.box.union(next.box))
                column.remove(at: place + 1)
            }
            return column.map(\.text)
        }
    }

    // MARK: Title

    /// As the file names itself, or else what stands largest on its first page; nothing where neither says it, nor for a scan, whose cover has more than the title.
    mutating func title() -> String? {
        let own = (document.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let isMade = own.count < 4 || own.contains(#/(?i)microsoft|\.(docx?|indd|qxd|pdf|sib|musx?|mscz|tiff?|jpe?g)\b|untitled|unknown|^[\d\W_]+$/#)
        if !isMade { return own }
        if isScan { return nil }
        let lines = lines(0).filter { $0.text.contains(#/\p{L}{2}|&/#) }
        guard let high = lines.filter({ $0.text.contains(#/\p{L}{3}/#) }).map(\.box.height).max() else { return nil }
        let text = lines.filter { $0.box.height > 0.8 * high }.prefix(4).map(\.text).joined(separator: " ")
        guard text.count > 3, text.count < 90 else { return nil }
        return text == text.uppercased() ? text.capitalized : text
    }

    /// The title of a piece on its first page: the first line of the upper part that is about as high as the highest.
    private mutating func head(_ page: Int) -> String? {
        let upper = lines(page).filter { $0.box.maxY < 0.25 && $0.text.contains(#/\p{L}{2}/#) }
        guard let high = upper.map(\.box.height).max() else { return nil }
        return upper.first { $0.box.height > 0.7 * high }?.text
    }

    // MARK: Pieces

    /// Each piece with its first page, counted from 0, and how many pages it has; none where the book does not say. `known`: the pieces of the books that the app
    /// knows, a line for each.
    mutating func parts(known: [[String]] = []) -> [Book.Part] {
        var found = marks()
        if found.count < 3 { found = listed() }
        var seen: Set<String> = []
        found = found.enumerated().sorted { ($0.element.page, $0.offset) < ($1.element.page, $1.offset) }.map(\.element).filter { seen.insert("\($0.page) \(Self.plain($0.title))").inserted }
        if isScan { found = zip(Self.named(found.map(\.title), known), found).map { ($0, $1.page) } }
        return found.enumerated().map { place, one in
            let next = found[(place + 1)...].first { $0.page > one.page }?.page ?? document.pageCount
            return Book.Part(title: one.title, page: one.page, count: next - one.page)
        }
    }

    /// The marks that the file has for its reader.
    private func marks() -> [(title: String, page: Int)] {
        func all(_ mark: PDFOutline) -> [(String, Int)] {
            let inside = (0..<mark.numberOfChildren).compactMap(mark.child(at:)).flatMap(all)
            guard inside.isEmpty else { return inside }
            guard let title = mark.label?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty, let page = mark.destination?.page ?? (mark.action as? PDFActionGoTo)?.destination.page else { return [] }
            return [(title, document.index(for: page))]
        }
        return document.outlineRoot.map(all) ?? []
    }

    /// Titles read from a picture have a wrong letter here and there: as the list of the app has them, where it knows the book by most of them. What it does not
    /// know, and stands all in capitals, gets small letters.
    static func named(_ titles: [String], _ known: [[String]]) -> [String] {
        // "Duke Ellington: African flower"; what stands in brackets may be missing.
        func title(_ line: String) -> String { line.firstRange(of: ": ").map { String(line[$0.upperBound...]) } ?? line }
        func names(_ line: String) -> [String] {
            let title = title(line)
            return Array(Set([title, title.replacing(#/\(.*?\)/#, with: "")].map(plain))).filter { $0.count > 2 }
        }
        let own = titles.map(names), all = Set(own.joined())
        let books = known.filter { $0.count > 4 && $0.count * 2 > titles.count }.map { lines in (lines: lines, hits: lines.count { !all.isDisjoint(with: names($0)) }) }
        let book = books.max { $0.hits < $1.hits }.flatMap { $0.hits * 2 > max(titles.count, $0.lines.count) ? $0.lines.map { (title: title($0), names: names($0)) } : nil } ?? []
        let isLoud = titles.count { $0 == $0.uppercased() } * 10 > titles.count * 9
        return zip(titles, own).map { read, own in
            if let same = book.first(where: { !Set($0.names).isDisjoint(with: own) }) { return same.title }
            // At most one letter in five differs.
            var near: String?, least = Int.max
            for one in book {
                for name in one.names {
                    for mine in own {
                        let far = apart(name, mine)
                        if far < least, far <= max(name.count, mine.count) / 5 { (near, least) = (one.title, far) }
                    }
                }
            }
            if let near { return near }
            return isLoud ? read.capitalized.replacing(#/\b[IVX][ivx]+\b/#) { $0.output.uppercased() } : read
        }
    }

    /// How many letters have to be changed, put in or left out.
    private static func apart(_ one: String, _ other: String) -> Int {
        let one = Array(one.utf8), other = Array(other.utf8)
        var row = Array(0...other.count)
        for (i, a) in one.enumerated() {
            var before = row[0]
            row[0] = i + 1
            for (j, b) in other.enumerated() { (before, row[j + 1]) = (row[j + 1], min(row[j + 1] + 1, row[j] + 1, before + (a == b ? 0 : 1))) }
        }
        return row[other.count]
    }

    private static func plain(_ text: String) -> String { String(text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }) }
    /// Without the dots before the number of the page.
    private static func tidy(_ text: some StringProtocol) -> String { String(text).replacing(#/[\s.·…_]*$/#, with: "").replacing(#/^[\s.·…_•]+/#, with: "").trimmingCharacters(in: .whitespaces) }

    /// Titles of the contents pages with the printed number of their page, or in their order with a number of their own.
    private mutating func listed() -> [(title: String, page: Int)] {
        let isScan = isScan
        var numbered: [(title: String, number: Int?)] = [], ordered: [(title: String, number: Int)] = [], last = 0
        for page in 0..<min(document.pageCount, 40) {
            // After the contents no more pages are read; and before them only so many of a scan.
            if last > 0 ? page > last + 3 : page > 15 && isScan { break }
            let rows = rows(page).filter { $0.contains(#/\p{L}{2}|\d/#) }
            let read = rows.map { row -> (String, Int, Bool)? in
                // The title was not read: its page has it, too.
                if isScan, let match = row.wholeMatch(of: #/[.·…_]*\s*(\d{1,3})/#), let number = Int(match.1), number > 0 { return ("", number, false) }
                guard let match = row.wholeMatch(of: #/(.*\p{L}.*?)([\s.·…_]+)(\d{1,3})/#), let number = Int(match.3), number > 0, number < document.pageCount + 50 else { return nil }
                let title = Self.tidy(match.1)
                // A list of numbers is an index of something else.
                guard title.count > 1, !title.contains(#/\d[,;]$/#) else { return nil }
                return (title, number, match.2.count { ".·…_".contains($0) } > 2)
            }
            let ends = read.compactMap(\.self)
            let own = rows.compactMap { row in row.wholeMatch(of: #/(?:\(\d+\)\s*)?((\d{1,3})[.)]\s+\p{L}.*)/#).flatMap { match in Int(match.2).map { (Self.tidy(match.1), $0) } } }
            let climbs = zip(ends, ends.dropFirst()).count { $0.1 <= $1.1 }
            if ends.count > 4 && ends.count * 2 > rows.count && climbs * 3 > ends.count * 2 || ends.count(where: \.2) > 2 {
                // Between them those of which the number was not read.
                numbered += zip(rows, read).map { row, one in one.map { ($0.0, $0.1) } ?? (Self.tidy(row), nil) }
                last = page
                continue
            }
            // Two columns mix their lines, but not their numbers.
            let sorted = own.sorted { $0.1 < $1.1 }
            if own.count > 7, zip(sorted, sorted.dropFirst()).count(where: { $0.1 + 1 == $1.1 }) * 10 > own.count * 8 { ordered += sorted; last = page }
        }
        return placed(numbered, after: last) + searched(ordered, after: last)
    }

    /// The pages of which the numbers are read: enough of them to be sure.
    private var some: [Int] { let count = isScan ? 12 : 40; return document.pageCount <= count ? Array(0..<document.pageCount) : (1...count).map { $0 * (document.pageCount - 1) / (count + 1) } }
    /// The file has no print, only pictures.
    private var isScan: Bool { (1...5).map { $0 * (document.pageCount - 1) / 6 }.allSatisfy { print($0).count < 4 || document.page(at: $0).map(isPicture) ?? false } }
    /// The print of a page without its places, which is read much sooner.
    private func print(_ number: Int) -> String { document.page(at: number)?.string ?? "" }

    /// Printed numbers become pages of the file: so far apart as most pages say.
    private mutating func placed(_ rows: [(title: String, number: Int?)], after last: Int) -> [(title: String, page: Int)] {
        let all = rows.compactMap { row in row.number.map { (title: row.title, number: $0) } }
        guard !all.isEmpty else { return [] }
        var votes: [Int: Int] = [:]
        for page in some where page > last {
            for shift in Set(lines(page).filter { $0.box.minY < 0.12 || $0.box.maxY > 0.88 }.compactMap { Int($0.text) }.map { page - $0 }) { votes[shift, default: 0] += 1 }
        }
        log.notice("book: \(all.count) titles of the contents; printed numbers and pages lie apart by \(votes.filter { $0.value > 1 })")
        let likely = votes.filter { $0.value > 2 }.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(3).map(\.key)
        guard var shift = likely.first else {
            log.notice("book: \(all.count) titles, but the pages do not say their numbers")
            return []
        }
        if likely.count > 1 {
            // Numbers of something else stand on the pages, too: the titles say which are those of the pages.
            let hits = likely.map { shift in all.count { one in (one.number + shift < document.pageCount) && one.number + shift > last && Self.plain(print(one.number + shift)).contains(Self.plain(one.title)) } }
            if let best = hits.indices.max(by: { hits[$0] < hits[$1] }),
               hits[best] > hits[0] {   // no fault: of several with as many the first one is found, so any other one has more
                shift = likely[best]
            }
        }
        var out: [(title: String, page: Int)] = []
        for (place, row) in rows.enumerated() {
            if let number = row.number {
                if (0..<document.pageCount).contains(number + shift), let title = row.title.isEmpty ? head(number + shift) : row.title { out.append((title, number + shift)) }
            } else if let from = out.last?.page, let to = rows[place...].lazy.compactMap(\.number).first.map({ $0 + shift }), from...from + 12 ~= to, to < document.pageCount {
                let own = Self.plain(String(row.title.drop { $0.isNumber || ".) ".contains($0) }))
                if own.count > 5, let page = (from...to).first(where: { lines($0).contains { Self.plain($0.text).contains(own) } }) { out.append((row.title, page)) }
            }
        }
        return out
    }

    /// Titles without a page are looked for on the pages.
    private mutating func searched(_ all: [(title: String, number: Int)], after last: Int) -> [(title: String, page: Int)] {
        guard !all.isEmpty, !isScan else { return [] }
        let pages = (last + 1..<max(last + 1, document.pageCount)).map { page in (page: page, text: Self.plain(print(page)), lines: Set(print(page).split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) })) }
        var places = all.map { one in
            let own = Self.plain(String(one.title.drop { $0.isNumber || ".) ".contains($0) }))
            let there = own.count < 4 ? [] : pages.filter { $0.text.contains(own) }
            // Of two pieces with one title each has its own number on its page.
            return (there.first { $0.lines.contains("\(one.number)") } ?? there.first)?.page
        }
        // One that is spelled otherwise there: between its neighbours the page with its number, or, where as many pages as titles lie between them, the one in its turn.
        for place in places.indices where places[place] == nil {
            let before = places[..<place].lastIndex { $0 != nil }, after = places[place...].firstIndex { $0 != nil }, from = before.flatMap { places[$0] } ?? last, to = after.flatMap { places[$0] } ?? document.pageCount
            places[place] = pages.first { $0.page > from && $0.page < to && $0.lines.contains("\(all[place].number)") }?.page
            if places[place] == nil, let before, let after, to - from == after - before { places[place] = from + place - before }
        }
        return zip(all, places).compactMap { one, page in page.map { (one.title, $0) } }
    }
}

#if canImport(UIKit)
private extension UIImage { var drawn: CGImage? { cgImage } }
#else
private extension NSImage { var drawn: CGImage? { cgImage(forProposedRect: nil, context: nil, hints: nil) } }
#endif
