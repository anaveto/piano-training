// Styles: each one with each of its progressions and with its songs gives full bars that can be engraved; a player who is right is right, one who is late, who plays
// another style or leaves out the third is not; and where the rhythm is free the app hears the style that was played.
//   tools/session/build.sh OUT tools/check-styles.swift -O     with the keys of tools/player.swift; arguments: the .leads files of the app
// beside a folder `data`, see Engraver.swift.
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
var bad: [String: Int] = [:]
func fail(_ kind: String, _ text: String) { bad[kind, default: 0] += 1; if bad[kind]! < 6 { print("BAD ", kind, text) } }
func percent(_ share: Double) -> String { "\(Int((100 * share).rounded()))" }
func table(_ heads: [String], _ rows: [(String, [String])]) {
    print("  " + "".padding(toLength: 10, withPad: " ", startingAt: 0) + heads.map { String(repeating: " ", count: max(1, 9 - $0.prefix(8).count)) + $0.prefix(8) }.joined())
    for (name, own) in rows { print("  " + name.padding(toLength: 10, withPad: " ", startingAt: 0) + own.map { String(repeating: " ", count: max(1, 9 - $0.count)) + $0 }.joined()) }
}

let book = LeadBook(CommandLine.arguments.dropFirst().map { URL(fileURLWithPath: $0) }), titles = Set(book.tunes.map(\.title))
let home = MusicKey(rawValue: 7), minor = MusicKey(rawValue: 22)

// MARK: The table

do {
    if Set(Style.all.map(\.id)).count != Style.all.count { fail("two styles of one name", "") }
    for style in Style.all {
        for id in style.progressions {
            guard let own = Progression.named[id] else { fail("no such progression", "\(style.id): \(id)"); continue }
            if !style.suits(own) { fail("a progression that does not suit", "\(style.id): \(id)") }
        }
        let missing = style.songs.subtracting(titles)
        if !missing.isEmpty { fail("songs that are not there", "\(style.id): \(missing.sorted())") }
        if let after = style.after, Style.named[after].map({ $0.level >= style.level }) ?? true { fail("comes before the one it builds on", "\(style.id) after \(after)") }
        if Voicing(rawValue: style.id) != nil || LeadWay(rawValue: style.id) != nil || SoloWay(rawValue: style.id) != nil { fail("a name that is taken", style.id) }
        for pattern in ([style.right, style.left, style.bass] + style.drums.map(\.strokes) + style.others.flatMap { [$0.right, $0.left] }) where !pattern.isEmpty && pattern != "walk" {
            for bar in pattern.split(separator: "|") where bar.count != style.metre.cells { fail("a bar that is not full", "\(style.id): \(bar)") }
        }
        if !(20...300).contains(style.tempo.lowerBound) || style.details.hasSuffix(".") { fail("tempo or text", style.id) }
        let own = Set(style.tunes(book.all, of: book).map(\.tune)), whole = Set(style.tunes(book.songs, of: book).map(\.tune)), byTitle = own.filter { style.songs.contains(book.tunes[$0].title) }.count
        print("\(style.id): \(own.count) tunes, \(byTitle) by their titles; \(whole.count) whole songs; level \(style.level), \(style.tempo.lowerBound) to \(style.tempo.upperBound)")
        if own.count < 5 { fail("too few tunes", "\(style.id): \(own.count)") }
    }
    let steps = Style.Step.allCases.filter { step in !Style.all.contains { $0.step == step } }
    if !steps.isEmpty { fail("a step without a style", "\(steps)") }
    // The path: one chord first, then sequences; every style is reached, none before the one it builds on.
    let harmony = Harmony().items(), leads = Leads().items
    for style in Style.all {
        let places = harmony.indices.filter { Harmony.style(harmony[$0])?.id == style.id }, tunes = leads.filter { Leads.group($0) == style.id }
        if places.count != 15 * style.progressions.count { fail("its place in Progressions", "\(style.id): \(places.count) items of \(style.progressions.count) progressions") }
        if tunes.count != 15 { fail("its place in Lead sheets", "\(style.id): \(tunes.count)") }
        for item in tunes { if let before = Leads.before(item), leads.firstIndex(of: before).map({ $0 > leads.firstIndex(of: item)! }) ?? true { fail("before what it builds on", "\(item) and \(before)") } }
        if Harmony.name("\(style.progressions[0]):\(style.id):7") == nil || Leads.name("\(style.id):0") == nil { fail("no name", style.id) }
    }
    print("Progressions: \(harmony.count) exercises, \(harmony.filter { Harmony.style($0) != nil }.count) of them in a style; the first in a style at place \(harmony.firstIndex { Harmony.style($0) != nil }!)")
    print("Lead sheets: \(leads.count) exercises, \(leads.filter { Leads.style($0) != nil }.count) of them in a style")
    print("  in C: " + harmony.filter { ["7", "22"].contains($0.split(separator: ":").last!) && Harmony.style($0) != nil }.map { $0.split(separator: ":").prefix(2).joined(separator: ":") }.joined(separator: " "))
}

// MARK: Players

struct Way { var late = 0.0, spread = 0.0, drops = 0.0, up = 0, bass = false, third = true }

@MainActor func tapped(_ piece: Piece, _ style: Style, _ tensions: [(tick: Int, keys: Set<Int>)], _ bass: [(key: Int, start: Int, end: Int)]) -> Passage.Tapping {
    var own = Passage.Tapping(share: 100)
    (own.secret, own.isAnywhere, own.tensions, own.isRhythm, own.low) = (Set(piece.notes.indices), true, tensions, true, style.hasBass ? 0 : 48)
    return own
}

/// The share that is right, as the app counts it, when `played` are the notes of the player.
@MainActor func judged(_ piece: Piece, _ style: Style, _ tensions: [(tick: Int, keys: Set<Int>)], _ bass: [(key: Int, start: Int, end: Int)], tempo: Int, as other: Piece? = nil, _ way: Way = Way()) -> (share: Double, extras: Int) {
    var settings = Settings()
    (settings.timing, settings.judgeTiming, settings.judgeLength, settings.judgeRests, settings.judgeWrongKeys) = (settings.harmony.timing, true, settings.harmony.judgeLength && style.isDry, false, true)
    let passage = Passage(piece, settings, tempo: tempo, extract: ("check", "", 0), tapping: tapped(piece, style, tensions, bass))
    passage.schedule(start: 100, tick: passage.pace)
    if piece.notes.indices.contains(where: { piece.notes[$0].key > 0 && passage.isSeen($0) }) { fail("hidden", "\(style.id): notes are seen before they are played") }
    let source = other.map { Passage($0, settings, tempo: tempo, extract: ("other", "", 0)) } ?? passage
    if other != nil { source.schedule(start: 100, tick: passage.tick) }
    var presses = score(source).filter { _ in way.drops == 0 || Double.random(in: 0..<1) >= way.drops }.map { press -> Press in
        let off = way.late + way.spread * (Double.random(in: -1...1) + Double.random(in: -1...1)) / 1.4
        return Press(key: press.key + 12 * way.up, on: press.on + off, off: press.off + off)
    }
    if !way.third {
        // The chords are those of the page: one of their notes, the third over the bass, is left out.
        presses = presses.filter { press in
            let tick = Int(((press.on - passage.start) / passage.tick).rounded()), low = bass.isEmpty ? nil : bass.last { $0.start <= tick }?.key
            return ![3, 4].contains((((press.key - (low ?? thirdless[tick / style.ticks % max(1, thirdless.count)])) % 12) + 12) % 12)
        }
    }
    if way.bass { presses += bass.map { Press(key: $0.key, on: passage.start + passage.sounds($0.start) * passage.tick, off: passage.start + passage.sounds($0.end) * passage.tick - 0.02) } }
    perform(passage, presses.sorted { ($0.on, $0.key) < ($1.on, $1.key) })
    passage.score(at: passage.end + 1)
    let own = passage.score
    return (own.count == 0 ? 0 : own.points / Double(own.count), passage.extras.count)
}
/// The roots of the chords, bar by bar.
nonisolated(unsafe) var thirdless: [Int] = []

MainActor.assumeIsolated {
    let engraver = Engraver(fonts: URL(fileURLWithPath: "data"))!
    // MARK: Progressions
    var built = 0, lows: [String: (Int, Int)] = [:], right: [String: Double] = [:], late: [String: [Double]] = [:], thirds: [String: [Double]] = [:]
    for style in Style.all {
        var least = 1.0, spans = 0, crossing = 0
        for id in style.progressions {
            guard let progression = Progression.named[id] else { continue }
            for (number, key) in progression.keys.enumerated() {
                guard let it = HarmonyExercise(progression, style, in: key, tempo: style.tempo.lowerBound, start: number % 4) else { fail("no exercise", "\(style.id) \(id) \(key.name)"); continue }
                built += 1
                if it.sheet.bars.indices.contains(where: { it.sheet.excess($0) != 0 }) { fail("bars not full", "\(style.id) \(id) \(key.name): \(it.sheet.bars.indices.filter { it.sheet.excess($0) != 0 })") }
                if it.bass.isEmpty == !style.hasBass { fail("who has the bass", "\(style.id) \(id)") }
                if it.drums.isEmpty == !style.drums.isEmpty { fail("the drums", "\(style.id) \(id)") }
                // Each chord has all its notes: those that its form has, and the bass note at the bottom.
                let whole = style.ticks, hands = (0...1).map { staff in
                    it.sheet.bars.enumerated().flatMap { bar, own in zip(own.voices[staff].events, Sheet.starts(own.voices[staff].events, bar: whole)).filter { !$0.0.pitches.isEmpty }.map { (tick: bar * whole + $0.1, keys: $0.0.pitches.map(\.key)) } }
                }
                for (index, symbol) in it.symbols.enumerated() {
                    let end = index + 1 < it.symbols.count ? it.symbols[index + 1].tick : it.sheet.bars.count * whole, name = "\(style.id) \(id) \(key.name) at \(symbol.tick)"
                    let high = Set(hands[0].filter { $0.tick >= symbol.tick && $0.tick < end }.flatMap(\.keys)), low = hands[1].filter { $0.tick >= symbol.tick && $0.tick < end }.flatMap(\.keys)
                    let numeral = Numeral(symbol.numeral), all = Set(Voicing.tones(numeral, in: key).map { Sheet.Pitch(step: $0.letter, alter: $0.alter).key % 12 })
                    if high.isEmpty { fail("a chord that nobody plays", name) }
                    if !Set(high.map { $0 % 12 }).isSubset(of: all) { fail("a note that is not in the chord", "\(name): \(high.sorted()) of \(all.sorted())") }
                    if style.voicing == .close, Set(high.map { $0 % 12 }).count < min(3, all.count) { fail("a chord with a gap", "\(name): \(high.sorted())") }
                    let first = numeral.low(in: key), wants = Sheet.Pitch(step: first.letter, alter: first.alter).key % 12
                    if style.hasBass, low.first.map({ $0 % 12 != wants }) ?? true { fail("the bass note", "\(name): \(low.first ?? 0), \(wants) wanted") }
                    if let top = low.max(), let bottom = high.min(), top >= bottom { crossing += 1 }
                }
                for hand in hands { for own in hand { spans = max(spans, own.keys.max()! - own.keys.min()!) } }
                let keys = hands[1].flatMap(\.keys)
                if let a = keys.min(), let b = keys.max() { lows[style.id] = (min(lows[style.id]?.0 ?? 99, a), max(lows[style.id]?.1 ?? 0, b)) }
                guard number % 5 == 0 || number == 7 else { continue }
                do {
                    let piece = try it.sheet.engraved(engraver, flows: true).piece
                    if piece.ticks != it.sheet.bars.count * whole { fail("engraved", "\(style.id) \(id): \(piece.ticks) ticks") }
                    if style.isSwung != piece.swings.contains(where: { $0.unit > 0 }) { fail("swing", "\(style.id): \(piece.swings)") }
                    let own = judged(piece, style, it.tensions, it.bass, tempo: style.tempo.lowerBound)
                    least = min(least, own.share)
                    if own.share < 1 || own.extras > 0 { fail("played as written", "\(style.id) \(id) \(key.name): \(percent(own.share)) %, \(own.extras) other keys") }
                    let high = judged(piece, style, it.tensions, it.bass, tempo: style.tempo.lowerBound, Way(up: 1, bass: !style.hasBass))
                    if high.share < 1 || high.extras > 0 { fail("an octave higher, with the app's bass", "\(style.id) \(id) \(key.name): \(percent(high.share)) %, \(high.extras) other keys") }
                    late[style.id, default: []].append(judged(piece, style, it.tensions, it.bass, tempo: style.tempo.lowerBound, Way(late: 0.15)).share)
                    let human = judged(piece, style, it.tensions, it.bass, tempo: style.tempo.lowerBound, Way(spread: 0.05)).share
                    if human < 0.95 { fail("a steady hand", "\(style.id) \(id): \(percent(human)) %") }
                } catch { fail("engraved", "\(style.id) \(id) \(key.name): \(error)") }
            }
        }
        right[style.id] = least
        print("\(style.id): left hand on keys \(lows[style.id].map { "\($0.0) to \($0.1)" } ?? "–"), widest reach \(spans) half steps, hands that cross \(crossing); 150 ms late \(percent(late[style.id]!.max()!)) % at the most")
        if spans > 12 { fail("too wide", "\(style.id): \(spans) half steps") }
        if late[style.id]!.max()! >= 0.8 { fail("late and still good", "\(style.id): \(percent(late[style.id]!.max()!)) %") }
    }
    print("\(built) exercises in Progressions")

    // MARK: One style asked for, another one played, on I-V-vi-IV or what else both can have
    for metre in [Style.Metre.four, .three] {
        let all = Style.all.filter { $0.metre == metre }
        var rows: [(String, [String])] = [], passes: [String] = []
        for asked in all {
            var row: [String] = []
            for other in all {
                let progression = Progression.named[asked.voicing == .guide || other.voicing == .guide ? "ii7-V7-Imaj7*2" : "I-V-vi-IV"]!, tempo = 90
                guard let one = HarmonyExercise(progression, asked, in: home, tempo: tempo), let two = HarmonyExercise(progression, other, in: home, tempo: tempo), let page = try? one.sheet.engraved(engraver, flows: true).piece, let hands = try? two.sheet.engraved(engraver, flows: true).piece else { row.append("–"); continue }
                let own = judged(page, asked, one.tensions, one.bass, tempo: tempo, as: hands).share
                row.append(percent(own))
                // Where the app has the bass, the player may play it, too; and who leaves out the bass has the chords right.
                if asked.id != other.id, own > 0.805, asked.hasBass || asked.right != other.right { passes.append("\(asked.id) played as \(other.id): \(percent(own))") }
            }
            rows.append((asked.id, row))
        }
        print("asked for (left), played (above), % right:")
        table(all.map(\.id), rows)
        print("  another style that is good enough: \(passes)")
        if !passes.isEmpty { fail("another style passes", "\(passes)") }
    }

    // MARK: Without the third
    for style in Style.all where style.voicing == .close {
        let progression = Progression.named["I-V-vi-IV"]!, it = HarmonyExercise(progression, style, in: home, tempo: 80)!, piece = try! it.sheet.engraved(engraver, flows: true).piece
        thirdless = (0..<it.sheet.bars.count).map { bar in let own = it.symbols.last { $0.tick <= bar * style.ticks }!, low = Numeral(own.numeral).root(in: home); return Sheet.Pitch(step: low.letter, alter: low.alter).key }
        let own = judged(piece, style, it.tensions, [], tempo: 80, Way(third: false))
        thirds[style.id] = [own.share]
        if own.share > 0.92 { fail("without the third and still right", "\(style.id): \(percent(own.share)) %") }
    }
    print("without the third: " + Style.all.compactMap { style in thirds[style.id].map { "\(style.id) \(percent($0[0]))" } }.joined(separator: ", "))

    // MARK: Lead sheets
    var made = 0, none: [String: Int] = [:], tried: [String: Int] = [:]
    for style in Style.all {
        let places = style.tunes(book.all, of: book)
        for (number, place) in places.enumerated() where number % max(1, places.count / 40) == 0 {
            let tune = book.tunes[place.tune], sharps = (number * 5) % 15 - 7
            tried[style.id, default: 0] += 1
            guard let it = LeadExercise(tune, book.music(place).counted, .block, sharps: sharps, tempo: 90, start: number % 4, style: style) else { none[style.id, default: 0] += 1; continue }
            made += 1
            if it.sheet.bars.indices.contains(where: { it.sheet.excess($0) != 0 }) { fail("bars not full", "\(style.id) \(tune.title) \(sharps)") }
            guard made % 6 == 0, let piece = try? it.sheet.engraved(engraver, flows: true).piece else { if made % 6 == 0 { fail("engraved", "\(style.id) \(tune.title)") }; continue }
            if piece.notes.contains(where: { $0.key > 0 && !it.isChord(staff: $0.staff, start: $0.start, key: $0.key) }) { fail("a note that is no chord's", "\(style.id) \(tune.title)") }
            let own = judged(piece, style, it.tensions, it.bass, tempo: 90)
            if own.share < 1 || own.extras > 0 { fail("a song played as written", "\(style.id) \(tune.title) \(sharps): \(percent(own.share)) %, \(own.extras) other keys") }
        }
    }
    print("\(made) exercises in Lead sheets; without a place in the pattern: \(Style.all.compactMap { style in none[style.id].map { "\(style.id) \($0) of \(tried[style.id]!)" } })")
    for (id, count) in none where Double(count) > 0.5 * Double(tried[id]!) { fail("most songs do not fit", "\(id): \(count) of \(tried[id]!)") }

    // MARK: Number charts
    var charts = 0, bars = 0, signs: [String: Int] = [:], shown = 0
    for place in book.songs {
        let tune = book.tunes[place.tune], own = book.music(place)
        guard let first = LeadExercise(tune, own, .chart, sharps: 0, tempo: 90) else { continue }
        charts += 1; bars += first.chart.count
        if first.chart.count != first.sheet.bars.count || first.chart.contains(where: \.names.isEmpty) { fail("a bar without a number", tune.title) }
        if first.chart.contains(where: { $0.names.count != $0.chords.count || $0.chords.contains("") }) { fail("a number without its chord", tune.title) }
        for sharps in [-4, 3] { if let other = LeadExercise(tune, own, .chart, sharps: sharps, tempo: 90), other.chart.map(\.names) != first.chart.map(\.names) { fail("other numbers in another key", "\(tune.title) \(sharps)") } }
        for name in first.chart.flatMap(\.names) { signs[name, default: 0] += 1 }
        if !tune.minor, first.chart.allSatisfy({ $0.names.count == 1 }), shown < 2 { shown += 1; print("  “\(tune.title)”: " + first.chart.map { $0.names.joined(separator: "+") }.joined(separator: " ")) }
    }
    print("\(charts) of \(book.songs.count) whole songs as number charts, \(bars) bars; most often \(signs.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(16).map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    if charts < book.songs.count * 9 / 10 { fail("songs without a chart", "\(book.songs.count - charts)") }

    // MARK: The part of a song that comes back
    var turning: [Int: Int] = [:], middle = 0, turns: [String: [Int]] = [:]
    for place in book.songs {
        let own = book.music(place), all = own.turns, edges = [0] + all + [own.bars.count]
        if zip(edges, edges.dropFirst()).contains(where: { $0 >= $1 }) { fail("a part without bars", "\(book.tunes[place.tune].title): \(all) of \(own.bars.count)") }
        if all.count > 1 { turning[all.count, default: 0] += 1 } else { middle += 1 }
        turns[book.tunes[place.tune].title] = all
    }
    print("\(book.songs.count - middle) of \(book.songs.count) whole songs have a part that comes back, with so many changes: \(turning.sorted { $0.key < $1.key }.map { "\($0.key) in \($0.value)" }.joined(separator: ", ")); the others change in the middle")
    for (title, want) in ["Misty": [16, 24], "Satin Doll": [16, 24], "Blue Moon": [16, 24], "The Way You Look Tonight": [32, 48], "Embraceable You": [8, 16, 24], "'O sole mio": [16]] where turns[title] != want { fail("the part that comes back", "\(title): \(turns[title] ?? []), not \(want)") }
    if turning.values.reduce(0, +) < book.songs.count * 2 / 5 { fail("few songs with a part that comes back", "\(turning)") }

    // MARK: Which style is heard
    // Each rhythm of each kind on eight bars, a chord a bar: exactly, by a person (each stroke up to 40 ms off, one in twenty left out), and without its bass or its chords.
    let marked = Style.Kind.heard(in: .four)
    // The keys are those of real chords: the bass note from F2 to E3, a left hand that would cross the right one an octave lower.
    func strokes(_ style: Style, _ right: String, _ left: String, tempo: Double, spread: Double, drops: Double, from phase: Int) -> [[Style.Struck]] {
        let second = 480 * tempo / 60, swing = style.isSwung ? Piece.Swing.share(tempo) : 0.5, far: [Character: Int] = ["3": 4, "5": 7, "6": 9, "7": 10, "8": 12, "0": 16, "u": 3, "v": 5]
        func at(_ cell: Int) -> Double { let tick = Double(120 * cell); return tick.truncatingRemainder(dividingBy: 480) == 240 ? tick - 240 + 480 * swing : tick }
        return (0..<8).map { bar in
            var keys: [(key: Int, on: Double)] = [], low = Int.random(in: 41...52)
            let base = Int.random(in: style.voicing == .guide ? 53...60 : 55...62), chord = style.voicing == .guide ? [base, base + 6] : [base, base + 4, base + 7], lows = Style.strokes(left, bar: bar + phase)
            if lows.contains(where: { low + (far[$0.sign] ?? 0) >= base }) { low -= 12 }
            // Both hands are off together, and a little apart.
            let off = (0..<16).map { _ in second * spread * Double.random(in: -1...1) }
            func on(_ cell: Int) -> Double { at(cell) + off[cell] + second * spread / 3 * Double.random(in: -1...1) }
            for (number, own) in Style.strokes(right, bar: bar + phase).enumerated() where Double.random(in: 0..<1) >= drops {
                let when = on(own.at)
                keys += (own.sign == "b" ? [chord[[0, 1, 2, 1][number % 4] % chord.count]] : own.sign == "1" ? [chord[0]] : own.sign == "u" ? Array(chord.dropFirst()) : chord).map { ($0, when + Double.random(in: 0...3)) }
            }
            for own in lows where Double.random(in: 0..<1) >= drops {
                let when = on(own.at)
                keys += (own.sign == "a" ? [low, low + 7] : own.sign == "b" ? [low, low + 9] : [low + (far[own.sign] ?? 0)]).map { ($0, when) }
            }
            return Style.moments(keys, second: second)
        }
    }
    func own(_ kind: Style.Kind) -> [(style: Style, right: String, left: String)] { Style.rhythms(kind) }
    func tempo(_ style: Style) -> Double { Double(style.tempo.lowerBound + style.tempo.upperBound) / 2 }
    func hear(_ struck: [[Style.Struck]], _ tempo: Double) -> [Style.Kind: (whole: Double, bars: [Double])] { Style.heard(struck, swing: Piece.Swing.share(tempo), slack: max(60, min(110, 0.1 * 480 * tempo / 60))) }
    print("\(marked.count) styles are told by their rhythm: \(marked.map { own($0).count }.reduce(0, +)) rhythms, \(marked.map { "\($0.rawValue) \(own($0).count)" }.joined(separator: ", "))")
    var rows: [(String, [String])] = [], lost: [String] = [], mixed: [String] = [], least = 1.0, narrow = 1.0
    for kind in marked {
        var sums = [Style.Kind: Double](), count = 0
        for (style, right, left) in own(kind) {
            for turn in 0..<20 {
                let near = hear(strokes(style, right, left, tempo: tempo(style), spread: turn == 0 ? 0 : 0.04, drops: turn == 0 ? 0 : 0.05, from: turn % 2), tempo(style)), mine = near[kind]!.whole, best = near.filter { $0.key != kind }.max { $0.value.whole < $1.value.whole }!
                near.forEach { sums[$0.key, default: 0] += $0.value.whole }; count += 1
                (least, narrow) = (min(least, mine), min(narrow, mine - best.value.whole))
                if mine < Style.least || best.value.whole - mine >= Style.margin { lost.append("\(style.id) \(right) \(left): \(percent(mine)), \(best.key.rawValue) \(percent(best.value.whole))") }
                // What is right for one that was not played.
                for other in marked where other != kind && near[other]!.whole >= Style.least && near.values.map(\.whole).max()! - near[other]!.whole < Style.margin { mixed.append("\(style.id) \(left) as \(other.rawValue)") }
            }
        }
        rows.append((kind.rawValue, marked.map { percent((sums[$0] ?? 0) / Double(count)) }))
    }
    print("played (left), how near it comes to each style (above), %:")
    table(marked.map(\.rawValue), rows)
    let times = marked.map { own($0).count * 20 }.reduce(0, +)
    print("  of \(times) times by a person \(lost.count) not heard as what was played; the least likeness \(percent(least)), the narrowest lead \(percent(narrow))")
    print("  not heard: \(Dictionary(grouping: lost) { $0.prefix { $0 != ":" } }.map { "\($0.key) \($0.value.count)" }.sorted())")
    print("  also right for another: \(Dictionary(grouping: mixed) { $0 }.map { "\($0.key) \($0.value.count)" }.sorted())")
    if Double(lost.count) > 0.03 * Double(times) { fail("styles that are not heard", "\(lost.count) of \(times)") }
    // Held chords and chords on every beat are pop, and no other style.
    for (name, right, left) in [("held", "x---------------", "1---------------"), ("on 1 and 3", "x-------x-------", "1-------1-------"), ("on every beat", "x---x---x---x---", "1-------1-------")] {
        let near = hear(strokes(Style.named["beats"]!, right, left, tempo: 100, spread: 0.02, drops: 0, from: 0), 100), best = near.max { $0.value.whole < $1.value.whole }!
        print("  \(name): nearest \(best.key.rawValue) \(percent(best.value.whole))")
        if best.key != .pop || near.contains(where: { $0.key != .pop && $0.value.whole > best.value.whole - Style.margin }) { fail("pop is not told from other styles", "\(name): \(best.key.rawValue) \(percent(best.value.whole))") }
    }
    var chance = 0
    for _ in 0..<400 {
        let struck = (0..<8).map { _ in (0..<Int.random(in: 3...8)).map { _ in Style.Struck(at: Double.random(in: 0..<1920), isLow: Bool.random(), isHigh: Bool.random()) }.sorted { $0.at < $1.at } }
        if hear(struck, 100).values.contains(where: { $0.whole >= Style.least }) { chance += 1 }
    }
    print("  strokes anywhere: \(chance) of 400 taken for a style")
    if chance > 4 { fail("a style where none is", "strokes anywhere, \(chance) of 400") }

    // MARK: One song, three styles: which ones come
    // The ticked ones first, then the firm ones, then the easiest with drums; each of another kind, and only such as the metre of the song has.
    let easiest: Set = ["eighths", "country", "reggae"]
    let cases: [(ticked: Set<String>, firm: Set<String>, always: Set<String>, count: Int, time: [Int])] = [([], [], easiest, 3, [4, 4]), (["bossa", "funk", "samba"], ["country"], ["bossa", "funk", "samba"], 3, [4, 4]), (["halves", "tenths", "walking"], [], ["halves", "tenths", "walking"], 3, [2, 2]),
                                                 (["bossa"], ["soul", "ballad"], ["bossa", "soul"], 3, [4, 4]), (["bossa", "waltz"], [], ["bossa"], 3, [4, 4]), (["bossa"], [], ["waltz", "threes"], 2, [3, 4]), (["threes", "waltz"], [], ["waltz", "threes"], 2, [3, 4]),
                                                 (["bossa"], [], ["six"], 1, [6, 8]), (["bossa"], [], [], 0, [5, 4])]
    for (ticked, firm, always, count, time) in cases {
        for _ in 0..<50 {
            let own = Style.three(for: time, ticked: ticked, firm: firm), ids = Set(own.map(\.id))
            if own.count != count || Set(own.map(\.kind)).count != count || !always.isSubset(of: ids) { fail("which three styles", "ticked \(ticked.sorted()), firm \(firm.sorted()), \(time): \(own.map(\.id))"); break }
        }
    }
    let many: Set = ["bossa", "funk", "samba", "soul", "country"], twice: Set = ["swing", "walkingChords", "bossa"], drawn = (0..<200).map { _ in Set(Style.three(for: [4, 4], ticked: many, firm: []).map(\.id)) }
    if drawn.contains(where: { !$0.isSubset(of: many) }) || drawn.reduce(Set()) { $0.union($1) } != many { fail("which three styles", "five ticked: \(drawn.reduce(Set()) { $0.union($1) }.sorted())") }
    if (0..<50).contains(where: { _ in Set(Style.three(for: [4, 4], ticked: twice, firm: []).map(\.id)).intersection(twice).count != 2 }) { fail("which three styles", "two of one kind") }

    // MARK: Tunes that were chosen by hand
    // Each comes in the styles of its metre and in no other one.
    var plain = Leads()
    for (time, metre) in [([4, 4], Style.Metre.four), ([3, 4], .three), ([6, 8], .six), ([2, 4], .four), ([6, 4], .three), ([12, 8], .six)] as [([Int], Style.Metre)] {
        guard let index = book.tunes.indices.first(where: { index in book.tunes[index].extracts.allSatisfy { $0.time == time } && book.songs.contains { $0.tune == index } }) else { fail("chosen tunes", "none in \(time)"); continue }
        plain.tunes = [book.tunes[index].id]
        for style in Style.all where !book.takes(plain, .block, style, whole: false).isEmpty != (style.metre == metre) { fail("chosen tunes", "\(style.id) with “\(book.tunes[index].title)” in \(time)") }
        for way in [LeadWay.named, .choice] where book.takes(plain, way, nil, whole: way.isWhole).isEmpty { fail("chosen tunes", "\(way) with “\(book.tunes[index].title)” in \(time)") }
        if book.takes(plain, .roots, nil, whole: false).count != book.tunes[index].extracts.count || book.takes(plain, .whole, nil, whole: true).count != 1 || book.takes(plain, .roots, nil, whole: true).count != 1 { fail("chosen tunes", "the other ways, \(time)") }
        print("  “\(book.tunes[index].title)” in \(time[0])/\(time[1]): \(Style.all.filter { !book.takes(plain, .block, $0, whole: false).isEmpty }.count) styles, three styles \(Style.three(for: Style.counted(time), ticked: [], firm: []).map(\.id).sorted())")
    }

    // MARK: Tunes in 2/4, 6/4 and 12/8, in the metre of the styles
    // The same notes at the same distances, tied ones once; full bars, and no chord is lost.
    func notes(_ own: Tune.Extract) -> [[Int]] {
        var at = 0.0, out: [[Int]] = [], held: [Int]?
        for n in own.bars.flatMap(\.n) {
            if n[0] >= 0, held != [n[0], n[1]] { out.append([Int(at.rounded()), n[0], n[1]]) }
            held = n[0] >= 0 && n[6] == 1 ? [n[0], n[1]] : nil
            at += Sheet.Length(type: n[2], dots: n[3], actual: n[4], normal: n[5]).ticks
        }
        return out.map { [$0[0] - out[0][0], $0[1], $0[2]] }
    }
    var filled: [String: Int] = [:]
    for place in book.all + book.songs {
        let own = book.music(place), other = own.counted, title = book.tunes[place.tune].title
        guard other.time != own.time else { continue }
        filled["\(own.time[0])/\(own.time[1]) in \(other.time[0])/\(other.time[1])", default: 0] += 1
        let sheet = book.tunes[place.tune].line(other, tempo: 90)
        if sheet.bars.indices.contains(where: { sheet.excess($0) != 0 }) { fail("bars that are not full in another metre", "\(title), \(own.time)") }
        if notes(own) != notes(other) { fail("other notes in another metre", "\(title), \(own.time)") }
        if own.bars.flatMap(\.c).count != other.bars.flatMap(\.c).count { fail("a chord that is lost in another metre", "\(title), \(own.time)") }
    }
    print("in the metre of the styles: \(filled.sorted { $0.key < $1.key }.map { "\($0.value) times \($0.key)" }.joined(separator: ", "))")
    if filled.count != 3 { fail("metres that are not filled", "\(filled)") }

    // MARK: One song, three styles, as the app judges it
    var settings = Settings(), judgedSongs = 0
    (settings.timing, settings.judgeLength, settings.judgeRests, settings.judgeWrongKeys) = (settings.leads.timing, false, false, true)
    let gentle: Set = ["halves", "tenths", "swing"], loud = Style.all.filter { $0.metre == .four && ![.pop, .ballad].contains($0.kind) }
    for (metre, songs) in [(Style.Metre.four, 24), (.three, 8), (.six, 4)] {
        let places = book.all.filter { book.metre($0) == metre }, each = max(1, places.count / songs)
        for (number, place) in places.enumerated() where number % each == 0 {
            // Every other song in 4/4 with held chords, a ballad without drums and swing, which are ticked; the others with three other ones.
            let tune = book.tunes[place.tune], alone = book.music(place).counted, isGentle = metre == .four && number / each % 2 == 1, sharps = number % 7 - 3
            let styles = Style.three(for: alone.time, ticked: isGentle ? gentle : Set(loud.shuffled().prefix(6).map(\.id)), firm: []), names = styles.map(\.kind.rawValue)
            if isGentle, Set(styles.map(\.id)) != gentle { fail("which three styles", "\(tune.title): \(names)") }
            guard let it = LeadExercise(tune, alone.rounds(styles.map(\.isSwung)), .named, sharps: sharps, tempo: 100), let piece = try? it.sheet.engraved(engraver, flows: true).piece else { fail("no three styles", tune.title); continue }
            let whole = it.sheet.bars[0].time!.ticks, round = (alone.bars.count + 2) * whole
            if it.sheet.bars.count != styles.count * (alone.bars.count + 2) || it.sheet.bars.indices.contains(where: { it.sheet.excess($0) != 0 }) { fail("three rounds", "\(tune.title): \(it.sheet.bars.count) bars") }
            // Each round in the style that is named; then in the one after it.
            for shift in 0...(isGentle || styles.count < 2 ? 0 : 1) {
                var tapping = Passage.Tapping(share: 100)
                (tapping.unders, tapping.tensions, tapping.secret) = (it.unders, it.tensions, Set(piece.notes.indices.filter { it.isChord(staff: piece.notes[$0].staff, start: piece.notes[$0].start, key: piece.notes[$0].key) }))
                for (place, style) in styles.enumerated() { tapping.feels.append(.init(from: place * round + 2 * whole, to: (place + 1) * round, kind: style.kind, metre: metre)) }
                let passage = Passage(piece, settings, tempo: 100, hand: 1, extract: ("check", "", 0), tapping: tapping)
                passage.schedule(start: 100, tick: passage.pace)
                var presses: [Press] = []
                for place in styles.indices {
                    let style = styles[(place + shift) % styles.count], all = Style.rhythms(style.kind, in: metre), rhythm = all.first { $0.style.id == style.id } ?? all.first { $0.style.isSwung == style.isSwung } ?? all[0], begin = place * round + 2 * whole
                    for bar in 0..<alone.bars.count {
                        let from = begin + bar * whole
                        func due(_ tick: Int) -> Under? { it.unders.last { $0.from <= tick } }
                        @MainActor func on(_ tick: Int) -> Double { passage.start + passage.sounds(tick) * passage.tick }
                        for own in Style.strokes(rhythm.right, bar: bar) { if let under = due(from + 120 * own.at) { for key in under.others { presses.append(Press(key: 60 + key % 12, on: on(from + 120 * own.at), off: on(from + 120 * (own.at + own.length)) - 0.02)) } } }
                        for own in Style.strokes(rhythm.left, bar: bar) { if let under = due(from + 120 * own.at) { presses.append(Press(key: 36 + under.bass, on: on(from + 120 * own.at), off: on(from + 120 * (own.at + own.length)) - 0.02)) } }
                    }
                }
                perform(passage, presses.sorted { ($0.on, $0.key) < ($1.on, $1.key) })
                passage.score(at: passage.end + 1); passage.judge()
                judgedSongs += 1
                let own = passage.score, share = own.points / Double(max(1, own.count))
                if number / each < 3 { print("  “\(tune.title)” \(shift == 0 ? "in" : "in another than") \(names): \(percent(share)) %, \(passage.extras.count) other keys; \(passage.feeling ?? "nothing said")") }
                if shift == 0, passage.felt.contains(where: { !$0.isRight }) { fail("a named style that is not heard", "\(tune.title): \(passage.feeling ?? "")") }
                if shift == 0, share < 0.85 { fail("a song in its styles", "\(tune.title): \(percent(share)) %") }
                if shift == 1, passage.felt.contains(where: \.isRight) { fail("another style is right", "\(tune.title): \(passage.feeling ?? "")") }
                if shift == 1, share >= 0.8 { fail("another style is good enough", "\(tune.title): \(percent(share)) %") }
            }
        }
    }
    print("\(judgedSongs) songs in three styles")

    // MARK: A whole song in one's own styles, as the app judges it
    var chosenSongs = 0
    let some = book.songs.filter { Style.Metre(book.music($0).time) == .four && book.music($0).turns.count == 2 && book.music($0).bars.count <= 36 }
    for (number, place) in some.enumerated() where number % max(1, some.count / 10) == 0 {
        let tune = book.tunes[place.tune], alone = book.music(place), kinds = Array(marked.filter { $0 != .ballad && $0 != .pop && !Style.rhythms($0)[0].style.isSwung }.shuffled().prefix(3))
        guard let it = LeadExercise(tune, alone, .choice, sharps: 0, tempo: 100, swings: false), let piece = try? it.sheet.engraved(engraver, flows: true).piece else { fail("no song for one's own style", tune.title); continue }
        let whole = it.sheet.bars[0].time!.ticks, edges = ([0] + alone.turns + [alone.bars.count]).map { $0 * whole }
        // Back in the first style; the same one all the time; a third one at the end.
        for (name, plays, right) in [("back", [0, 1, 0], [true, true, true]), ("one style", [0, 0, 0], [true, false, true]), ("a third one", [0, 1, 2], [true, true, false])] {
            var tapping = Passage.Tapping(share: 100)
            (tapping.unders, tapping.tensions, tapping.secret) = (it.unders, it.tensions, Set(piece.notes.indices.filter { it.isChord(staff: piece.notes[$0].staff, start: piece.notes[$0].start, key: piece.notes[$0].key) }))
            tapping.feels = zip(edges, edges.dropFirst()).enumerated().map { .init(from: $1.0, to: $1.1, isOther: $0 % 2 == 1) }
            let passage = Passage(piece, settings, tempo: 100, hand: 1, extract: ("check", "", 0), tapping: tapping)
            passage.schedule(start: 100, tick: passage.pace)
            var presses: [Press] = []
            for bar in 0..<alone.bars.count {
                let from = bar * whole, part = edges.lastIndex { $0 <= from }!, rhythm = Style.rhythms(kinds[plays[part]])[0]
                func due(_ tick: Int) -> Under? { it.unders.last { $0.from <= tick } }
                @MainActor func on(_ tick: Int) -> Double { passage.start + passage.sounds(tick) * passage.tick }
                for own in Style.strokes(rhythm.right, bar: bar) { if let under = due(from + 120 * own.at) { for key in under.others { presses.append(Press(key: 60 + key % 12, on: on(from + 120 * own.at), off: on(from + 120 * (own.at + own.length)) - 0.02)) } } }
                for own in Style.strokes(rhythm.left, bar: bar) { if let under = due(from + 120 * own.at) { presses.append(Press(key: 36 + under.bass, on: on(from + 120 * own.at), off: on(from + 120 * (own.at + own.length)) - 0.02)) } }
            }
            perform(passage, presses.sorted { ($0.on, $0.key) < ($1.on, $1.key) })
            passage.score(at: passage.end + 1); passage.judge()
            chosenSongs += 1
            if number == 0 { print("  “\(tune.title)”, \(name): \(passage.feeling ?? "nothing said")") }
            if passage.felt.map(\.isRight) != right { fail("one's own styles, \(name)", "\(tune.title) \(kinds.map(\.rawValue)): \(passage.feeling ?? "")") }
        }
    }
    print("\(chosenSongs) songs in one's own styles")
}
print(bad.isEmpty ? "all checks passed" : "bad: \(bad.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
exit(bad.isEmpty ? 0 : 1)
