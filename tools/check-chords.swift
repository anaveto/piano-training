// Checks the chord symbols (ChordTypes.swift): spelling, what counts as right, the frequencies, the saved ids.
//   swiftc -swift-version 5 -o check-chords check-chords.swift(as main.swift) no-passages.swift ../PianoTraining/{Music,Evenness,Push,Kept,Day,Shade,Expression,ChordTypes,ChordOrder,Bank,Technique,Leaps,TechniqueForms,Rhythm,Harmony,Styles,OwnChords,Accompaniment,Voicing,Quiz,Swing,Finding,Theory,TheoryOrder,KeyOrder,Harmonising,Solo,SoloSong,Ideas,SameTune,Song,Sheet,SheetSigns,Engraver,Lead,Transposing,Sparing,Others,Performing,Fingers,Fingering,FingerOrder,Wall,Scale,Library,Recall,Shift,SkillMap,Course,Statistics,EarRows,Areas,FirstSteps,Pieces,Placement,NoteLog,Notices,OwnVerdict,Repertoire,Practice,Books,WorkTime,Figures,OwnPlaying,Slips}.swift; check-chords
import Foundation
import os

let log = Logger(OSLog.disabled)

var bad = 0
func expect(_ name: String, _ ok: Bool) { if !ok { bad += 1 }; print(ok ? "ok  " : "BAD ", name) }
func quiet(_ name: String, _ ok: Bool) { if !ok { bad += 1; print("BAD ", name) } }
func names(_ notes: [Written]) -> String { notes.map(Chord.name).joined(separator: " ") }
func chord(_ root: Int, _ type: String, _ bass: Int? = nil, other: Bool = false) -> Chord { Chord(root: root, type: ChordType(rawValue: type)!, bass: bass, otherRoot: other) }

// Spelled by hand.
for (made, symbol, notes) in [
    (chord(0, "m7"), "Cm7", "C E♭ G B♭"), (chord(1, "m7♭5"), "C♯m7♭5", "C♯ E G B"), (chord(3, "m9"), "E♭m9", "E♭ G♭ B♭ D♭ F"), (chord(11, "aug"), "Baug", "B D♯ F𝄪"),
    (chord(10, "7"), "B♭7", "B♭ D F A♭"), (chord(11, "dim7"), "Bdim7", "B D F A♭"), (chord(2, "sus2"), "Dsus2", "D E A"), (chord(7, "sus4"), "Gsus4", "G C D"),
    (chord(0, "7♭9"), "C7♭9", "C E G B♭ D♭"), (chord(7, "7♯9"), "G7♯9", "G B D F A♯"), (chord(0, "7♯9♯5"), "C7♯9♯5", "C E G♯ B♭ D♯"), (chord(5, "maj7♯11"), "Fmaj7♯11", "F A C E B"),
    (chord(0, "13"), "C13", "C E G B♭ D A"), (chord(2, "7♭9♭13"), "D7♭9♭13", "D F♯ A C E♭ B♭"), (chord(9, "m(maj7)"), "Am(maj7)", "A C E G♯"), (chord(0, "6/9"), "C6/9", "C E G A D"),
    (chord(0, "11"), "C11", "C E G B♭ D F"), (chord(4, "7alt"), "E7alt", "E G♯ B♯ D F𝄪"), (chord(7, "5"), "G5", "G D"), (chord(0, "9sus4"), "C9sus4", "C F G B♭ D"),
    (chord(0, "", 4), "C/E", "E G C"), (chord(0, "", 7), "C/G", "G C E"), (chord(2, "", 4), "D/F♯", "F♯ A D"), (chord(0, "7", 10), "C7/B♭", "B♭ C E G"),
    (chord(9, "m", 10), "Am/G", "G A C E"), (chord(5, "", 2), "F/G", "G F A C"), (chord(0, "", 10), "C/B♭", "B♭ C E G"), (chord(9, "m7", 3), "Am7/C", "C E G A"),
    (chord(0, "9", 4), "C9/E", "E C G B♭ D"), (chord(1, "", nil, other: true), "C♯", "C♯ E♯ G♯"), (chord(6, ""), "G♭", "G♭ B♭ D♭"), (chord(6, "", nil, other: true), "F♯", "F♯ A♯ C♯"),
    (chord(8, "m", nil, other: true), "A♭m", "A♭ C♭ E♭"), (chord(11, "", nil, other: true), "C♭", "C♭ E♭ G♭"), (chord(3, "", nil, other: true), "E♭", "E♭ G B♭"),
] { expect("\(symbol) = \(notes)" + (made.symbol == symbol && names(made.notes) == notes ? "" : "; found \(made.symbol) = \(names(made.notes))"), made.symbol == symbol && names(made.notes) == notes) }

// All of them: right letters, notes on the keyboard, the id leads back, what is shown is right and no other chord's note is.
let all = FrequentChord.all
var played = 0
for entry in all {
    guard let made = Chord(id: entry.id) else { quiet("id \(entry.id)", false); continue }
    quiet("\(entry.id) id", made.id == entry.id)
    quiet("\(made.symbol) signs", made.notes.allSatisfy { abs($0.alter) <= 2 && (40...100).contains($0.key) })
    quiet("\(made.symbol) lowest", made.notes[0].key % 12 == (made.root + (made.bass ?? 0)) % 12 && made.notes.min { $0.key < $1.key } == made.notes[0])
    for other in [false, true] {
        let it = Chord(root: made.root, type: made.type, bass: made.bass, otherRoot: other), keys = Set(it.notes.map(\.key))
        quiet("\(it.symbol) shown is right, with all notes needed, too", it.judge(keys) == .right && it.judge(keys, omissions: false) == .right)
        quiet("\(it.symbol) same keys", Set(it.notes.map { $0.key % 12 }) == made.pitchClasses)
        quiet("\(it.symbol) doubled below", it.judge(keys.union([it.notes[0].key - 12])) == .right)
        quiet("\(it.symbol) written back", it.written(keys).map(\.key) == keys.sorted() && it.written(keys) == it.notes.sorted { $0.key < $1.key })
        // One note a semitone or two off, where that is no note that may be added.
        for note in it.notes {
            for off in [-1, 1] where !it.notes.contains(where: { ($0.key - note.key - off) % 12 == 0 }) {
                let changed = keys.subtracting([note.key]).union([note.key + off]), judged = it.judge(changed)
                let added = made.type.rawValue == "7alt" || it.written([note.key + off]).count == 1
                if !added { quiet("\(it.symbol) with \(note.key + off) for \(note.key): \(judged)", judged != .right && judged != .bass); played += 1 }
            }
        }
        if let bass = it.bass, keys.count > 2 {
            let low = it.notes.dropFirst().first { ($0.key - it.root) % 12 != bass }!
            quiet("\(it.symbol) with another lowest note", it.judge(keys.union([low.key - 24])) == .bass)
        }
    }
}
expect("\(all.count) chords, each as shown right, \(played) with one note off not", all.count > 2000)

// What may be missing or be added.
func keys(_ text: String) -> Set<Int> { Set(text.split(separator: " ").map { Int($0)! }) }
let c13 = chord(0, "13"), c7 = chord(0, "7"), alt = chord(0, "7alt"), c = chord(0, "")
expect("C7 without the fifth, not where it is needed", c7.judge(keys("60 64 70")) == .right && c7.judge(keys("60 64 70"), omissions: false) == .open)
expect("a triad needs its fifth", c.judge(keys("60 64")) == .open)
expect("C13: without G and D, with F, not without A", c13.judge(keys("60 64 70 81")) == .right && c13.judge(keys("60 64 65 70 81")) == .right && c13.judge(keys("60 64 67 70 74")) == .open)
expect("C7 is not right for C9, C9 not for C7", chord(0, "9").judge(keys("60 64 67 70")) == .open && c7.judge(keys("60 64 67 70 74")) == .wrong)
expect("maj7 for 7", c7.judge(keys("60 64 67 71")) == .wrong)
expect("C7alt: one altered fifth and one altered ninth, any of them", alt.judge(keys("60 64 66 70 73")) == .right && alt.judge(keys("60 64 68 70 75")) == .right && alt.judge(keys("60 64 68 70")) == .open
       && alt.judge(keys("60 64 67 70 73")) == .wrong && alt.judge(keys("60 64 68 70 74")) == .wrong)
expect("without the root, if so set", c7.judge(keys("64 67 70"), rootless: true) == .right && c7.judge(keys("64 67 70")) == .open && c7.judge(keys("64 70"), rootless: true) == .right)
expect("the root below, if so set", c.judge(keys("64 67 72")) == .right && c.judge(keys("64 67 72"), rootLowest: true) == .bass && c.judge(keys("60 64 67"), rootLowest: true) == .right)
expect("C/E: E below, C/D: D below", chord(0, "", 4).judge(keys("52 60 67")) == .right && chord(0, "", 4).judge(keys("60 64 67")) == .bass && chord(0, "", 2).judge(keys("50 60 64 67")) == .right
       && chord(0, "", 2).judge(keys("60 62 64 67")) == .bass && chord(0, "", 2).judge(keys("60 64 67")) == .open)

// No two kinds that are the same, and every kind of the usual lists is there: iReal Pro's chord qualities, MusicXML's.
let kinds = ChordType.allCases
expect("\(kinds.count) kinds in \(ChordType.groups.count) groups, each once", Set(kinds.map(\.rawValue)).count == kinds.count && ChordType.groups.flatMap(\.types) == kinds)
var shapes: [String: String] = [:]
for kind in kinds {
    let shape = kind.intervals.map { "\($0.letters):\($0.semitones)" }.joined(separator: " ")
    quiet("\(kind.rawValue) and \(shapes[shape] ?? "") are the same", shapes[shape] == nil || kind.rawValue == "7alt" || shapes[shape] == "7alt"); shapes[shape] = shapes[shape] ?? kind.rawValue
}
let usual = """
    5 sus2 add9 aug dim m7♭5 sus4  m maj7 m7 7 7sus4 dim7 maj9 maj13 6 6/9 maj7♯11 maj9♯11 maj7♯5 m6 m6/9 m(maj7) m(maj9) m9 m11 m9♭5 m♭6 m(♯5) 9 7♭9 7♯9 7♯11 7♭5 7♯5
    9♯11 9♭5 9♯5 7♭13 7♯9♯5 7♯9♭5 7♯9♯11 7♭9♯11 7♭9♭5 7♭9♯5 7♭9♯9 7♭9♭13 7alt 13 13♯11 13♭9 13♯9 7♭9sus4 9sus4 13sus4 7♭13sus4 11 maj11 m13
    """.split(whereSeparator: \.isWhitespace).map(String.init)
expect("all of iReal Pro's and MusicXML's kinds: missing \(usual.filter { ChordType(rawValue: $0) == nil })", usual.allSatisfy { ChordType(rawValue: $0) != nil })
var ways: [String: String] = [:], twice: [String] = []
for kind in kinds { for way in kind.writings + [kind.rawValue] { if let other = ways[way], other != kind.rawValue { twice.append("\(way): \(other), \(kind.rawValue)") }; ways[way] = kind.rawValue } }
expect("no way of writing stands for two kinds: \(twice)", twice.isEmpty)
print("       \(ways.count) ways of writing")

// The frequencies, and the settings of the version before.
@MainActor func order() {
    let both = Settings().frequent, first = both.prefix(12).map(\.id)
    expect("\(both.count) by songs and jazz: \(first.compactMap { Chord(id: $0)?.symbol })", both.count == all.count && zip(both, both.dropFirst()).allSatisfy { $0.share(.both) >= $1.share(.both) })
    for source in ChordSource.allCases {
        var s = Settings(); s.chordSource = source; let list = s.frequent
        expect("\(source.title): \(list.prefix(16).map { Chord(id: $0.id)!.symbol }.joined(separator: " ")); 100 are \(Int(100 * s.coverage(100))) %, 600 \(Int(100 * s.coverage(600))) %",
               abs(list.reduce(0) { $0 + $1.share(source) } - 1) < 0.03 && Set(list.map(\.id)).count == all.count)
    }
    var s = Settings(); s.inversions = false; s.otherBass = false
    expect("no bass notes: \(s.frequent.count)", s.frequent.count == 12 * kinds.count && s.frequent.allSatisfy { $0.bass == nil })
    s.inversions = true
    expect("inversions only: \(s.frequent.count)", s.frequent.count > 12 * kinds.count && s.frequent.allSatisfy { $0.bass == nil || $0.isInversion })
    let old = #"{"autoFrequent":192,"chords":["","m","dim","aug","sus2","sus4","6","m6","7","maj7","m7","m7♭5","dim7","9","maj9","m9"],"frequentCount":10,"byFrequency":true}"#
    let read = try! Settings(saved: Data(old.utf8)), few = try! Settings(saved: Data(#"{"autoFrequent":50,"chords":["m7","7"]}"#.utf8))
    expect("the version before: all 192 are all now, a choice stays", read.autoFrequent == Settings.allChords && read.chords.count == kinds.count && read.frequentCount == 10 && few.autoFrequent == 50
           && few.chords.map(\.rawValue).sorted() == ["7", "m7"])
    let again = try! Settings(saved: JSONEncoder().encode({ var x = Settings(); x.chords = Set(old.isEmpty ? [] : ["", "m"].map { ChordType(rawValue: $0)! }); x.autoFrequent = 192; return x }()))
    expect("saved by this version: 192 stays 192", again.autoFrequent == 192 && again.chords.count == 2)
}
MainActor.assumeIsolated { order() }
print(bad == 0 ? "all checks passed" : "\(bad) bad"); exit(bad == 0 ? 0 : 1)
