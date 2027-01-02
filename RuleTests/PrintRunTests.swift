import Foundation
import PDFKit
import Testing

/// Made-up files with notes (MadeFiles.swift) and sheets, as the app reads them and as it prints them: what stands where on which page, in which size, with which words. Compared with what stands in RuleTests/Runs/ (RunTests.swift says how).
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct PrintRunTests {
    init() throws {
        try MadeMusic.takesPlace()
        begin()
        Today.held = Date(timeIntervalSince1970: 1_793_966_400)
        // What it says of itself as it opens differs from one Mac to another.
        _ = Library.shared
        (Log.on, Log.lines) = (true, [])
    }

    // MARK: Files

    /// What the app makes of a file, and what it gives to the printer of it.
    @Test(arguments: MadeFiles.all) func read(_ own: MadeFiles.Made) throws {
        var run = WholeRun()
        let file = own.make()
        run.attempt("read") { run in
            let sheet = try Sheet(file: file)
            run.say(sheet.inFull.joined(separator: "\n"))
            var old = sheet
            old.mend()
            run.say("read by an earlier version and mended: " + old.told(from: sheet) + (old == sheet ? "" : "\n" + old.bars.flatMap(\.inFull).joined(separator: "\n")))
            run.attempt("drawn") { run in let own = try sheet.fitted.engraved(theEngraver, tolerant: true, flows: true); run.say("drawn in lines \(own.lines), missing \(own.missing.sorted()), \(digest(own.inFull))") }
            run.attempt("over its file") { run in
                var changed = sheet
                changed.insertBar(after: 0)
                run.say("as it is, over its file: \(try sheet.written(over: file) == file ? "the file itself" : "written anew"), changed: \(digest(Node.read(try changed.written(over: file))?.lines ?? []))")
                if file.range(of: Data("lyric".utf8)) != nil { run.say((Node.read(try changed.written(over: file))?.lines ?? []).filter { $0.contains("lyric") || $0.hasPrefix("measure") }.joined(separator: "\n")) }
            }
        }
        run.attempt("for the printer") { run in
            let all = try Printable(file)
            run.say("\"\(all.title)\" \"\(all.subtitle)\" by \"\(all.composer)\" \"\(all.arranger)\" from \"\(all.source)\" \"\(all.rights)\", \(all.count) bars, free \(all.rests.map { thousandth($0) }.joined(separator: " "))")
            run.say("notes " + all.notes.map { "\($0.id) \($0.bar) \($0.place)" }.joined(separator: ", "))
            for begins in [[], [1, 2, 5], [0, 3, 99]] { let text = all.text(begins); run.say("lines at \(begins)\n" + (begins.isEmpty ? Node.read(Data(text.utf8))?.lines.joined(separator: "\n") ?? "no XML" : digest(Node.read(Data(text.utf8))?.lines ?? []))) }
            let some = all.notes.filter { !$0.place.isEmpty }.map(\.place)
            guard let first = some.first, let last = some.last else { return }
            run.say("with fingers of one's own: " + (Node.read(Data(try Printable(file, Dictionary([(first, "5"), (last, ""), (some[some.count / 2], "1-2"), ("nowhere", "3")]) { $1 }).text().utf8))?.lines.filter { $0.contains("finger") || $0.contains("fing") }.joined(separator: "\n") ?? ""))
        }
        run.attempt("printed") { run in run.say(Self.told(try PrintedScore(file, title: "", composer: ""), isShort: true)) }
        try run.compare("print \(own.name)")
    }

    // MARK: Pages

    /// Lines, pages and sides; `isShort`: what stands in the lines as one number.
    private static func told(_ own: PrintedScore, isShort: Bool) -> String {
        func millimetre(_ value: CGFloat) -> String { thousandth((Double(value) * 10).rounded() / 10) }
        var out = ["\"\(own.title)\" \"\(own.subtitle)\", right \(own.right), foot \"\(own.foot)\", missing \(own.missing), starts left \(own.startsLeft), sides \(own.sides.map { $0.map { $0 ?? -1 } }), free \(own.rests.map { thousandth($0) })"]
        for (number, page) in own.pages.enumerated() { out.append("page \(number): " + page.map { "line \($0.line) at \(millimetre($0.y))" }.joined(separator: ", ")) }
        for (number, line) in own.lines.enumerated() {
            let marks = line.marks.map { mark -> String in
                let box = line.shown(mark), group = line.groups[mark.group], kind: String
                switch mark.shape {
                case .path(_, let fills, let width, let round, let dash): kind = "\(fills ? "filled" : "drawn") \(thousandth(Double(width)))\(round ? " round" : "")\(dash.isEmpty ? "" : " \(dash.map { Int($0) })")"
                case .sign(let glyph, let scale, _): kind = "sign \(glyph) \(thousandth(Double(scale)))"
                case .text(let text, _): kind = "\"\(CTLineGetStringRange(text).length)\""
                }
                return "\(group.kind) \(box.isNull ? "gone" : [box.minX, box.minY, box.width, box.height].map { millimetre($0 * line.scale) }.joined(separator: " ")) \(kind)"
            }
            out.append("line \(number): \(line.bars.count) bars \(line.bars.map { millimetre($0.upperBound * line.scale) }), scale \(thousandth(Double(line.scale) * 100)), staves \(line.staves.map(millimetre)), from \(millimetre(line.top)) to \(millimetre(line.bottom)), right \(millimetre(line.right)), \(line.notes.count) notes, touching \(line.touching.sorted())")
            out += isShort ? ["  " + digest(marks)] : ["  words " + line.groups.filter { !$0.words.isEmpty }.map { "\($0.kind) \"\($0.words)\"\($0.move == .zero ? "" : " moved \(millimetre($0.move.dx * line.scale)) \(millimetre($0.move.dy * line.scale))")" }.joined(separator: ", ")] + marks.filter { !$0.hasPrefix("staff ") }.map { "  " + $0 }
        }
        return out.joined(separator: "\n")
    }

    /// A sheet on paper as it is printed the first time.
    @Test(arguments: MadeSheets.all) func printed(_ own: MadeSheets.Made) throws {
        var run = WholeRun()
        let sheet = own.make()
        run.attempt("printed") { run in run.say(Self.told(try PrintedScore(sheet.written(), title: sheet.title, composer: sheet.composer), isShort: false)) }
        try run.compare("print sheet \(own.name)")
    }

    /// Each paper, size and way to number the bars, and what the PDF has of it.
    @Test(arguments: ["sixty bars", "words and tempo", "a bar with more notes than a line has room for", "one short bar"]) func onEachPaper(_ name: String) throws {
        var run = WholeRun()
        let sheet = MadeSheets.all.first { $0.name == name }!.make(), file = try sheet.written()
        for paper in PrintedScore.Paper.allCases { for size in [5.0, 6.5, 8, 10] {
            run.attempt("\(paper.rawValue) \(size)") { run in
                let numbers = size == 5 ? BarNumbers.bars : size == 8 ? .none : .lines
                let own = try PrintedScore(file, title: size == 8 ? "" : "Nocturne in C, for the tests of this app, a name that is longer than the page is wide, Op. 99 No. 3, KV 9", composer: size < 7 ? "Nobody" : "", source: size == 5 ? "Made up" : "", paper: paper, size: size, numbers: numbers)
                run.say("\(paper.rawValue), \(size) high, numbers \(numbers.rawValue)\n" + Self.told(own, isShort: true))
                try Self.pdf(own.pdf(), &run)
                // A finger on the page means the nearest note.
                for page in own.pages.indices.prefix(2) {
                    let notes = stride(from: 15.0, to: 200, by: 23).flatMap { x in stride(from: 40.0, to: 280, by: 31).compactMap { own.note(at: CGPoint(x: x, y: $0), on: page) } }
                    run.say("touched on page \(page): " + notes.map { "\($0.place) \(thousandth($0.box.standardized.applying(.identity).integral))" }.joined(separator: ", ") + " there \(notes.first.flatMap { own.box(of: $0.place, on: page) } == notes.first?.box) \(own.box(of: "nowhere", on: page) == nil)")
                }
            }
        } }
        try run.compare("print on each paper, \(name)")
    }

    /// The pages of a PDF: how large, which words, and how each kind of line is drawn.
    private static func pdf(_ data: Data, _ run: inout WholeRun) throws {
        let own = try #require(PDFDocument(data: data))
        run.say("PDF \"\(own.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String ?? "")\", \(own.pageCount) pages")
        for number in 0..<own.pageCount {
            let page = try #require(own.page(at: number)), box = page.bounds(for: .mediaBox), content = try #require(page.pageRef)
            let look = PagesOnPaper.look(at: page, PagesOnPaper.size(of: page))
            run.say("  \(Int(box.width.rounded())) x \(Int(box.height.rounded())), ink \([look.ink.minX, look.ink.minY, look.ink.maxX, look.ink.maxY].map { Int(($0 / 10).rounded()) }), \(Drawn(content).told)")
        }
    }

    @Test func namesOfScores() throws {
        var run = WholeRun()
        for title in ["", "Tune", "Nocturne, Op. 9 No. 2", "Op. 9 No. 2", "Sonata, K. 99, second movement", "Tune, in C, BWV 1", "Tune, no. of it", "Suite, WoO 3, Hob. XVI:5", "Tune, Opus 4, opus posthumous", "Tune,Op. 3", "Tune, op. posth. 7, D. 9, Anh. 1"] { let own = PrintedScore.names(title); run.say("\"\(title)\": \"\(own.name)\" \"\(own.below)\" \"\(own.number)\"") }
        for paper in PrintedScore.Paper.allCases { for count in [0, 1, 2, 3, 4, 5, 8, 9] { for left in [false, true] { run.say("\(count) pages on \(paper.rawValue)\(left ? " from the left" : ""): \(paper.sides(count, startsLeft: left).map { $0.map { $0 ?? -1 } })") } } }
        let pages = [[], [0], [0, 1, 2], [4, 2, 3, 9], [1, 3, 5], [7, 8, 9, 11, 12]]
        run.say("pages " + pages.map { "\($0) \"\(PageNumbers.name($0))\"" }.joined(separator: ", "))
        run.say("pages " + ["", "1", "3-5", "5-3", "2, 4; 6 8", "1–3, x, 9-", "0", "11", "99999", "3-20", "-4"].map { "\"\($0)\" \(PageNumbers.pages($0, of: 10))" }.joined(separator: ", "))
        try run.compare("print names, sides and page numbers")
    }

    // MARK: Pages as they were published

    private struct Scan { var size = CGSize(width: 595, height: 842), crop: CGRect?, turn = 0, paper = [1.0, 1, 1], edge: [CGFloat] = [0, 0, 0, 0], ink: [CGRect] = [CGRect(x: 80, y: 100, width: 400, height: 600)], dust: [CGPoint] = [] }
    /// The edge: left, below, right, above.
    private static func page(_ own: Scan) throws -> PDFPage {
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: own.size)
        let out = try #require(CGDataConsumer(data: data)), context = try #require(CGContext(consumer: out, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.setFillColor(red: 0.05, green: 0.05, blue: 0.05, alpha: 1)
        if own.edge != [0, 0, 0, 0] { context.fill(box) }
        context.setFillColor(red: own.paper[0], green: own.paper[1], blue: own.paper[2], alpha: 1)
        context.fill(CGRect(x: own.edge[0], y: own.edge[1], width: box.width - own.edge[0] - own.edge[2], height: box.height - own.edge[1] - own.edge[3]))
        context.setFillColor(gray: 0, alpha: 1)
        for own in own.ink { for line in 0..<Int(own.height / 40) { context.fill(CGRect(x: own.minX, y: own.minY + 40 * CGFloat(line), width: own.width, height: 8)) } }
        for own in own.dust { context.fill(CGRect(x: own.x, y: own.y, width: 2, height: 2)) }
        context.endPDFPage()
        context.closePDF()
        let page = try #require(PDFDocument(data: data as Data)?.page(at: 0))
        if let crop = own.crop { page.setBounds(crop, for: .cropBox) }
        page.rotation = own.turn
        return page
    }

    @Test func pagesAsTheyWerePublished() throws {
        var run = WholeRun()
        let scans: [(String, Scan)] = [
            ("a plain one", Scan()), ("nothing on it", Scan(ink: [])), ("lying", Scan(size: CGSize(width: 842, height: 595), ink: [CGRect(x: 60, y: 60, width: 700, height: 480)])), ("turned", Scan(turn: 90)), ("turned round", Scan(turn: 180, ink: [CGRect(x: 20, y: 20, width: 300, height: 200)])), ("cut", Scan(crop: CGRect(x: 50, y: 80, width: 480, height: 700))),
            ("yellow", Scan(paper: [1, 0.9, 0.7])), ("a dark edge", Scan(paper: [0.95, 0.9, 0.8], edge: [60, 0, 30, 90])), ("a dark edge all around", Scan(edge: [80, 80, 80, 80], ink: [CGRect(x: 150, y: 150, width: 300, height: 500)])), ("a thin dark edge", Scan(edge: [3, 0, 0, 0])), ("almost all dark", Scan(edge: [250, 380, 250, 380], ink: [])), ("ink at the edge", Scan(ink: [CGRect(x: 1, y: 1, width: 593, height: 800)])),
            ("dust", Scan(dust: [CGPoint(x: 10, y: 10), CGPoint(x: 560, y: 820)])), ("small", Scan(size: CGSize(width: 300, height: 200), ink: [CGRect(x: 30, y: 20, width: 200, height: 120)])), ("as large as A3", Scan(size: CGSize(width: 842, height: 1191), ink: [CGRect(x: 30, y: 20, width: 780, height: 1100)])), ("nearly A4", Scan(size: CGSize(width: 590, height: 838))), ("grey", Scan(paper: [0.3, 0.3, 0.3]))]
        func told(_ look: PagesOnPaper.Look) -> String { "ink \([look.ink.minX, look.ink.minY, look.ink.maxX, look.ink.maxY].map { $0.isFinite ? Int(($0 / 4).rounded()) : -1 }), sheet \([look.sheet.minX, look.sheet.minY, look.sheet.maxX, look.sheet.maxY].map { Int(($0 / 4).rounded()) }), paper \(look.paper.map { thousandth(($0 * 50).rounded() / 50) }), edge \(look.hasEdge), stained \(look.isStained)" }
        let document = PDFDocument()
        for (number, scan) in scans.enumerated() {
            let page = try Self.page(scan.1)
            run.say("\(scan.0): \(thousandth(PagesOnPaper.size(of: page).width)) x \(thousandth(PagesOnPaper.size(of: page).height)), " + told(PagesOnPaper.look(at: page, PagesOnPaper.size(of: page))))
            document.insert(page, at: number)
        }
        for paper in PrintedScore.Paper.allCases { for cleans in [false, true] {
            let out = try #require(PDFDocument(data: PagesOnPaper.pdf(document, paper == .booklet ? [0, 2, 7, 99, 8] : Array(scans.indices), paper, title: "Made up", cleans: cleans)))
            run.say("\(paper.rawValue)\(cleans ? ", clean" : ""): \(out.pageCount) sides")
            for number in 0..<out.pageCount { let page = try #require(out.page(at: number)); run.say("  \(number): " + told(PagesOnPaper.look(at: page, PagesOnPaper.size(of: page)))) }
        } }
        for (page, ink) in [(CGSize(width: 595, height: 842), CGRect.zero), (CGSize(width: 595, height: 842), CGRect(x: 2, y: 2, width: 590, height: 838)), (CGSize(width: 400, height: 842), CGRect(x: 0, y: 300, width: 400, height: 100)), (CGSize(width: 900, height: 500), CGRect(x: 880, y: 10, width: 20, height: 480)), (CGSize(width: 600, height: 845), CGRect(x: 100, y: 100, width: 100, height: 100))] {
            let own = PagesOnPaper.place(page, ink, on: CGSize(width: 595.3, height: 841.9))
            run.say("\(Int(page.width)) x \(Int(page.height)), ink \(thousandth(ink)): \(thousandth(own.x)) \(thousandth(own.y)) \(thousandth(own.scale))")
        }
        try run.compare("print pages as they were published")
    }

    // MARK: Extracts

    /// Music in two, three and four staves and in other keys, as the questions show it.
    @Test func extracts() throws {
        var run = WholeRun()
        let four = MadeSheets.sheet([(0, "E5:4 F5:4 G5:8 F5:8 E5:4 | D5:2 C5:2"), (0, "C5:4 C5:2 B4:4 | B4:2 C5:2"), (1, "G3:2. G3:4 | G3:2 E3:2"), (1, "C3:4 A2:4 G2:2 | r:4 G2:4 C3:2")]), two = MadeSheets.sheet([(0, "E5:4/trill-mark/above_sharp F5:4 G#5:4 A5:4 | B5+D6:2 C6:2"), (1, "C3:2 G3:2 | G2:2 C3:2")]), wide = MadeSheets.sheet([(0, Array(repeating: "C5:16 D5:16 E5:16 F5:16 G5:16 F5:16 E5:16 D5:16 C5:16 D5:16 E5:16 F5:16 G5:16 F5:16 E5:16 D5:16", count: 6).joined(separator: " | ")), (1, "")]), change = MadeSheets.sheet([(0, "C5:1 | C5:1"), (1, "")]) { $0.bars[1].sharps = 3 }, high = MadeSheets.sheet([(0, "C8:1"), (1, "A0:1")])
        for (name, sheet) in [("four voices", four), ("two voices", two), ("a wide one", wide), ("a change of key", change), ("the whole keyboard", high)] {
            for (number, layout) in Music.Layout.allCases.enumerated() {
                run.attempt("\(name), \(layout)") { run in
                    let music = try Self.music(sheet, swing: number == 0 ? "either" : "0:8 960:0", sung: "72:0:480 74:480:960 x")
                    run.say("\(name), \(layout), \(music.sharps) sharps\n" + (try Sheet.engraved(music, layout, theEngraver, exercise: 7, key: MusicKey(rawValue: 7))).inFull.joined(separator: "\n"))
                }
            }
            for sharps in [-7, -3, 0, 1, 4, 6] {
                run.attempt("\(name) in \(sharps)") { run in
                    let music = try Self.music(sheet, sung: "72:0:480").transposed(to: sharps)
                    run.say("\(name) in \(sharps): sung \(Music.sung(music.root).map { "\($0.key)" }), \(digest(music.root.lines))" + (sharps == 1 ? "\n" + music.root.lines.joined(separator: "\n") : ""))
                }
            }
        }
        // The first group of each kind has its number.
        for sheet in [MadeSheets.all.first { $0.name == "groups of notes" }!.make(), MadeSheets.all.first { $0.name == "ornaments" }!.make()] {
            let root = try sheet.whole()
            for own in root.every("tuplet") { own.attributes["show-number"] = "none" }
            Music.numberTuplets(root)
            run.say("numbers of groups: " + root.every("tuplet").map { "\($0.attributes["type"]!)\($0.attributes["show-number"] == nil ? "!" : "")\($0.attributes["bracket"] ?? "")" }.joined(separator: " "))
        }
        try run.compare("print extracts")
    }
    /// As the shelves have them: with the key of each note, and a metre in groups.
    private static func music(_ sheet: Sheet, swing: String? = nil, sung: String? = nil) throws -> Music {
        let root = try sheet.whole()
        for note in root.every("note") { if let key = Printable.key(note) { note.attributes["key"] = "\(key)" } }
        root.first("part/measure/attributes/time")?.attributes["groups"] = "3+1"
        (root.attributes["swing"], root.attributes["sung"]) = (swing, sung)
        return Music(root: root)
    }
}

/// How each kind of line, area and letter of a page of a PDF is drawn: the colours, widths, ends and dashes that it sets, and how often each thing is done.
private final class Drawn {
    private var seen: [String: Int] = [:], order: [String] = []
    private func add(_ name: String) { if seen[name] == nil { order.append(name) }; seen[name, default: 0] += 1 }
    var told: String { order.sorted().map { "\($0) \(seen[$0]!)" }.joined(separator: ", ") }

    init(_ page: CGPDFPage) {
        guard let table = CGPDFOperatorTableCreate() else { return }
        CGPDFOperatorTableSetCallback(table, "w") { Drawn.number("w", $0, $1) }
        CGPDFOperatorTableSetCallback(table, "J") { Drawn.number("J", $0, $1) }
        CGPDFOperatorTableSetCallback(table, "j") { Drawn.number("j", $0, $1) }
        CGPDFOperatorTableSetCallback(table, "d") { scanner, info in
            var phase: CGPDFReal = 0, array: CGPDFArrayRef?
            guard CGPDFScannerPopNumber(scanner, &phase), CGPDFScannerPopArray(scanner, &array), let array else { return }
            let all = (0..<CGPDFArrayGetCount(array)).map { place -> String in var own: CGPDFReal = 0; return CGPDFArrayGetNumber(array, place, &own) ? thousandth(Double(own)) : "?" }
            Unmanaged<Drawn>.fromOpaque(info!).takeUnretainedValue().add("dash \(all.joined(separator: " "))")
        }
        CGPDFOperatorTableSetCallback(table, "S") { Drawn.done("lines", $0, $1) }
        CGPDFOperatorTableSetCallback(table, "f") { Drawn.done("areas", $0, $1) }
        CGPDFOperatorTableSetCallback(table, "q") { Drawn.done("kept", $0, $1) }
        CGPDFOperatorTableSetCallback(table, "Q") { Drawn.done("back", $0, $1) }
        CGPDFOperatorTableSetCallback(table, "Tj") { Drawn.done("letters", $0, $1) }
        CGPDFOperatorTableSetCallback(table, "TJ") { Drawn.done("letters", $0, $1) }
        CGPDFOperatorTableSetCallback(table, "g") { Drawn.number("grey", $0, $1) }
        CGPDFOperatorTableSetCallback(table, "G") { Drawn.number("grey line", $0, $1) }
        let stream = CGPDFContentStreamCreateWithPage(page), scanner = CGPDFScannerCreate(stream, table, Unmanaged.passUnretained(self).toOpaque())
        CGPDFScannerScan(scanner)
        CGPDFScannerRelease(scanner)
        CGPDFContentStreamRelease(stream)
        CGPDFOperatorTableRelease(table)
    }
    private static func number(_ name: String, _ scanner: CGPDFScannerRef, _ info: UnsafeMutableRawPointer?) {
        var own: CGPDFReal = 0
        if CGPDFScannerPopNumber(scanner, &own) { Unmanaged<Drawn>.fromOpaque(info!).takeUnretainedValue().add("\(name) \(thousandth(Double(own)))") }
    }
    private static func done(_ name: String, _ scanner: CGPDFScannerRef, _ info: UnsafeMutableRawPointer?) { Unmanaged<Drawn>.fromOpaque(info!).takeUnretainedValue().add(name) }
}
