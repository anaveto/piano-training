// Transposition: that each step holds what it says (distance, signs, hands, compass), that none is empty, that by hand only what is chosen comes, at the levels that are set and in the keys that are named, that the chords which the player found come in another key, and that a check-up finds its place.
//   tools/session/build.sh OUT tools/check-transposing.swift; HOMEDIR=(an empty folder) OUT [steps|search|exercises|chosen|keys|levels|own|checkups], beside it the .scores, the .leads and a folder `data`, see Engraver.swift
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
UserDefaults.standard.register(defaults: ["checkUp": false])
nonisolated(unsafe) var failed = 0
func expect(_ name: String, _ ok: Bool) { if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name) }

/// The table: the keys that each step has, and how much music there is for it.
@MainActor func steps() {
    let own = Transposing(), library = Library.shared
    expect("\(Transposing.steps.count) steps, each with a name of its own and without a number", Set(Transposing.steps.map(\.name)).count == Transposing.steps.count && !Transposing.steps.contains { $0.name.isEmpty || $0.name.contains { $0.isNumber } })
    let path = Transposing.order.map(\.step.kind), kinds = path.reduce(into: [Transposing.Kind]()) { if $0.last != $1 { $0.append($1) } }
    expect("the kinds one after the other, chords of one's own after a tune over chords", kinds == Transposing.Kind.allCases && kinds.firstIndex(of: .own) == kinds.firstIndex(of: .tunes)! + 1 && Set(Transposing.order.map(\.item)).count == Transposing.steps.count)
    // What was learned under a name of version 36 is still that step.
    expect("the steps of version 36 keep their names", Transposing.name("tunes:16") == "A tune over chords, a half step up or down" && Transposing.name("leads:17") == "A lead sheet, a whole step up or down" && Transposing.name("all:29") == "Music of all kinds, up to a fifth up or down")
    forget()
    expect("without chords that were found their steps do not come", !own.items.contains { $0.hasPrefix("own") } && !own.list.contains("own:0") && own.items.count == Transposing.steps.count - 3)
    harmonise(80)
    expect("with them they do", own.items.filter { $0.hasPrefix("own") } == ["own:30", "own:31", "own:32"] && own.list.contains("own:0") && own.items == Transposing.order.map(\.item))
    for (number, step) in Transposing.steps.enumerated() {
        let all = own.moves(step, isLimited: false), item = "\(step.kind.rawValue):\(number + 1)"
        let isRight = all.allSatisfy { sharps, by, signs in
            let there = MusicKey(rawValue: sharps + 7).moved(by: by), minor = MusicKey(rawValue: sharps + 22).moved(by: by)
            return MusicKey.place(signs: sharps) <= Double(step.keys) && MusicKey.place(signs: there.sharps) <= Double(step.keys) && signs == there.sharps && ((there.sharps - sharps) * 7 - by) % 12 == 0 && minor.sharps == there.sharps && minor.isMinor && (!step.keepsLetters || there.sharps - sharps == 7 * by)
        }
        // Every distance, and every written key with so many signs, somewhere.
        let by = Set(all.map(\.by)), signs = Set(all.map(\.sharps))
        var words = "\(all.count) pairs of keys, \(signs.count) signatures", isFull = true
        if step.isKnown || [.leads, .chords].contains(step.kind) { let count = LeadBook.shared.takes(step).count; words += ", \(count) extracts of tunes"; isFull = count >= 60 } else if step.kind == .own { words += ", \(Harmonised.there.count) tunes with chords that were found" } else if !step.isMade {
            let music = library.extracts.indices.filter { step.takes($0, of: library) }, minor = music.filter { library.extracts[$0].isMinor }.count
            words += ", \(music.count) extracts, \(minor) in minor"; isFull = min(minor, music.count - minor) >= 100
            if step.isLine { let some = music.shuffled().prefix(1000), hands = step.isAlone ? [[0], [1]] : [[0, 1]]; words += ", of 1000 one note at a time\(step.kind == .five ? " in one place" : ""): \(hands.map { hands in some.filter { library.isLine($0, hands, inPlace: step.kind == .five) }.count })" }
        }
        expect("\(item) \(step.name): \(words)", isRight && by == Set(step.by) && isFull && own.items.contains(item) && Transposing.name(item) == step.name)
    }
}

func forget() { UserDefaults.standard.removeObject(forKey: "harmonised") }
/// So many tunes get chords as in Theory: any that fit, in any key, close, wide, doubled, low or high, in both hands.
@MainActor func harmonise(_ count: Int) {
    let keys = Array(MusicKey.major.union(MusicKey.minor))
    var number = 0
    while Harmonised.there.count < count {
        number += 1
        guard number < 40 * count, let tune = Harmonising(number % Harmonising.levels + 1, in: keys.randomElement()!) else { return }
        Harmonised.keep(tune, tune.fits.map { fits in
            let fit = Bool.random() ? fits[0] : fits.randomElement()!, low = Int.random(in: 36...64), classes = fit.classes.shuffled()
            let keys = classes.map { tone in low + ((tone - low) % 12 + 12) % 12 + 12 * Int.random(in: 0...1) } + (Bool.random() ? [low + ((classes[0] - low) % 12 + 12) % 12 + 24] : [])
            return tune.found(fit, Set(keys))
        })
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
    let kinds = Dictionary(grouping: Transposing.order.map(\.step).enumerated().filter { !$1.keepsLetters || $1.kind != .parts }, by: \.element.kind)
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
            (reader.move, reader.series) = ((item, step, next.sharps, next.by, next.there, !step.isMade && number % 6 == 0, [false, true]), (item, step.isKnown ? 1 : 2))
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
    if step.kind == .own {
        // The chords that were found, by their notes above the tonic, for one hand and under the tune.
        let home = (own.piece.key.sharps * 7 + (own.piece.key.isMinor ? 9 : 0) + 840) % 12, chords = Dictionary(grouping: notes.filter { $0.staff == 1 && $0.end > $0.start }, by: \.start).sorted { $0.key < $1.key }
        let entry = Harmonised.there.first { own.id.hasSuffix(":" + $0.own.id) }?.own, wanted = entry.map { entry -> [Set<Int>] in
            let old = MusicKey(rawValue: entry.key), home = (old.sharps * 7 + (old.isMinor ? 9 : 0) + 840) % 12
            return entry.chords.map { Set($0.notes.map { (Written(step: $0[0], alter: $0[1]).key - home + 120) % 12 }) }
        }
        let there = chords.map { Set($0.value.map { ($0.key - home + 120) % 12 }) }.reduce(into: [Set<Int>]()) { if $0.last != $1 { $0.append($1) } }
        if wanted?.reduce(into: [Set<Int>](), { if $0.last != $1 { $0.append($1) } }) != there { odd.append("other chords than those that were found") }
        if chords.contains(where: { $0.value.map(\.key).max()! - $0.value.map(\.key).min()! > 12 || $0.value.count > 5 }) { odd.append("a chord that one hand does not reach") }
        if chords.contains(where: { chord in notes.contains { $0.staff == 0 && $0.start < chord.value[0].end && $0.end > chord.key && $0.key <= chord.value.map(\.key).max()! } && chord.value.map(\.key).min()! > 55 }) { odd.append("a chord over the tune") }
        if own.tapping?.symbols.count != entry?.chords.count || !own.secret.isEmpty || !staves.contains(1) { odd.append("not every chord has its symbol, or notes that are not written") }
    }
    if step.kind == .parts, staves != [0] { odd.append("a part in the bass staff") }
    if step.kind == .five { for staff in staves { let own = notes.filter { $0.staff == staff }.map(\.key); if own.max()! - own.min()! > 7 { odd.append("a hand over \(own.max()! - own.min()!) half steps") } } }
    if [.line, .lines, .parts].contains(step.kind) { for staff in staves { if Dictionary(grouping: notes.filter { $0.staff == staff && $0.touch != .grace && $0.end > $0.start }, by: \.start).contains(where: { Set($0.value.map(\.key)).count > 1 }) { odd.append("two notes at a time") } } }
    // An extract says how hard it is to read in the key that is played; a tune that is known says nothing.
    let words = own.caption ?? "", isExtract = !step.isKnown && ![.leads, .chords, .own].contains(step.kind) && own.style != FirstSteps.style
    if words.contains("difficulty") || words.contains(" to read") == step.isKnown || isExtract && !words.contains(" to read in \(own.target!.name) ") { odd.append("how hard it is: \(words)") }
    return odd
}

@MainActor func exercises() {
    harmonise(150)
    for (number, step) in Transposing.steps.enumerated() where CommandLine.arguments.count < 3 || CommandLine.number(2) == number % 3 {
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
    let library = Library.shared, folder = ownFolder()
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
    // The first question above began it already.
    library.measure(folder)
    while !library.isMeasured { RunLoop.main.run(until: Date() + 0.05) }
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

/// The key of the page and the key to play in by their names, also with seven signs, and as far as an octave.
@MainActor func keys() {
    harmonise(80)
    let all = Transposing.allKeys
    func named(_ names: String...) -> Set<MusicKey> { let own = Set(all.filter { names.contains($0.name) }); expect("the keys \(names)", own.count == names.count); return own }
    struct Choice { let name: String, by: Set<Int>, kinds: Int, set: (inout Transposing) -> Void }
    let count = Transposing.Kind.allCases.count
    // Parts go only a whole step, a minor third, a fifth or a major sixth down.
    let ways = [
        Choice(name: "from E♭ to F", by: [2, -10], kinds: count - 1) { own in (own.written, own.played) = (named("E♭"), named("F")); own.far.formUnion([10]) },
        Choice(name: "to G♭, not to F♯", by: [], kinds: count) { own in own.played = named("G♭") },
        Choice(name: "from C to C♯, seven sharps", by: [1, -11], kinds: count - 1) { own in (own.written, own.played, own.signs) = (named("C"), named("C♯"), 7); own.far.formUnion([11]) },
        Choice(name: "a page with seven signs", by: [], kinds: count) { own in (own.written, own.signs) = (named("C♯", "C♭", "A♯m", "A♭m"), 7) },
        Choice(name: "only to minor keys", by: [], kinds: count) { own in own.played = MusicKey.minor },
        Choice(name: "to B and D♭, written in any major key", by: [], kinds: count) { own in (own.written, own.played) = (MusicKey.major, named("B", "D♭")) },
        Choice(name: "an octave", by: [12, -12], kinds: count - 1) { own in own.far = [12] },
        Choice(name: "an octave down", by: [-12], kinds: count - 1) { own in (own.far, own.way) = ([12], .down) },
        Choice(name: "ten and eleven half steps", by: [10, -10, 11, -11], kinds: count - 1) { own in own.far = [10, 11] }]
    for way in ways { for automatic in [false, true] {
        var settings = Settings(); (settings.autoTransposing, settings.transposing.chosen) = (automatic, automatic); way.set(&settings.transposing)
        let own = settings.transposing, name = "\(automatic ? "automatic, only what is chosen" : "by hand"), \(way.name)"
        // By hand each kind alone, so that none is left out; the steps of the automatic mode have no more than a sixth.
        if automatic, own.far.isDisjoint(with: 1...9) { expect("\(name): no step goes so far", own.items.isEmpty); continue }
        var music: [(passage: Passage, step: Transposing.Step, by: Int)] = [], kinds = 0, short: [String] = []
        let lists: [Set<Transposing.Kind>] = automatic ? [own.music] : own.music.sorted { $0.rawValue < $1.rawValue }.map { [$0] }
        for list in lists {
            settings.transposing.music = list
            // The chords of one's own, and tunes on four chords, may be there in one of the two modes alone.
            guard automatic || !settings.transposing.list.isEmpty else { short.append(list.first!.rawValue); continue }
            let some = made(automatic ? 40 : 12, settings, nil)
            if some.count != (automatic ? 40 : 12) { short.append("\(list.count == 1 ? list.first!.rawValue : "all") \(some.count)") }
            (music, kinds) = (music + some, kinds + 1)
        }
        let odd = music.filter { $0.passage.shift != 0 || $0.step.kind != .five }.filter { one in
            let page = one.passage.piece.key, there = one.passage.target, notes = one.passage.piece.notes.filter { $0.key > 0 }.map { $0.key + one.passage.shift }
            return there == nil || !own.written.contains(page) || !own.played.contains(there!) || !way.by.isEmpty && !way.by.contains(one.by) || (one.passage.shift - one.by) % 12 != 0 || notes.contains { !(21...108).contains($0) }
                || one.passage.caption?.contains(page.name) != true || abs(one.by) == 12 && there != page
        }
        let pages = Set(music.map(\.passage.piece.key.name)), others = Set(music.compactMap { $0.passage.target?.name }), turned = music.filter { $0.passage.shift != $0.by && $0.passage.shift != 0 }.count
        expect("\(name): \(music.count) exercises, \(kinds) kinds, written in \(pages.count) keys, played in \(others.count <= 4 ? "\(others.sorted())" : "\(others.count)"), \(turned) in another octave, without \(short); not as chosen \(odd.count) \(odd.prefix(3).map { "\($0.step.kind) \($0.passage.piece.key.name) \($0.passage.shift) \($0.passage.target?.name ?? "-")" })",
               odd.isEmpty && !music.isEmpty && (automatic ? short.isEmpty : kinds >= way.kinds - 2))
    } }
    // Where nothing fits, nothing begins; a limit of signs holds for the named keys, too.
    var settings = Settings(); settings.autoTransposing = false
    (settings.transposing.written, settings.transposing.played, settings.transposing.far) = (named("C"), named("D"), [3])
    expect("no distance leads there: nothing to begin", settings.transposing.list.isEmpty && made(1, settings, nil).isEmpty)
    (settings.transposing.far, settings.transposing.signs) = ([2], 1)
    let few = settings.transposing.list
    settings.transposing.signs = 2
    expect("D has two sharps: nothing with one at the most, then \(settings.transposing.list.count) kinds", few.isEmpty && settings.transposing.list.count >= count - 3)
    // What was set before stays as it was.
    let old = try! Settings(saved: Data(#"{"transposing":{"far":[2,3],"signs":4,"tempo":72}}"#.utf8)).transposing, first = Transposing()
    expect("settings from before: any key, as it goes, not heard first, with the beat", (old.far, old.signs, old.tempo) == ([2, 3], 4, 72) && (old.written, old.played) == (all, all) && (old.fixed, old.listens, old.isFree) == (0, false, false) && first.far == Set(1...9) && first.signs == 6)
    // The app by itself: the keys of each step are those of before, five flats to six sharps to play in.
    let there = Set(Transposing.steps.flatMap { first.moves($0, isLimited: false).map(\.there) })
    expect("automatic: played with \(there.min()!) to \(there.max()!) signs", there == Set(-5...6))
}

/// How hard the music is: by hand what the page says of it lies between the levels that are set, or it is the nearest that there is; in the automatic mode it follows the player.
@MainActor func levels() {
    harmonise(80)
    func level(_ passage: Passage) -> Double? { passage.caption.flatMap { $0.components(separatedBy: "level ").dropFirst().first }.flatMap { Double($0.prefix { "0123456789.,".contains($0) }.replacingOccurrences(of: ",", with: ".")) } }
    let scale = Scale.reading, usual = Transposing()
    expect("by hand at first from \(scale.half(usual.levelLow)) to \(scale.half(usual.levelHigh))", scale.half(usual.levelLow) == 0 && scale.half(usual.levelHigh) == 5)
    for (low, high) in [(0.0, 0.5), (0, 5), (1, 2), (3, 4), (6, 8), (10, 12)] {
        for kind in Transposing.Kind.allCases {
            var settings = Settings(); settings.autoTransposing = false
            (settings.transposing.music, settings.transposing.levelLow, settings.transposing.levelHigh) = ([kind], scale.tenths(low), scale.tenths(high))
            let start = ProcessInfo.processInfo.systemUptime, all = made(16, settings, nil), time = Int(1000 * (ProcessInfo.processInfo.systemUptime - start)) / 16, found = all.compactMap { level($0.passage) }.sorted()
            // What a kind has at the most and at the least, where nothing lies between.
            let ends: ClosedRange<Double> = [.leads, .chords, .own].contains(kind) ? Scale.lead.range : 0.5...12, inside = max(low, ends.lowerBound)...max(max(low, ends.lowerBound), min(high, ends.upperBound))
            let odd = found.filter { !((inside.lowerBound - 0.35)...(inside.upperBound + 0.35)).contains($0) }
            // Few extracts are easy or hard and of such a kind; of the tunes with one's own chords there are as many as were found.
            let isRare = kind != .all && (low >= 6 || high <= 0.5) || kind == .own || kind == .chords || kind == .five
            expect("by hand, level \(low) to \(high), \(kind.name.lowercased()): \(all.count) exercises, level \(found.first ?? -1) to \(found.last ?? -1), \(time) ms each\(odd.isEmpty ? "" : ", outside \(odd)")", all.count == 16 && found.count == 16 && (odd.isEmpty || isRare))
        }
    }
    for item in ["hymns:20", "songs:24", "leads:17", "own:30"] {
        var settings = Settings(); settings.autoTransposing = true
        var means: [Double] = [], shown: [Double] = []
        for wanted in [1.0, 3, 5] {
            let (reader, _, _, _) = session(.transposing, settings)
            reader.start(settings, waiting: false)
            while reader.course.tuneLevel < wanted - 0.1 { reader.course.played(harmony: item, share: 1) }
            let step = settings.transposing.step(item)!
            let all = (0..<16).compactMap { _ -> Passage? in
                let next = settings.transposing.move(step, isLimited: false)!
                (reader.move, reader.series) = ((item, step, next.sharps, next.by, next.there, false, [false, true]), (item, 2))
                return reader.transposed().map { reader.passages.append($0); return $0 }
            }
            means.append(all.compactMap(level).reduce(0, +) / Double(max(1, all.count))); shown.append(scale.level(reader.course.tuneLevel))
            reader.stop()
        }
        let words = zip(shown, means).map { "\(($0 * 10).rounded() / 10): \(($1 * 10).rounded() / 10)" }.joined(separator: ", ")
        expect("automatic, \(item): the player's level and the mean of what comes: \(words)", means[0] < means[1] && means[1] < means[2] || item == "own:30" && means[0] < means[2])
    }
    // Settings of version 36, where no level could be set and no chords of one's own were there.
    func read(_ music: [String], _ more: String = "") -> Transposing { try! Settings(saved: Data("{\"transposing\":{\"music\":[\(music.map { "\"\($0)\"" }.joined(separator: ","))]\(more)}}".utf8)).transposing }
    let old = Transposing.Kind.allCases.filter { $0 != .own }.map(\.rawValue)
    expect("settings from before: all music is still all of it, some music stays as it was, and what is left out stays out", read(old).music == Set(Transposing.Kind.allCases) && read(["line", "hymns"]).music == [.line, .hymns] && !read(old, ",\"levelLow\":0,\"levelHigh\":50").music.contains(.own)
           && (read(old).levelLow, read(old).levelHigh) == (0, 50))
}

/// The chords that were found last take the place of those before; what the app has no tune for any more stays on the iPad and does not come.
@MainActor func own() {
    forget()
    let key = MusicKey(rawValue: 9), tune = Harmonising(2, in: key, number: 3)!, again = Harmonising(tune.place, in: MusicKey(rawValue: 4))!
    func found(_ tune: Harmonising, _ pick: ([Harmonising.Fit]) -> Harmonising.Fit) -> [Harmonising.Found] { tune.fits.map { let fit = pick($0); return tune.found(fit, Set(fit.classes.map { 48 + $0 })) } }
    Harmonised.keep(tune, Array(found(tune) { $0[0] }.dropLast()))
    expect("chords for a part of the tune are not kept", Harmonised.there.isEmpty)
    Harmonised.keep(tune, found(tune) { $0[0] })
    let first = Harmonised.there.first?.own
    Harmonised.keep(again, found(again) { $0.last! })
    let last = Harmonised.there.first?.own
    expect("the chords of the last time stand there: \(first?.chords.map(\.type) ?? []) in \(tune.key.name), then \(last?.chords.map(\.type) ?? []) in \(again.key.name)", Harmonised.there.count == 1 && first?.key == 9 && last?.key == 4 && first?.id == last?.id)
    let gone = Harmonised(tune: "gone", extract: 1, bar: 0, key: 7, chords: [])
    Kept.set([gone] + Harmonised.there.map(\.own), "harmonised")
    Harmonised.keep(tune, found(tune) { $0[0] })
    let kept = Kept.defaults([Harmonised].self, "harmonised", "") ?? []
    expect("a tune that the app does not have: kept, and not asked", kept.count == 2 && kept.contains(gone) && Harmonised.there.count == 1)
    // One tune alone: no key twice in a row.
    var settings = Settings(); settings.autoTransposing = false; settings.transposing.music = [.own]
    let all = made(8, settings, nil), pairs = zip(all, all.dropFirst()).filter { $0.passage.piece.key == $1.passage.piece.key && $0.passage.shift == $1.passage.shift }.count
    expect("one tune alone: \(all.count) exercises, \(pairs) times the same key and distance twice in a row; \(all.first?.passage.caption?.replacingOccurrences(of: "\n", with: " | ") ?? "")", all.count == 8 && pairs <= 2)
    // Found at the piano, also with the player's own verdict first.
    RunLoop.main.add(Port(), forMode: .default)
    func wait(_ seconds: Double, until isDone: () -> Bool = { false }) { let end = Date.now + seconds; while Date.now < end, !isDone() { RunLoop.main.run(mode: .default, before: min(end, .now + 0.005)) } }
    for isOwn in [false, true] {
        forget()
        var settings = Settings(); (settings.firstWait, settings.autoTheory, settings.verdictEverywhere) = (0.02, false, isOwn)
        (settings[quiz: .theory].chosen, settings[quiz: .theory].kinds) = (["tune:2"], [.tune])
        let (reader, player, statistics, _) = session(.theory, settings), trainer = Asker(player, statistics, reader.course)
        trainer.enter(); trainer.start(settings)
        wait(8) { trainer.phase == .answering }
        for keys in trainer.question?.tune?.fits.map({ $0[0].classes.map { 48 + $0 } }) ?? [] { keys.forEach { trainer.key($0, true) }; wait(0.3); keys.forEach { trainer.key($0, false) }; wait(0.05) }
        if isOwn { wait(4) { trainer.verdict.isOpen }; trainer.verdict.act(.right) }
        wait(4) { trainer.phase == .shown }
        let count = trainer.question?.tune?.places.count ?? 0, kept = Harmonised.there.map(\.own)
        expect("Harmonising tunes\(isOwn ? ", own verdict first" : ""): \(trainer.question?.tune?.title ?? "none"), \(count) chords, \(kept.first?.chords.count ?? 0) kept", count > 0 && kept.count == 1 && kept[0].chords.count == count && trainer.phase == .shown)
        trainer.stop()
    }
    // A course that was there before the first chords were found.
    forget()
    let (reader, _, _, _) = session(.transposing, { var own = Settings(); own.autoTransposing = true; return own }())
    let before = reader.course.path.count
    harmonise(12); reader.course.begin()
    expect("their steps come with the next session: \(before) steps before, \(reader.course.path.count) after", before == Transposing.steps.count - 3 && reader.course.path.count == Transposing.steps.count)
    forget()
}

/// Players who can do the first so many steps: the check-up ends where they do.
@MainActor func checkups(hasOwn: Bool) {
    forget()
    if hasOwn { harmonise(20) }
    defer { forget() }
    let places = Transposing().items
    func before(_ kind: Transposing.Kind) -> Int { places.firstIndex { Transposing.kind($0) == kind }! }
    for (name, can) in [("nothing", 0), ("five fingers", before(.line)), ("one line", before(.chords)), ("tunes with the main chords", before(.lines)), ("a line in each hand", before(.tunes)),
                        ("up to hymns", before(.songs)), ("everything", places.count)] {
        var counts: [Int] = [], passed = 0, odd: Set<String> = [], asked: [String] = [], left: Set<Int> = []
        for _ in 0..<12 {
            let folder = ownFolder()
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
        expect("\(name)\(hasOwn ? ", with chords of their own" : ""), \(can) steps: the first open one is \(left.sorted().map { $0 + 1 }), after \(counts.min()!)-\(counts.max()!) exercises, \(passed) passed with \"I can't play this\"; asked, - what went wrong: \(asked.prefix { $0 != "|" }.joined(separator: " "))\(odd.isEmpty ? "" : "; \(odd.prefix(3))")",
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
    if ["", "keys"].contains(part) { keys() }
    if ["", "levels"].contains(part) { levels() }
    if ["", "own"].contains(part) { own() }
    if ["", "checkups"].contains(part) { checkups(hasOwn: false); checkups(hasOwn: true) }
    forget()
}
print(failed == 0 ? "all checks passed" : "\(failed) BAD")
exit(failed == 0 ? 0 : 1)
