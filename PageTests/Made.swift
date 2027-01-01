import CoreText
import SwiftUI
import Testing
@testable import PianoTraining

/// Music, lists and books that are made up here, given to the app as it reads its own, and nothing kept from the case before.
@MainActor enum Made {
    /// Pieces, scores, repertoire, takes and books are empty; the list of pieces and the table of books are those that are given.
    static func begin(_ list: PieceList = .init(nil), _ table: BookTable = .init(nil)) {
        let folder = folder
        Pieces.shared = Pieces(folder.appending(path: "pieces"))
        Originals.shared = Originals(folder.appending(path: "originals"))
        Books.shared = Books(folder, list, table, Catalogues { _ in Data("<x/>".utf8) })
        Repertoire.shared = Repertoire(folder, list)
        Speeds.shared = Speeds(isKept: false)
        Takes.shared = Takes(folder.appending(path: "performing"))
        Recordings.shared = Recordings(folder.appending(path: "recordings"))
        PieceTurns.shared = PieceTurns(isKept: false)
        Wishes.shared.wish = .init()
        Draft.forget()
        for key in ["printPaper", "printSize", "printCleans"] { UserDefaults.standard.removeObject(forKey: key) }
        Web.begin()
    }
    static var folder: URL { URL.temporaryDirectory.appending(path: UUID().uuidString) }

    /// Four quarter notes for the right hand, two half notes for the left one, each bar on other notes than its neighbours.
    static func sheet(_ bars: Int, title: String = "Little tune", hasLeft: Bool = true) -> Sheet {
        func event(_ type: Int, _ step: Int?) -> Sheet.Event {
            var own = Sheet.Event(length: .init(type: type))
            if let step { own.pitches = [.init(step: step, alter: 0)] }
            return own
        }
        var out = Sheet()
        out.title = title
        out.bars = (0..<bars).map { number in
            var bar = Sheet.Bar()
            let up = number % 5
            bar.voices = [.init(staff: 0, events: [28, 30, 32, 30].map { event(4, $0 + up) }), .init(staff: 1, events: hasLeft ? [21, 25].map { event(2, $0 + up) } : [event(0, nil)])]
            if number == 0 { (bar.time, bar.sharps) = (.init(beats: 4, unit: 4), 0) }
            return bar
        }
        return out
    }
    @discardableResult static func piece(_ bars: Int, title: String = "Little tune", hasLeft: Bool = true) -> Work {
        let own = Work(id: Pieces.newID(), sheet: sheet(bars, title: title, hasLeft: hasLeft), source: .hand)
        Pieces.shared.save(own)
        return own
    }

    /// A PDF as a program for notes makes it, its notes signs of a font: on each page a piece of its own, two bars for both hands. `pieces`: four places on the staff of the
    /// right hand, 0 for its top line to 8. `marks`: what the file says is in it, by the number of the page.
    static func engraved(_ pieces: [[Int]], marks: [(name: String, page: Int)] = []) throws -> Data {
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
        for places in pieces {
            context.beginPDFPage(nil)
            line(left, tops[0], left, bottom)
            for (hand, top) in tops.enumerated() {
                for step in 0..<5 { line(left, top + Double(step) * gap, right, top + Double(step) * gap, 0.7) }
                // The clef, 4/4, a bar line and the thick one at the end.
                sign(hand == 0 ? 0xE050 : 0xE062, left + 6, top + (hand == 0 ? 3 : 1) * gap)
                for step in [1.0, 3] { sign(0xE084, left + 30, top + step * gap) }
                for (x, width) in [(middle, 0.8), (right - 5, 0.8), (right - 1.5, 3)] { line(x, top, x, top + 4 * gap, width) }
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

    /// Recordings of a piece with the notes of its score, a quarter note in half a second; the bars that are named are louder. As tools/performances packs them.
    static func performances(_ piece: Work, _ players: [String], video: String? = nil, louder: Range<Int> = 0..<0) throws -> Performances {
        let notes = Ground(piece.sheet).notes, file = folder.appendingPathExtension("data")
        var before = 0, columns: [[UInt16]] = [[], []]
        for note in notes { let on = Int(note.on * 500); columns[0].append(UInt16(on - before)); before = on; columns[1].append(UInt16((note.off - note.on) * 125) - 10) }
        let plain = columns.reduce(Data()) { out, column in column.reduce(out) { $0 + withUnsafeBytes(of: $1.littleEndian) { Data($0) } } } + Data(notes.map { UInt8($0.key) }) + Data(notes.map { louder.contains(Int($0.on / 4)) ? 95 : 60 })
        let packed = try (plain as NSData).compressed(using: .lzma) as Data
        let rows = players.map { player in ["piece": SideBySide.name(piece.id), "id": player, "player": player, "seconds": (notes.last?.off ?? 0) / 2, "part": 2, "offset": 0, "length": packed.count].merging(video.map { ["video": $0, "start": 0] } ?? [:]) { $1 } as [String: Any] }
        let head = try JSONSerialization.data(withJSONObject: ["performances": rows, "order": [String](), "levels": [String: Double]()] as [String: Any])
        try (Data("PRF1".utf8) + withUnsafeBytes(of: UInt32(head.count).littleEndian) { Data($0) } + head).write(to: file)
        try packed.write(to: file.deletingPathExtension().deletingLastPathComponent().appending(path: file.deletingPathExtension().lastPathComponent + "-2.data"))
        return Performances(file)
    }

    /// Packed as the app's own lists.
    static func packed(_ rows: [String: Any]) -> URL {
        let file = folder
        do { try ((JSONSerialization.data(withJSONObject: rows, options: .sortedKeys) as NSData).compressed(using: .lzma) as Data).write(to: file) } catch { Issue.record(error) }
        return file
    }
}
