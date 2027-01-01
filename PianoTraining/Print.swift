import CoreGraphics
import CoreText
import Foundation
import Verovio

/// A score as pages to print, in the look of Henle's editions. Verovio lays out the lines of the whole file; the heads, the pages and
/// their turns are made here. Lengths are millimetres on paper, those of a line hundredths of one.
struct PrintedScore: @unchecked Sendable {
    enum Paper: String, CaseIterable, Codable, Identifiable {
        case a4 = "A4", booklet = "A3 booklet", henle = "Henle's size"
        var id: Self { self }
        /// One page, and the sheet that goes through the printer.
        var page: CGSize { self == .henle ? CGSize(width: 235, height: 310) : CGSize(width: 210, height: 297) }
        var sheet: CGSize { self == .booklet ? CGSize(width: 420, height: 297) : page }

        /// So many pages on the sides of the sheets, from left to right: each by its number from 0, or nothing.
        func sides(_ count: Int, startsLeft: Bool = false) -> [[Int?]] {
            guard self == .booklet else { return (0..<count).map { [$0] } }
            if count == 1 { return [[nil, 0]] }
            if count == 2 { return [[0, 1]] }
            let skip = startsLeft ? 1 : 0, all = (count + skip + 3) / 4 * 4
            func page(_ slot: Int) -> Int? { let own = slot - 1 - skip; return (0..<count).contains(own) ? own : nil }
            return (0..<all / 4).flatMap { [[page(all - 2 * $0), page(1 + 2 * $0)], [page(2 + 2 * $0), page(all - 1 - 2 * $0)]] }
        }
    }
    struct Unprintable: Error, CustomStringConvertible { let description: String }

    /// How high a staff is: on A4 the same share of the page as at Henle.
    static let sizes = 5.0...10.0, size = 6.5

    /// A line of the music on its page: `y` moves it down.
    struct Placed { let line: Int, y: CGFloat }

    let paper: Paper, title: String, subtitle: String, right: [String], foot: String
    fileprivate(set) var lines: [Line]
    private(set) var pages: [[Placed]] = []
    /// The first page is a left one, inside a booklet.
    private(set) var startsLeft = false
    /// The bars of which a note is not on the page, by their numbers there: an upbeat is 0.
    let missing: [Int]
    private let places: [String: String]
    /// How long, in quarters, a hand is free where a page ends.
    private(set) var rests: [Double] = []

    /// The pages of a file as a PDF. `fingers`: the user's own, by the note (Printable.places).
    static func pdf(of file: Data, title: String, composer: String, source: String = "", paper: Paper = .a4, size: Double = size, fingers: [String: String] = [:]) async throws -> Data {
        try await Task.detached(priority: .userInitiated) { try PrintedScore(file, title: title, composer: composer, source: source, paper: paper, size: size, fingers: fingers).pdf() }.value
    }

    init(_ file: Data, title: String, composer: String, source: String = "", paper: Paper = .a4, size: Double = size, fingers: [String: String] = [:], numbers: BarNumbers = .lines) throws {
        let score = try Printable(file, fingers), (name, below, number) = Self.names(title.isEmpty ? score.title : title)
        self.paper = paper
        // The file's own second title, where it says more than the first one.
        let words = { (text: String) in Set(PieceList.split(text)) }, more = words(score.subtitle), isKnown = 2 * more.subtracting(words(title + " " + composer)).count < more.count
        (self.title, subtitle) = (name, ([below, isKnown ? "" : score.subtitle] as [String]).filter { !$0.isEmpty }.joined(separator: " · "))
        right = [composer.isEmpty ? score.composer : composer, score.arranger, number].filter { !$0.isEmpty }
        places = Dictionary(score.notes.filter { !$0.place.isEmpty }.map { ($0.id, $0.place) }) { first, _ in first }
        foot = [source.isEmpty ? score.source : source, score.rights].filter { !$0.isEmpty }.joined(separator: " · ")
        let width = (paper.page.width - 2 * Self.side) * 100
        lines = try PrintEngraver.shared.lines(score, width: width, size: size, numbers: numbers)
        let drawn = Set(lines.flatMap(\.notes)), drawnBars = lines.reduce(0) { $0 + $1.bars.count }
        missing = (drawnBars != score.count ? Array(0..<score.count) : Array(Set(score.notes.filter { $0.bar >= 0 && !drawn.contains($0.id) }.map(\.bar))).sorted()).map { $0 + score.first }
        for line in lines.indices { lines[line].fit(width, size) }
        breakPages(score.rests, size)
    }

    /// "Nocturne, Op. 9 No. 2": the name in the middle, the number at the right; what else there is under the name.
    static func names(_ title: String) -> (name: String, below: String, number: String) {
        let parts = title.components(separatedBy: ", "), isNumber = { (part: String) in part.range(of: #"^((Op(us|\.)|No\.|K(V|\.|k\.)?|BWV|BuxWV|WoO|D\.|S\.|L\.|HWV|RV|BB|Sz\.?|Wq|H\.|P\.|B\.|Anh\.?) ?\d|Op\. ?posth|Hob\.? ?[XVI]+)"#, options: [.regularExpression, .caseInsensitive]) != nil }
        let names = parts.filter { !isNumber($0) }, numbers = parts.filter(isNumber)
        guard let first = names.first else { return (title, "", "") }
        return (first, names.dropFirst().joined(separator: ", "), numbers.joined(separator: ", "))
    }

    // MARK: Pages

    static let side = 14.0, top = 17.0, bottom = 15.0
    /// Where the music begins on the first page.
    private var head: CGFloat { max(title.isEmpty ? 0 : subtitle.isEmpty ? 34 : 40, right.isEmpty ? 0 : 26 + 5.5 * CGFloat(right.count)) }

    /// The least room between two lines, the usual one and the most, from staff to staff.
    private static func rooms(_ size: Double) -> (least: CGFloat, usual: CGFloat, most: CGFloat) { (1.2 * size, 1.7 * size, 3.2 * size) }

    /// The lines of a page one under the other: the room between the staves is the same where the signs allow it. Nil: too many.
    /// `cost`: how far it is from a page that is just full.
    private func place(_ range: Range<Int>, _ size: Double) -> (rows: [Placed], cost: Double)? {
        let top = range.lowerBound == 0 ? max(Self.top, head) : Self.top, height = paper.page.height - Self.bottom - top
        let own = range.map { lines[$0] }, gap = 0.22 * size
        // The first staff may stand as high as the signs over it leave room.
        let first = max(range.lowerBound == 0 ? 0 : 3, own[0].staves.first! - own[0].top), last = own.last!.bottom - own.last!.staves.last!
        let inner = own.reduce(0) { $0 + $1.staves.last! - $1.staves.first! }
        let needs = zip(own, own.dropFirst()).map { ($0.bottom - $0.staves.last!) + ($1.staves.first! - $1.top) + gap }
        let (least, usual, most) = Self.rooms(size), free = height - first - last - inner
        func used(_ room: CGFloat) -> CGFloat { needs.reduce(0) { $0 + max($1, room) } }
        guard used(least) <= free || range.count == 1 else { return nil }
        var (low, high) = (least, most)
        if used(most) <= free { low = most } else { for _ in 0..<30 { let middle = (low + high) / 2; if used(middle) <= free { low = middle } else { high = middle } } }
        // A page that would stay half empty is not pulled apart.
        let room = low >= most && !needs.isEmpty && used(most) < 0.8 * free ? 1.15 * usual : low
        var y = top + first, rows: [Placed] = []
        for (number, line) in own.enumerated() {
            rows.append(Placed(line: range.lowerBound + number, y: y - line.staves.first!))
            y += line.staves.last! - line.staves.first! + (number < needs.count ? max(needs[number], room) : 0)
        }
        let empty = Double((free - used(usual)) / height)
        return (rows, empty > 0 ? 8 * empty * empty : 2 * pow(Double((usual - low) / usual), 2))
    }

    /// Where the pages end: filled evenly, and at a turn a hand rests.
    private mutating func breakPages(_ rests: [Double], _ size: Double) {
        guard !lines.isEmpty else { return }
        let ends = lines.reduce(into: [0]) { $0.append($0.last! + $1.bars.count) }
        func choose(_ startsLeft: Bool) -> (cost: Double, pages: [[Placed]]) {
            // Of each number of lines on so many pages the best way.
            var best: [Int: [Int: (cost: Double, from: Int, rows: [Placed])]] = [0: [0: (0, 0, [])]]
            for end in 1...lines.count {
                for start in stride(from: end - 1, through: max(0, end - 16), by: -1) {
                    guard let (rows, own) = place(start..<end, size) else { break }
                    for (page, before) in best[start] ?? [:] {
                        let isLast = end == lines.count, isTurn = !isLast && (page % 2 == 0) != startsLeft
                        var cost = before.cost + 0.7 + (isLast ? (page > 0 ? 1.2 / Double(end - start) : 0) + 0.25 * own : own)
                        if isTurn { cost += 0.8 * max(0, 1 - rests[ends[end] - 1] / 2) }
                        if cost < best[end]?[page + 1]?.cost ?? .infinity { best[end, default: [:]][page + 1] = (cost, start, rows) }
                    }
                }
            }
            guard var (page, last) = best[lines.count]?.min(by: { $0.value.cost < $1.value.cost }) else { return (.infinity, []) }
            var out = [last.rows], cost = last.cost
            while last.from > 0 { page -= 1; last = best[last.from]![page]!; out.insert(last.rows, at: 0) }
            if startsLeft, out.count > 2, (out.count + 4) / 4 > (out.count + 3) / 4 { cost += 100 }
            return (cost, out)
        }
        var chosen = choose(false)
        if paper == .booklet {
            let left = choose(true)
            if left.pages.count <= 2 || left.cost + Double(left.pages.count / 2) * 0.2 < chosen.cost + Double(chosen.pages.count / 2) * 0.2 { (chosen, startsLeft) = (left, true) }
        }
        pages = chosen.pages
        self.rests = pages.map { rests[ends[($0.last?.line ?? 0) + 1] - 1] }
    }

    /// What goes on each side of the sheets, from left to right: the pages by their number from 0, or nothing.
    var sides: [[Int?]] { paper.sides(pages.count, startsLeft: startsLeft) }

    /// The note next to a point of a page, and where it stands, in millimetres.
    func note(at point: CGPoint, on page: Int) -> (place: String, box: CGRect)? {
        notes(on: page).map { ($0, hypot($0.box.midX - point.x, $0.box.midY - point.y)) }.filter { $0.1 < 4 }.min { $0.1 < $1.1 }?.0
    }
    func box(of place: String, on page: Int) -> CGRect? { notes(on: page).first { $0.place == place }?.box }

    private func notes(on page: Int) -> [(place: String, box: CGRect)] {
        pages[page].flatMap { row -> [(place: String, box: CGRect)] in
            let line = lines[row.line]
            return line.marks.compactMap { mark -> (place: String, box: CGRect)? in
                guard line.groups[mark.group].kind == "notehead", let place = line.groups[mark.group].parent.flatMap({ places[line.groups[$0].id] }) else { return nil }
                return (place, mark.box.applying(CGAffineTransform(scaleX: line.scale, y: line.scale)).offsetBy(dx: Self.side, dy: row.y))
            }
        }
    }

    // MARK: Drawing

    static let point = 72 / 25.4

    func pdf() throws -> Data {
        let out = NSMutableData(), size = paper.sheet
        var box = CGRect(x: 0, y: 0, width: size.width * Self.point, height: size.height * Self.point)
        guard let consumer = CGDataConsumer(data: out), let context = CGContext(consumer: consumer, mediaBox: &box, [kCGPDFContextTitle: title] as CFDictionary) else { throw Unprintable(description: "no PDF") }
        for side in sides {
            context.beginPDFPage(nil)
            context.translateBy(x: 0, y: box.height)
            context.scaleBy(x: Self.point, y: -Self.point)
            for (place, page) in side.enumerated() {
                guard let page else { continue }
                context.saveGState()
                context.translateBy(x: CGFloat(place) * paper.page.width, y: 0)
                draw(page, in: context)
                context.restoreGState()    // no fault: a side begins with a fresh state, and only its second page is moved
            }
            context.endPDFPage()
        }
        context.closePDF()
        return out as Data
    }

    /// One page, in millimetres from its upper left corner.
    func draw(_ page: Int, in context: CGContext) {
        context.setFillColor(gray: 0, alpha: 1)
        context.setStrokeColor(gray: 0, alpha: 1)
        let width = paper.page.width, middle = width / 2, scale = width / 235
        func write(_ text: String, _ size: CGFloat, _ x: CGFloat, _ y: CGFloat, _ anchor: CGFloat, _ font: PrintFonts.Cut = .regular, most: CGFloat? = nil) {
            guard !text.isEmpty else { return }
            // Sizes in points, as printers count them.
            var line = PrintFonts.line(text, font, size / Self.point), own = CTLineGetTypographicBounds(line, nil, nil, nil)
            if let most, own > most { line = PrintFonts.line(text, font, size / Self.point * most / own); own = most }
            PrintFonts.draw(line, at: CGPoint(x: x - anchor * own, y: y), in: context)
        }
        if page == 0 {
            write(title, 27 * scale, middle, 21, 0.5, most: width - 50)
            write(subtitle, 12.5 * scale, middle, 29, 0.5, most: width - 2 * Self.side)
            for (row, text) in right.enumerated() { write(text, 12 * scale, width - Self.side, head - 5.5 * CGFloat(right.count - row), 1, most: width / 2) }
            write(foot, 7.5, middle, paper.page.height - 8, 0.5, most: width - 2 * Self.side)
        }
        if pages.count > 1 { write("\(page + 1)", 13, (page % 2 == 0) != startsLeft ? width - Self.side : Self.side, 12, (page % 2 == 0) != startsLeft ? 1 : 0, .bold) }
        for row in pages[page] {
            context.saveGState()
            context.translateBy(x: Self.side, y: row.y)
            lines[row.line].draw(in: context)
            context.restoreGState()
        }
    }
}

// MARK: - The file

/// A MusicXML or MEI file as Verovio can print all of it: without what stops it, and with what it would pass over written in another way.
struct Printable {
    /// A note that is to be seen, its bar, and its place for the user's fingerings: in MusicXML its bar, its time there and its key,
    /// "12:480:64". The bar is -1 for a rest and what is hidden.
    struct Note { let id: String, bar: Int, place: String }
    private(set) var title = "", subtitle = "", composer = "", arranger = "", source = "", rights = ""
    let root: Node
    /// An MEI file stays text: its words stand between signs, in an order that `Node` does not keep.
    private var mei: String?
    fileprivate(set) var count = 0, notes: [Note] = []
    /// The number of its first bar.
    private(set) var first = 1
    /// After each bar: how long, in quarters, a hand is free there.
    fileprivate(set) var rests: [Double] = []

    init(_ file: Data, _ fingers: [String: String] = [:]) throws {
        let data = try Zip.score(file)
        if Self.isMEI(data) {
            let text = Self.cleaned(String(decoding: data, as: UTF8.self), fingers)
            guard let own = Node.read(Data(text.utf8)) else { throw PrintedScore.Unprintable(description: "a damaged MEI file") }
            (root, mei) = (own, Self.placeFingers(text, own))
            read(own)
            return
        }
        guard let own = Node.read(data) else { throw PrintedScore.Unprintable(description: "neither MusicXML nor MEI") }
        root = own.name == "score-timewise" ? Self.byParts(own) : own
        guard root.name == "score-partwise", !root.all("part/measure").isEmpty else { throw PrintedScore.Unprintable(description: "not a MusicXML file") }
        title = Self.line(root.text("work/work-title") ?? root.text("movement-title"))
        composer = Self.line(root.all("identification/creator").first { $0.attributes["type"] == "composer" }?.text)
        (source, rights) = (Self.line(root.text("identification/source")), Self.line(root.text("identification/rights")))
        for credit in root.all("credit") {
            let words = Self.line(credit.all("credit-words").map(\.text).joined(separator: " "))
            switch credit.text("credit-type") {
            case "subtitle": subtitle = words
            case "arranger", "lyricist": arranger = [arranger, words].filter { !$0.isEmpty }.joined(separator: ", ")
            // Without a type: at the right who made it, else what stands under the title.
            case nil where credit.attributes["page"] ?? "1" == "1" && !words.isEmpty && ![title, composer, rights].contains(words):
                if credit.first("credit-words")?.attributes["justify"] == "right" { if composer.isEmpty { composer = words } else { arranger = [arranger, words].filter { !$0.isEmpty }.joined(separator: ", ") } } else if title.isEmpty { title = words } else { subtitle = [subtitle, words].filter { !$0.isEmpty }.joined(separator: " · ") }
            default: break
            }
        }
        root.children.removeAll { ["credit", "defaults"].contains($0.name) }
        name()
        root.all("part").forEach(Sheet.partGroups)
        // The app counts the bars, as on the page of the piece.
        first = (try? Sheet(root))?.number(0) ?? 1
        for part in root.all("part") {
            clean(part)
            for (bar, measure) in part.all("measure").enumerated() {
                measure.attributes["number"] = "\(first + bar)"
                measure.attributes["implicit"] = first + bar > 0 ? nil : "yes"
            }
        }
        rests = Self.rests(root)
        for part in root.all("part") {
            for (bar, note, tick) in Self.notes(part) {
                let id = "n\(notes.count)", place = Self.key(note).map { "\(bar):\(tick):\($0)" } ?? ""
                note.attributes["id"] = id
                notes.append(Note(id: id, bar: note.first("pitch") == nil && note.first("unpitched") == nil || note.attributes["print-object"] == "no" ? -1 : bar, place: place))
                if !place.isEmpty, let finger = fingers[place] { Self.finger(note, finger) }
            }
            count = max(count, part.all("measure").count)
        }
        // Two parts of one staff each are a piano, as in Sheet.
        let parts = root.all("part"), isPair = parts.count == 2 && !root.every("staves").contains { Int($0.text) ?? 1 > 1 }
        for (number, part) in parts.enumerated() { Self.placeFingers(part, isLeft: isPair && number == 1) }
    }

    /// Fingers stand above the notes of the right hand and below those of the left one, where the file does not say another place.
    private static func placeFingers(_ part: Node, isLeft: Bool) {
        for measure in part.all("measure") {
            // The hand of a voice is the staff on which most of its notes stand.
            let voices = Dictionary(grouping: measure.all("note").filter { $0.first("pitch") != nil }) { $0.text("voice") ?? "1" }
            for notes in voices.values {
                let isBelow = isLeft || 2 * notes.count { $0.number("staff") ?? 1 > 1 } > notes.count
                for note in notes {
                    guard let own = Sheet.finger(note), let finger = note.first("notations/technical/fingering") else { continue }
                    // One finger after the other stands in one line, as on the page.
                    finger.text = own
                    for technical in note.all("notations/technical") { technical.children.removeAll { $0.name == "fingering" && $0 !== finger } }
                    if finger.attributes["placement"] == nil { finger.attributes["placement"] = isBelow ? "below" : "above" }
                }
            }
        }
    }

    /// The file for Verovio, with lines that begin at these bars.
    func text(_ begins: [Int] = []) -> String {
        if let mei {
            // Bars of a variant that is not printed stand between the others.
            let numbers = Set(begins.filter { $0 > 0 && $0 < bars.count }.map { bars[$0] })
            let parts = mei.components(separatedBy: "<measure ")
            return parts[0] + parts.dropFirst().enumerated().map { (numbers.contains($0.offset) ? "<sb/>" : "") + "<measure " + $0.element }.joined()
        }
        for part in root.all("part") {
            let bars = part.all("measure")
            for (bar, measure) in bars.enumerated() {
                measure.children.removeAll { $0.name == "print" }
                if bar > 0, begins.contains(bar) {
                    Self.moveStars(from: measure, to: bars[bar - 1])
                    measure.children.insert(Node("print", ["new-system": "yes"]), at: 0)
                }
            }
        }
        return root.xml
    }

    /// The star of a pedal that goes up with the first note of a line stands at the end of the line before (Sheet.Sign.parted).
    private static func moveStars(from bar: Node, to before: Node) {
        func step(_ e: Node) -> Double {
            guard ["note", "backup", "forward"].contains(e.name), e.first("chord") == nil, e.first("grace") == nil else { return 0 }
            return (Double(e.text("duration") ?? "") ?? 0) * (e.name == "backup" ? -1 : 1)
        }
        var now = 0.0, stars: [Node] = []
        bar.children = bar.children.filter { e in
            now += step(e)
            guard now == 0, e.name == "direction", e.number("offset") ?? 0 == 0, let pedal = e.first("direction-type/pedal"), let type = pedal.attributes["type"], ["stop", "change"].contains(type) else { return true }
            let star = e.copy()
            star.first("direction-type/pedal")!.attributes["type"] = "stop"
            stars.append(star)
            pedal.attributes["type"] = "start"
            return type == "change"
        }
        guard !stars.isEmpty else { return }
        let ends = before.children.reduce(into: [0.0]) { $0.append($0.last! + step($1)) }, rest = Int(ends.max()! - ends.last!)
        before.children += (rest > 0 ? [Node("forward", [:], [Node("duration", text: "\(rest)")])] : []) + stars
    }

    // MARK: MEI

    static func isMEI(_ file: Data) -> Bool { file.prefix(3000).range(of: Data("<mei".utf8)) != nil }

    /// The bars that are printed, by their number among all in the file.
    private var bars: [Int] = []

    /// Without the lines and pages of the edition, bar numbers that would stand there twice, and a metre that is written again; every note has a name.
    private static func cleaned(_ text: String, _ fingers: [String: String]) -> String {
        var text = change(text, #"<(sb|pb|mNum)\b[^>]*/>|<(sb|pb|mNum)\b[^>]*>.*?</\2>"#) { _ in "" }, metre: String?, number = 0
        text = change(text, #"<scoreDef\b[^>]*>"#) { own in
            func value(_ key: String) -> String? { own.range(of: "\\b" + key + #"="[^"]*""#, options: .regularExpression).map { String(own[$0]) } }
            guard let count = value("meter\\.count") else { return own }
            let new = count + (value("meter\\.unit") ?? "")
            defer { metre = new }
            return new == metre ? own.replacingOccurrences(of: #"\s+meter\.(count|unit|sym)="[^"]*""#, with: "", options: .regularExpression) : own
        }
        text = change(text, #"<note\b[^>]*>"#) { own in
            number += 1
            return own.contains("xml:id=") ? own : "<note xml:id=\"print-\(number)\"" + own.dropFirst(5)
        }
        guard !fingers.isEmpty else { return text }
        // A finger stands in the bar of its note.
        return text.components(separatedBy: "</measure>").map { bar in
            var bar = bar
            for (note, finger) in fingers where bar.contains("xml:id=\"\(note)\"") {
                bar = change(bar, "<fing\\b[^>]*startid=\"#" + NSRegularExpression.escapedPattern(for: note) + "\"[^>]*>.*?</fing>") { _ in "" }
                if !finger.isEmpty { bar += "<fing startid=\"#\(note)\">\(finger)</fing>" }
            }
            return bar
        }.joined(separator: "</measure>")
    }

    /// As those of MusicXML, by the staff of their note.
    private static func placeFingers(_ text: String, _ root: Node) -> String {
        let left = Set(root.every("staff").filter { $0.attributes["n"] == "2" }.flatMap { $0.every("note") }.compactMap { $0.attributes["xml:id"] })
        return change(text, #"<fing\b[^>]*>"#) { own in
            guard !own.contains(" place="), let note = own.components(separatedBy: "startid=\"#").last?.components(separatedBy: "\"").first, left.contains(note) else { return own }
            return "<fing place=\"below\"" + own.dropFirst(5)
        }
    }

    private static func change(_ text: String, _ pattern: String, _ new: (String) -> String) -> String {
        guard let sign = try? NSRegularExpression(pattern: pattern, options: .dotMatchesLineSeparators) else { return text }
        let whole = text as NSString
        var out = "", at = 0
        for found in sign.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
            out += whole.substring(with: NSRange(location: at, length: found.range.location - at)) + new(whole.substring(with: found.range))
            at = NSMaxRange(found.range)
        }
        return out + whole.substring(from: at)
    }

    private mutating func read(_ root: Node) {
        let head = root.first("meiHead/fileDesc/titleStmt")
        title = Self.line(head?.all("title").first?.text)
        let marked = head?.every("persName").first { $0.attributes["role"] == "composer" }, named = head?.first("composer")
        composer = Self.line((marked ?? named?.every("persName").first ?? named)?.text)
        var number = -1, hands: [String: [(before: Double, after: Double)]] = [:]
        func walk(_ node: Node, _ isShown: Bool) {
            if node.name == "measure" {
                number += 1
                if isShown { bars.append(number); bar(node, bars.count - 1) }
                return
            }
            for (child, shown) in Self.printed(node) { walk(child, isShown && shown) }
        }
        /// The notes of a bar, and when each hand is free in it.
        func bar(_ measure: Node, _ place: Int) {
            var staves: [(name: String, first: Double, end: Double)] = [], longest = 0.0
            func staff(_ node: Node) {
                guard node.name == "staff" else { return Self.printed(node).filter(\.isShown).forEach { staff($0.node) } }
                var first = Double.infinity, end = 0.0
                for layer in node.every("layer") {
                    var now = 0.0
                    func go(_ node: Node, _ ratio: Double, _ chord: Double?) {
                        let isGrace = node.attributes["grace"] != nil, dots = Double(node.number(of: "dots"))
                        var own = 0.0
                        if let written = node.attributes["dur"].flatMap(Double.init), written > 0 { own = 4 / written * (2 - pow(0.5, dots)) * ratio }
                        switch node.name {
                        case "note":
                            if let id = node.attributes["xml:id"] { notes.append(Note(id: id, bar: node.attributes["visible"] == "false" ? -1 : place, place: id)) }
                            guard !isGrace else { return }
                            (first, end) = (min(first, now), max(end, now + (chord ?? own)))
                            if chord == nil { now += own }
                        case "chord":
                            for (child, isShown) in Self.printed(node) where isShown { go(child, ratio, isGrace ? 0 : own) }
                            if !isGrace { now += own }
                        case "rest", "space": now += own
                        case "tuplet":
                            let part = Double(max(1, node.number(of: "numbase"))) / Double(max(1, node.number(of: "num")))
                            for (child, isShown) in Self.printed(node) where isShown { go(child, ratio * part, chord) }
                        default: for (child, isShown) in Self.printed(node) where isShown { go(child, ratio, chord) }
                        }
                    }
                    go(layer, 1, nil)
                    longest = max(longest, now)
                }
                staves.append((node.attributes["n"] ?? "", first, end))
            }
            for (child, isShown) in Self.printed(measure) where isShown { staff(child) }
            for own in staves {
                while hands[own.name, default: []].count < place { hands[own.name, default: []].append((0, 0)) }
                hands[own.name, default: []].append((own.first.isFinite ? own.first : longest, longest - own.end))
            }
        }
        walk(root, true)
        count = bars.count
        rests = Self.free(hands, count)
    }

    /// Of several readings Verovio prints the first one.
    private static func printed(_ node: Node) -> [(node: Node, isShown: Bool)] {
        node.children.enumerated().map { ($0.element, !["app", "choice"].contains(node.name) || $0.offset == (node.children.firstIndex { $0.name == "lem" } ?? 0)) }
    }

    // MARK: MusicXML

    /// The notes with their bars and their times there, 480 to a quarter.
    static func notes(_ part: Node) -> [(bar: Int, note: Node, tick: Int)] {
        var out: [(bar: Int, note: Node, tick: Int)] = [], divisions = 1.0
        for (bar, measure) in part.all("measure").enumerated() {
            var now = 0.0, last = 0.0
            for e in measure.children {
                let length = (e.text("duration").flatMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0) * 480 / divisions
                switch e.name {
                case "attributes": if let own = e.number("divisions"), own > 0 { divisions = Double(own) }
                case "backup": now -= length
                case "forward": now += length
                case "note":
                    let isChord = e.first("chord") != nil
                    out.append((bar, e, Int((isChord ? last : now).rounded())))
                    if !isChord, e.first("grace") == nil { (last, now) = (now, now + length) } else if !isChord { last = now }
                default: break
                }
            }
        }
        return out
    }

    static func key(_ note: Node) -> Int? {
        guard let step = note.text("pitch/step").flatMap({ ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11][$0.trimmingCharacters(in: .whitespacesAndNewlines)] }), let octave = note.number("pitch/octave") else { return nil }
        return 12 * (octave + 1) + step + (note.number("pitch/alter") ?? 0)
    }

    private static func line(_ text: String?) -> String { (text ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    private static func byParts(_ root: Node) -> Node {
        var parts: [String: Node] = [:], order: [Node] = []
        for bar in root.all("measure") {
            for own in bar.all("part") {
                let id = own.attributes["id"] ?? "", part = parts[id] ?? { let new = Node("part", ["id": id]); parts[id] = new; order.append(new); return new }()
                part.children.append(Node("measure", bar.attributes, own.children))
            }
        }
        return Node("score-partwise", root.attributes, root.children.filter { $0.name != "measure" } + order)
    }

    /// One instrument has no name beside its lines, and its first line stands in a little. Two parts of one staff each are a piano, as in Sheet.
    private func name() {
        let all = root.all("part-list/score-part"), isPair = all.count == 2 && !root.every("staves").contains { Int($0.text) ?? 1 > 1 }
        for part in all { part.children.removeAll { ["part-abbreviation", "part-abbreviation-display"].contains($0.name) || (all.count == 1 || isPair) && ["part-name", "part-name-display"].contains($0.name) } }
        guard all.count == 1 || isPair, let list = root.first("part-list") else { return }
        all[0].children.insert(Node("part-name", text: "\u{2003}\u{2003}"), at: 0)
        list.children = isPair ? [Node("part-group", ["type": "start", "number": "1"], [Node("group-symbol", text: "brace"), Node("group-barline", text: "yes")])] + all + [Node("part-group", ["type": "stop", "number": "1"])] : all
    }

    private static func finger(_ note: Node, _ finger: String) {
        let own = note.first("notations") ?? { let new = Node("notations"); note.children.append(new); return new }()
        for technical in own.all("technical") { technical.children.removeAll { $0.name == "fingering" } }
        if !finger.isEmpty { own.children.append(Node("technical", [:], [Node("fingering", text: finger)])) }
    }

    private func clean(_ part: Node) {
        Self.closeEndings(part.all("measure"))
        for measure in part.all("measure") {
            // Bars that rest or repeat are written out, each with what is in it.
            for own in measure.all("attributes") { own.children.removeAll { $0.name == "measure-style" } }
            for note in measure.all("note") {
                let own = note.all("notations").filter { $0.attributes["print-object"] != "no" }
                note.children.removeAll { $0.name == "notations" }
                // Verovio reads the first fermata and the like in the first of them, and stops at a fret.
                if !own.isEmpty { note.children.append(Node("notations", [:], own.flatMap(\.children))) }
                for technical in note.all("notations/technical") { technical.children.removeAll { ["fret", "string"].contains($0.name) } }
            }
            measure.children = measure.children.flatMap { child -> [Node] in
                switch child.name {
                case "print": return []
                // The labels of an analysis: Verovio stops at them.
                case "harmony": return child.first("root") == nil || child.first("numeral") != nil || child.first("function") != nil ? [] : [child]
                case "direction": return Self.split(child)
                // Some files write the dynamics as words to sing.
                case "note":
                    let sung = child.all("lyric").filter { Self.loudness.contains(Self.line($0.text("text"))) }
                    guard !sung.isEmpty, child.first("chord") == nil else { return [child] }
                    child.children.removeAll { own in sung.contains { $0 === own } }
                    return sung.map { Node("direction", ["placement": "below"], [Node("direction-type", [:], [Node("dynamics", [:], [Node(Self.line($0.text("text")))])])] + child.all("staff").map { $0.copy() }) } + [child]
                default: return [child]
                }
            }
        }
        Self.moveSlurs(part.all("measure"))
        Self.plain(part)
    }

    /// Verovio holds a slur on notes only: one that begins at a rest begins at the next note of its voice, one that ends there ends at the note before.
    private static func moveSlurs(_ bars: [Node]) {
        var last: [String: Node] = [:], waiting: [String: [Node]] = [:]
        func add(_ slurs: [Node], to note: Node) {
            if let own = note.first("notations") { own.children += slurs } else { note.children.append(Node("notations", [:], slurs)) }
        }
        for note in bars.flatMap({ $0.all("note") }) where note.first("chord") == nil {
            let voice = note.text("voice") ?? "1"
            if note.first("rest") == nil {
                if let slurs = waiting.removeValue(forKey: voice) { add(slurs, to: note) }
                last[voice] = note
            } else if let own = note.first("notations") {
                waiting[voice, default: []] += own.children.filter { $0.name == "slur" && $0.attributes["type"] == "start" }
                if let last = last[voice] { add(own.children.filter { $0.name == "slur" && $0.attributes["type"] == "stop" }, to: last) }
                own.children.removeAll { $0.name == "slur" }
            }
        }
    }

    /// An ending that nothing ends goes to the end of its bar, or Verovio leaves it out; its words are its number.
    private static func closeEndings(_ bars: [Node]) {
        var open: [String: Node] = [:]
        func close(_ number: String, _ bar: Node) {
            let line = bar.all("barline").first { $0.attributes["location"] != "left" } ?? { let new = Node("barline", ["location": "right"]); bar.children.append(new); return new }()
            line.children.append(Node("ending", ["number": number, "type": "discontinue"]))
        }
        for bar in bars {
            for ending in bar.all("barline/ending") {
                let number = ending.attributes["number"] ?? "1"
                if ending.attributes["type"] == "start" {
                    if let old = open[number] { close(number, old) }
                    open[number] = bar
                    if ending.text.contains("<") || ending.text.contains("&") { ending.text = number + "." }
                } else { open[number] = nil }
            }
        }
        for (number, bar) in open { close(number, bar) }
    }

    /// No colours, and words in the size and type of the page.
    private static func plain(_ node: Node) {
        node.attributes["color"] = nil
        node.attributes["comment"] = nil
        if node.name != "part" { node.attributes["id"] = nil }
        if !node.children.isEmpty { node.text = "" }
        if ["words", "dynamics", "metronome", "rehearsal", "fingering", "text"].contains(node.name) { for key in ["font-family", "font-size"] { node.attributes[key] = nil } }
        if node.name == "words" { node.text = folded(node.text) }
        node.children.forEach(plain)
    }

    /// Long words in several lines, and "rit. _ _ _ _ _ _" without most of its dashes: neither ends on the page otherwise.
    private static func folded(_ text: String) -> String {
        let text = text.replacingOccurrences(of: #"([_\-–.] ?){7,}"#, with: "- - - ", options: .regularExpression)
        guard text.count > 48 else { return text }
        return text.components(separatedBy: .newlines).map { line in
            line.split(separator: " ").reduce(into: [""]) { lines, word in
                if lines.last!.isEmpty { lines[lines.count - 1] = String(word) } else if lines.last!.count + word.count < 48 { lines[lines.count - 1] += " " + word } else { lines.append(String(word)) }
            }.joined(separator: "\n")
        }.joined(separator: "\n")
    }

    private static let loudness: Set = ["pppp", "ppp", "pp", "p", "mp", "mf", "f", "ff", "fff", "ffff", "fp", "sf", "sfz", "sff", "sffz", "sfp", "sfpp", "rf", "rfz", "fz"]

    /// Verovio reads one pedal, octave line, bracket or letter of a direction, the first one: each gets a direction of its own.
    private static func split(_ direction: Node) -> [Node] {
        let kinds = direction.all("direction-type").flatMap { type in
            type.children.map { child in
                let text = line(child.text)
                return Node("direction-type", type.attributes, [child.name == "words" && loudness.contains(text) ? Node("dynamics", child.attributes.filter { $0.key.hasPrefix("default") || $0.key == "placement" }, [Node(text)]) : child])
            }
        }
        var words = kinds.filter { ["words", "symbol", "metronome", "dynamics", "coda", "segno"].contains($0.children[0].name) && !($0.children[0].name == "words" && line($0.children[0].text).isEmpty) }
        let alone = kinds.filter { ["wedge", "pedal", "octave-shift", "bracket", "dashes", "rehearsal", "principal-voice"].contains($0.children[0].name) }
        let around = direction.children.filter { !["direction-type", "sound"].contains($0.name) }, sound = direction.first("sound")
        func own(_ types: [Node], _ sound: [Node] = []) -> Node { Node("direction", direction.attributes, types + around.map { $0.copy() } + sound) }
        var out: [Node] = []
        if !words.isEmpty {
            // "rit." with a speed for playing is no tempo of its own, and words with a loudness are no dynamics.
            let names = Set(words.map { $0.children[0].name }), text = line(words.first { $0.children[0].name == "words" }?.children[0].text)
            if let sound {
                if names != ["dynamics"], names.contains("words") || !names.contains("dynamics") { sound.attributes["dynamics"] = nil }
                if !names.contains("metronome"), names.contains("dynamics") || text.first?.isLowercase ?? true { sound.attributes["tempo"] = nil }
            }
            // Verovio sets all words before the metronome mark: brackets around it are its own.
            if let mark = words.firstIndex(where: { $0.children[0].name == "metronome" }), mark > 0, mark + 1 < words.count, words[mark - 1].children[0].name == "words", line(words[mark + 1].children[0].text) == ")" {
                let before = words[mark - 1].children[0]
                if line(before.text).hasSuffix("(") {
                    before.text = String(line(before.text).dropLast()).trimmingCharacters(in: .whitespaces) + " "
                    words[mark + 1].children[0].text = ""
                    words[mark].children[0].attributes["parentheses"] = "yes"
                }
            }
            words.removeAll { $0.children[0].name == "words" && line($0.children[0].text).isEmpty }
            // A line that goes on from the words has to come right after them.
            let lines = alone.filter { ["dashes", "bracket"].contains($0.children[0].name) && $0.children[0].attributes["type"] == "start" }
            if names.isSuperset(of: ["dynamics", "metronome"]) {
                out += [own(words.filter { $0.children[0].name == "dynamics" }), own(words.filter { $0.children[0].name != "dynamics" }, sound.map { [$0] } ?? [])]
            } else { out.append(own(words + lines, sound.map { [$0] } ?? [])) }
            return out + alone.filter { kind in !lines.contains { $0 === kind } }.map { own([$0]) }
        }
        out = alone.map { own([$0]) }
        if let sound { out.append(sound) }
        return out
    }

    /// How long a hand is free around the end of each bar: a turn of the page needs one.
    private static func rests(_ root: Node) -> [Double] {
        var hands: [String: [(before: Double, after: Double)]] = [:], count = 0
        for (number, part) in root.all("part").enumerated() {
            var divisions = 1.0
            let staves = part.all("measure").compactMap { $0.all("attributes").compactMap { $0.number("staves") }.first }.first ?? 1
            for (bar, measure) in part.all("measure").enumerated() {
                var now = 0.0, longest = 0.0, last = 0.0, first = [Double](repeating: .infinity, count: staves), end = [Double](repeating: 0, count: staves)
                for e in measure.children {
                    if e.name == "attributes", let own = e.number("divisions"), own > 0 { divisions = Double(own) }
                    guard ["note", "backup", "forward"].contains(e.name), e.first("grace") == nil else { continue }
                    let length = Double(e.number("duration") ?? 0) / divisions, isChord = e.first("chord") != nil, start = isChord ? last : now
                    if e.name == "note", e.first("rest") == nil {
                        let staff = min(staves, max(1, e.number("staff") ?? 1)) - 1
                        (first[staff], end[staff]) = (min(first[staff], start), max(end[staff], start + length))
                    }
                    if e.name == "backup" { now -= length } else if !isChord { (last, now) = (now, now + length) }
                    longest = max(longest, now)
                }
                for staff in 0..<staves { hands["\(number) \(staff)", default: []].append((first[staff].isFinite ? first[staff] : longest, longest - end[staff])) }
                count = max(count, bar + 1)
            }
        }
        return free(hands, count)
    }

    private static func free(_ hands: [String: [(before: Double, after: Double)]], _ count: Int) -> [Double] {
        (0..<count).map { bar in hands.values.map { own in (bar < own.count ? own[bar].after : 0) + (bar + 1 < own.count ? own[bar + 1].before : 0) }.max() ?? 0 }
    }
}

private extension Node {
    func number(of key: String) -> Int { attributes[key].flatMap { Int($0) } ?? 0 }
}

extension Zip {
    /// The score of a file, as it is or packed (.mxl).
    static func score(_ data: Data) throws -> Data {
        guard data.prefix(2) == Data("PK".utf8) else { return data }
        let files = try files(data), name = files["META-INF/container.xml"].flatMap { try? $0() }.flatMap(Node.read)?.every("rootfile").first?.attributes["full-path"]
        guard let file = name.flatMap({ files[$0] }) ?? files.first(where: { ($0.key.hasSuffix(".xml") || $0.key.hasSuffix(".musicxml")) && !$0.key.hasPrefix("META-INF") })?.value else { throw PrintedScore.Unprintable(description: "no music in the file") }
        return try file()
    }
}

// MARK: - The type

/// Libre Bodoni for words, as Henle's is a Bodoni, and Bravura for signs.
enum PrintFonts {
    enum Cut: String { case regular = "Regular", italic = "Italic", bold = "Bold" }
    /// The folder of the app's files; the checks set another.
    nonisolated(unsafe) static var folder = Bundle.main.resourceURL ?? URL(fileURLWithPath: ".")

    static func file(_ cut: Cut) -> URL { folder.appending(path: "LibreBodoni-\(cut.rawValue).ttf") }
    private static func load(_ file: URL) -> CTFontDescriptor? { (CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor])?.first }
    nonisolated(unsafe) private static let cuts: [Cut: CTFontDescriptor] = [Cut.regular, .italic, .bold].reduce(into: [:]) { $0[$1] = load(file($1)) }
    nonisolated(unsafe) private static let signs = load(folder.appending(path: "Bravura.otf"))

    static func font(_ cut: Cut, _ size: CGFloat) -> CTFont { cuts[cut].map { CTFontCreateWithFontDescriptor($0, size, nil) } ?? CTFontCreateWithName("Times New Roman" as CFString, size, nil) }
    static func music(_ size: CGFloat) -> CTFont { signs.map { CTFontCreateWithFontDescriptor($0, size, nil) } ?? CTFontCreateWithName("Bravura" as CFString, size, nil) }
    /// A thousand to the em, as Verovio writes its signs.
    nonisolated(unsafe) static let music = music(1000)

    static func text(_ text: String, _ font: CTFont, spaced: CGFloat = 0, raised: CGFloat = 0) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.init(kCTFontAttributeName as String): font, .init(kCTKernAttributeName as String): spaced * CTFontGetSize(font), .init(kCTBaselineOffsetAttributeName as String): raised, .init(kCTForegroundColorFromContextAttributeName as String): true])
    }
    static func line(_ words: String, _ cut: Cut, _ size: CGFloat) -> CTLine { CTLineCreateWithAttributedString(text(words, font(cut, size), spaced: 0.015)) }

    /// In a context whose y goes down.
    static func draw(_ line: CTLine, at place: CGPoint, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: place.x, y: place.y)
        context.scaleBy(x: 1, y: -1)
        context.textMatrix = .identity
        context.textPosition = .zero
        CTLineDraw(line, context)
        context.restoreGState()
    }
}

// MARK: - A line of the music

/// One line as Verovio drew it, in hundredths of a millimetre from the left end of its staves; what is outside of it in millimetres.
struct Line {
    enum Shape {
        case path(CGPath, fills: Bool, width: CGFloat, round: Bool, dash: [CGFloat])
        case sign(CGGlyph, CGFloat, CGPoint)
        case text(CTLine, CGPoint)
    }
    struct Mark { var shape: Shape, box: CGRect, group: Int }
    /// A sign or a note with its parts: its name in the drawing, the one it belongs to, and how far it was moved from where Verovio put it.
    struct Group { let kind: String, id: String, parent: Int?; var words = "", move = CGVector.zero, isGone = false }

    fileprivate(set) var marks: [Mark] = [], groups: [Group] = []
    /// From where to where each bar goes.
    fileprivate(set) var bars: [ClosedRange<CGFloat>] = []
    /// The first and the last line of each staff.
    fileprivate(set) var rows: [ClosedRange<CGFloat>] = []

    /// Where the first note or rest stands.
    fileprivate var begin: CGFloat { marks.lazy.filter { ["notehead", "rest", "mRest", "accid"].contains(groups[$0.group].kind) }.map(\.box.minX).min().map { max(0, $0 - 120) } ?? 0 }

    var notes: [String] { groups.filter { $0.kind == "note" }.map(\.id) }
    /// Millimetres for one of its units: less for a bar that needs more than the width of the page.
    fileprivate(set) var scale: CGFloat = 0.01
    var staves: [CGFloat] { [(rows.first?.lowerBound ?? 0) * scale, (rows.last?.upperBound ?? 0) * scale] }
    /// All that is drawn, once it stands where it stays.
    private var box = CGRect.zero
    var top: CGFloat { box.minY * scale }
    var bottom: CGFloat { box.maxY * scale }
    var right: CGFloat { box.maxX * scale }

    func shown(_ mark: Mark) -> CGRect { mark.box.offsetBy(dx: groups[mark.group].move.dx, dy: groups[mark.group].move.dy) }

    func draw(in context: CGContext) {
        context.saveGState()
        context.scaleBy(x: scale, y: scale)
        for mark in marks {
            let move = groups[mark.group].move
            if move != .zero { context.saveGState(); context.translateBy(x: move.dx, y: move.dy) }
            switch mark.shape {
            case .path(let path, let fills, let width, let round, let dash):
                if fills { context.addPath(path); context.fillPath() }
                if width > 0 {
                    context.setLineWidth(width)
                    context.setLineCap(round ? .round : .butt)
                    context.setLineJoin(round ? .round : .miter)
                    context.setLineDash(phase: 0, lengths: dash)
                    context.addPath(path)
                    context.strokePath()
                }
            case .sign(let glyph, let scale, let place):
                context.saveGState()
                context.translateBy(x: place.x, y: place.y)
                context.scaleBy(x: scale, y: -scale)
                context.textMatrix = .identity
                CTFontDrawGlyphs(PrintFonts.music, [glyph], [.zero], 1, context)
                context.restoreGState()
            case .text(let line, let place): PrintFonts.draw(line, at: place, in: context)
            }
            if move != .zero { context.restoreGState() }
        }
        context.restoreGState()
    }

    /// The line within the page, and its words free of all else. `width` in hundredths of a millimetre, `size` in millimetres.
    fileprivate mutating func fit(_ width: CGFloat, _ size: Double) {
        let end = bars.last?.upperBound ?? 0, share = scale / 0.01, width = width / share, size = size / share
        if end > 1.005 * width { scale *= width / end }
        free(max(width, end), 25 * size)
        box = marks.reduce(CGRect.null) { $0.union(shown($1)) }
    }

    private static let words: Set = ["dir", "dynam", "tempo", "reh", "mNum"]

    /// Around the words of each group, without the dashes that go on from them.
    private func boxes(_ box: (Mark) -> CGRect) -> [Int: CGRect] {
        marks.reduce(into: [:]) { all, mark in
            guard Self.words.contains(groups[mark.group].kind), case .text = mark.shape else { return }
            all[mark.group] = (all[mark.group] ?? .null).union(box(mark))
        }
    }

    /// How much of the line a box of words touches. `box`: where it would stand.
    private func touched(_ box: CGRect, by own: Int, _ near: [Int]) -> Double {
        var sum = 0.0
        for row in rows where box.maxY > row.lowerBound && box.minY < row.upperBound { sum += 4 }
        for index in near where marks[index].group != own {
            let mark = marks[index], move = groups[mark.group].move
            guard shown(mark).intersects(box) else { continue }
            // Of a hairpin or a slur the line itself counts, not the room under it.
            if case .path(let path, let fills, let width, _, _) = mark.shape, mark.box.width > 100, mark.box.height > 60 {
                let place = CGPath(rect: box.offsetBy(dx: -move.dx, dy: -move.dy), transform: nil)
                guard (fills ? path : path.copy(strokingWithWidth: width, lineCap: .butt, lineJoin: .miter, miterLimit: 4)).intersects(place) else { continue }
            }
            sum += groups[mark.group].kind == "barLine" ? 1 : 3
        }
        return sum
    }

    /// Words that touch a hairpin, a bar line, a note or each other go to the nearest free place; where a bar line is all that stays in
    /// their way, it stops for them.
    private mutating func free(_ width: CGFloat, _ space: CGFloat) {
        let own = boxes { $0.box }
        let still: Set = ["staff", "grpSym", "system", "measure"], all = marks.indices.filter { !still.contains(groups[marks[$0].group].kind) }
        for (group, box) in own.sorted(by: { ($0.value.minX, $0.key) < ($1.value.minX, $1.key) }) {
            let box = box.insetBy(dx: -0.12 * space, dy: -0.1 * space), reach = box.insetBy(dx: -5 * space, dy: -7 * space), near = all.filter { shown(marks[$0]).intersects(reach) }
            func outside(_ box: CGRect) -> Double { box.maxX > width + space ? 1000 : 0 }
            let before = touched(box, by: group, near) + outside(box)
            guard before > 0 else { continue }
            let onlyUp = ["tempo", "mNum", "reh"].contains(groups[group].kind), back = min(0, width - box.maxX)
            var best = (cost: 4 * before, move: CGVector.zero)
            let beside: [CGFloat] = groups[group].kind == "mNum" ? [0] : (-8...8).map { CGFloat($0) / 2 } + [back / space]
            for y in (onlyUp ? -12...0 : -12...12).map({ CGFloat($0) / 2 }) {
                for x in beside {
                    let cost = Double(abs(y) + 1.3 * abs(x))
                    guard cost < best.cost else { continue }
                    let new = box.offsetBy(dx: x * space, dy: y * space), sum = cost + 4 * (touched(new, by: group, near) + outside(new))
                    if sum < best.cost { best = (sum, CGVector(dx: x * space, dy: y * space)) }
                }
            }
            groups[group].move = best.move
            let place = box.offsetBy(dx: best.move.dx, dy: best.move.dy)
            for index in near where groups[marks[index].group].kind == "barLine" && marks[index].box.width < space && marks[index].box.intersects(place) { stop(index, at: place, 0.25 * space) }
        }
    }

    /// The part of a bar line above the words, and the one below them.
    private mutating func stop(_ index: Int, at place: CGRect, _ room: CGFloat) {
        guard case .path(_, _, let width, let round, let dash) = marks[index].shape, width > 0, dash.isEmpty else { return }
        let box = marks[index].box, group = marks[index].group
        let parts = [(box.minY, place.minY - room), (place.maxY + room, box.maxY)].filter { $0.1 > $0.0 }.map { from, to in
            let path = CGMutablePath()
            path.addLines(between: [CGPoint(x: box.midX, y: from), CGPoint(x: box.midX, y: to)])
            return Mark(shape: .path(path, fills: false, width: width, round: round, dash: []), box: CGRect(x: box.minX, y: from, width: box.width, height: to - from), group: group)
        }
        marks[index] = parts.first ?? Mark(shape: .path(CGMutablePath(), fills: false, width: 0, round: false, dash: []), box: .null, group: group)
        marks += parts.dropFirst()
    }

    /// The words that still touch something, for the check.
    var touching: [String] {
        let still: Set = ["staff", "grpSym", "system", "measure"], all = marks.indices.filter { !still.contains(groups[marks[$0].group].kind) }
        return boxes(shown).filter { touched($0.value, by: $0.key, all) > 0 }.map { groups[$0.key].words }
    }
}

// MARK: - The engraver

/// Verovio with the settings of the printed page. It holds one piece at a time.
final class PrintEngraver {
    static let shared = PrintEngraver()
    private let turn = NSLock()
    private lazy var toolkit: UnsafeMutableRawPointer? = {
        guard let own = vrvToolkit_constructorResourcePath(PrintFonts.folder.appending(path: "data").path) else { return nil }
        for cut in [PrintFonts.Cut.regular, .italic, .bold] { _ = vrvToolkit_registerTextFontFile(own, PrintFonts.file(cut).path, "Libre Bodoni") }
        return own
    }()

    func lines(_ score: Printable, width: Double, size: Double, numbers: BarNumbers) throws -> [Line] {
        turn.lock()
        defer { turn.unlock() }
        guard let toolkit else { throw PrintedScore.Unprintable(description: "no engraver") }
        enableLog(false)
        /// `unit` is half the distance of two staff lines, in tenths of a millimetre. Verovio takes none above 12 and keeps the one before it: a larger staff is engraved with 12 and drawn larger.
        let unit = min(12, 1.25 * size), share = 1.25 * size / unit, width = width / share
        func lay(_ xml: String, _ breaks: String, isLoose: Bool) throws -> [Line] {
            let options = """
                {"pageWidth": \(Int(width / 10)), "pageHeight": 60000, "pageMarginTop": 0, "pageMarginBottom": 0, "pageMarginLeft": 0, "pageMarginRight": 0, "scale": 100, "unit": \(unit), \
                "adjustPageHeight": true, "header": "none", "footer": "none", "svgViewBox": true, "font": "Bravura", "fontText": "Libre Bodoni", "mnumInterval": \(numbers == .bars ? 1 : 0), "breaks": "\(breaks)", \
                "noJustification": \(isLoose), "minLastJustification": 0.0, "justifyVertically": false, "mdivAll": true}
                """
            guard vrvToolkit_setOptions(toolkit, options) else { throw PrintedScore.Unprintable(description: "no such settings") }
            guard vrvToolkit_loadData(toolkit, xml) else { throw PrintedScore.Unprintable(description: "Verovio does not read the file") }
            return try (1...max(1, vrvToolkit_getPageCount(toolkit))).flatMap { page in
                try autoreleasepool {
                    guard let text = vrvToolkit_renderToSVG(toolkit, page, false), let svg = Node.read(Data(bytes: text, count: strlen(text))) else { throw PrintedScore.Unprintable(description: "no drawing") }
                    var reader = LineReader(hidden: numbers == .none ? "mNum" : nil)
                    return reader.read(svg).map { var line = $0; line.scale *= share; return line }
                }
            }
        }
        let loose = try lay(score.text(), "auto", isLoose: true), begins = Self.balanced(loose, width)
        guard begins.count > 1, loose.reduce(0, { $0 + $1.bars.count }) == score.count else { return try lay(score.text(), "auto", isLoose: false) }
        return try lay(score.text(begins), "encoded", isLoose: false)
    }

    /// The bars with which the lines begin, so that all are filled alike, the last one too. `loose`: each bar as wide as its notes need.
    private static func balanced(_ loose: [Line], _ width: Double) -> [Int] {
        var bars: [CGFloat] = [], heads: [CGFloat] = []
        for (number, line) in loose.enumerated() {
            // Clef, key and metre at the beginning.
            let head = max(0, line.begin - (line.bars.first?.lowerBound ?? 0))
            for (place, bar) in line.bars.enumerated() {
                bars.append(bar.upperBound - bar.lowerBound - (place == 0 ? head : 0))
                heads.append(number == 0 && place == 0 ? line.begin : number == 0 && loose.count > 1 ? loose[1].begin : line.begin)
            }
        }
        var best: [(cost: Double, from: Int)] = [(0, 0)]
        for end in 1...max(1, bars.count) where !bars.isEmpty {
            var own = (cost: Double.infinity, from: end - 1), used: CGFloat = 0
            for start in (0..<end).reversed() {
                used += bars[start]
                let share = Double((used + heads[start]) / width)
                if share > 1.02, start < end - 1 { break }
                let cost = best[start].cost + pow(max(0, 1 - share), 2) + 0.02
                if cost < own.cost { own = (cost, start) }
            }
            best.append(own)
        }
        var out: [Int] = [], at = bars.count
        while at > 0 { at = best[at].from; out.insert(at, at: 0) }
        return out
    }
}

/// Verovio's drawing, taken apart into lines.
private struct LineReader {
    private var lines: [Line] = [], signs: [String: Node] = [:]
    /// What is not taken over.
    private let hidden: Substring?

    init(hidden: Substring?) { self.hidden = hidden }

    mutating func read(_ svg: Node) -> [Line] {
        for node in svg.all("defs").flatMap(\.children) { if let id = node.attributes["id"] { signs[id] = node } }
        for child in svg.children where child.name != "defs" { walk(child, .identity, nil) }
        return lines
    }

    private static func numbers(_ text: String) -> [CGFloat] { text.split { " ,()\n".contains($0) }.compactMap { Double($0).map { CGFloat($0) } } }

    private static func transform(_ text: String?) -> CGAffineTransform {
        var out = CGAffineTransform.identity
        for part in (text ?? "").split(separator: ")") {
            let words = part.split(separator: "("), n = words.count == 2 ? numbers(String(words[1])) : []
            guard !n.isEmpty else { continue }
            switch words[0].trimmingCharacters(in: [" ", ","]) {
            case "translate": out = out.translatedBy(x: n[0], y: n.count > 1 ? n[1] : 0)
            case "scale": out = out.scaledBy(x: n[0], y: n.count > 1 ? n[1] : n[0])
            case "rotate": out = n.count > 2 ? out.translatedBy(x: n[1], y: n[2]).rotated(by: n[0] * .pi / 180).translatedBy(x: -n[1], y: -n[2]) : out.rotated(by: n[0] * .pi / 180)
            default: break
            }
        }
        return out
    }

    private static func path(_ text: String) -> CGMutablePath {
        let path = CGMutablePath(), signs = Array(text.utf8)
        var at = 0, command = UInt8(ascii: "M"), now = CGPoint.zero
        func number() -> CGFloat? {
            while at < signs.count, signs[at] == 32 || signs[at] == 44 || signs[at] == 10 { at += 1 }
            let from = at
            while at < signs.count, (48...57).contains(signs[at]) || signs[at] == 46 || signs[at] == 101 || signs[at] == 45 && (at == from || signs[at - 1] == 101) { at += 1 }
            return at > from ? Double(String(decoding: signs[from..<at], as: UTF8.self)).map { CGFloat($0) } : nil
        }
        func point(_ isNear: Bool) -> CGPoint? { number().flatMap { x in number().map { isNear ? CGPoint(x: now.x + x, y: now.y + $0) : CGPoint(x: x, y: $0) } } }
        while true {
            while at < signs.count, signs[at] == 32 || signs[at] == 44 || signs[at] == 10 { at += 1 }
            guard at < signs.count else { return path }
            if (65...90).contains(signs[at]) || (97...122).contains(signs[at]) {
                command = signs[at]
                at += 1
                if command | 32 == UInt8(ascii: "z") { path.closeSubpath(); now = path.currentPoint; continue }
            }
            let isNear = command > 96
            switch command & 95 {
            case UInt8(ascii: "M"): guard let to = point(isNear) else { return path }; path.move(to: to); now = to; command = isNear ? UInt8(ascii: "l") : UInt8(ascii: "L")
            case UInt8(ascii: "L"): guard let to = point(isNear) else { return path }; path.addLine(to: to); now = to
            case UInt8(ascii: "H"): guard let x = number() else { return path }; now.x = isNear ? now.x + x : x; path.addLine(to: now)
            case UInt8(ascii: "V"): guard let y = number() else { return path }; now.y = isNear ? now.y + y : y; path.addLine(to: now)
            case UInt8(ascii: "C"): guard let a = point(isNear), let b = point(isNear), let to = point(isNear) else { return path }; path.addCurve(to: to, control1: a, control2: b); now = to
            case UInt8(ascii: "Q"): guard let a = point(isNear), let to = point(isNear) else { return path }; path.addQuadCurve(to: to, control: a); now = to
            default: return path
            }
        }
    }

    private mutating func add(_ shape: Line.Shape, _ box: CGRect, _ group: Int?) {
        guard let group, !lines.isEmpty, !box.isNull else { return }
        lines[lines.count - 1].marks.append(Line.Mark(shape: shape, box: box, group: group))
    }

    private mutating func walk(_ node: Node, _ outer: CGAffineTransform, _ outerGroup: Int?) {
        let kinds = (node.attributes["class"] ?? "").split(separator: " ")
        if node.name == "desc" || node.name == "style" || node.attributes["opacity"].flatMap(Double.init) == 0 || kinds.contains("placeholder") || kinds.contains("bounding-box") || hidden != nil && kinds.first == hidden { return }
        let own = node.name == "use" ? outer : Self.transform(node.attributes["transform"]).concatenating(outer)
        var group = outerGroup
        func value(_ key: String) -> CGFloat { CGFloat(Double(node.attributes[key] ?? "") ?? 0) }
        func path(_ path: CGPath, fills: Bool? = nil) {
            var move = own
            let width = value("stroke-width") * abs(own.a), fills = fills ?? (node.attributes["fill"] != "none" && (width == 0 || node.attributes["d"]?.contains("C") == true || node.name == "polygon"))
            guard let path = path.copy(using: &move) else { return }
            let box = path.boundingBoxOfPath
            add(.path(path, fills: fills, width: width, round: node.attributes["stroke-linecap"] == "round" || node.attributes["stroke-linejoin"] == "round", dash: node.attributes["stroke-dasharray"].map(Self.numbers) ?? []), box.isNull ? .null : box.insetBy(dx: -width / 2, dy: -width / 2), group)
            if node.name == "path", let last = lines.indices.last, let group, lines[last].groups[group].kind == "staff", box.height < 1 { staff(box, last) }
        }
        switch node.name {
        case "g":
            if kinds.first == "system" { lines.append(Line()) }
            guard let kind = kinds.first, let last = lines.indices.last else { break }
            lines[last].groups.append(Line.Group(kind: String(kind), id: node.attributes["id"] ?? "", parent: outerGroup))
            group = lines[last].groups.count - 1
            if kind == "measure" { lines[last].bars.append(0...0); isFirst = true; staffLines = 0 }
            if kind == "staff" { staffLines = 0 }
        case "use":
            let id = String((node.attributes["xlink:href"] ?? node.attributes["href"] ?? "#").dropFirst()), move = Self.transform(node.attributes["transform"]).concatenating(own)
            if let code = id.split(separator: "-").first.flatMap({ UInt32($0, radix: 16) }).flatMap(UnicodeScalar.init) {
                var glyphs = [CGGlyph](repeating: 0, count: 2)
                let units = Array(String(Character(code)).utf16)
                if CTFontGetGlyphsForCharacters(PrintFonts.music, units, &glyphs, units.count) {
                    var box = CGRect.zero
                    CTFontGetBoundingRectsForGlyphs(PrintFonts.music, .default, glyphs, &box, 1)
                    return add(.sign(glyphs[0], move.a, CGPoint(x: move.tx, y: move.ty)), CGRect(x: move.tx + move.a * box.minX, y: move.ty - move.a * box.maxY, width: move.a * box.width, height: move.a * box.height), group)
                }
            }
            if let sign = signs[id] {
                var move = Self.transform(sign.attributes["transform"]).concatenating(move)
                if let path = Self.path(sign.attributes["d"] ?? "").copy(using: &move) { add(.path(path, fills: true, width: 0, round: false, dash: []), path.boundingBoxOfPath, group) }
            }
        case "path": path(Self.path(node.attributes["d"] ?? ""))
        case "polygon", "polyline":
            let n = Self.numbers(node.attributes["points"] ?? ""), own = CGMutablePath()
            own.addLines(between: stride(from: 0, to: n.count - 1, by: 2).map { CGPoint(x: n[$0], y: n[$0 + 1]) })
            if node.name == "polygon" { own.closeSubpath() }
            path(own)
        case "rect": path(CGPath(rect: CGRect(x: value("x"), y: value("y"), width: value("width"), height: value("height")), transform: nil))
        case "ellipse": path(CGPath(ellipseIn: CGRect(x: value("cx") - value("rx"), y: value("cy") - value("ry"), width: 2 * value("rx"), height: 2 * value("ry")), transform: nil))
        case "text": return text(node, own, group)
        default: break
        }
        for child in node.children { walk(child, own, group) }
    }

    private var isFirst = false, staffLines = 0
    /// The five lines of a staff in one bar.
    private mutating func staff(_ box: CGRect, _ last: Int) {
        if isFirst { lines[last].bars[lines[last].bars.count - 1] = box.minX...box.maxX; isFirst = false }
        staffLines += 1
        guard lines[last].bars.count == 1 else { return }
        if staffLines == 1 { lines[last].rows.append(box.midY...box.midY) } else { let row = lines[last].rows.count - 1; lines[last].rows[row] = lines[last].rows[row].lowerBound...max(lines[last].rows[row].lowerBound, box.midY) }
    }

    /// Words, line by line: what Verovio measured with the same type is set here with it.
    private mutating func text(_ node: Node, _ move: CGAffineTransform, _ group: Int?) {
        guard let group, let last = lines.indices.last else { return }
        let kind = lines[last].groups[group].kind, whole = NSMutableAttributedString()
        let high = lines[last].rows.first.map { $0.upperBound - $0.lowerBound } ?? 0
        var place = CGPoint.zero, anchor = "start", raised: CGFloat = 0, words = ""
        let isHeading = node.every("tspan").map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines).first?.isLowercase == false
        func flush(_ reader: inout LineReader) {
            guard whole.length > 0 else { return }
            let line = CTLineCreateWithAttributedString(whole), width = CTLineGetTypographicBounds(line, nil, nil, nil)
            let at = CGPoint(x: place.x - (anchor == "end" ? width : anchor == "middle" ? width / 2 : 0), y: place.y - (kind == "tempo" ? 0.12 * high : 0)).applying(move)
            var box = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            if box.isNull || box.isEmpty { box = CGRect(x: 0, y: 0, width: width, height: 1) }
            reader.add(.text(line, at), CGRect(x: at.x + box.minX, y: at.y - box.maxY, width: box.width, height: box.height), group)
            whole.setAttributedString(NSAttributedString())
        }
        func go(_ node: Node, _ style: (isItalic: Bool, isBold: Bool, family: String, size: CGFloat), _ reader: inout LineReader) {
            var style = style
            // Words within the music are italic, whatever the file says; "Fine", "D.C." and headings are not.
            if let own = node.attributes["font-style"] { style.isItalic = own != "normal" || kind == "dir" && !isHeading }
            if let own = node.attributes["font-weight"] { style.isBold = own == "bold" && (kind != "dir" || isHeading) }
            if let own = node.attributes["font-family"] { style.family = own }
            if let own = node.attributes["font-size"].flatMap({ Double($0.replacingOccurrences(of: "px", with: "")) }), own > 0 { style.size = own }
            if node.attributes["x"] != nil || node.attributes["y"] != nil {
                flush(&reader)
                if let x = node.attributes["x"].flatMap(Double.init) { place.x = x }
                if let y = node.attributes["y"].flatMap(Double.init) { place.y = y }
                raised = 0
            }
            if let own = node.attributes["text-anchor"] { anchor = own }
            if let dy = node.attributes["dy"].flatMap(Double.init) { raised -= dy }
            let text = node.children.isEmpty ? node.text : node.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                words += text
                let isMusic = style.family.contains("Bravura") || style.family.contains("Leipzig")
                // Henle's tempo is upright, larger and not bold. A dynamic among words is as large as one alone: four spaces to the em.
                let size = kind == "tempo" && !isMusic ? 1.2 * style.size : isMusic && text.unicodeScalars.contains { (0xE520...0xE54F).contains($0.value) } ? max(style.size, high) : style.size
                let font = isMusic ? PrintFonts.music(size) : PrintFonts.font(style.isBold && kind != "tempo" ? .bold : style.isItalic ? .italic : .regular, size)
                whole.append(PrintFonts.text(text, font, spaced: isMusic || kind == "fing" ? 0 : 0.02, raised: raised))
            }
            for child in node.children { go(child, style, &reader) }
        }
        go(node, (["dir", "dynam", "mNum"].contains(kind), kind == "reh", "", 0), &self)
        flush(&self)
        lines[last].groups[group].words += words
    }
}

// MARK: - A piece without a file

extension Pieces {
    /// The score to print: the file that the piece was read from, with the notes as they are now; without one, written out again.
    func original(_ id: String) -> Data? {
        self[id].flatMap { piece in
            do { return try piece.sheet.written(over: source(of: id)) } catch {
                log.error("no file of \(id, privacy: .public): \(error, privacy: .public)")
                return nil
            }
        }
    }

    /// A piece from before the app kept all signs of a page gets them from its file, where its notes are still those of the file.
    func complete(_ id: String) {
        guard var piece = self[id], piece.isMended != true || piece.hasPedalLines != true || piece.sheet.notesAlone.bars == piece.sheet.bars, let own = source(of: id).flatMap({ try? Sheet(file: $0) })?.fitted else { return }
        let old = piece, isAlone = piece.sheet.notesAlone.bars == piece.sheet.bars && own.notesAlone.bars == piece.sheet.cleared.bars
        if piece.hasPedalLines != true { piece.sheet.takePedalLines(from: own) }
        if isAlone || piece.isMended != true && own.usuallyFingered.bars == piece.sheet.cleared.bars { piece.sheet.bars = own.bars }
        (piece.isMended, piece.hasPedalLines) = (true, true)
        if piece != old { save(piece) }
    }

    /// The file itself; that of a ready score which was opened before files were kept comes from its shelf.
    func source(of id: String) -> Data? {
        if let own = kept(id, "musicxml") { return own }
        for shelf in shelves + [scores].compactMap({ $0 }) {
            if let entry = shelf.entries.first(where: { shelf.id.lowercased() + "-" + $0.id == id }) {
                do { return try file(entry, of: shelf) } catch {
                    log.error("the score of \(id, privacy: .public) not read: \(error, privacy: .public)")
                    return nil
                }
            }
        }
        return nil
    }
}

extension Sheet {
    /// The sheet as MusicXML. `file`: what it was read from. It comes back as it is where no note was changed; else the sheet takes over its
    /// lyrics, the one thing that it does not hold.
    func written(over file: Data? = nil) throws -> Data {
        var old: Sheet?
        if let file {
            // The app reads no MEI: an edition in it is printed as it is.
            if Printable.isMEI(file) { return file }
            do { old = try Sheet(file: file) } catch { log.error("printed without the words and fingerings of its file, \(self.title, privacy: .public): \(error, privacy: .public)") }
            // One that was saved before the app kept these signs has its notes alone.
            if let old, old.fitted.bars == cleared.bars || old.fitted.notesAlone.bars == cleared.bars { return file }
        }
        let root = try whole(), bars = root.all("part")[0].all("measure")
        if let file, let old, let other = Node.read((try? Zip.score(file)) ?? file) { take(from: other, old.bars, into: bars) }
        root.children.insert(contentsOf: [Node("work", [:], [Node("work-title", text: title)]), Node("identification", [:], [Node("creator", ["type": "composer"], text: composer)])], at: 0)
        return Data(root.xml.utf8)
    }

    /// The pedals that are lines in the file, where they are still those of the file.
    fileprivate mutating func takePedalLines(from file: Sheet) {
        for bar in bars.indices where file.bars.count == bars.count {
            for (place, sign) in (bars[bar].signs ?? []).enumerated() where sign.isPedal { bars[bar].signs![place].line = file.bars[bar].signs?.first { $0.name == sign.name && $0.tick == sign.tick }?.line }
        }
    }

    /// Its notes and signs alone, without what the app noted of its bars.
    var cleared: Sheet {
        var out = fitted
        for bar in out.bars.indices { out.bars[bar].isRepaired = false }
        return out
    }

    /// What a sheet does not hold, from the bars of its file: each finds its place by the bars around it that stayed as they were.
    private func take(from root: Node, _ old: [Bar], into bars: [Node]) {
        var place: [Int: Int] = [:]
        if old.count == bars.count { place = Dictionary(uniqueKeysWithValues: old.indices.map { ($0, $0) }) } else {
            // Key, metre, clefs and swing of a bar that is taken out go to the next one: this is still the same bar.
            func plain(_ bars: [Bar]) -> [Bar] { bars.map { var own = $0; (own.sharps, own.time, own.clefs, own.swing) = (nil, nil, [], nil); return own } }
            var gone: Set<Int> = [], added: Set<Int> = []
            for step in plain(self.bars).difference(from: plain(old)) { switch step { case .remove(let at, _, _): gone.insert(at); case .insert(let at, _, _): added.insert(at) } }
            for (from, to) in zip(old.indices.filter { !gone.contains($0) }, self.bars.indices.filter { !added.contains($0) }) { place[from] = to }
            for bar in old.indices where place[bar] == nil { if let before = place[bar - 1], before + 1 < bars.count, !place.values.contains(before + 1) { place[bar] = before + 1 } }
        }
        let all = root.all("part"), piano = all.first { $0.every("staves").contains { Int($0.text) == 2 } }, parts = piano.map { [$0] } ?? Array(all.prefix(2))
        for part in parts {
            let new = Node("part", [:], bars), notes = Dictionary(Printable.notes(new).compactMap { own in Printable.key(own.note).map { ("\(own.bar):\(own.tick):\($0)", own.note) } }) { first, _ in first }
            for (bar, note, tick) in Printable.notes(part) {
                let sung = note.all("lyric")
                guard !sung.isEmpty, let to = place[bar], let key = Printable.key(note), let own = notes["\(to):\(tick):\(key)"] else { continue }
                own.children += sung
            }
        }
    }
}
