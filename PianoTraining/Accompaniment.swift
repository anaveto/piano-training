import Foundation

/// What the left hand does in one bar of a piece, by the notes of the chord in place of their pitches, so that it goes under any other chord.
struct Accompaniment: Codable, Equatable, Identifiable {
    struct Stroke: Codable, Equatable {
        /// Letters above the root, 2 for the third, 7 for the octave; none for a rest.
        var steps: [Int], length: Sheet.Length
    }
    let id: String
    var name: String
    /// How long the bar is.
    let ticks: Int
    let strokes: [Stroke]

    /// Of a bar in which the left hand has one voice and its notes are those of a chord, with passing notes at most.
    init?(_ sheet: Sheet, bar number: Int, id: String) {
        let bar = sheet.bars[number], voices = bar.voices.filter { $0.staff == 1 && $0.events.contains { !$0.pitches.isEmpty } }
        guard voices.count == 1, let own = voices.first, !own.events.contains(where: \.isGrace) else { return nil }
        let pitches = own.events.flatMap(\.pitches)
        guard own.events.count > 1, pitches.count > 1, let low = pitches.min(by: { $0.key < $1.key }), let (root, _) = OwnChords.chord(pitches.map(\.key)) ?? OwnChords.chord(sheet.bars[number].voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } + [low.key - 24]) else { return nil }
        // The letter of the root as it is written there; else the one of its lowest note.
        let home = pitches.first { ($0.key - root) % 12 == 0 } ?? low
        let base = low.step - ((low.step - home.step) % 7 + 7) % 7
        (self.id, ticks) = (id, sheet.ticks(of: number))
        name = "\(sheet.title.isEmpty ? "Own" : sheet.title), bar \(number + 1)"
        strokes = own.events.map { event in Stroke(steps: Set(event.pitches.map { $0.step - base }).sorted(), length: event.length) }
        guard abs(strokes.reduce(0) { $0 + $1.length.ticks } - Double(ticks)) < 2 else { return nil }
    }

    /// Under a chord for so long, with its bass note between F1 and E2 as in the other ways, one octave higher where it all lies high enough.
    func events(_ chord: Numeral, in key: MusicKey, ticks: Int, under top: Int = 127) -> [Sheet.Event] {
        let tones = Voicing.tones(chord, in: key), root = chord.low(in: key)
        var base = Sheet.Pitch(step: root.letter + 14, alter: root.alter)
        while base.key < 41 { base.step += 7 }
        // Over another bass note than the root the pattern begins there and goes through the same chord: 0 4 2 4 over G/B is B G D G.
        let steps = Set(tones.map { $0.degree % 7 }).sorted(), turn = steps.firstIndex(of: (root.letter - chord.root(in: key).letter + 7) % 7) ?? 0
        func turned(_ step: Int) -> Int {
            let within = (step % 7 + 7) % 7, index = steps.lastIndex { $0 <= within }!, to = index + turn
            return step - steps[index] + steps[to % steps.count] + to / steps.count * 7 - steps[turn]
        }
        func pitch(_ step: Int) -> Sheet.Pitch {
            // A note of the chord has its sign, any other one that of the key.
            let own = base.step + turned(step)
            return Sheet.Pitch(step: own, alter: tones.first { $0.letter % 7 == own % 7 }?.alter ?? OwnChords.sign(own, key.sharps))
        }
        let highest = strokes.flatMap(\.steps).map { pitch($0).key }.max() ?? 0
        // Below the tune, and not lower than the keys go.
        if highest >= top, base.step >= 21 { base.step -= 7 } else if highest + 12 < min(top, 62), (strokes.flatMap(\.steps).min() ?? 0) >= 0 { base.step += 7 }
        var out: [Sheet.Event] = [], now = 0.0
        for stroke in strokes where now < Double(ticks) - 1 {
            let left = Double(ticks) - now
            if stroke.length.ticks <= left + 1 {
                out.append(Sheet.Event(pitches: stroke.steps.map(pitch), length: stroke.length))
                now += stroke.length.ticks
            } else {
                // Where the next chord comes earlier the last note ends there.
                var rest = Int(left.rounded())
                while rest > 0 {
                    let length = Sheet.Length.filling(rest), next = rest - Int(length.plain)
                    out.append(Sheet.Event(pitches: stroke.steps.map { var own = pitch($0); own.isTied = next > 0; return own }, length: length))
                    rest = next
                }
                now = Double(ticks)
            }
        }
        return out
    }
}
