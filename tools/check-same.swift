// Looks for exercises that the app makes itself and that are the same apart from the key: Technique, Progressions, Improvisation, Rhythm and the
// questions of Ear and Theory, each in one key, moved to the same lowest note; and the book's exercises, which come once. For the files of extracts,
// tunes and pieces see sight-reading/same.py.
//   tools/session/build.sh OUT tools/check-same.swift -O
//   check-same; beside it a folder `data`, see Engraver.swift.
import Foundation

var failed = 0
let engraver = Engraver.own

/// Names by what is played; every name with another one is a fault.
func same(_ area: String, _ all: [(name: String, notes: String)]) {
    let twice = Dictionary(grouping: all, by: \.notes).values.filter { $0.count > 1 }.map { $0.map(\.name) }.sorted { $0[0] < $1[0] }
    failed += twice.isEmpty ? 0 : 1
    print(twice.isEmpty ? "ok  " : "BAD ", "\(area): \(all.count) in one key, \(twice.reduce(0) { $0 + $1.count - 1 }) too many")
    for names in twice { print("       ", names.joined(separator: "  =  ")) }
}

func text(_ piece: Piece, _ from: Int? = nil) -> String {
    let all = piece.notes.filter { $0.key > 0 }, low = from ?? all.map(\.key).min() ?? 0
    return all.map { "\($0.start).\($0.staff).\($0.key - low).\($0.end - $0.start)" }.sorted().joined(separator: " ")
}

@MainActor func go() throws {
    // Technique: every pattern of the automatic mode at one speed. Given fingers make another exercise of the same notes.
    let course = Course(.technique, Settings(), FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
    var drills: [(name: String, notes: String)] = []
    for group in course.patterns.values.joined().sorted() {
        guard let drill = Drill(group), let key = drill.keys.min(by: { abs($0.sharps) < abs($1.sharps) }) else { continue }
        let own = Drill(group, speed: 60, hand: nil, variation: nil).fitted(in: key), fingers = drill.given + (drill.form == .repeated || drill.form == .held ? drill.short : "")
        // Leaps go on with the next degree of the key, four notes in every order with the next order: the first four times, from the lowest note of the first one.
        var low: Int?
        let notes = try (drill.form == .reach || drill.form == .orders ? [0, 1, 2, 3] : [own.seed]).map { seed in
            var own = own
            own.seed = seed
            let piece = try own.piece(in: key, engraver)
            low = low ?? piece.notes.map(\.key).filter { $0 > 0 }.min()
            return text(piece, low)
        }.joined(separator: " | ")
        drills.append((group, notes + " " + fingers))
    }
    if ProcessInfo.processInfo.environment["LIST"] != nil { for (name, notes) in drills { print("DRILL", name, notes) } }
    same("Technique", drills)

    // Progressions in one way of playing, and what is played over them.
    let first = { (own: Progression) in own.keys.min { abs($0.sharps) < abs($1.sharps) }! }
    var chords: [(name: String, notes: String)] = []
    var met: Set<String> = []
    for group in Harmony().items().map(Harmony.group) where met.insert(group).inserted {
        let (own, voicing) = Harmony.split(group)!
        guard let exercise = Harmony.style(group).map({ HarmonyExercise(own, $0, in: first(own), tempo: 80) }) ?? HarmonyExercise(own, voicing, in: first(own), tempo: 80, pattern: .allCases[0], start: 0) else { continue }
        chords.append((group, text(try exercise.sheet.engraved(engraver, flows: true).piece)))
    }
    same("Progressions", chords)
    same("Improvisation", Set(Solo().items().filter { Songs.split($0) == nil }.map { $0.split(separator: ":").prefix(2).joined(separator: ":") }).sorted().map { group in
        let (own, way) = Solo.split(group)!
        return (group, own.chords.map { "\($0.text) \($0.beats)" }.joined(separator: ",") + "\(way)\(own.isMinor)")
    })
    same("Rhythm", Skill.all.map { own in (own.id, "\(own.figures) \(own.metres) \(own.bars) \(own.swings) \(own.group == .tempo ? own.id : "")") })

    // What sounds and what is answered, from the lowest note; Theory: what stands there, the passage and the circled places too, what is asked in words, and what is answered, from the tonic.
    func one(_ item: String, _ settings: Quiz) -> MusicKey { settings.keys(for: item, all: true).min { (abs($0.sharps), $0.rawValue) < (abs($1.sharps), $1.rawValue) }! }
    same("By ear", Quiz.items.compactMap { item in
        guard ![.melody, .voices, .side].contains(Quiz.kind(item)!), let own = Question(item, in: one(item, Quiz()), tempo: 90, given: true, phrase: 0) else { return nil }
        let low = own.sounds.map(\.key).min() ?? 0
        return (item, own.sounds.map { "\($0.key - low) \(Int(100 * $0.on)) \(Int(100 * $0.off))" }.sorted().joined(separator: ",") + " \(own.answer.map { $0.map { $0.key - low } })")
    })
    same("Theory", Quiz.theory.compactMap { item in
        let key = one(item, Quiz(.theory))
        guard let own = Question.theory(item, in: key, tempo: 90), own.tune == nil else { return nil }
        let home = Question.tonic(key, from: 57).key, kind = Quiz.kind(item)!
        return (item, "\(kind) \(key.isMinor) \(own.clef.map { "\($0)" } ?? "") \(own.asks ?? "") \(own.example.map { "\($0.id) \($0.chosen) \(own.choices)" } ?? "") \(own.figures ?? "") \(own.given.map { $0.map { $0.key - home } }) \(own.answer.map { $0.map { $0.key - home } }) \(kind == .signature ? item : "") \(own.fifths?.words(0, false) ?? "")")
    })
    // The book: what it prints in two grades counts as played in both.
    var book: [(name: String, notes: String)] = []
    for grade in Course.grades {
        guard let bank = try Bank.file(grade).map(Bank.init) else { continue }
        for entry in bank.entries where entry.key.sharps == 0 {
            let name = "\(grade)-\(entry.exercise)", notes = text(bank.piece(entry))
            if let twin = Course.twin(name), let other = book.first(where: { $0.name == twin }), other.notes == notes { continue }
            book.append((name, notes))
        }
    }
    same("Book", book)
    print(failed == 0 ? "all passed" : "\(failed) BAD")
}
try MainActor.assumeIsolated { try go() }
exit(failed == 0 ? 0 : 1)
