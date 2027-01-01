import Foundation
import Testing

/// Scales and exercises for both hands: each hand has its keys for itself.
@MainActor struct HandsTests {
    init() { begin() }

    private typealias Note = (key: Int, start: Int, end: Int)

    /// What each hand has to play, as it stands on the page: the key, and from when to when it is held.
    private func hands(_ sheet: Sheet) -> [[Note]] {
        (0...1).map { staff in
            var out: [Note] = []
            for (bar, begins) in zip(sheet.bars.indices, sheet.begins) {
                for voice in sheet.bars[bar].voices where voice.staff == staff {
                    let starts = Sheet.starts(voice.events, bar: sheet.ticks(of: bar))
                    for (number, event) in voice.events.enumerated() { out += event.pitches.map { ($0.key, begins + starts[number], begins + starts[number + 1]) } }
                }
            }
            return out
        }
    }

    /// The first key that one hand has to play while the other one is on it or has only just left it.
    private func shared(_ drill: Drill, in key: MusicKey) throws -> String? {
        let own = drill.fitted(in: key), hands = hands(own.sheet(in: key)), left = Dictionary(grouping: hands[1], by: \.key)
        try #require(!hands[0].isEmpty && !hands[1].isEmpty)
        return hands[0].first { note in left[note.key]?.contains { $0.start <= note.end + 1 && $0.end >= note.start - 1 } == true }
            .map { "\(own.title(in: key)), \(own.octaves) octaves: both hands on the key \($0.key), the right one from \($0.start) to \($0.end)" }
    }

    /// The left hand had to go to a key from which the right thumb was only just lifting off: nobody can play that.
    @Test(arguments: Drill.Form.allCases.filter { !$0.isBass && $0 != .reach }, Drill.Motion.allCases)
    func noKeyIsForBothHands(_ form: Drill.Form, _ motion: Drill.Motion) throws {
        for material in ["major", "chromatic", "M", "7"] where Drill.forms(Material.named[material]!).contains(form) {
            for (octaves, holder) in [1, 2, 4].flatMap({ octaves in (form == .held ? 1...5 : 1...1).map { (octaves, $0) } }) {
                var drill = Drill(material: material, form: form, motion: motion, octaves: octaves, figure: motion.isParallel ? 4 : 1)
                drill.holder = holder
                guard drill.range == octaves else { continue }
                let both = try drill.keys.compactMap { try shared(drill, in: $0) }
                #expect(both == [], "finger \(holder) holds")
            }
        }
    }

    /// The same under chords: the pattern of the left hand comes up to the chords of the right one.
    @Test(arguments: Material.all.filter { $0.group == .changes }.map(\.id))
    func noBassGoesIntoTheChords(_ material: String) throws {
        for form in Drill.forms(Material.named[material]!) {
            let drill = Drill(material: material, form: form)
            for key in drill.keys { #expect(try shared(drill, in: key) == nil) }
        }
    }

    /// A hand that spans an octave is two octaves from the other one, as in every book: one octave apart both thumbs would lie on one key.
    @Test(arguments: [Drill.Form.octaves, .brokenOctaves, .heldOctaves, .full], [1, 2, 4])
    func octavesAreTwoOctavesApart(_ form: Drill.Form, _ octaves: Int) {
        for key in Drill(material: "M", form: form).keys {
            let hands = hands(Drill(material: form == .full ? "M" : "major", form: form, octaves: octaves, figure: 1).fitted(in: key).sheet(in: key))
            #expect(hands[0].map(\.key) == hands[1].map { $0.key + 24 }, "\(key.name)")
        }
    }

    /// Growing leaps over one octave: at its top the left hand came to the key on which the right one begins.
    @Test func growingLeapsAreTwoOctavesApart() {
        let drill = Drill(material: "major", form: .leaps, octaves: 1, figure: 2)
        for key in drill.keys {
            let hands = hands(drill.fitted(in: key).sheet(in: key))
            #expect(hands[0].map(\.key) == hands[1].map { $0.key + 24 }, "\(key.name)")
        }
    }
}
