import CoreGraphics
import Foundation

/// What the picture of a page shows plainly and the reader took otherwise. This is the interface alone: the rules come with the branch `scan`, whose file of this name takes the place of this one.
enum ScanRepair {
    struct Change: Identifiable, Equatable {
        enum Kind: String, CaseIterable { case octaveLine, clef, doubleSign, sign }
        /// One note: its chord by bar, voice and place in the picture, which one of the chord from below, and what changes in it.
        struct Note: Equatable { let bar: Int, voice: Int, spot: CGPoint, rank: Int, steps: Int, was: Int, now: Int }
        let id: Int, kind: Kind, bars: ClosedRange<Int>, staff: Int, words: String
        let notes: [Note]
        /// The clef that comes in with it, and the bar.
        var clef: Sheet.Clef?

        func made(in sheet: Sheet) -> Sheet { moved(sheet, 1) }
        func undone(in sheet: Sheet) -> Sheet { moved(sheet, -1) }

        private func moved(_ sheet: Sheet, _ way: Int) -> Sheet {
            var out = sheet
            for note in notes where out.bars.indices.contains(note.bar) && out.bars[note.bar].voices.indices.contains(note.voice) {
                guard let event = out.bars[note.bar].voices[note.voice].events.firstIndex(where: { $0.spot == note.spot && $0.pitches.indices.contains(note.rank) }) else { continue }
                var pitch = out.bars[note.bar].voices[note.voice].events[event].pitches[note.rank]
                pitch.step += way * note.steps
                if pitch.alter == (way > 0 ? note.was : note.now) { pitch.alter = way > 0 ? note.now : note.was }
                out.bars[note.bar].voices[note.voice].events[event].pitches[note.rank] = pitch
            }
            if let clef, out.bars.indices.contains(bars.lowerBound) {
                if way > 0 { out.bars[bars.lowerBound].clefs.append(clef) } else if let own = out.bars[bars.lowerBound].clefs.lastIndex(of: clef) { out.bars[bars.lowerBound].clefs.remove(at: own) }
            }
            return out
        }
    }

    /// `file`: what the reader wrote for this picture, which `sheet` was made from. `changes` are made in the sheet; `doubts` are not, and can be with `made(in:)`.
    static func plain(_ sheet: Sheet, file: Data, picture: CGImage) -> (sheet: Sheet, changes: [Change], doubts: [Change]) { (sheet, [], []) }
}
