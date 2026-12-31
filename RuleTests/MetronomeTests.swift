import Foundation
import Testing

/// What a session asks of the metronome and of the singer. The Player of these tests only keeps it: how it sounds is shown by tools/check-metronome.swift, tools/check-kawai.swift and tools/check-piano.swift.
@MainActor struct MetronomeTests {
    init() { begin() }

    /// The listen button ticks between the beats as a session does at the same tempo, whatever is set for slow beats.
    @Test(arguments: [30, 45, 59, 60, 90, 120], ["{}", #"{"divides":false}"#, #"{"divideBelow":100,"divideLeast":120,"divideMost":240}"#]) func listenAsInASession(tempo: Int, saved: String) throws {
        let settings = try Settings(saved: Data(saved.utf8))
        for (metre, line, time) in [("4/4", "C4:4 D4:4 E4:4 F4:4 | C4:4 D4:4 E4:4 F4:4", (4, 4)), ("6/8", "C4:4. D4:4. | C4:4. D4:4.", (6, 8))] {
            let work = Work(id: Pieces.newID(), sheet: sheet([(0, line)], time: time), source: .hand)
            Pieces.shared.save(work)
            let own = Sitting(.passages, with: settings, .init(id: work.id, bars: 0..<2, tempo: tempo)), first = own.reader.passages[0]
            own.hand.go(first.end - 0.01)
            let bar = Double(first.piece.bar) * first.tick, start = first.start + bar
            func within(_ all: [Double]) -> [Double] { all.map { $0 - start }.filter { $0 > -0.001 && $0 < bar - 0.001 } }
            let rule = MetronomeSubdivision(divides: settings.divides, below: settings.divideBelow, least: settings.divideLeast, most: settings.divideMost)
            let listened = MetronomeAudition(tempo: tempo, metre: try #require(MetronomeMetre.named(metre))), clicks = listened.clicks(rule)
            #expect(abs(listened.barSeconds - bar) < 0.001)
            func areAlike(_ a: [Double], _ b: [Double]) -> Bool { a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) < 0.002 } }
            #expect(areAlike(within(own.player.clicks.map(\.at)), clicks.filter { !$0.between }.map(\.at)), "\(metre)")
            // Beside the button it ticks between the beats at each tempo, in a session where the beats are slow.
            let isSlow = rule.parts(bar / Double(metre == "4/4" ? 4 : 2), hands: [], isCompound: metre == "6/8") > 1
            if isSlow { #expect(areAlike(within(own.player.between), clicks.filter(\.between).map(\.at)), "\(metre)") } else { #expect(own.player.between.isEmpty, "\(metre)") }
            #expect(own.player.clicks.filter { $0.at > start - 0.001 && $0.at < start + bar - 0.001 }.map(\.strong) == clicks.filter { !$0.between }.map(\.strong), "\(metre)")
        }
    }

    /// Songs for voice and piano: the singer comes with the player, each note at its place in the bar.
    @Test func theSingerComesToo() throws {
        let own = try Sitting(.keys, #"{"saysWhy":true,"tempo":100,"ahead":2,"reading":{"kinds":["Accompaniment"]},"options":{"sings":true}}"#), first = own.reader.passages[0]
        try #require(!first.sung.isEmpty)
        own.hand.go(first.end)
        let heard = own.player.performed.flatMap { part in part.notes.filter { $0.by == .singer }.map { (key: $0.key, at: (part.at ?? 0) + $0.on) } }.prefix(first.sung.count)
        #expect(heard.map(\.key) == first.sung.map(\.key))
        #expect(zip(heard, first.sung).allSatisfy { abs($0.at - (first.start + first.sounds($1.start) * first.tick)) < 0.002 })
        // Without the switch nobody sings.
        let alone = try Sitting(.keys, #"{"saysWhy":true,"tempo":100,"ahead":2,"reading":{"kinds":["Accompaniment"]}}"#)
        alone.hand.go(Clock.now + 30)
        #expect(alone.player.performed.isEmpty)
    }
}
