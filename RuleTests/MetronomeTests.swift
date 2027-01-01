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

    /// The listen button has any time signature: what is written is what sounds and what the next start begins with, for every number of beats of every note value.
    @Test(arguments: [1, 2, 4, 8, 16, 32, 64, 128]) func anyTimeSignature(unit: Int) throws {
        let name = "any time signature \(unit)", kept = try #require(UserDefaults(suiteName: name))
        defer { kept.removePersistentDomain(forName: name) }
        for beats in 1...99 {
            kept.set("\(beats)/\(unit)", forKey: MetronomeAudition.metreKey)
            for tempo in [1, 60, 500] {
                kept.set(tempo, forKey: MetronomeAudition.tempoKey)
                let own = MetronomeAudition.load(from: kept), clicks = own.clicks(), around = Double(beats * 4 * 60) / Double(unit * tempo)
                #expect((own.metre.beats, own.metre.unit) == (beats, unit) && abs(own.barSeconds - around) < 0.0001, "\(beats)/\(unit)")
                // The first beat alone is strong, but in 5/4 and 7/4; nothing sounds closer than sixteenths do at 500, over the bar line neither.
                #expect(clicks[0].strong && clicks[0].at == 0 && (unit < 8 || clicks.filter(\.strong).count == 1), "\(beats)/\(unit)")
                let at = clicks.map(\.at) + [own.barSeconds * Double(own.bars)]
                #expect(zip(at.dropFirst(), at).allSatisfy { $0 - $1 > 0.0299 }, "\(beats)/\(unit) at \(tempo)")
                own.save(to: kept)
                #expect(MetronomeAudition.load(from: kept) == own, "\(beats)/\(unit)")
            }
        }
    }

    /// With its groups, as a score writes them; what is none leaves the one before.
    static let grouped: [String: [Int]] = ["15/16": [3, 3, 3, 3, 3], "5+5+5/16": [3, 2, 3, 2, 3, 2], "15/16 (15)": [15], "2+2+3+2+2/8": [2, 2, 3, 2, 2], "7/8 (3+2+2)": [3, 2, 2], " 3 + 4 / 4 ": [3, 4],
                                           "5/16": [5], "6/8": [3, 3], "4+4/4": [4, 4]]
    static let unread = ["0/4", "100/8", "50+50/8", "7/8 (2+2)", "3+/8", "5/7", "5", "/", "", "-3/4", "99999999999999999999/8"]
    @Test(arguments: grouped.keys.sorted() + unread) func groupsOfATimeSignature(text: String) throws {
        let name = "groups of \(text.replacing("/", with: " over "))", kept = try #require(UserDefaults(suiteName: name))
        defer { kept.removePersistentDomain(forName: name) }
        kept.set(text, forKey: MetronomeAudition.metreKey)
        let own = MetronomeAudition.load(from: kept)
        #expect(own.metre.groups == Self.grouped[text] ?? [4])
        own.save(to: kept)
        #expect(MetronomeAudition.load(from: kept) == own)
    }

    /// The strong beats of quarters are the first of each group: 4+4/4 and 5+5/4 have two.
    static let strong: [String: [Int]] = ["4+4/4": [0, 4], "5+5/4": [0, 5], "3+4/4": [0, 3], "8/4": [0], "4/4": [0]]
    @Test(arguments: strong.keys.sorted()) func strongBeats(text: String) throws {
        let clicks = MetronomeAudition(tempo: 60, metre: try #require(MetronomeMetre.named(text))).clicks()
        #expect(clicks.filter(\.strong).map { Int($0.at.rounded()) } == Self.strong[text])
    }

    /// "Horrible metronome bell": no piano rings a bell on the beat unless its player chose one, neither at the first start nor with the sound that an earlier version had.
    @Test(arguments: [nil] + MetronomeSound.allCases.map(\.rawValue)) func noBellUnasked(_ before: String?) throws {
        let kept = try #require(UserDefaults(suiteName: "no bell"))
        defer { kept.removePersistentDomain(forName: "no bell") }
        kept.set(before, forKey: MetronomeSound.defaultsKey)
        let own = MetronomeSounds.load(from: kept)
        #expect([own.keyboardBeat, own.keyboardSubdivision].allSatisfy { !$0.name.contains(/[Bb]ell|Triangle/) }, "\(own.keyboardBeat.name), \(own.keyboardSubdivision.name)")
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
