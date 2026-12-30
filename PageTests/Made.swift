import SwiftUI
import Testing
@testable import PianoTraining

/// Music, lists and books that are made up here, given to the app as it reads its own, and nothing kept from the case before.
@MainActor enum Made {
    /// Pieces, scores, repertoire and books are empty; the list of pieces and the table of books are those that are given.
    static func begin(_ list: PieceList = .init(nil), _ table: BookTable = .init(nil)) {
        let folder = folder
        Pieces.shared = Pieces(folder.appending(path: "pieces"))
        Originals.shared = Originals(folder.appending(path: "originals"))
        Books.shared = Books(folder, list, table, Catalogues { _ in Data("<x/>".utf8) })
        Repertoire.shared = Repertoire(folder, list)
        Speeds.shared = Speeds(isKept: false)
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

    /// Packed as the app's own lists.
    static func packed(_ rows: [String: Any]) -> URL {
        let file = folder
        do { try ((JSONSerialization.data(withJSONObject: rows, options: .sortedKeys) as NSData).compressed(using: .lzma) as Data).write(to: file) } catch { Issue.record(error) }
        return file
    }
}
