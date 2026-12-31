import SwiftUI
import Testing
@testable import PianoTraining

/// Pianists and the player side by side: before anything was played, while it is played, and what stands there once it is compared. The pianists and their playing are made up here; none has a video, so nothing is loaded.
/// Which places differ is in tools/check-alike.swift.
@MainActor @Suite(.serialized) struct BesideTests {
    private let first = "Ada Example", second = "Ben Example", sheet = Made.sheet(16)
    private let begin = "Play the piece or a passage in your own way first, before you hear anybody."

    init() { Drawn.step("silent") }

    /// All of the piece, two seconds a bar, some bars of it louder.
    private func playing(loud: Range<Int> = 0..<0) -> [Stroke] {
        sheet.sounding(tempo: 120, .plain).sorted { ($0.on, $0.key) < ($1.on, $1.key) }.map { Stroke(key: $0.key, on: $0.on, off: $0.off, velocity: loud.contains(Int($0.on / 2)) ? 105 : 60) }
    }

    /// A file of performances as the app has it: a head, and behind it the notes of each by columns.
    private func store(_ playings: [(player: String, strokes: [Stroke])], piece: String, style: String? = nil) throws -> Performances {
        func word(_ value: Int) -> [UInt8] { [UInt8(value & 255), UInt8(value >> 8)] }
        let room = 8192
        var body = Data(), performances: [[String: Any]] = []
        for (player, strokes) in playings {
            let times = strokes.map { Int((1000 * $0.on).rounded()) }, gaps = zip(times, [0] + times).flatMap { word($0 - $1) }, lengths = strokes.flatMap { word(Int((250 * ($0.off - $0.on)).rounded())) }
            let notes = try (Data(gaps + lengths + strokes.map { UInt8($0.key) } + strokes.map { UInt8($0.velocity) }) as NSData).compressed(using: .lzma) as Data
            var own: [String: Any] = ["piece": piece, "id": player, "player": player, "year": 1980, "seconds": 32, "offset": 8 + room + body.count, "length": notes.count]
            own["style"] = style
            performances.append(own)
            body += notes
        }
        let head = try JSONSerialization.data(withJSONObject: ["performances": performances, "order": [String](), "levels": [String: Double]()] as [String: Any]), file = emptyFolder()
        var all = Data("PRF1".utf8)
        all.append(contentsOf: word(room) + [0, 0])
        // Blanks behind the head, so that the places in the file do not hang on its length.
        for part in [head, Data(repeating: 0x20, count: room - head.count), body] { all.append(part) }
        try all.write(to: file)
        return Performances(file)
    }

    /// The page with the notes of all pianists read: it would look for them in the app's own file.
    private func open(_ page: SideBySide, _ store: Performances, _ size: CGSize) async throws -> Visit {
        for one in page.performances.reversed() {
            page.second = .pianist(one.id)
            await page.load(store)
        }
        #expect(page.performances.allSatisfy { page.takes[.pianist($0.id)] != nil })
        return try await Visit(on: NavigationStack { SideBySideView(page, player: Drawn.player) }, size)
    }
    private func piece(_ size: CGSize) async throws -> Visit {
        let store = try store([(first, playing()), (second, playing(loud: 10..<12))], piece: "made-up")
        return try await open(SideBySide(Work(id: "made-up", sheet: sheet, source: .hand), store, folder: emptyFolder()), store, size)
    }

    /// Keys of the player, the last one just now.
    private func play(_ strokes: [Stroke]) {
        let begin = SightReader.now - (strokes.map(\.off).max() ?? 0)
        for (time, down, own) in strokes.flatMap({ [($0.on, true, $0), ($0.off, false, $0)] }).sorted(by: { ($0.0, $0.1 ? 1 : 0) < ($1.0, $1.1 ? 1 : 0) }) { Drawn.midi.onKey?(own.key, down, begin + time, own.velocity) }
    }

    /// All that the page tells from its top to its end, and that nothing covers another there.
    private func names(_ app: Visit) async throws -> [String] {
        var all: [String] = []
        try await app.drawn.through { _ in
            app.isClear()
            all += app.all.compactMap(\.label).filter { !all.contains($0) }
        }
        return all
    }

    /// First only the pianists and what to do; after one's own playing the two lines over the bars, the one place that differs, and the score.
    @Test(arguments: [Drawn.upright, Drawn.across]) func compared(_ size: CGSize) async throws {
        let app = try await piece(size)
        try await app.see(begin)
        let before = try await names(app)
        #expect(app.bar == sheet.title && before.contains("Hear \(first) from the notes") && before.contains { $0.hasPrefix("\(second), 1980, ") && $0.hasSuffix("without video") } && !before.contains { $0.contains(" of both over the bars") }, "\(before)")
        play(playing(loud: 4..<6))
        try await app.see("Playing: \(playing().count) notes. It is compared 3 seconds after the last one.")
        app.isClear()
        try await app.see("Hear \(first) now. ", begins: true, within: 15)
        let after = try await names(app)
        #expect(after.contains("Time of both over the bars") && after.contains("Loudness of both over the bars"), "\(after)")
        #expect(after.filter { $0.contains(" here than ") }.count == 1 && after.contains { $0.hasSuffix("You are louder here than \(first)") } && after.contains { $0.contains(sheet.name(4..<6).capitalizedFirst) }, "\(after)")
        #expect(after.contains { $0.hasPrefix("Line ") && $0.contains(", bars ") } && after.contains("One after the other") && !after.contains("In the video"), "\(after)")
        try await app.close()
    }

    /// Keys that are not in the piece are told; then one is heard, slower, too, and played after, and the next pianist has other places.
    @Test func oneAfterTheOther() async throws {
        let app = try await piece(Drawn.upright)
        play((0..<12).map { Stroke(key: 30 + $0 % 2, on: Double($0) / 4, off: Double($0) / 4 + 0.2, velocity: 60) })
        try await app.see("These notes are not found in the piece. Play at least one or two bars of it.", within: 15)
        app.isClear()
        play(playing(loud: 4..<6))
        try await app.see("Hear \(first) now. ", begins: true, within: 15)
        try await app.step("Tempo", up: false, 10)
        #expect(app.says("50%"))
        try await app.tap("Hear \(first) from the notes")
        try await app.see("Stop")
        app.isClear()
        try await app.see("Play the same passage as \(first) does. It is compared by itself when you stop.")
        try await app.tap("Stop")
        try await app.gone("Stop")
        play(playing(loud: 4..<6))
        try await app.see("These places differ most. Hear both, and play again if you like.", within: 15)
        try await app.scroll(to: "Next: \(second)", .button)
        try await app.tap("Next: \(second)")
        #expect(app.one("\(second), 1980, ", .selected, begins: true) != nil)
        let there = try await names(app)
        #expect(there.contains { $0.contains(" here than \(second)") } && !there.contains { $0.contains(" here than \(first)") }, "\(there)")
        try await app.close()
    }

    /// A recording without a score: its places are named by the time in it, and no score is drawn.
    @Test(arguments: [Drawn.upright, Drawn.across]) func aRecording(_ size: CGSize) async throws {
        let title = "Made-up blues", store = try store([(first, playing())], piece: title, style: "jazz"), solo = try #require(store.solos[Performances.tune("jazz", title)]?.first)
        let app = try await open(try #require(SideBySide(solo, store, folder: emptyFolder())), store, size)
        try await app.see(begin)
        #expect(app.bar == title)
        app.isClear()
        play(playing(loud: 4..<6))
        try await app.see("Hear \(first) now. ", begins: true, within: 15)
        let after = try await names(app)
        #expect(after.filter { $0.contains(" here than ") }.count == 1 && after.contains { $0.range(of: "^[0-9]+:[0-9]{2} to [0-9]+:[0-9]{2}, You are louder here than \(first)$", options: .regularExpression) != nil }, "\(after)")
        #expect(!after.contains { $0.hasPrefix("Line ") })
        try await app.close()
    }
}
