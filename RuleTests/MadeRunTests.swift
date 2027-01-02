import Foundation
import Testing

/// Every kind of exercise that the app makes by itself, written down and compared with what is kept (RunTests says how): each form of Technique in each material, each rhythm, each progression in its
/// voicings, each line to copy, each question. What another person wrote is not among it.
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct MadeRunTests {
    init() throws {
        try MadeMusic.takesPlace()
        begin()
        (Log.on, Log.lines) = (true, [])
    }

    private static let keys = [7, 8, 2, 11, 5, 13, 1, 9].map(MusicKey.init), minor = [22, 20, 26, 17, 24, 28, 15, 23].map(MusicKey.init)
    private static func key(_ number: Int, isMinor: Bool = false) -> MusicKey { (isMinor ? minor : keys)[number % 8] }

    // MARK: Technique

    nonisolated static let groups = Material.Group.allCases.map(\.rawValue)
    /// Each form of each material, and with it in turn one of the ways in which it comes once it is firm, a speed, a hand and a key.
    @Test(arguments: groups) func exercisesOfTechnique(_ group: String) throws {
        var run = WholeRun(), number = 0
        for material in Material.all where material.group.rawValue == group {
            let forms = Drill.forms(material).flatMap { form in form == .pattern ? [] : form == .reach ? Leap.ready.prefix(6).map(\.id) : [form.short] }.flatMap { Drill.versions("\(material.id):\($0)") }
            run.say("\(material.id): \(material.name), level \(material.level), \(material.fifths) fifths, usual \(Drill.usual(material).map(\.short).joined(separator: " "))\(material.isLocked ? ", locked" : "")")
            for form in forms {
                let ways = Drill.variations(form), way: String? = number % 3 == 0 ? nil : ways[number % ways.count], speed = [60.0, 100, 160, 250, 400][number % 5], hand = [nil, nil, 0, nil, 1][number / 2 % 5]
                var own = Drill(form, speed: speed, hand: hand, variation: way)
                own.seed = number % 7
                if number % 4 == 1 { own.loudness = Drill.Loudness.allCases[number / 4 % Drill.Loudness.allCases.count] }
                let key = Self.key(number, isMinor: material.isMinor), sheet = own.sheet(in: key), notes = own.hands(in: key)
                run.say("\(own.id) in \(key.name): \(own.title(in: key)) | \(own.symbol(in: key)) | \(own.details.joined(separator: ", ")) | level \(own.level), pace \(own.pace), \(own.keys.count) keys, \(own.family)\(own.canBeCut ? ", part \(own.around(3, in: key).map { "\($0)" } ?? "-")" : "")\n"
                    + Self.told(sheet) + "\n  fingers " + (0...1).map { staff in own.numbers(staff, notes[staff], .all).map { "\($0.0):" + $0.1.map(String.init).joined() }.joined(separator: " ") }.joined(separator: " / "))
                number += 1
            }
        }
        try run.compare("exercises, \(group.lowercased())")
    }

    // MARK: Rhythm

    @Test func rhythms() throws {
        var run = WholeRun(), number = 0
        for skill in Skill.all {
            for hands in [Rhythm.Hands.right, .both, .beatLeft] {
                let on = Rhythm.On.allCases.filter { $0 != .pieces }, other = Skill.all[(number * 5 + 1) % Skill.all.count]
                let own = Rhythm.exercise(skill, with: number % 2 == 0 ? [] : [other], in: number % 3 == 0 ? skill.metres : [], bars: [1, 2, 4, 8][number % 4], hands, on: on[number % on.count], key: Self.key(number, isMinor: number % 5 == 4), tempo: [60, 90, 132][number % 3], seed: number)
                run.say(Self.told(own))
                number += 1
            }
        }
        for ratio in Ratio.ready {
            for (alone, other) in [(nil, nil), (0, nil), (1, nil), (nil, Ratio(right: 4, left: 3))] as [(Int?, Ratio?)] {
                let on = Rhythm.On.allCases.filter { $0 != .pieces }
                run.say(Self.told(Rhythm.exercise(ratio, other, bars: 1 + number % 4, alone: alone, on: on[number % on.count], key: Self.key(number), tempo: [60, 80][number % 2])))
                number += 1
            }
        }
        for item in Rhythm().items { run.say("\(item): \(Rhythm.name(item) ?? "-"), ease \(Rhythm.ease(item)), pace \(Rhythm.pace(item))") }
        try run.compare("rhythms")
    }

    private static func told(_ own: RhythmExercise) -> String {
        "\(own.item) \(own.title) | \(own.details.joined(separator: ", ")) | level \(own.level), \(own.metre.groups)/\(own.metre.unit), on \(own.on.rawValue), hand \(own.hand.map { "\($0)" } ?? "both")\(own.isAccompanied ? ", accompanied" : "")"
            + own.words.map { " \($0.name)@\($0.tick)" }.joined() + ", \(own.bends.count) bends\n" + told(own.sheet)
    }

    // MARK: Progressions, and lines over them

    @Test func progressions() throws {
        var run = WholeRun(), number = 0
        for progression in Progression.all {
            run.say("\(progression.id): \(progression.name ?? "-"), \(progression.bars) bars, \(progression.keys.count) keys, songs \(progression.share(.songs)), jazz \(progression.share(.jazz))")
            let voicings = Voicing.allCases.filter { $0.suits(progression) }
            // Each voicing comes with every third progression.
            for voicing in voicings where (number + voicings.firstIndex(of: voicing)!) % 3 == 0 {
                let key = progression.keys[number % progression.keys.count], pattern = Harmony.Pattern.allCases[number % 4]
                for (isFree, room) in number % 4 == 0 ? [(false, Room.whole), (true, Room(keys: 49))] : [(number % 2 == 1, .whole)] {
                    guard let own = HarmonyExercise(progression, voicing, in: key, tempo: 80, rounds: 1 + number % 2, pattern: pattern, start: number % 3, isFree: isFree, on: room) else { run.say("  \(voicing.rawValue) in \(key.name): none"); continue }
                    run.say("  \(voicing.rawValue) in \(key.name), \(pattern.rawValue)\(isFree ? ", free" : "")\n  symbols \(own.symbols.map { "\($0.tick) \($0.name) \($0.numeral) \($0.form)" }.joined(separator: " | "))\n  may \(own.tensions.map { "\($0.tick):\($0.keys.sorted())" }.joined(separator: " "))\n"
                        + "  bass \(own.bass.map { "\($0.key)@\($0.start)-\($0.end)" }.joined(separator: " "))\n  positions \(own.positions.map { "\($0.tick) \($0.staves.sorted()) \($0.forms) \($0.under.map { "\($0)" } ?? "-")" }.joined(separator: " | "))\n" + Self.told(own.sheet))
                }
            }
            number += 1
        }
        try run.compare("progressions in their voicings")
    }

    @Test func linesToCopy() throws {
        var run = WholeRun(), number = 0
        for (progression, level) in Progression.ladder(.both) {
            let ways = SoloWay.allCases.filter { $0.suits(progression) }
            for way in ways where (number + ways.firstIndex(of: way)!) % 4 == 0 {
                let own = SoloExercise(progression, way, in: progression.keys[number * 3 % progression.keys.count], bars: [8, 16][number % 2], turn: number % 3, chords: number % 5 != 4, bass: number % 7 != 6, plan: number % 2 == 0 ? .init() : nil, on: number % 6 == 5 ? Room(keys: 37) : .whole)
                func notes(_ all: [SoloExercise.Note]) -> String { all.map { String(format: "%d@%.2f-%.2f", $0.key, $0.on, $0.off) }.joined(separator: " ") }
                run.say("\(progression.id) \(way.rawValue) in \(own.key.name), level \(level + way.level), \(own.bars) bars\(own.isSwung ? ", swung" : ""), \(own.copied) copied, \(own.round) a round, \(own.lead) before, \(own.count) counted\(own.motif.map { ", motif \($0.beats) \($0.steps) \($0.end)" } ?? "")\n  "
                    + own.moments.map { "\($0.from) \($0.symbol) \($0.numeral) \($0.tones.sorted()) \($0.guide.sorted()) \($0.scale.sorted()) \($0.altered.sorted())" }.joined(separator: "\n  ") + "\n  the app: \(Self.digest(notes(own.backing)))\n  the line: " + notes(own.line))
            }
            number += 1
        }
        try run.compare("lines to copy")
    }

    // MARK: Questions

    /// By ear and in Theory, each in two keys.
    @Test(arguments: [false, true]) func questions(_ isTheory: Bool) throws {
        var run = WholeRun(), number = 0
        for item in isTheory ? Quiz.theory : Quiz.items where !item.hasPrefix("melody") {
            for turn in 0..<2 {
                let key = Self.key(number, isMinor: number % 4 == 3)
                let own = isTheory ? Question.theory(item, in: key, tempo: 90, met: turn == 1, most: [3, 10][turn]) : Question(item, in: key, tempo: 90, given: turn == 0, bass: [72, 40][turn], upper: [40, 72][turn])
                number += 1
                guard let own else { run.say("\(item) in \(key.name): none"); continue }
                // What comes from a real piece is not written down.
                guard own.source == nil, own.example == nil, own.tune == nil else { run.say("\(item) in \(key.name): of a real piece"); continue }
                run.say("\(item) in " + Self.told(own))
            }
        }
        try run.compare(isTheory ? "questions of theory" : "questions by ear")
    }

    /// Melodies by ear where the app has no tunes.
    @Test func melodiesThatAreMadeUp() throws {
        var run = WholeRun()
        for level in 1...Phrase.levels { run.say("level \(level)\n" + (Phrase.made(level, minor: level % 2 == 0).prefix(8) + Phrase.made(level, minor: level % 2 == 1).prefix(2)).map(Self.told).joined(separator: "\n")) }
        try run.compare("melodies that are made up")
    }

    // MARK: In words

    static func told(_ own: Phrase) -> String {
        "  \(own.title)\(own.isMinor ? "minor" : "major") \(own.time.beats)/\(own.time.unit), upbeat \(own.upbeat), \(own.source ?? "-"): " + own.notes.map { "\($0.letters)/\($0.semitones)@\($0.start)+\($0.length)" }.joined(separator: " ")
    }

    static func told(_ own: Question) -> String {
        func written(_ all: [[Written]]) -> String { all.map { $0.map { "\($0.key)/\($0.step)" }.joined(separator: "+") }.joined(separator: " ") }
        func some(_ name: String, _ value: Any?) -> String { value.map { ", \(name) \($0)" } ?? "" }
        var lines = ["\(own.key.name), \(own.kind): \(own.says) | asks \(own.asks ?? "-") | names \(own.names) | choices \(own.choices) | signature \(own.signature)"]
        lines[0] += some("figures", own.figures) + some("clef", own.clef) + some("side", own.side) + some("hand", own.hand)
        for (isSo, name) in [(own.turned, "turned"), (own.isLine, "a line"), (own.hidesCount, "count hidden"), (own.isAfloat, "afloat"), (own.isRow, "a row")] where isSo { lines[0] += ", " + name }
        lines.append("  answer \(written(own.answer)) given \(written(own.given)) may \(own.may.map { $0.sorted() }) lacks \(own.lacks.map { $0.sorted() })")
        for (number, other) in own.others.sorted(by: { $0.key < $1.key }) { lines[1] += " or \(number) " + other.map { "\($0.name) \(written([$0.notes])) lacks \($0.lacks.sorted()) says \($0.says)" }.joined(separator: " / ") }
        lines.append("  sounds " + own.sounds.map { String(format: "%d@%.2f-%.2f", $0.key, $0.on, $0.off) }.joined(separator: " "))
        if let sheet = own.sheet(tempo: 90) { lines.append(told(sheet)) }
        return lines.joined(separator: "\n")
    }

    /// Bar by bar the keys and lengths of each voice, and everything else of it as one number.
    private static func told(_ own: Sheet) -> String {
        func length(_ own: Sheet.Length) -> String { "\(own.type)\(String(repeating: ".", count: own.dots))\(own.isTuplet ? "t\(own.actual)" : "")" }
        let count = own.bars.map(\.voices.count).max() ?? 0
        let voices = (0..<count).map { voice in
            var last = ""
            return "  voice \(voice): " + own.bars.map { bar in
                guard bar.voices.indices.contains(voice) else { return "-" }
                return bar.voices[voice].events.map { event in
                    let now = event.gap.map { "gap\($0)" } ?? length(event.length), keys = event.pitches.isEmpty ? "r" : event.pitches.map { "\($0.key)\($0.isTied ? "~" : "")" }.joined(separator: "+")
                    defer { last = now }
                    return now == last ? keys : "\(now):\(keys)"
                }.joined(separator: " ")
            }.joined(separator: " | ")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let marks = Dictionary(grouping: own.bars.flatMap(\.voices).flatMap(\.events).flatMap(\.marks)) { $0 }.map { "\($0.key)×\($0.value.count)" }.sorted().joined(separator: " ")
        return "  “\(own.title)”, \(own.bars.count) bars, \(own.bars.first?.sharps ?? 0) sharps\(own.isMinor ? ", minor" : "")\(marks.isEmpty ? "" : ", " + marks), in all \(digest((try? encoder.encode(own)).map { String(decoding: $0, as: UTF8.self) } ?? "?"))\n" + voices.joined(separator: "\n")
    }

    /// A text as one number, where all of it would fill the kept one.
    private static func digest(_ text: String) -> String {
        var own: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 { own = (own ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return String(own, radix: 16)
    }
}
