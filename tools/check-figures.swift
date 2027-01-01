// Checks the figures of Scales and exercises and the octave lines of all music: where each pattern lies, the leaps, how far notes stand from the staff, and pictures.
//   tools/session/build.sh OUT tools/check-figures.swift -O
//   check-figures ranges | leaps | places PART PARTS | same | leads [every] | lines [every] | exercises | draw FOLDER     beside a folder `data` and Bravura.otf, see Engraver.swift, and the *.scores
import AppKit

var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func say(_ right: Bool, _ what: String) { if !right { failed += 1 }; print(right ? "ok  " : "BAD ", what) }
func name(_ key: Int) -> String { ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"][key % 12] + "\(key / 12 - 1)" }

/// Lowest and highest key of each hand over all keys, at 60 and at the fastest tempo.
@MainActor func ranges() {
    print("| Pattern | Speed | Octaves | Right hand | Left hand | Middle, right | Middle, left |\n|---|---|---|---|---|---|---|")
    var seen: Set<String> = []
    for item in Technique().items {
        let group = item.split(separator: ":").prefix(2).joined(separator: ":"), form = Drill(group)!.form
        // One material of each kind; the others lie on the same keys.
        guard ["major", "harmonic", "M", "7", "cadence", "twoFive", "blues", "chromatic"].contains(where: { group.hasPrefix($0 + ":") }), seen.insert(group).inserted else { continue }
        if form == .pattern, !["p13", "h1", "h20"].contains(where: { group.hasSuffix(":" + $0) }) { continue }
        if group.hasPrefix("harmonic"), form == .reach { continue }
        for speed in [60.0, 480] {
            let drill = Drill(group, speed: speed, hand: nil, variation: nil)
            let all = drill.keys.map { drill.hands(in: $0) }
            func range(_ staff: Int) -> (String, String) {
                let keys = all.flatMap { $0[staff].joined().map(\.key) }
                guard let low = keys.min(), let high = keys.max() else { return ("", "") }
                return ("\(name(low)) to \(name(high))", name((low + high) / 2))
            }
            print("| \(group) | \(Int(speed)) | \(drill.range) | \(range(0).0) | \(range(1).0) | \(range(0).1) | \(range(1).1) |")
        }
    }
}

/// Two positions, back and forth, the same each time, on notes of the key and on the keyboard; every degree of the key begins a passage.
@MainActor func leaps() {
    for leap in Leap.ready {
        var bad: [String] = [], number = 0, widest = 0, lows = [127, 127], highs = [0, 0]
        for material in ["major", "harmonic"] { for key in 0..<15 { for hands in 0...2 {
            var starts: [Set<Int>] = [[], []], different: Set<[[[Drill.Tone]]]> = []
            for seed in 0..<leap.passages {
                var drill = Drill("\(material):\(leap.id)")!
                (drill.hands, drill.figure, drill.seed) = (hands, 1, seed)
                let key = MusicKey(rawValue: key), lines = drill.hands(in: key), key12 = key.sharps, scale = Set((0..<7).map { drill.tone($0, key12, base: 4).key % 12 }), inTurn = hands == 2 && leap.isApart
                number += 1
                different.insert(lines)
                if lines != drill.hands(in: key) { bad.append("the same number, other leaps") }
                drill.seed = seed + 3 * leap.passages
                if lines != drill.hands(in: key) { bad.append("the numbers do not go round") }
                for staff in 0...1 where hands == 2 || hands == staff {
                    let own = lines[staff].filter { !$0.isEmpty }, size = leap.kind == .mixed ? 4 : 2
                    if own.count != (leap.kind.isFind ? 8 : 16) / (inTurn ? 2 : 1) || lines[staff].count != 16 { bad.append("\(own.count) of \(lines[staff].count)"); continue }
                    if own.indices.contains(where: { own[$0] != own[$0 % size] }) || own[0] == own[1] { bad.append("not back and forth") }
                    if leap.kind == .mixed {
                        let far = own.enumerated().filter { $0.offset % 2 == 0 }.map { $0.element[0].key }, from = staff == 0 ? own[1][0].key : own[1].last!.key, ways = far.map { staff == 0 ? $0 - from : from - $0 }
                        if ways[0] > leap.reach || ways[1] <= 0 || ways[1] >= ways[0] { bad.append("\(key.name) mixed \(ways.prefix(2))") }
                    }
                    if leap.kind != .mixed, own[0].count != leap.kind.ends[0] || own[1].count != leap.kind.ends.last! { bad.append("sizes") }
                    let keys = own.map { $0.map(\.key) }, all = keys.joined(), home = keys[leap.kind == .mixed ? 1 : 0], away = keys[leap.kind == .mixed ? 0 : 1]
                    if !all.allSatisfy({ (21...108).contains($0) && scale.contains($0 % 12) }) { bad.append("\(key.name) \(keys.prefix(4))") }
                    if keys.contains(where: { $0 != $0.sorted() || $0.last! - $0[0] > 12 }) { bad.append("no hand takes \(keys.prefix(4))") }
                    let inner = staff == 0 ? home[0] : home.last!, outer = staff == 0 ? away[0] : away.last!, way = staff == 0 ? outer - inner : inner - outer
                    if way <= 0 || !leap.kind.isFind && leap.kind != .mixed && (abs(way - leap.reach) > 1 || way > leap.reach && scale.contains((inner + (staff == 0 ? 1 : -1) * (2 * leap.reach - way)) % 12)) { bad.append("\(key.name) \(keys.prefix(2)): \(way)") }
                    if !(36...84).contains(inner) { bad.append("\(key.name) begins at \(name(inner))") }
                    widest = max(widest, way)
                    (lows[staff], highs[staff]) = (min(lows[staff], all.min()!), max(highs[staff], all.max()!))
                    starts[staff].insert(inner % 12)
                }
                for (right, left) in zip(lines[0], lines[1]) where !right.isEmpty && !left.isEmpty { if right[0].key <= left.last!.key { bad.append("crossed") } }
            }
            for staff in 0...1 where hands == 2 || hands == staff { if starts[staff].count != 7 { bad.append("begins on \(starts[staff].count) degrees") } }
            if different.count != leap.passages { bad.append("\(different.count) different of \(leap.passages)") }
        } } }
        say(bad.isEmpty, "\(leap.id) \(leap.name): \(number) passages, right \(name(lows[0])) to \(name(highs[0])), left \(name(lows[1])) to \(name(highs[1])), at most \(widest) half steps \(bad.count) \(Array(Set(bad)).prefix(4))")
    }
}

/// How many ledger lines each note has as it is drawn, by its glyph.
func ledgers(_ piece: Piece) -> [Int] { piece.drawn.compactMap { $0.map { abs($0.ledgers) } } }

/// Every leap in every key from every degree as it is drawn: no note beyond the third ledger line, each position in one way each time, and the hand of each note known.
@MainActor func places(_ part: Int, _ parts: Int) {
    let engraver = Library().engraver!
    let all = Leap.Kind.allCases.flatMap { kind in (kind.isFind ? [0] : Leap.reaches).flatMap { [Leap(kind, $0, isApart: true), Leap(kind, $0)] } }.filter { $0.isApart || $0.fitsBoth }
    var number = 0, notes = 0, across = 0, over: [Int: Int] = [:], none: Set<String> = [], bad: [String: Int] = [:]
    for leap in all { for material in ["major", "harmonic"] { for key in 0..<15 { for seed in 0..<leap.passages { for figure in key == 7 && seed == 0 ? [1, 2] : [1] {
        number += 1
        if number % parts != part { continue }
        var drill = Drill("\(material):\(leap.id)")!
        (drill.hands, drill.figure, drill.seed) = (2, figure, seed)
        let key = MusicKey(rawValue: key), lines = drill.hands(in: key)
        if lines.contains(where: { $0.allSatisfy(\.isEmpty) }) { none.insert(leap.id); continue }
        do {
            let piece = try drill.piece(in: key, engraver), drawn = piece.drawn, sounding = piece.notes.indices.filter { piece.notes[$0].key > 0 }
            for hand in 0...1 where sounding.filter({ piece.notes[$0].staff == hand }).map({ piece.notes[$0].key }).sorted() != lines[hand].joined().map(\.key).sorted() { bad["\(leap.id) hand \(hand)", default: 0] += 1 }
            let steps = Dictionary(lines.joined().joined().map { ($0.key, $0.step) }) { a, _ in a }
            var tops: [Int: Int] = [:], ways: [[Int]: Set<[Int]>] = [:]
            for line in piece.lines { for head in line.glyphs where head.note >= 0 && (0xE0A0...0xE0A4).contains(head.code) { tops[head.note] = head.y - line.staves[piece.notes[head.note].place] } }
            let moments = Dictionary(grouping: sounding) { [piece.notes[$0].staff, piece.notes[$0].start] }
            for (moment, own) in moments {
                let position = [moment[0]] + (leap.kind == .mixed ? [own.count] : own.map { piece.notes[$0].key }.sorted())
                for note in own {
                    guard let y = tops[note], let place = drawn[note] else { bad["\(leap.id) no head", default: 0] += 1; continue }
                    notes += 1; over[abs(place.ledgers), default: 0] += 1
                    if place.staff != moment[0] { across += 1 }
                    if abs(place.ledgers) > 3 { bad["\(leap.id) \(key.name) from \(seed): \(place.ledgers) ledger lines", default: 0] += 1 }
                    ways[position, default: []].insert([place.staff, steps[piece.notes[note].key]! - (place.staff == 0 ? 38 : 26) + y / 90])
                }
            }
            if ways.values.contains(where: { $0.count > 1 }) { bad["\(leap.id) \(key.name) from \(seed): one position in two ways", default: 0] += 1 }
        } catch { bad["\(leap.id) figure \(figure) \(error)", default: 0] += 1 }
    } } } } }
    print("part \(part): \(number) passages of all parts, \(notes) notes, ledger lines \(over.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }), on the other hand's staff \(across); no room on the keyboard: \(none.sorted())")
    say(bad.isEmpty, "leaps as drawn \(bad.values.reduce(0, +)) \(bad.sorted { $0.key < $1.key }.prefix(8))")
    let c = MusicKey(rawValue: 7)
    func ledger(_ key: Int, _ hand: Int, _ drawn: [(staff: Int, ledgers: Int)?]) -> [String] { Ability.reading([(0, key, hand)], in: c, drawn: drawn)[0].filter { $0.hasPrefix("r.ledger") }.sorted() }
    say(ledger(91, 0, []) == ["r.ledger.0.up"] && ledger(91, 0, [(0, 0)]) == [] && ledger(72, 1, [(0, 0)]) == [] && ledger(60, 0, [(0, -1)]) == [] && ledger(57, 0, [(0, -2)]) == ["r.ledger.0.down"], "the skill of ledger lines goes by the place as drawn")
}

/// The same exercise, key and number: the same notes. The sum at the end is the same in each run of the program.
@MainActor func same() {
    var bad: [String] = [], sum: UInt64 = 14_695_981_039_346_656_037, count = 0
    func add(_ keys: [Int]) { for key in keys { sum = (sum ^ UInt64(key + 1)) &* 1_099_511_628_211 } }
    for group in Set(Technique().items.map { $0.split(separator: ":").prefix(2).joined(separator: ":") }).sorted() {
        for variation in [nil, "start", "repeats", "touches"] {
            if variation == "start", Drill(group)!.source.steps.count < 2 { continue }
            var different: Set<String> = []
            for seed in 0..<12 {
                func made() -> Drill { var own = Drill(group, speed: 200, hand: nil, variation: variation); own.seed = seed; return own }
                let one = made(), notes = one.hands(in: one.keys[0])
                count += 1
                if one != made() || notes != made().hands(in: one.keys[0]) { bad.append("\(group) \(variation ?? "")") }
                different.insert("\(one.start) \(one.repeats) \(one.touch)")
                add(notes.joined().joined().map(\.key) + [one.start, one.repeats, one.touch == .legato ? 1 : 0])
            }
            if let variation, different.count != ["start": min(12, Drill(group)!.source.steps.count - 1), "repeats": 3, "touches": 2][variation]! { bad.append("\(group) \(variation): \(different.count) different") }
        }
    }
    say(bad.isEmpty, "\(count) exercises of Technique by their number \(bad.prefix(5))")
    bad = []; count = 0
    for skill in Skill.all {
        var different: Set<[Int]> = []
        for seed in 0..<40 {
            func made() -> RhythmExercise { Rhythm.exercise(skill, with: Skill.all, in: Array(Set(Skill.all.flatMap(\.metres))), bars: 4, .both, on: .scale, key: MusicKey(rawValue: 7), tempo: 60, seed: seed) }
            let one = made(), other = made(), notes = one.sheet.bars.flatMap { $0.voices.flatMap { $0.events.flatMap { event in [Int(event.length.ticks)] + event.pitches.map(\.key) } } } + one.bends.map { Int(1000 * $0.to) }
            count += 1
            if one.sheet.bars != other.sheet.bars || "\(one.bends)" != "\(other.bends)" { bad.append(skill.id) }
            different.insert(notes); add(notes)
        }
        if skill.bars.isEmpty, different.count < 5 { bad.append("\(skill.id): \(different.count) different of 40") }
    }
    say(bad.isEmpty, "\(count) rhythms by their number \(bad.prefix(5)); sum \(sum)")
}

/// Lead sheets in all keys and ways: how many notes stand beyond the third ledger line.
@MainActor func leads(_ every: Int) {
    let engraver = Library().engraver!, book = LeadBook([Bundle.main.bundleURL.appending(path: "Standards.leads"), Bundle.main.bundleURL.appending(path: "OpenEWLD.leads")])
    var count = 0, over: [Int: Int] = [:], sheets = 0, unfit = 0
    for index in stride(from: 0, to: book.all.count, by: every) { for way in LeadWay.allCases { for sharps in [-5, 0, 6] {
        guard let own = LeadExercise(book.tunes[book.all[index].tune], book.all[index].extract!, way, sharps: sharps, tempo: 80) else { continue }
        guard let piece = try? own.sheet.engraved(engraver, flows: true).piece else { unfit += 1; continue }
        sheets += 1
        for lines in ledgers(piece) { count += 1; if lines > 3 { over[lines, default: 0] += 1 } }
    } } }
    say(unfit == 0 && sheets > 0, "\(sheets) lead sheets, \(count) notes, beyond the third ledger line \(over.sorted { $0.key < $1.key }), not drawn \(unfit)")
}

@MainActor func lines(_ every: Int) {
    let library = Library()
    var far = 0, count = 0, over: [Int: Int] = [:], unfit: [String: Int] = [:], extracts = 0
    for index in stride(from: 0, to: library.extracts.count, by: every) where library.extracts[index].layout.rawValue == 0 {
        for sharps in [-5, 0, 6] {
            do {
                let own = ledgers(try library.piece(index, in: MusicKey(rawValue: sharps + 7)))
                extracts += 1; count += own.count; far += own.filter { $0 > 3 }.count
                for lines in own where lines > 3 { over[lines, default: 0] += 1 }
            } catch { unfit["\(error)", default: 0] += 1 }
        }
    }
    print("\(extracts) extracts, \(count) notes, \(far) beyond the third ledger line: \(over.sorted { $0.key < $1.key }); not drawn: \(unfit)")
}

/// The exercises of Technique in all keys, slow and at their goal, and all progressions: how many notes stand beyond the third ledger line, and in which patterns.
@MainActor func exercises() {
    let engraver = Library().engraver!
    var count = 0, far = 0, most: [String: Int] = [:], unfit: [String: Int] = [:]
    func add(_ name: String, _ piece: () throws -> Piece) {
        do {
            let own = ledgers(try piece()), beyond = own.filter { $0 > 3 }.count
            (count, far) = (count + own.count, far + beyond)
            if beyond > 0 { most[name] = max(most[name] ?? 0, own.max()!) }
        } catch { unfit["\(name) \(error)", default: 0] += 1 }
    }
    func told(_ what: String) {
        print("\(what): \(count) notes, \(far) beyond the third ledger line; most: \(most.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
        say(unfit.isEmpty, "\(what): all drawn \(unfit.sorted { $0.key < $1.key }.prefix(6))")
        (count, far, most, unfit) = (0, 0, [:], [:])
    }
    for group in Set(Technique().items.map { $0.split(separator: ":").prefix(2).joined(separator: ":") }).sorted() where ["major", "M", "7", "cadence"].contains(String(group.split(separator: ":")[0])) {
        for speed in [60.0, 480] { let drill = Drill(group, speed: speed, hand: nil, variation: nil); for key in drill.keys { add(group) { try drill.fitted(in: key).piece(in: key, engraver) } } }
    }
    told("Technique")
    for progression in Progression.all { for voicing in Voicing.allCases where voicing.suits(progression) { for key in progression.keys {
        if let own = HarmonyExercise(progression, voicing, in: key, tempo: 60, start: 0) { add("\(voicing)") { try own.sheet.engraved(engraver, flows: true).piece } }
    } } }
    told("Progressions")
    for skill in Skill.all { for key in 0..<15 { add(skill.id) { try Rhythm.exercise(skill, with: [], in: skill.metres, bars: 4, .right, on: .scale, key: MusicKey(rawValue: key), tempo: 60, seed: key).sheet.engraved(engraver, flows: true).piece } } }
    told("Rhythm")
}

@MainActor func draw(_ piece: Piece, _ title: String, to folder: String) {
    let font = CTFontCreateWithGraphicsFont(CGFont(CGDataProvider(url: Bundle.main.url(forResource: "Bravura", withExtension: "otf")! as CFURL)!)!, CGFloat(4 * Engraver.space), nil, nil)
    let scale = 0.055, gap = 700, width = Int(Double(piece.lines.map { $0.columns.last!.x }.max()! + 1500) * scale), height = Int(Double(piece.lines.map { $0.height + gap }.reduce(0, +)) * scale)
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(.white); context.fill(CGRect(x: 0, y: 0, width: width, height: height)); context.setFillColor(.black)
    context.scaleBy(x: scale, y: scale)
    var top = Double(height) / scale - Double(gap) / 2
    for line in piece.lines {
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x + 200, y: top - y) }
        for glyph in line.glyphs {
            var characters = Array(String(UnicodeScalar(glyph.code)!).utf16), glyphs = [CGGlyph](repeating: 0, count: characters.count)
            CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count)
            var place = at(Double(glyph.x), Double(glyph.y))
            CTFontDrawGlyphs(font, &glyphs, &place, 1, context)
        }
        for stroke in line.strokes { context.setLineWidth(CGFloat(stroke.width)); context.strokeLineSegments(between: [at(Double(stroke.x1), Double(stroke.y1)), at(Double(stroke.x2), Double(stroke.y2))]) }
        for shape in line.shapes where !shape.curved && shape.points.count > 2 { context.addLines(between: shape.points.map { at($0.x, $0.y) }); context.fillPath() }
        top -= Double(line.height + gap)
    }
    let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(folder)/\(title).png") as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(out, context.makeImage()!, nil)
    say(CGImageDestinationFinalize(out), "\(title): most ledger lines \(ledgers(piece).max() ?? 0)")
}

@MainActor func pictures(_ folder: String) throws {
    let library = Library(), engraver = library.engraver!
    func technique(_ group: String, _ key: Int, _ title: String, speed: Double? = nil, hands: Int = 2, seed: Int = 0) throws {
        var drill = speed.map { Drill(group, speed: $0, hand: nil, variation: nil) } ?? Drill(group)!
        if speed == nil { (drill.hands, drill.figure) = (hands, 1) }
        drill.seed = seed
        draw(try drill.piece(in: drill.keys[key], engraver), title, to: folder)
    }
    try technique("major:leap.1-1.12.t", 4, "leap-octave-both-E-flat")
    try technique("major:leap.1-1.4.t", 7, "leap-third")
    try technique("major:leap.1-1.16.t", 7, "leap-tenth")
    try technique("major:leap.1-1.24.t", 7, "leap-two-octaves")
    try technique("major:leap.1-1.48.a", 7, "leap-four-octaves")
    try technique("major:leap.4-4.24.a", 7, "leap-chords")
    try technique("major:leap.all.24.a", 9, "leap-mixed", seed: 1)
    try technique("major:leap.all.36.a", 7, "leap-mixed-three-octaves")
    // Of three octaves the key and the start with the most ledger lines.
    var hardest = (key: 0, seed: 0, lines: -1)
    for key in 0..<15 { for seed in 0..<7 {
        var drill = Drill("major:leap.1-1.36.a")!
        (drill.hands, drill.figure, drill.seed) = (2, 1, seed)
        let lines = ledgers(try drill.piece(in: drill.keys[key], engraver)).reduce(0, +)
        if lines > hardest.lines { hardest = (key, seed, lines) }
    } }
    try technique("major:leap.1-1.36.a", hardest.key, "leap-three-octaves", seed: hardest.seed)
    let book = LeadBook([Bundle.main.bundleURL.appending(path: "Standards.leads")])
    let sheets = stride(from: 0, to: book.all.count, by: 7).flatMap { index in [-5, 0, 6].compactMap { LeadExercise(book.tunes[book.all[index].tune], book.all[index].extract!, .block, sharps: $0, tempo: 80)?.sheet } }
    func top(_ sheet: Sheet) -> Int { sheet.bars.flatMap { $0.voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } }.max() ?? 0 }
    draw(try sheets.max { top($0) < top($1) }!.engraved(engraver, flows: true).piece, "lead-sheet-highest", to: folder)
    try technique("M:run", 6, "arpeggio-widest", speed: 480)
    try technique("major:run", 4, "scale-widest", speed: 480)
    try technique("major:leap.1-1.48.a", 5, "leap-four-octaves-B-flat")
    try technique("major:octaves", 0, "octaves-left-lowest", speed: 480)
    let ties = Skill.named["ties"]!, rhythm = Rhythm.exercise(ties, with: [], in: ties.metres, bars: 4, .right, on: .scale, key: MusicKey(rawValue: 7), tempo: 60, seed: 0)
    draw(try rhythm.sheet.engraved(engraver, flows: true).piece, "rhythm", to: folder)
    let progression = Progression.all[3], voicing = Voicing.allCases.first { $0.suits(progression) }!
    draw(try HarmonyExercise(progression, voicing, in: progression.keys[5], tempo: 60, start: 0)!.sheet.engraved(engraver, flows: true).piece, "progression", to: folder)
    // Of the extracts one whose notes go far, in the key that lies lowest and the one that lies highest.
    var best = (index: 0, high: 0)
    for index in stride(from: 0, to: library.extracts.count, by: 397) where library.extracts[index].layout.rawValue == 0 {
        let high = (try? library.music(index))?.root.every("note").compactMap { $0.attributes["key"].flatMap(Int.init) }.max() ?? 0
        if high > best.high, high < 98 { best = (index, high) }
    }
    let all = (0..<15).compactMap { key in (try? library.piece(best.index, in: MusicKey(rawValue: key))).map { ($0, $0.notes.map(\.key).max()!) } }
    draw(all.min { $0.1 < $1.1 }!.0, "extract-lowest", to: folder)
    draw(all.max { $0.1 < $1.1 }!.0, "extract-highest", to: folder)
}

MainActor.assumeIsolated {
    let arguments = CommandLine.arguments
    switch arguments[1] {
    case "ranges": ranges()
    case "leaps": leaps()
    case "exercises": exercises()
    case "places": let (part, parts) = CommandLine.part(2); places(part, parts)
    case "same": same()
    case "leads": leads(arguments.count > 2 ? CommandLine.count(2) : 7)
    case "lines": lines(arguments.count > 2 ? CommandLine.count(2) : 97)
    case "draw": try! pictures(CommandLine.folder(2).path)
    default: stop("there is no “\(arguments[1])”")
    }
}
exit(failed == 0 ? 0 : 1)
