// Transposition: that each step holds what it says (distance, signs, hands, compass), that none is empty, that by hand only what is chosen comes, and that a check-up finds its place.
//   tools/session/build.sh OUT tools/check-transposing.swift; HOMEDIR=(an empty folder) OUT [steps|search|exercises|chosen|checkups], beside it the .scores, the .leads and a folder `data`, see Engraver.swift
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
            return MusicKey.place(signs: sharps) <= Double(step.keys) && MusicKey.place(signs: there.sharps) <= Double(step.keys) && ((there.sharps - sharps) * 7 - by) % 12 == 0 && minor.sharps == there.sharps && minor.isMinor && (!step.keepsLetters || there.sharps - sharps == 7 * by)
        }
        // Every distance, and every written key with so many signs, somewhere.
        let by = Set(all.map(\.by)), signs = Set(all.map(\.sharps))
        var words = "\(all.count) pairs of keys, \(signs.count) signatures", isFull = true
        if step.isKnown || [.leads, .chords].contains(step.kind) { let count = LeadBook.shared.takes(step).count; words += ", \(count) extracts of tunes"; isFull = count >= 60 } else if !step.isMade {
            let music = library.extracts.indices.filter { step.takes($0, of: library) }, minor = music.filter { library.extracts[$0].isMinor }.count
            words += ", \(music.count) extracts, \(minor) in minor"; isFull = min(minor, music.count - minor) >= 100
            if step.isLine { let some = music.shuffled().prefix(1000), hands = step.isAlone ? [[0], [1]] : [[0, 1]]; words += ", of 1000 one note at a time\(step.kind == .five ? " in one place" : ""): \(hands.map { hands in some.filter { library.isLine($0, hands, inPlace: step.kind == .five) }.count })" }
        }
        expect("\(item) \(step.name): \(words)", isRight && by == Set(step.by) && isFull && own.items.contains(item) && Transposing.name(item) == step.name)
    }
}

/// The keys come in by their use, and in each kind a whole step before a half step.
@MainActor func order() {
    let own = Transposing()
    for step in [Transposing.steps[0], Transposing.steps[4], Transposing.steps[15]] {
        let parts = [0.25, 0.5, 1].map { share in Set((0..<400).compactMap { _ in own.move(step, isLimited: false, share: share).map { "\($0.sharps) \($0.by)" } }) }
        let first = Set(parts[0].map { MusicKey(rawValue: Int($0.split(separator: " ")[0])! + 7).name }).sorted()
        expect("\(step.name): \(parts.map(\.count)) pairs of keys with a quarter, a half and all of them; written first \(first)", parts[0].isSubset(of: parts[1]) && parts[1].isSubset(of: parts[2]) && parts[0].count < parts[2].count && parts[2].count == own.moves(step, isLimited: false).count)
    }
    let kinds = Dictionary(grouping: Transposing.steps.enumerated().filter { !$1.keepsLetters || $1.kind != .parts }, by: \.element.kind)
    let late = kinds.filter { _, steps in (steps.first { $0.element.by == [-2, 2] }?.offset ?? -1) > (steps.first { $0.element.by == [-1, 1] }?.offset ?? 99) }.keys
    expect("a half step before a whole step in \(late.count) kinds", late.isEmpty)
}

/// The first step: a tune that is known comes in the other key at once, another one as it is written first.
@MainActor func known() {
    let book = LeadBook.shared, step = Transposing.steps[0], ids = book.takes(step).map(book.id)
    var settings = Settings(); settings.autoTransposing = true
    for count in [0, 5] {
        UserDefaults.standard.set(Array(ids.prefix(count)), forKey: "knownTunes")
        let all = made(24, settings, "five:1"), written = all.indices.filter { all[$0].passage.shift == 0 }, names = all.map { String($0.passage.id.split(separator: ":", maxSplits: 2).last!) }
        let paired = written.filter { $0 + 1 == all.count || names[$0 + 1] == names[$0] && all[$0 + 1].passage.shift != 0 }.count, told = all.indices.filter { all[$0].passage.shift != 0 && !written.contains($0 - 1) }
        expect("\(count) known tunes: \(written.count) of \(all.count) as they are written, \(paired) of them with the same tune moved after it, \(told.count) moved at once; the first ones \(all.prefix(3).map { $0.passage.caption!.prefix { $0 != "\n" } })",
               all.count == 24 && paired == written.count && (count == 0 ? written.count == 12 : !told.isEmpty && told.allSatisfy { ids.prefix(count).contains(names[$0]) && $0 < written.min()! }))
    }
    UserDefaults.standard.removeObject(forKey: "knownTunes")
}

/// So many exercises of a step, one after the other as a session makes them.
@MainActor func made(_ count: Int, _ settings: Settings, _ item: String?) -> [(passage: Passage, step: Transposing.Step, by: Int)] {
    let (reader, _, _, _) = session(.transposing, settings)
    reader.start(settings, waiting: false)
    defer { reader.stop() }
    return (0..<count).compactMap { number in
        // The step in place of the one that the course names, every second time a new key.
        if let item, reader.heard == nil, let step = settings.transposing.step(item), number % 2 == 0 || step.isKnown, let next = settings.transposing.move(step, isLimited: settings.transposing.chosen) {
            (reader.move, reader.series) = ((item, step, next.sharps, next.by, !step.isMade && number % 6 == 0), (item, step.isKnown ? 1 : 2))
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
    if MusicKey.place(signs: sharps) > Double(step.keys) || own.target.map({ MusicKey.place(signs: $0.sharps) > Double(step.keys) }) != false { odd.append("signs \(sharps) to \(own.target?.sharps ?? 99)") }
    if step.keepsLetters, own.target!.sharps - sharps != 7 * by { odd.append("other letters") }
    if keys.contains(where: { $0 < 21 || $0 > 108 }) { odd.append("off the keyboard") }
    if step.isAlone, step.kind != .five || !step.isMade, staves.count != 1 || own.hand != staves.first && own.piece.notes.contains(where: { $0.key > 0 && $0.staff != staves.first }) { odd.append("not one hand alone") }
    if step.kind == .chords {
        // On these degrees, by notes under the tune, and all of them written.
        let home = (own.piece.key.sharps * 7 + (own.piece.key.isMinor ? 9 : 0) + 840) % 12, low = notes.filter { $0.staff == 1 }, degrees = Set(low.map { ($0.key - home + 120) % 12 })
        if step.way == .roots, degrees != [0, 7] { odd.append("bass notes on \(degrees.sorted())") }
        if staves != [0, 1] || !own.secret.isEmpty { odd.append("not both hands, or notes that are not written") }
    }
    if step.kind == .parts, staves != [0] { odd.append("a part in the bass staff") }
    if step.kind == .five { for staff in staves { let own = notes.filter { $0.staff == staff }.map(\.key); if own.max()! - own.min()! > 7 { odd.append("a hand over \(own.max()! - own.min()!) half steps") } } }
    if [.line, .lines, .parts].contains(step.kind) { for staff in staves { if Dictionary(grouping: notes.filter { $0.staff == staff && $0.touch != .grace && $0.end > $0.start }, by: \.start).contains(where: { Set($0.value.map(\.key)).count > 1 }) { odd.append("two notes at a time") } } }
    // An extract says how hard it is to read in the key that is played; a tune that is known says nothing.
    let words = own.caption ?? "", isExtract = !step.isKnown && ![.leads, .chords].contains(step.kind) && own.style != FirstSteps.style
    if words.contains("difficulty") || words.contains(" to read") == step.isKnown || isExtract && !words.contains(" to read in \(own.target!.name) ") { odd.append("how hard it is: \(words)") }
    return odd
}

@MainActor func exercises() {
    for (number, step) in Transposing.steps.enumerated() where CommandLine.arguments.count < 3 || Int(CommandLine.arguments[2])! == number % 3 {
        let item = "\(step.kind.rawValue):\(number + 1)", count = 60, start = ProcessInfo.processInfo.systemUptime
        var settings = Settings(); settings.autoTransposing = true
        let made = made(step.isKnown ? 2 * count : count, settings, item), all = made.filter { $0.passage.shift != 0 }, time = Int(1000 * (ProcessInfo.processInfo.systemUptime - start)) / count
        let odd: [String] = all.flatMap { faults($0.passage, $0.step, $0.by) }, sums: [String: Int] = Dictionary(grouping: odd) { $0 }.mapValues(\.count), octaves = sums["another octave"] ?? 0, isFine = sums.count == (octaves > 0 ? 1 : 0)
        let own = Set(all.map { $0.passage.id }).count, firsts = all.filter { $0.passage.style == FirstSteps.style }.count, keys = Set(all.map { $0.passage.piece.key }).count
        let levels: [Double] = all.map { $0.passage.level ?? 0 }.sorted()
        expect("\(item) \(step.name): \(all.count) exercises, \(own) different, \(keys) keys, \(firsts) made by the app, to read \(levels.first ?? 0) to \(levels.last ?? 0), \(time) ms each, \(octaves) in another octave\(isFine ? "" : "; \(sums)")",
               all.count == count && own > count * 9 / 10 && isFine && octaves <= 3)
        if CommandLine.arguments.count > 3 { all.prefix(4).forEach { print("     ", $0.passage.caption ?? "", $0.passage.id) } }
    }
}

/// How much music is looked through until an exercise is there, while the page stands still: none for five fingers before all of it was measured, few afterwards.
@MainActor func search() {
    let library = Library.shared, folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!)
    func looks(_ step: Transposing.Step, _ number: Int) -> (all: [Int], made: Int) {
        var settings = Settings(); settings.autoTransposing = true
        var before = library.looked, all: [Int] = [], own = 0
        for passage in 0..<12 {
            // One after the other, each in a new session, so that none leaves something to the next one.
            let next = made(1, settings, "\(step.kind.rawValue):\(number + 1)")
            if next.isEmpty { print("BAD  no exercise \(passage)") }
            own += next.filter { $0.passage.style == FirstSteps.style }.count
            all.append(library.looked - before); before = library.looked
        }
        return (all.sorted(), own)
    }
    let lines = Transposing.steps.enumerated().filter { $1.isLine && !$1.isMade }
    for (number, step) in lines where step.kind == .five {
        let (all, own) = looks(step, number)
        expect("\(step.name), the music is not measured yet: \(own) of 12 made by the app, \(all.reduce(0, +)) extracts looked through", library.isMeasured || own == 12 && all.last == 0)
    }
    var isDone = library.isMeasured
    library.measure(folder) { isDone = true }
    while !isDone { RunLoop.main.run(until: Date() + 0.05) }
    for (number, step) in lines {
        let (all, own) = looks(step, number)
        expect("\(step.name): for each of 12 exercises \(all) extracts looked through, \(own) made by the app", all.last! <= 20 && own <= 1)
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
        expect("by hand, \(hands.rawValue.lowercased()): \(all.count) exercises, the other hand has notes in \(all.filter { $0.passage.piece.notes.contains { $0.key > 0 && $0.staff != wanted } }.map(\.passage.id))", all.count == 16 && all.allSatisfy { !$0.passage.piece.notes.contains { $0.key > 0 && $0.staff != wanted } })
    }
    var settings = Settings(); (settings.autoTransposing, settings.transposing.music, settings.transposing.way) = (false, [.parts], .up)
    expect("nothing to choose from: the list is empty", settings.transposing.list.isEmpty && made(1, settings, nil).isEmpty)
}

/// Players who can do the first so many steps: the check-up ends where they do.
@MainActor func checkups() {
    let places = Transposing().items
    func before(_ kind: Transposing.Kind) -> Int { Transposing.steps.firstIndex { $0.kind == kind }! }
    for (name, can) in [("nothing", 0), ("five fingers", before(.line)), ("one line", before(.chords)), ("tunes with the main chords", before(.lines)), ("a line in each hand", before(.tunes)),
                        ("up to hymns", before(.songs)), ("everything", Transposing.steps.count)] {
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
    if ["", "steps"].contains(part) { order(); known() }
    // First, while nothing is measured.
    if ["", "search"].contains(part) { search() }
    if ["", "exercises"].contains(part) { exercises() }
    if ["", "chosen"].contains(part) { chosen() }
    if ["", "checkups"].contains(part) { checkups() }
}
print(failed == 0 ? "all checks passed" : "\(failed) BAD")
exit(failed == 0 ? 0 : 1)
