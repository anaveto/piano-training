// Checks the figures of Scales and exercises and the octave lines of all music: where each pattern lies, the leaps, how far notes stand from the staff, and pictures.
//   check-figures ranges | leaps | lines [every] | exercises | draw FOLDER     beside a folder `data` and Bravura.otf, see Engraver.swift, and the *.scores
// Built with the files of check-course, and SheetNotation.
import AppKit
import os

let log = Logger(OSLog.disabled)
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
func ledgers(_ piece: Piece) -> [Int] {
    piece.lines.flatMap { line in
        line.glyphs.filter { $0.note >= 0 && (0xE0A2...0xE0A4).contains($0.code) }.map { head in
            let top = line.staves[piece.notes[head.note].staff], space = Engraver.space
            return max(0, top - head.y, head.y - top - 4 * space) / space
        }
    }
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
    for skill in Skill.all { for key in 0..<15 { add(skill.id) { try Rhythm.exercise(skill, with: [], in: skill.metres, bars: 4, .right, on: .scale, key: MusicKey(rawValue: key), tempo: 60).sheet.engraved(engraver, flows: true).piece } } }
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
    try technique("M:run", 6, "arpeggio-widest", speed: 480)
    try technique("major:run", 4, "scale-widest", speed: 480)
    try technique("major:leap.1-1.48.a", 5, "leap-four-octaves-B-flat")
    try technique("major:octaves", 0, "octaves-left-lowest", speed: 480)
    let rhythm = Rhythm.exercise(Skill.all[8], with: [], in: Skill.all[8].metres, bars: 4, .right, on: .scale, key: MusicKey(rawValue: 7), tempo: 60)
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
    case "lines": lines(arguments.count > 2 ? Int(arguments[2])! : 97)
    default: try! pictures(arguments[2])
    }
}
exit(failed == 0 ? 0 : 1)
