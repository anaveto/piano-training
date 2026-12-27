// Transposition: that each step holds what it says (distance, signs, hands, compass), that none is empty, that by hand only what is chosen comes, and that a check-up finds its place.
//   tools/session/build.sh OUT tools/check-transposing.swift; HOMEDIR=(an empty folder) OUT [steps|exercises|chosen|checkups], beside it the .scores, the .leads and a folder `data`, see Engraver.swift
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
UserDefaults.standard.register(defaults: ["checkUp": false])
nonisolated(unsafe) var failed = 0
func expect(_ name: String, _ ok: Bool) { if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name) }

/// The table: the keys that each step has, and how much music there is for it.
@MainActor func steps() {
    let own = Transposing(), library = Library.shared
    expect("\(Transposing.steps.count) steps, each with a name of its own and without a number", Set(Transposing.steps.map(\.name)).count == Transposing.steps.count && !Transposing.steps.contains { $0.name.isEmpty || $0.name.contains { $0.isNumber } })
    expect("the kinds one after the other", zip(Transposing.steps, Transposing.steps.dropFirst()).allSatisfy { Transposing.Kind.allCases.firstIndex(of: $0.kind)! <= Transposing.Kind.allCases.firstIndex(of: $1.kind)! })
    for (number, step) in Transposing.steps.enumerated() {
        let all = own.moves(step, isLimited: false), item = "\(step.kind.rawValue):\(number + 1)"
        let isRight = all.allSatisfy { sharps, by in
            let there = MusicKey(rawValue: sharps + 7).moved(by: by), minor = MusicKey(rawValue: sharps + 22).moved(by: by)
            return abs(sharps) <= step.signs && abs(there.sharps) <= step.signs && ((there.sharps - sharps) * 7 - by) % 12 == 0 && minor.sharps == there.sharps && minor.isMinor && (!step.keepsLetters || there.sharps - sharps == 7 * by)
        }
        // Every distance, and every written key with so many signs, somewhere.
        let by = Set(all.map(\.by)), signs = Set(all.map(\.sharps))
        var words = "\(all.count) pairs of keys, \(signs.count) signatures", isFull = true
        if step.kind == .leads { let count = LeadBook.shared.takes(Settings().leads).count; words += ", \(count) tunes"; isFull = count > 100 } else if !step.isMade {
            let music = library.extracts.indices.filter { step.takes($0, of: library) }, minor = music.filter { library.extracts[$0].isMinor }.count
            words += ", \(music.count) extracts, \(minor) in minor"; isFull = min(minor, music.count - minor) >= 100
            if step.isLine { let some = music.shuffled().prefix(1000), hands = step.isAlone ? [[0], [1]] : [[0, 1]]; words += ", of 1000 one note at a time\(step.kind == .five ? " in one place" : ""): \(hands.map { hands in some.filter { library.isLine($0, hands, inPlace: step.kind == .five) }.count })" }
        }
        expect("\(item) \(step.name): \(words)", isRight && by == Set(step.by) && isFull && own.items.contains(item) && Transposing.name(item) == step.name)
    }
}

/// So many exercises of a step, one after the other as a session makes them.
@MainActor func made(_ count: Int, _ settings: Settings, _ item: String?) -> [(passage: Passage, step: Transposing.Step, by: Int)] {
    let (reader, _, _, _) = session(.transposing, settings)
    reader.start(settings, waiting: false)
    defer { reader.stop() }
    return (0..<count).compactMap { number in
        // The step in place of the one that the course names, every second time a new key.
        if let item, let step = settings.transposing.step(item), number % 2 == 0, let next = settings.transposing.move(step, isLimited: settings.transposing.chosen) {
            (reader.move, reader.series) = ((item, step, next.sharps, next.by, !step.isMade && number % 6 == 0), (item, 2))
        }
        return reader.transposed().map { reader.passages.append($0); return ($0, reader.move!.step, reader.move!.by) }
    }
}

/// What is wrong with an exercise, of what its step says.
@MainActor func faults(_ own: Passage, _ step: Transposing.Step, _ by: Int) -> [String] {
    let notes = own.piece.notes.indices.filter { own.isPlayed($0) }.map { own.piece.notes[$0] }.filter { $0.key > 0 }, sharps = own.piece.key.sharps, staves = Set(notes.map(\.staff)), keys = notes.map { $0.key + own.shift }
    var odd: [String] = []
    if notes.isEmpty { odd.append("nothing to play") }
    if (own.shift - by) % 12 != 0 { odd.append("moved by \(own.shift), not \(by)") } else if own.shift != by { odd.append("another octave") }
    if abs(sharps) > step.signs || abs(own.target?.sharps ?? 99) > step.signs { odd.append("signs \(sharps) to \(own.target?.sharps ?? 99)") }
    if step.keepsLetters, own.target!.sharps - sharps != 7 * by { odd.append("other letters") }
    if keys.contains(where: { $0 < 21 || $0 > 108 }) { odd.append("off the keyboard") }
    if step.isAlone, step.kind != .five || !step.isMade, staves.count != 1 || own.hand != staves.first && own.piece.notes.contains(where: { $0.key > 0 && $0.staff != staves.first }) { odd.append("not one hand alone") }
    if step.kind == .parts, staves != [0] { odd.append("a part in the bass staff") }
    if step.kind == .five { for staff in staves { let own = notes.filter { $0.staff == staff }.map(\.key); if own.max()! - own.min()! > 7 { odd.append("a hand over \(own.max()! - own.min()!) half steps") } } }
    if [.line, .lines, .parts].contains(step.kind) { for staff in staves { if Dictionary(grouping: notes.filter { $0.staff == staff && $0.touch != .grace && $0.end > $0.start }, by: \.start).contains(where: { Set($0.value.map(\.key)).count > 1 }) { odd.append("two notes at a time") } } }
    if own.caption?.range(of: #"level|difficulty"#, options: .regularExpression) != nil { odd.append("a number for the music: \(own.caption!)") }
    return odd
}

@MainActor func exercises() {
    for (number, step) in Transposing.steps.enumerated() where CommandLine.arguments.count < 3 || Int(CommandLine.arguments[2])! == number % 3 {
        let item = "\(step.kind.rawValue):\(number + 1)", count = 60, start = ProcessInfo.processInfo.systemUptime
        var settings = Settings(); settings.autoTransposing = true
        let all = made(count, settings, item), time = Int(1000 * (ProcessInfo.processInfo.systemUptime - start)) / count
        let odd: [String] = all.flatMap { faults($0.passage, $0.step, $0.by) }, sums: [String: Int] = Dictionary(grouping: odd) { $0 }.mapValues(\.count), octaves = sums["another octave"] ?? 0, isFine = sums.count == (octaves > 0 ? 1 : 0)
        let own = Set(all.map { $0.passage.id }).count, firsts = all.filter { $0.passage.style == FirstSteps.style }.count, keys = Set(all.map { $0.passage.piece.key }).count
        let levels: [Double] = all.map { $0.passage.level ?? 0 }.sorted()
        expect("\(item) \(step.name): \(all.count) exercises, \(own) different, \(keys) keys, \(firsts) made by the app, to read \(levels.first ?? 0) to \(levels.last ?? 0), \(time) ms each, \(octaves) in another octave\(isFine ? "" : "; \(sums)")",
               all.count == count && own > count * 9 / 10 && isFine && octaves <= 3)
        if CommandLine.arguments.count > 3 { all.prefix(4).forEach { print("     ", $0.passage.caption ?? "", $0.passage.id) } }
    }
}

/// By hand, and where the automatic mode keeps to it: only what is chosen.
@MainActor func chosen() {
    struct Choice { let name: String, set: (inout Transposing) -> Void, holds: (Passage, Transposing.Step, Int) -> Bool }
    let ways = [
        Choice(name: "a third down, two signs, hymns and tunes") { own in
            own.music = [.hymns, .tunes]; own.far = [3, 4]; own.way = .down; own.signs = 2
        } holds: { passage, step, by in (by == -3 || by == -4) && (step.kind == .hymns || step.kind == .tunes) && abs(passage.piece.key.sharps) <= 2 && abs(passage.target!.sharps) <= 2 },
        Choice(name: "a half step up") { own in own.far = [1]; own.way = .up } holds: { _, step, by in by == 1 && step.kind != .parts },
        Choice(name: "parts for a horn") { own in own.music = [.parts]; own.far = [7] } holds: { _, step, by in by == -7 && step.kind == .parts },
        Choice(name: "one line") { own in own.music = [.line] } holds: { _, step, _ in step.kind == .line }]
    for way in ways { for automatic in [false, true] {
        var settings = Settings(); settings.autoTransposing = automatic; settings.transposing.chosen = automatic; way.set(&settings.transposing)
        let count = 24, all = made(count, settings, nil), odd = all.filter { !way.holds($0.passage, $0.step, $0.by) }, words = odd.prefix(2).map { "\($0.step.kind) \($0.by)" }
        expect("\(automatic ? "automatic, only what is chosen" : "by hand"): \(way.name): \(all.count) exercises, not chosen \(odd.count) \(words)", all.count == count && odd.isEmpty)
    } }
    for hands in [Transposing.Hands.right, .left] {
        var settings = Settings(); settings.autoTransposing = false; (settings.transposing.hands, settings.transposing.music) = (hands, [.lines, .hymns, .songs])
        let all = made(16, settings, nil), wanted = hands == .right ? 0 : 1
        expect("by hand, \(hands.rawValue.lowercased()): \(all.count) exercises, the other hand has notes in \(all.filter { $0.passage.piece.notes.contains { $0.key > 0 && $0.staff != wanted } }.count)", all.count == 16 && all.allSatisfy { !$0.passage.piece.notes.contains { $0.key > 0 && $0.staff != wanted } })
    }
    var settings = Settings(); (settings.autoTransposing, settings.transposing.music, settings.transposing.way) = (false, [.parts], .up)
    expect("nothing to choose from: the list is empty", settings.transposing.list.isEmpty && made(1, settings, nil).isEmpty)
}

/// Players who can do the first so many steps: the check-up ends where they do.
@MainActor func checkups() {
    let places = Transposing().items
    for (name, can) in [("nothing", 0), ("five fingers", 3), ("one line", 7), ("a line in each hand", 10), ("up to hymns", 15), ("everything", 20)] {
        var counts: [Int] = [], passed = 0, odd: Set<String> = [], asked: [String] = [], left: Set<Int> = []
        for _ in 0..<12 {
            let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!).appending(path: UUID().uuidString)
            UserDefaults.standard.register(defaults: ["checkUp": true])
            let course = Course(.transposing, Settings(), folder)
            course.begin()
            var number = 0
            while course.isPlacing, number < 40 {
                let item = course.next(), place = places.firstIndex(of: item)!, isAble = place < can
                number += 1; asked.append("\(place + 1)\(isAble ? "" : "-")")
                // "I can't play this" where it is far off.
                if place > can + 4 { course.pass(item); passed += 1 } else { course.played(harmony: item, share: isAble ? .random(in: 0.92...1) : .random(in: 0.2...0.6)) }
            }
            counts.append(number); asked.append("|")
            // What counts as learned has to be what this player can do, and what is worked first the first of the rest.
            let firm = places.indices.filter { course.isFirm(places[$0]) }, open = places.indices.filter { !course.isFirm(places[$0]) }
            left.insert(open.first ?? places.count)
            if firm.contains(where: { $0 >= can }) { odd.insert("taken as learned: \(firm.filter { $0 >= can }.map { places[$0] })") }
        }
        expect("\(name), \(can) steps: the first open one is \(left.sorted().map { $0 + 1 }), after \(counts.min()!)-\(counts.max()!) exercises, \(passed) passed with \"I can't play this\"; asked, - what went wrong: \(asked.prefix { $0 != "|" }.joined(separator: " "))\(odd.isEmpty ? "" : "; \(odd.prefix(3))")",
               counts.max()! <= 14 && odd.isEmpty && left.allSatisfy { $0 <= can && $0 >= can - 3 })
    }
    UserDefaults.standard.register(defaults: ["checkUp": false])
}

let part = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ""
MainActor.assumeIsolated {
    if ["", "steps"].contains(part) { steps() }
    if ["", "exercises"].contains(part) { exercises() }
    if ["", "chosen"].contains(part) { chosen() }
    if ["", "checkups"].contains(part) { checkups() }
}
print(failed == 0 ? "all checks passed" : "\(failed) BAD")
exit(failed == 0 ? 0 : 1)
