import Foundation
import Vision

/// Reads the pieces of a book out of pictures of its contents pages, on the iPad alone.
struct ContentsPage {
    /// A printed word and its place, in parts of the width of the page, from the left and from above.
    struct Word: Codable { var text: String, left: Double, right: Double, y: Double, height: Double }
    private struct Row {
        var text: String
        /// It has the number of its page, or its place in the list.
        var isEntry = false, isNumbered = false
        /// The composer in front of it, or all there is of the row; as printed where the list does not have him.
        var first: String?, isHeading = false
        /// Composers that the list has, anywhere in the row; works by number.
        var names: [Int] = [], hasWork = false
        /// A page stands in the middle: two columns read as one.
        var isGlued = false
        /// Where it begins, and the height of its middle in lines.
        var left = 0.0, line = 0.0
    }

    let reader: BookReader
    /// Of a book with one composer.
    let composer: String

    // MARK: Words

    static func words(in image: CGImage) throws -> [Word] {
        let high = Double(image.height) / Double(image.width)
        var out: [Word] = [], tilts: [(tilt: Double, wide: Double)] = []
        // In parts that overlap: of a whole page at once the small italics are lost. Each word counts in the part that its middle lies in.
        let across = 2, down = 3, edge = 0.06
        for part in 0..<across * down {
            let core = CGRect(x: Double(part % across) / Double(across), y: Double(part / across) / Double(down), width: 1 / Double(across), height: 1 / Double(down)), region = core.insetBy(dx: -4 * edge, dy: -edge).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            let request = VNRecognizeTextRequest()
            (request.recognitionLevel, request.usesLanguageCorrection, request.regionOfInterest) = (.accurate, true, region)
            request.recognitionLanguages = ["en-US", "de-DE", "fr-FR", "it-IT", "es-ES", "pt-BR"]
            try VNImageRequestHandler(cgImage: image).perform([request])
            func place(_ point: CGPoint) -> CGPoint { CGPoint(x: region.minX + point.x * region.width, y: region.minY + point.y * region.height) }
            for one in request.results ?? [] {
                guard let best = one.topCandidates(1).first else { continue }
                let left = place(one.topLeft), right = place(one.topRight), wide = right.x - left.x
                if wide > 0.1 { tilts.append(((left.y - right.y) * high / wide, wide)) }
                for word in best.string.split(separator: " ") {
                    guard let box = (try? best.boundingBox(for: word.startIndex..<word.endIndex))??.boundingBox else { continue }
                    let low = place(CGPoint(x: box.minX, y: box.minY)), top = place(CGPoint(x: box.maxX, y: box.maxY)), middle = CGPoint(x: (low.x + top.x) / 2, y: (low.y + top.y) / 2)
                    guard middle.x >= core.minX, middle.x < core.maxX, middle.y >= core.minY, middle.y < core.maxY else { continue }
                    // On the line between two parts a word may have been found in both.
                    if out.contains(where: { $0.text == word && abs($0.left - low.x) < 0.01 && abs($0.y - (1 - middle.y) * high) < 0.004 }) { continue }
                    out.append(Word(text: String(word), left: low.x, right: top.x, y: (1 - middle.y) * high, height: one.boundingBox.height * region.height * high))
                }
            }
        }
        // A page held at a slant: the middle one of all lines says by how much.
        let sorted = tilts.sorted { $0.tilt < $1.tilt }, half = sorted.reduce(0) { $0 + $1.wide } / 2
        var sum = 0.0
        if let tilt = sorted.first(where: { sum += $0.wide; return sum >= half })?.tilt { for at in out.indices { out[at].y -= tilt * (out[at].left + out[at].right) / 2 } }
        return out
    }

    // MARK: Lines

    /// The entries of all pages, "Composer: Title". A page may have several columns, and the composer may stand before, behind, above or below his pieces: the way that finds the most pieces of the list is the right one.
    func lines(_ pages: [[Word]]) -> [String] {
        var out: [String] = [], last: String? = composer.isEmpty ? nil : composer
        for words in pages where !words.isEmpty {
            var best: (worth: Double, lines: [String], last: String?)?
            for columns in Self.columns(words) {
                let rows = columns.map(rows)
                // Where a composer stands above the first piece, none stands below his own.
                let isAbove = rows.joined().first { $0.isHeading || $0.isEntry }?.isHeading ?? false
                for isBelow in isAbove ? [false] : [false, true] {
                    let read = entries(rows, last, isBelow), found = read.lines.map { reader.line($0) }
                    // A good row has its composer and its page; two rows read as one name two works.
                    let good = rows.joined().count { $0.isEntry && ($0.first != nil || !$0.names.isEmpty) }, glued = read.lines.count { $0.count > 90 || BookReader.numbers(in: $0).count > 2 } + rows.joined().count { $0.isGlued }
                    let worth = Double(Set(found.flatMap { $0.prefix(1).map(\.id) }).count) + 0.4 * Double(good) - Double(glued) - 0.15 * Double(rows.joined().count { !$0.isEntry && !$0.isNumbered && !$0.isHeading }) - (isBelow ? 0.5 : 0) - 0.5 * Double(columns.count - 1)
                    if best.map({ worth > $0.worth }) ?? true { best = (worth, read.lines, read.last) }
                }
            }
            guard let best else { continue }
            out += best.lines.filter { !out.contains($0) }
            last = best.last
        }
        return out
    }

    /// The words in one column, and in two or three where a gap goes down the page.
    private static func columns(_ words: [Word]) -> [[[Word]]] {
        func gap(_ words: [Word], _ range: ClosedRange<Double>) -> Double? {
            guard words.count > 16 else { return nil }
            let steps = stride(from: range.lowerBound, through: range.upperBound, by: 0.005).map { at in (at, words.count { $0.left - 0.004 < at && at < $0.right + 0.004 }) }
            guard let least = steps.map(\.1).min(), least * 12 <= words.count else { return nil }
            // The middle of the widest such gap.
            let runs = steps.split { $0.1 > least + words.count / 60 }
            guard let run = runs.max(by: { $0.count < $1.count }) else { return nil }
            let at = (run.first!.0 + run.last!.0) / 2, left = words.count { $0.right <= at }
            return left * 5 > words.count && (words.count - left) * 5 > words.count ? at : nil
        }
        func cut(_ words: [Word], _ places: [Double]) -> [[Word]] {
            let edges = [-1] + places.sorted() + [2]
            return zip(edges, edges.dropFirst()).map { from, to in words.filter { (from..<to).contains(($0.left + $0.right) / 2) } }
        }
        var out = [[words]]
        let low = words.map(\.left).min()!, wide = words.map(\.right).max()! - low
        func range(_ a: Double, _ b: Double) -> ClosedRange<Double> { low + a * wide...low + b * wide }
        for places in [[gap(words, range(0.4, 0.6))], [gap(words, range(0.25, 0.42)), gap(words, range(0.58, 0.75))]] where places.allSatisfy({ $0 != nil }) { out.append(cut(words, places.compactMap { $0 })) }
        return out
    }

    /// The words of a column in rows from above; a wide space between two of them is a new cell.
    private func rows(_ words: [Word]) -> [Row] {
        guard !words.isEmpty else { return [] }
        let height = words.map(\.height).sorted()[words.count / 2]
        var rows: [[Word]] = []
        for word in words.sorted(by: { $0.y < $1.y }) {
            // Along the row the height may still change a little: the nearest word counts.
            if let at = rows.indices.suffix(3).last(where: { place in
                let near = rows[place].min { abs($0.left - word.left) < abs($1.left - word.left) }!
                return abs(near.y - word.y) < 0.5 * height
            }) { rows[at].append(word) } else { rows.append([word]) }
        }
        let texts: [(text: String, left: Double, line: Double)] = rows.sorted { $0[0].y < $1[0].y }.map { words in
            var text = "", right: Double?
            for word in words.sorted(by: { $0.left < $1.left }) where word.text.contains(where: { $0.isLetter || $0.isNumber || "\"„“”″".contains($0) }) {
                if let right { text += word.left - right > 2.5 * height ? " / " : " " }
                text += word.text
                right = word.right
            }
            return (Self.figures(text), words.map(\.left).min()!, words[0].y / height)
        }.filter { !$0.text.isEmpty && $0.text.wholeMatch(of: Wording.heading) == nil && !Self.isOther($0.text) }
        // The pages may stand in front: "12 March in G major".
        let isInFront = texts.count { $0.text.firstMatch(of: Wording.pageInFront) != nil } * 5 > texts.count * 2
        return texts.map { one in var own = row(one.text, isInFront); (own.left, own.line) = (one.left, one.line); return own }.filter { !$0.text.isEmpty }
    }

    /// What a book has beside its pieces, and the names of periods.
    private static func isOther(_ text: String) -> Bool {
        text.firstMatch(of: Wording.imprint) != nil || text.firstMatch(of: Wording.other) != nil
    }

    /// Dots go, and the figures of old prints that were read as letters: "No. I", "Op. I2", "Nº 4", "N? 4".
    private static func figures(_ text: String) -> String {
        text.replacing(Wording.dots, with: " / ")
            // "Prelude, " 28, " 20": as above, opus and number.
            .replacing(Wording.ditto) { "Op. \(digits($0.1)), No. \(digits($0.2))" }
            .replacing(Wording.raisedNo, with: "No. ")
            .replacing(Wording.numberAsLetters) { "\($0.1)\($0.2)\(digits($0.3))" }
            .replacing(Wording.pageAsLetters) { "\($0.1)\(digits($0.2))" }
    }
    private static func digits(_ text: Substring) -> String { String(text.map { "Il|".contains($0) ? "1" : $0 == "O" ? "0" : $0 }) }

    /// A row without the number of its page and its place in the list, and who stands in front of it.
    private func row(_ text: String, _ isInFront: Bool) -> Row {
        var text = text, row = Row(text: "")
        if isInFront {
            if let hit = text.firstMatch(of: Wording.leadingPage) { (text, row.isEntry) = (String(text[hit.range.upperBound...]), true) }
        } else if let hit = text.firstMatch(of: Wording.page), hit.range.lowerBound > text.startIndex {
            let rest = text[..<hit.range.lowerBound]
            // "Op. 28 No. 4" at the end of a line is no page.
            if rest.firstMatch(of: Wording.number) == nil { (text, row.isEntry) = (String(rest), true) }
        }
        // The grade, "a" to "c", in a cell of its own.
        text = text.replacing(Wording.grade, with: "")
        row.isGlued = text.firstMatch(of: Wording.pageInside) != nil && text.firstMatch(of: Wording.numberInside) == nil
        if let hit = text.firstMatch(of: Wording.place) { (text, row.isNumbered) = (String(text[hit.range.upperBound...]), true) }
        text = text.replacing(Wording.cells, with: " / ").trimmingCharacters(in: CharacterSet(charactersIn: " /.·•,;-–—"))
        (row.text, row.names, row.hasWork) = (text, reader.composers(in: text) ?? [], !BookReader.numbers(in: text).isEmpty)
        // "SCARLATTI, DOMENICO (1685-1757)", "PASQUINI, ERCOLE (BORN ABOUT 1580)": a heading, whether the list has him or not.
        let bare = text.replacing(Wording.years, with: "").trimmingCharacters(in: CharacterSet(charactersIn: " /.,;"))
        if !row.isEntry, !row.hasWork, let own = name(bare) ?? (bare != text || bare == bare.uppercased() ? bare.wholeMatch(of: Wording.surnameFirst).map { String($0.0) } : nil) {
            (row.first, row.isHeading) = (own, true)
            return row
        }
        // What stands before a colon, a wide space or the number of a work.
        let end = text.firstMatch(of: Wording.endOfName)?.range.lowerBound ?? text.endIndex, head = text[..<end].trimmingCharacters(in: CharacterSet(charactersIn: " ,.;"))
        if let name = name(head) {
            // "Legend ... 23" is a title, though a composer has that name.
            if end == text.endIndex, row.isEntry { row.names = [] } else { (row.first, row.isHeading) = (name, end == text.endIndex) }
        } else if end != text.endIndex, let hit = head.wholeMatch(of: Wording.initials) { row.first = String(hit.0) }
        // "KVOSTCHINSKY / Berceuse"
        if row.first == nil, row.names.isEmpty, end != text.endIndex, text[end] == "/", text != text.uppercased(), head.wholeMatch(of: Wording.capitals) != nil { row.first = head.capitalized }
        return row
    }

    /// The composer, if the text is nothing but his name; a letter may be wrong.
    private func name(_ text: String) -> String? {
        guard text.count > 2, text.count < 48 else { return nil }
        let own = reader.composers(in: text) ?? [], words = text.split { !$0.isLetter && !"'’.-".contains($0) }
        // In capitals, or with a given name that the list has, he may have more names: "JOHANN FRIEDRICH BURGMÜLLER".
        let isLikely = words.count < 6 && !text.contains(where: \.isNumber) && own.first.map { text == text.uppercased() || reader.hasGiven(text, $0) } ?? false
        return (own.first { reader.isName(text, $0) } ?? (isLikely ? own.first : nil) ?? reader.near(text)).map(reader.list.name)
    }

    /// The rows as entries. A composer alone in a row, or in front of one, is that of the rows below without a name (or above them); a title may go on in a second row.
    private func entries(_ columns: [[Row]], _ last: String?, _ isBelow: Bool) -> (lines: [String], last: String?) {
        let all = columns.joined(), pages = all.count { $0.isEntry }, hasPages = pages * 2 > all.count { !$0.isHeading } || pages > 5 && pages * 3 > all.count { !$0.isHeading }
        // Between lines of music only the numbers of the works say something.
        let onlyWorks = !hasPages && all.count { $0.hasWork } > 7 && !composer.isEmpty
        // Where the composers stand behind the titles, a row without a known one has one that the list does not know.
        let behind = all.count { $0.first == nil && !$0.names.isEmpty }, isBehind = behind > all.count { $0.first != nil } && behind * 5 > all.count
        var out: [String] = [], now = last, waiting: [Int] = []
        func add(_ row: Row) {
            guard row.text.count(where: \.isLetter) > 2, !onlyWorks || row.hasWork else { return }
            if !isBehind, let first = row.first { now = first }
            // "Happy Farmer / Schumany"
            if isBehind, row.names.isEmpty, let cell = row.text.range(of: " / ", options: .backwards), let name = name(String(row.text[cell.upperBound...])) { return out.append(row.text[..<cell.lowerBound] + " / " + name) }
            if row.first != nil || !row.names.isEmpty || isBehind { out.append(row.text) } else if isBelow { waiting.append(out.count); out.append(row.text) } else { out.append(now.map { "\($0): \(row.text)" } ?? row.text) }
        }
        for rows in columns {
            var open: Row?
            // A row that begins where many entries begin is one, though its page was not read.
            let lefts = rows.filter(\.isEntry).map(\.left)
            func isAligned(_ row: Row) -> Bool { lefts.count { abs($0 - row.left) < 0.012 } * 5 > lefts.count && lefts.count > 4 }
            /// The title is not at its end, or the next row begins in the middle of one.
            func goesOn(_ row: Row, _ next: Row) -> Bool {
                // What stands apart is a heading.
                guard next.line - row.line < 2.4 else { return false }
                return isAligned(row) ? isCut(row, next) : true
            }
            func isCut(_ row: Row, _ next: Row) -> Bool {
                row.text.firstMatch(of: Wording.cut) != nil || next.text.firstMatch(of: Wording.middle) != nil || next.left > row.left + 0.012
            }
            for var row in rows {
                // "(French, 1668-1733)", "(The Butterflies)": of the row above.
                if row.text.hasPrefix("("), !row.isEntry { continue }
                if row.isHeading {
                    if isBelow { for at in waiting { out[at] = "\(row.first!): \(out[at])" }; waiting = [] } else { now = row.first }
                    open = nil
                    continue
                }
                if let before = open {
                    open = nil
                    // The second row of a title has no composer and no work of its own.
                    if row.first == nil, !row.isNumbered, !(before.hasWork && row.hasWork), before.names.isEmpty || row.names.isEmpty, goesOn(before, row) {
                        let text = before.text + " " + row.text
                        row = Row(text: text, isEntry: row.isEntry, isNumbered: before.isNumbered, first: before.first, names: before.names + row.names, hasWork: before.hasWork || row.hasWork, left: before.left, line: row.line)
                    } else if before.hasWork || before.first != nil || isAligned(before) || before.isNumbered && !before.names.isEmpty { add(before) }
                }
                if hasPages, !row.isEntry { open = row } else { add(row) }
            }
            if let open, open.hasWork || open.first != nil || isAligned(open) { add(open) }
        }
        return (out, now)
    }
}

/// How contents pages are printed. Made once: a pattern in a function is built anew at each call.
private enum Wording {
    nonisolated(unsafe) static let heading = #/(?i)[\s\/]*(?:(?:table of )?contents?|index|inhalt(?:sverzeichnis)?|table(?: des matières)?|indice|pages?|seite|compos(?:er|itions?)|title|pieces?|vol(?:ume)?|book|of|no|[ivx\d]{1,3}|[\s\/.:,])+/#
    nonisolated(unsafe) static let pageInFront = #/^\s*\d{1,3}[\s\/]+\p{L}/#
    nonisolated(unsafe) static let imprint = #/(?i)\b(?:ltd|corporation|publish(?:ers?|ing)|verlag|printed|copyright|[ée]ditions?|company)\b|&\s*co\b/#
    nonisolated(unsafe) static let other = #/(?i)^[\s\/]*(?:(?:the )?(?:baroque|classical|classic|romantic|contemporary|modern|impressionis\w*|renaissance|(?:20th|21st|twentieth)[ \-]century)(?: (?:era|period|music|composers|compositions))?[\s\/]*(?:\(.*|\d.*)?$|(?:preface|foreword|vorwort|pr[ée]face|introduction|einleitung|acknowledg\w+|about (?:the|this)|glossary|bibliograph\w+|biograph\w+|bemerkungen|critical notes|kritischer|dictionary of|alphabetical|classified index|index of|the periods|copyright|printed in|price \d|library no|all rights|©))/#
    nonisolated(unsafe) static let dots = #/[.·•…_]{2,}|(?:\s[.·•…,\-–*]){1,}(?=\s|$)/#
    nonisolated(unsafe) static let ditto = #/(?:["“”„″]|\b66)\s+([\dIl]{1,3})\s*,\s*(?:["“”„″]|\b66)\s+([\dIl]{1,3})\b/#
    nonisolated(unsafe) static let raisedNo = #/\b[Nn]\s?[º°?"'*]{1,2}\.?\s*(?=[\dIl])/#
    nonisolated(unsafe) static let numberAsLetters = #/(?i:\b(op|opus|no|nr|bwv|woo|k|kv|d)\b)([.,]?\s*)([\dIlO|]{1,4})(?![\p{L}\d])/#
    nonisolated(unsafe) static let pageAsLetters = #/(^|[\s\/])([\dIlO|]{1,3})[\s\/.]*$/#
    nonisolated(unsafe) static let leadingPage = #/^\s*\d{1,3}[\s\/]+(?=\p{L})/#
    nonisolated(unsafe) static let page = #/(?:^|[\s\/.)])(\d{1,3})[\s\/.]*$/#
    nonisolated(unsafe) static let number = #/(?i)(?:\b(?:op|opus|no|nr|nos|k|kv|bwv|hwv|woo|d|hob|anh|anhang|app|appendix|l|s|h|book|vol)\.?|[:,\-–&])\s*$/#
    nonisolated(unsafe) static let grade = #/\s\/\s*\p{L}[\s\/.]*$/#
    nonisolated(unsafe) static let pageInside = #/[\p{L})’'!]\s*(?:\/\s*)?\.?\d{1,3}\s*\/\s*(?:\d{1,2}\.\s*)?\p{L}{2}/#
    nonisolated(unsafe) static let numberInside = #/(?i)\b(?:op|opus|no|nr|bwv|woo|k|kv|d|hob)\.?\s*\d{1,3}\s*\//#
    nonisolated(unsafe) static let place = #/^[\s\/]*(\d{1,3})\s*[.)\/]\s*/#
    nonisolated(unsafe) static let cells = #/(?:\s*\/\s*)+/#
    nonisolated(unsafe) static let years = #/\s*[(\[][^()\[\]]*\d{4}[^()\[\]]*[)\]]?/#
    nonisolated(unsafe) static let surnameFirst = #/\p{Lu}[\p{L}'’\-]{2,},\s+\p{Lu}[\p{L}.'’ \-]{1,40}/#
    nonisolated(unsafe) static let endOfName = #/[:\/]|(?i:,?\s*\b(?:op|opus|no|nr|bwv|woo|kv|hob)\b)/#
    nonisolated(unsafe) static let initials = #/\p{Lu}[\p{L}'’\-]{2,},?\s+(?:\p{L}{2,}\s+)?(?:\p{Lu}\.?[\s\-]*)+|\p{Lu}[\p{Lu}'’\-]{2,},\s+\p{L}{2,}/#
    nonisolated(unsafe) static let capitals = #/\p{Lu}[\p{Lu}'’\-]{3,}/#
    nonisolated(unsafe) static let cut = #/(?i)(?:[,\-–:]|\b(?:from|of|and|the|in|for|by|de|la|le|aus|und|der|on|a))$/#
    nonisolated(unsafe) static let middle = #/^(?:\p{Ll}|[(“"„]|(?i:op|no|nr|bwv|k|kv|d)\b\.?\s*\d)/#
}
