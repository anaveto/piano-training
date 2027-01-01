import PDFKit
import Testing

/// Scores as they come in, made up here: pages, notes, a picture, a shelf of ready ones. And none that a test before has left.
@MainActor enum Scores {
    static func none() {
        let folder = scratch.appending(path: UUID().uuidString), list = PieceList(nil)
        Store.shared.settings = Settings()
        Originals.shared = Originals(folder.appending(path: "originals"))
        Repertoire.shared = Repertoire(folder, list)
        Books.shared = Books(folder, list, BookTable(nil), Catalogues { _ in Data("<x/>".utf8) })
        // Nor one of the shelves that lie in this copy of the app.
        (Pieces.shared.shelves, Pieces.shared.scores) = ([], nil)
        Draft.forget()
        (Inbox.shared.file, Inbox.shared.isOpen) = (nil, false)
        PhotoReader.reader = nil
        PagesDesk.height = 400
        PieceSearch.seen = []
        KnownPiece.knows = { sheet, fixes, _, _ in .init(sheet: sheet, fixes: fixes, names: []) }
        for key in ["printPaper", "printSize", "printCleans"] { UserDefaults.standard.removeObject(forKey: key) }
    }

    /// Each with its number on it. `size`: of the paper, in points. `marks`: what the file says is in it, by the number of the page; `title`: what it says it is; `isYellow`: as old paper is scanned.
    static func pages(_ count: Int, size: CGSize = CGSize(width: 595, height: 842), marks: [(name: String, page: Int)] = [], title: String? = nil, isYellow: Bool = false) -> Data {
        let data = NSMutableData()
        var page = CGRect(origin: .zero, size: size)
        let context = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &page, title.map { [kCGPDFContextTitle: $0] as CFDictionary })!
        for number in 1...count {
            context.beginPDFPage(nil)
            if isYellow { context.setFillColor(red: 1, green: 0.9, blue: 0.7, alpha: 1); context.fill(page); context.setFillColor(gray: 0, alpha: 1) }
            for line in 0..<5 { context.stroke(CGRect(x: 70, y: 600 + 6 * line, width: 20 * number, height: 1)) }
            // With print on it: a file without any is a scan, and the names in it are compared with those of all books.
            context.textPosition = CGPoint(x: 70, y: 40)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "\(10000 + number)")), context)
            context.endPDFPage()
        }
        if !marks.isEmpty { CGPDFContextSetOutline(context, ["Children": marks.map { ["Title": $0.name, "Destination": $0.page] as [String: Any] }] as CFDictionary) }
        context.closePDF()
        return data as Data
    }

    /// A PDF as a program for notes makes it, its notes signs of a font: on each page a piece of its own, two bars for both hands. `pieces`: four places on the staff of the
    /// right hand, 0 for its top line to 8. `marks`: what the file says is in it, by the number of the page. `isOne`: all pages are one piece.
    static func engraved(_ pieces: [[Int]], marks: [(name: String, page: Int)] = [], isOne: Bool = false) throws -> Data {
        let file = try #require(Bundle.main.url(forResource: "data/fonts/Leipzig", withExtension: "woff2")), own = try #require(CTFontManagerCreateFontDescriptorFromData(try Data(contentsOf: file) as CFData))
        let gap = 6.0, face = CTFontCreateWithFontDescriptor(own, 4 * gap, nil), data = NSMutableData()
        var page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let consumer = try #require(CGDataConsumer(data: data)), context = try #require(CGContext(consumer: consumer, mediaBox: &page, nil)), left = 70.0, right = page.width - 70, tops = [200.0, 260.0], bottom = tops[1] + 4 * gap, middle = (left + right) / 2 + 20
        func line(_ x: Double, _ y: Double, _ toX: Double, _ toY: Double, _ width: Double = 0.8) {
            context.setLineWidth(width)
            context.strokeLineSegments(between: [CGPoint(x: x, y: page.height - y), CGPoint(x: toX, y: page.height - toY)])
        }
        func sign(_ code: UInt16, _ x: Double, _ y: Double) {
            var code = code, glyph = CGGlyph(), place = CGPoint(x: x, y: page.height - y)
            CTFontGetGlyphsForCharacters(face, &code, &glyph, 1)
            CTFontDrawGlyphs(face, &glyph, &place, 1, context)
        }
        for (number, places) in pieces.enumerated() {
            context.beginPDFPage(nil)
            line(left, tops[0], left, bottom)
            for (hand, top) in tops.enumerated() {
                for step in 0..<5 { line(left, top + Double(step) * gap, right, top + Double(step) * gap, 0.7) }
                // The clef, 4/4, a bar line and the thick one at the end.
                sign(hand == 0 ? 0xE050 : 0xE062, left + 6, top + (hand == 0 ? 3 : 1) * gap)
                if !isOne || number == 0 { for step in [1.0, 3] { sign(0xE084, left + 30, top + step * gap) } }
                for (x, width) in [(middle, 0.8), (right - 5, 0.8)] + (!isOne || number == pieces.count - 1 ? [(right - 1.5, 3)] : []) { line(x, top, x, top + 4 * gap, width) }
                for from in [left + 55, middle + 15] {
                    for (beat, place) in places.enumerated() {
                        let x = from + 42 * Double(beat), y = top + Double(place + hand) * gap / 2
                        sign(0xE0A4, x, y)
                        line(x + 1.18 * gap, y - 1, x + 1.18 * gap, y - 3.5 * gap, 0.7)
                    }
                }
            }
            context.endPDFPage()
        }
        // An outline that PDFKit sets is not written.
        if !marks.isEmpty { CGPDFContextSetOutline(context, [kCGPDFOutlineChildren as String: marks.map { [kCGPDFOutlineTitle as String: $0.name, kCGPDFOutlineDestination as String: $0.page] as [String: Any] }] as CFDictionary) }
        context.closePDF()
        return data as Data
    }

    /// A tune of quarter notes, four in a bar, as a file with notes.
    nonisolated static func notes(_ bars: Int = 3, title: String = "", composer: String = "") -> Data {
        Data("""
        <?xml version="1.0" encoding="UTF-8"?><score-partwise version="3.1"><work><work-title>\(title)</work-title></work><identification><creator type="composer">\(composer)</creator></identification><part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list><part id="P1">\((1...bars).map { number in """
        <measure number="\(number)">\(number == 1 ? "<attributes><divisions>1</divisions><key><fifths>0</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time><clef><sign>G</sign><line>2</line></clef></attributes>" : "")\(["C", "E", "G", "E"].map { "<note><pitch><step>\($0)</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type></note>" }.joined())</measure>
        """ }.joined())</part></score-partwise>
        """.utf8)
    }

    /// What the reader of pictures writes of a page: quarter notes of the octave from C4, each with its place in the picture. "C E G E | D F A F"
    nonisolated static func written(_ bars: String) -> String {
        let all = bars.components(separatedBy: " | ").enumerated().map { bar, notes in
            let own = notes.split(separator: " ").enumerated().map { place, step in "<note><!-- imgpos: (\(20 + 130 * bar + 30 * place), \(40 + 5 * ((3 * bar + place * place) % 7))) --><pitch><step>\(step)</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type></note>" }
            return "<measure number=\"\(bar + 1)\">\(bar == 0 ? "<attributes><divisions>1</divisions><time><beats>4</beats><beat-type>4</beat-type></time></attributes>" : "")\(own.joined())</measure>"
        }
        return "<score-partwise><part-list><score-part id=\"P1\"/></part-list><part id=\"P1\">\(all.joined())</part></score-partwise>"
    }

    /// White, with a black corner at the upper left, a tenth of each side.
    static func picture(_ width: Int = 60, _ height: Int = 80) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: UIGraphicsImageRendererFormat()).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width / 10, height: height / 10))
        }
    }

    /// What another thread does is over: waits until something is so, and no longer than it takes a program that hangs to be noticed.
    static func until(_ isSo: () -> Bool) async {
        let end = ContinuousClock.now + .seconds(20)
        while !isSo(), ContinuousClock.now < end { await Task.yield() }
    }

    /// As it lies in a folder.
    static func file(_ data: Data, _ name: String, in folder: String = "Files") throws -> URL {
        let own = scratch.appending(path: UUID().uuidString).appending(path: folder)
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        try data.write(to: own.appending(path: name))
        return own.appending(path: name)
    }

    /// Pages in the list of those that came in; their file is not there.
    static func taken(_ count: Int? = nil, place: String = "Files", added: Date = Date()) -> Taken { Taken(kind: .pages, piece: nil, title: "Pages", composer: "", place: place, name: "pages.pdf", added: added, count: count) }

    struct Ready { let id: String, title: String; var composer = "", group: String?, whole: Bool?, source: String?, text: Data? }
    /// A shelf as the app's private files have it. A text that is no music cannot be shown.
    static func shelf(_ id: String, _ title: String, _ all: [Ready]) throws -> Pieces.Shelf {
        // The list has a place of its own, however long it is.
        let place = 8 + 4096
        var texts = Data()
        let entries = try all.map { one -> [String: Any] in
            let text = try ((one.text ?? notes()) as NSData).compressed(using: .lzma) as Data
            defer { texts.append(text) }
            var row: [String: Any] = ["id": one.id, "title": one.title, "composer": one.composer, "offset": place + texts.count, "length": text.count]
            (row["group"], row["whole"], row["source"]) = (one.group, one.whole, one.source)
            return row
        }
        var list = try JSONSerialization.data(withJSONObject: entries)
        list.append(Data(repeating: 0x20, count: 4096 - list.count))
        let file = try file(Data("PCS1".utf8) + withUnsafeBytes(of: UInt32(list.count).littleEndian) { Data($0) } + list + texts, id + ".pieces")
        return try #require(Pieces.Shelf(id, title, file))
    }

    /// The passages, as they stand after some days: what is known of them, "3f2a91bc/1:7", and at which share of its tempo each was clean.
    static func course(known: [String] = [], clean: [String: Double] = [:]) throws -> Course {
        let kept: [String: Any] = ["version": 3, "items": Dictionary(uniqueKeysWithValues: known.map { ($0, ["stage": "known", "due": 1_000_000]) }), "asked": 0, "times": [Double](), "seen": [String](), "levels": clean]
        return Course(.passages, Store.shared.settings, try file(JSONSerialization.data(withJSONObject: kept), "passages.json").deletingLastPathComponent())
    }

    /// A piece that is kept: one voice for each staff that is written, "C4:4 D4:4 E4:2 | G4:1".
    @discardableResult static func piece(_ voices: String..., title: String = "Little tune", composer: String = "", source: Work.Source = .hand, change: (inout Work) -> Void = { _ in }) -> Work {
        var own = Work(id: Pieces.newID(), sheet: sheet(voices.enumerated().map { ($0.offset, $0.element) }, title: title), source: source)
        own.sheet.composer = composer
        change(&own)
        Pieces.shared.save(own)
        return Pieces.shared[own.id]!
    }
    static let twoBars = "C4:4 D4:4 E4:4 F4:4 | G4:4 F4:4 E4:4 D4:4"
    static let fourBars = twoBars + " | E4:4 F4:4 G4:4 A4:4 | C5:4 B4:4 A4:4 G4:4"
}

/// This copy of the app has the real pieces that come after an exercise: their counts are in the code, the pieces themselves are not (docs/music-files.md).
let hasFigures = !figuresInPieces.isEmpty && Bundle.main.urls(forResourcesWithExtension: "figures", subdirectory: nil)?.isEmpty == false
