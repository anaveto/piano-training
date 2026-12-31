import SwiftUI
import Testing
@testable import PianoTraining

extension Sheet {
    /// A page by its two hands: "C4:4 r:4 E4+G4:8. D5:8t | B4:8g C5:1", the keys, the length, a dot, t for a third of a triplet, g for a small note.
    init(_ right: String, _ left: String, title: String = "A page", sharps: Int = 0) {
        func events(_ bar: Substring) -> [Event] {
            bar.split(separator: " ").map { word in
                let parts = word.split(separator: ":"), isTriplet = parts[1].contains("t")
                let keys = parts[0] == "r" ? [] : parts[0].split(separator: "+").map { Pitch(step: 7 * Int(String($0.last!))! + Music.letters.firstIndex(of: String($0.first!))!, alter: $0.contains("#") ? 1 : $0.contains("b") ? -1 : 0) }
                return Event(pitches: keys, length: Length(type: Int(parts[1].prefix { $0.isNumber })!, dots: parts[1].contains(".") ? 1 : 0, actual: isTriplet ? 3 : 1, normal: isTriplet ? 2 : 1), isGrace: parts[1].contains("g"))
            }
        }
        self.init()
        self.title = title
        bars = zip(right.split(separator: "|"), left.split(separator: "|")).map { Bar(voices: [Voice(staff: 0, events: events($0)), Voice(staff: 1, events: events($1))]) }
        (bars[0].time, bars[0].sharps) = (Time(beats: 4, unit: 4), sharps)
    }

    /// The same as it is read from a picture, four bars in a line, and that picture.
    func read() -> (sheet: Sheet, picture: UIImage) {
        var sheet = self
        let size = CGSize(width: 1200, height: 1600), space = 8.0
        func top(_ line: Int, _ staff: Int) -> Double { 120 + 330 * Double(line) + 110 * Double(staff) }
        for bar in bars.indices { for voice in bars[bar].voices.indices {
            let own = bars[bar].voices[voice], starts = Sheet.starts(own.events, bar: ticks(of: bar))
            for event in own.events.indices {
                let step = own.events[event].pitches.first?.step ?? 34, high = own.staff == 0 ? 38 : 26
                sheet.bars[bar].voices[voice].events[event].spot = CGPoint(x: 130 + 260 * (Double(bar % 4) + 0.1 + 0.85 * Double(starts[event]) / 1920), y: top(bar / 4, own.staff) + space / 2 * Double(high - step))
            }
        } }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let picture = UIGraphicsImageRenderer(size: size, format: format).image { page in
            UIColor.white.setFill(); page.fill(CGRect(origin: .zero, size: size)); UIColor.black.setFill()
            for line in 0...(bars.count - 1) / 4 { for staff in 0...1 { for number in 0..<5 { page.fill(CGRect(x: 100, y: top(line, staff) + space * Double(number), width: 1050, height: 1)) } } }
            for spot in sheet.bars.flatMap({ $0.voices.flatMap { $0.events.filter { !$0.pitches.isEmpty }.compactMap(\.spot) } }) { page.cgContext.fillEllipse(in: CGRect(x: spot.x - 5, y: spot.y - 4, width: 10, height: 8)) }
        }
        return (sheet, picture)
    }
}

/// An empty folder of its own, for what a page keeps.
@MainActor func emptyFolder() -> URL { FileManager.default.temporaryDirectory.appending(path: UUID().uuidString) }

/// What stands in the log of today since `begin`.
@MainActor struct Told {
    private let start: Int
    private static var lines: [String] {
        log.flush()
        let folder = URL.libraryDirectory.appending(path: "Logs"), days = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "log" }
        return days.max { $0.lastPathComponent < $1.lastPathComponent }.flatMap { try? String(contentsOf: $0, encoding: .utf8) }?.components(separatedBy: "\n") ?? []
    }
    init() { start = Self.lines.count - 1 }
    var lines: [String] { Array(Self.lines.dropFirst(start)) }
}
