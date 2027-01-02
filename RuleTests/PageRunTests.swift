import Foundation
import SwiftUI
import Testing

/// Exercises as sheets, notes as the trainings draw them, what is said of loudness and pedal, and the signs beside wrong notes: each for many made-up cases. Compared with what stands in RuleTests/Runs/ (RunTests.swift says how).
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct PageRunTests {
    init() throws {
        try MadeMusic.takesPlace()
        begin()
        Today.held = Date(timeIntervalSince1970: 1_793_966_400)
        // What it says of itself as it opens differs from one Mac to another.
        _ = Library.shared
        (Log.on, Log.lines) = (true, [])
    }

    /// The same numbers in each run.
    private struct Dice {
        var now: UInt64
        mutating func callAsFunction(_ most: Int) -> Int { now = now &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int((now >> 33) % UInt64(max(1, most))) }
        mutating func of<T>(_ all: [T]) -> T { all[self(all.count)] }
    }
    private func millimetre(_ value: CGFloat) -> String { thousandth((Double(value) * 20).rounded() / 20) }
    private func box(_ own: CGRect) -> String { own.isNull ? "none" : [own.minX, own.minY, own.width, own.height].map(millimetre).joined(separator: " ") }

    // MARK: Exercises

    /// Each form in some keys, with every touch and every way to be loud somewhere.
    @Test(arguments: Drill.Form.Group.allCases) func exercises(_ group: Drill.Form.Group) throws {
        var run = WholeRun(), dice = Dice(now: 7)
        for form in Drill.Form.allCases where form.group == group {
            let materials = form.isBass ? ["cadence", "twoFiveMinor", "blues"] : form == .run ? ["major", "harmonic", "chromatic", "M", "m"] : [.solid, .broken, .outer, .falling, .splitOuter, .splitLow, .splitHigh, .full, .locked, .open, .tremolo].contains(form) ? ["M", "7"] : ["major", "harmonic"]
            for (number, material) in materials.filter({ Material.named[$0] != nil }).enumerated() {
                for turn in 0..<3 {
                    var own = Drill(material: material, form: form)
                    own.octaves = turn + 1
                    own.figure = [2, 4, 3][turn]
                    own.hands = turn == 2 ? number % 2 : 2
                    own.touch = Drill.Touch.allCases[(number + turn + form.rawValue.count) % Drill.Touch.allCases.count]
                    own.leftTouch = turn == 1 ? dice.of(Drill.Touch.allCases) : nil
                    own.accent = [0, 3, 4][turn]
                    own.lengths = turn == 1 ? dice.of(Drill.Lengths.allCases) : .even
                    own.loudness = Drill.Loudness.allCases[(number + 3 * turn + form.rawValue.count) % Drill.Loudness.allCases.count]
                    own.motion = form == .run && turn > 0 ? dice.of(Drill.Motion.allCases) : .octave
                    own.seed = turn
                    let key = own.keys[[7, 1, 12][turn]]
                    var drill = own.fitted(in: key)
                    if turn == 2, drill.canBeCut { drill.cut = drill.around([0, 9, 40][number % 3], in: key) }
                    run.attempt("\(form.rawValue) \(material) \(turn)") { run in
                        let sheet = drill.sheet(in: key)
                        run.say("\(form.rawValue), \(material), \(key.name), \(own.octaves) octaves, touch \(own.touch.rawValue), \(own.lengths.rawValue), \(own.loudness.rawValue)\n" + sheet.inFull.joined(separator: "\n"))
                        for fingers in turn == 0 || form == .reach ? Technique.Fingers.allCases : [.all] {
                            let piece = try drill.piece(in: key, theEngraver, fingers: fingers)
                            run.say("\(fingers.rawValue): \(piece.lines.map { "\($0.start)-\($0.end) \($0.height) \($0.staves) \($0.glyphs.filter { $0.code >= 0xED10 && $0.code < 0xED16 }.map { "\($0.code - 0xED10) at \($0.x / 20) \($0.y / 20)" }.joined(separator: ", "))" }.joined(separator: " | ")), notes \(digest(piece.notes.map(\.inFull)))")
                        }
                    }
                }
            }
        }
        try run.compare("page exercises, \(group.rawValue.replacingOccurrences(of: ",", with: ""))")
    }

    // MARK: Notes as they are drawn

    private func told(_ own: StaffLayout) -> String {
        "\(millimetre(own.width)) x \(millimetre(own.height)), lines \(box(own.lines.boundingRect)), signs \(box(own.glyphs.boundingRect)), notes \(own.notes.map { "\($0.moment).\($0.number) \(box($0.path.boundingRect))" }.joined(separator: ", ")), heads \(own.heads.map { $0.map(box) })"
    }

    @Test func notesAsTheyAreDrawn() throws {
        var run = WholeRun(), dice = Dice(now: 3)
        func row(_ keys: [[Int]]) -> [[Written]] { keys.map { $0.map { Written(key: $0) } } }
        var all: [(String, [[Written]])] = [
            ("nothing", []), ("one moment without a note", [[]]), ("middle C", row([[60]])), ("a low one", row([[40]])), ("the lowest", row([[21]])), ("the highest", row([[108]])), ("both ends", row([[21, 108]])), ("neighbours", row([[60, 62, 64, 65]])), ("signs beside each other", [[Written(step: 30, alter: 1), Written(step: 31, alter: -1), Written(step: 32, alter: 2), Written(step: 33, alter: -2), Written(step: 35, alter: 0)]]),
            ("over two staves", row([[48, 52, 55, 60, 64, 67]])), ("a scale", row((60...72).map { [$0] })), ("far up and back", row([[72], [96], [98], [84], [108], [60]])), ("far down and back", row([[48], [30], [28], [24], [60]])), ("far apart", row([[24, 100], [26, 96], [50, 70]])), ("one letter twice", [[Written(step: 28, alter: 0), Written(step: 28, alter: 1)]]), ("keys beyond the piano", row([[2, 120]]))]
        for number in 0..<12 { all.append(("made \(number)", (0..<(1 + dice(6))).map { _ in (0..<(1 + dice(5))).map { _ in 28 + dice(70) }.reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }.sorted().map { Written(key: $0) } })) }
        let rooms: [(String, StaffLayout.Room?)] = [("", nil), ("with room", .init(steps: 25...40, count: 4)), ("with room for chords", .init(steps: 20...36, count: 2, chords: true)), ("with room for all", .all)]
        for (name, moments) in all {
            for (index, room) in rooms.enumerated() {
                run.say("\(name) \(room.0): " + told(StaffLayout(moments: moments, room: room.1, signature: index == 1 ? 3 : index == 2 ? -4 : 0)))
            }
            for clef in Clef.allCases { run.say("\(name) in \(clef.rawValue): " + told(StaffLayout(moments: moments, signature: dice(15) - 7, clef: clef))) }
            for (wide, high, size) in [(300.0, 200.0, 1.0), (1000, 700, 1), (120, 600, 1), (400, 90, 0.5), (0, 0, 1)] {
                let own = NotationView(moments: moments, size: size).placed(in: CGSize(width: wide, height: high))
                run.say("\(name) in \(Int(wide)) x \(Int(high)): scale \(thousandth(own.scale)) at \(millimetre(own.origin.x)) \(millimetre(own.origin.y)), " + digest([told(own.layout)]) + " \(millimetre(own.layout.width)) x \(millimetre(own.layout.height))")
            }
        }
        for sharps in -7...7 { for clef in Clef.allCases { run.say("\(sharps) in \(clef.rawValue): " + told(StaffLayout(moments: row([[60]]), signature: sharps, clef: clef))) } }
        try run.compare("page notes as they are drawn")
    }

    // MARK: Loudness and pedal

    private func told(_ own: Expression.Result) -> String { "\(own.right) of \(own.count), \"\(own.text)\"" + own.missed.map { "; \($0.kind) at \($0.tick) \($0.staff.map(String.init) ?? "both") \($0.text)" }.joined() }

    @Test func loudnessAndPedal() throws {
        var run = WholeRun(), dice = Dice(now: 11)
        typealias Sign = Piece.Sign
        func signs(_ count: Int) -> [Sign] {
            var out: [Sign] = []
            for _ in 0..<count {
                let start = 240 * dice(32), kind: Sign.Kind = dice(3) == 0 ? .louder : dice(3) == 0 ? .softer : .level(Double(dice(15)) / 2)
                out.append(Sign(kind: kind, staff: dice(2), start: start, end: kind == .louder || kind == .softer ? start + 240 * dice(9) : start))
            }
            return out.sorted { $0.start < $1.start }
        }
        for level in stride(from: -1.0, through: 8, by: 0.5) { run.say("level \(level): \(thousandth(Expression.velocity(level))), velocity \(Int(level * 16)): \(thousandth(Expression.level(level * 16)))") }
        for number in 0..<80 {
            let own = number == 0 ? [] : signs(1 + dice(6)), ticks = 7680, asked = Expression.asked(own, ticks: ticks), touch = Double(dice(21) - 10), way = dice(4)
            var strokes: [Expression.Stroke] = []
            for place in 0..<32 { for staff in 0...1 { for note in 0..<(1 + dice(3)) {
                let tick = place * 240, want: Double = asked(staff, tick) ?? 64
                let played: Double = switch way { case 0: want + touch; case 1: 64 + touch; case 2: want + Double(dice(30) - 15); default: Double(30 + dice(70)) }
                strokes.append(Expression.Stroke(tick: tick, key: (staff == 0 ? 60 : 36) + 4 * note, staff: staff, velocity: min(127, max(1, Int(played))), isAccented: dice(5) == 0))
            } } }
            run.say("signs " + own.map { "\($0.kind) \($0.staff) \($0.start)-\($0.end)" }.joined(separator: ", "))
            run.say("  stretches " + Expression.stretches(own, ticks).map { "\($0.start)-\($0.end) \(tenth($0.from))-\(tenth($0.to))" }.joined(separator: ", ") + "; asked " + stride(from: 0, to: ticks, by: 960).map { tick in (0...1).map { asked($0, tick).map(tenth) ?? "-" }.joined(separator: "/") }.joined(separator: " "))
            run.say("  way \(way), touch \(Expression.touch(own, strokes, ticks: ticks).map(tenth) ?? "none"), usual; \(told(Expression.dynamics(own, strokes, ticks: ticks, touch: touch))); strict \(told(Expression.dynamics(own, strokes, ticks: ticks, touch: 0, .init(level: 0.5, change: 0.6))))")
            run.say("  \(Expression.accents(strokes) ?? "no accents"); \(Expression.accents(strokes.filter { !$0.isAccented }) ?? "no accents"); melody \(told(Expression.melody(strokes, begins: [0] + Array(stride(from: [1920, 480][number % 2], to: ticks, by: 1920)), least: 4))); highest \(told(Expression.voice(strokes, top: true, bar: 1920, least: 3))); lowest \(told(Expression.voice(strokes, top: false, bar: 1920, least: 3)))")
        }
        typealias Stroke = Expression.Stroke
        func chords(_ keys: [(key: Int, staff: Int, velocity: Int)], accent: Int? = nil) -> [Stroke] { (0..<8).flatMap { place in keys.map { Stroke(tick: 480 * place, key: $0.key, staff: $0.staff, velocity: $0.velocity, isAccented: place == accent) } } }
        let plain: [(String, [Stroke])] = [("none", []), ("one", [Stroke(tick: 0, key: 60, staff: 0, velocity: 64)]), ("the melody loud", chords([(72, 0, 90), (64, 0, 60), (48, 1, 60), (43, 1, 60)])), ("all the same", chords([(72, 0, 60), (64, 0, 60)], accent: 4))]
        for (name, own) in plain {
            run.say("\(name): \(told(Expression.melody(own, begins: [0, 1920], least: 10))); \(told(Expression.voice(own, top: true, bar: 1920, least: 10))); \(told(Expression.voice(own, top: false, bar: 1920, least: 10))); \(Expression.accents(own) ?? "no accents"); \(told(Expression.dynamics([Sign(kind: .level(4), staff: 0, start: 0, end: 0)], own, ticks: 3840, touch: 0)))")
        }
        // The pedal: signs at each bar or beat, and a foot that is early, late, lazy or not there.
        for number in 0..<90 {
            let step = [480, 960, 1920][number % 3], second = [480.0, 960, 1600][dice(3)], off = [0.0, -0.04, -0.1, 0.1, 0.28, 0.4, 0.65, -0.5][number % 8], gap = [0.05, 0.2, 0.5, 0.8][dice(4)], misses = number % 5 == 4
            let own = stride(from: 0, through: 5760, by: step).flatMap { tick in tick == 0 ? [Sign(kind: .down, staff: 1, start: 0, end: 0)] : tick == 5760 ? [Sign(kind: .up, staff: 1, start: tick, end: tick)] : [Sign(kind: .up, staff: 1, start: tick, end: tick), Sign(kind: .down, staff: 1, start: tick, end: tick)] }
            var moves: [(tick: Double, down: Bool)] = number % 7 == 6 ? [] : [(-0.2 * second * Double(dice(3)) + 0.1 * second, true)], struck: [Int: Double] = [:]
            for tick in stride(from: step, through: 5760, by: step) {
                if dice(3) == 0 { struck[tick] = Double(tick) + Double(dice(200) - 100) / 1000 * second }
                if misses, dice(3) == 0 { continue }
                let up = Double(tick) + off * second + Double(dice(20)) / 1000 * second
                moves.append((up, false))
                if tick < 5760 { moves.append((up + gap * second, true)) }
            }
            var notes: [Piece.Note] = []
            for place in 0..<12 {
                notes.append(Piece.Note(key: [36, 43, 36, 41, 48, 31][(place / 2 + number) % 6], start: 480 * place, end: 480 * place + 480, staff: 1, voice: 5, touch: .plain))
                notes.append(Piece.Note(key: [60, 64, 67, 65][(place + number) % 4], start: 480 * place, end: 480 * place + 240, staff: 0, voice: 1, touch: .plain))
            }
            run.say("pedal \(number), each \(step), \(tenth(second)) a second, off \(off), gap \(gap): joined \(told(Expression.joins(own, moves, struck: struck, second: second))); by its signs \(told(Expression.pedal(own, moves, notes: notes, second: second))); without \(told(Expression.pedal([], moves, notes: notes, second: second)))")
        }
        try run.compare("page loudness and pedal")
    }

    // MARK: The signs beside wrong notes

    @Test func signsBesideNotes() throws {
        var run = WholeRun(), dice = Dice(now: 5)
        typealias Row = SightReader.Row
        let slips: [Passage.Slip] = [.early, .late, .even, .short, .long, .downLate, .upEarly, .upLate, .loud, .soft, .extra, .key("C", isSign: false), .key("C♯", isSign: false), .key("C♯", isSign: true), .key("F♮", isSign: true)]
        for slip in slips { run.say("\(slip): \(slip.width) \(slip.look)") }
        for number in 0..<160 {
            let isOne = number % 5 == 4, staves = isOne ? [60.0] : [60.0, 60 + Double(70 + dice(50))], page = CGRect(x: 1, y: -10, width: 500, height: (staves.last ?? 0) + 110)
            var obstacles: [CGRect] = []
            for _ in 0..<dice(50) { obstacles.append(CGRect(x: Double(dice(500)), y: Double(dice(Int(page.height))) - 10, width: Double(2 + dice(30)), height: Double(2 + dice(25)))) }
            if number % 9 == 8 { obstacles.append(CGRect(x: 100, y: -20, width: Double(40 + dice(200)), height: 500)) }
            var entries: [Row.Entry] = []
            for staff in staves.indices {
                var x = Double(5 + dice(30)), place = dice(3), last = [Passage.Slip.late]
                for _ in 0..<dice(12) {
                    if dice(3) == 0 { last = (0..<(1 + dice(3))).map { _ in dice.of(slips) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
                    entries.append(Row.Entry(slips: last, info: ["\(staff).\(place)"], mark: dice(4) == 0 ? .wrong : .off, staff: staff, left: x - 5, right: x + 5, place: dice(6) == 0 ? nil : place))
                    place += 1 + dice(5) / 3
                    x += Double(8 + dice(45))
                }
            }
            let high = [10.0, 13, 15][dice(3)], signs = Row.signs(entries, high: high, among: obstacles, staves: staves, staff: 28, in: page)
            run.say("line \(number), \(entries.count) notes, \(obstacles.count) things, \(high) high: " + signs.map { "\($0.slips.map { "\($0.slip) \(box($0.box))" }.joined(separator: " + ")) \($0.mark) \($0.staff)\($0.last.map { " to \(millimetre($0))" } ?? "") \($0.info.joined(separator: " "))\($0.more.map { " " + $0 } ?? "") \(box($0.whole))" }.joined(separator: "; "))
        }
        try run.compare("page signs beside notes")
    }

    /// A piece as a hand has played it with faults: the signs, what a tap opens, what a tap means while the player points out the mistakes, and how each key stands on the staff.
    @Test(arguments: ["over two staves", "one staff alone", "many lines"]) func aPageThatWasPlayed(_ name: String) throws {
        var run = WholeRun()
        let voices = ["over two staves": [(0, "C5+E5:4 D5:8 E5:8 F5:4 G5:4 | A5:2 r:4 B5:4 | C6:1 | G5:8 F5:8 E5:8 D5:8 C5:2"), (1, "C3:2 G3:2 | F3:4 A3:4 C4:2 | C3+G3:1 | G2:2 C3:2")], "one staff alone": [(0, "C5:4 D5:4 E5:4 F5:4 | G5:2 E5:2 | C5:1")], "many lines": [(0, Array(repeating: "C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8", count: 9).joined(separator: " | ")), (1, Array(repeating: "C3:1", count: 9).joined(separator: " | "))]][name]!
        let work = Work(id: ["over two staves": "aaaa0001", "one staff alone": "aaaa0002"][name] ?? "aaaa0003", sheet: sheet(voices), source: .hand)
        Pieces.shared.save(work)
        let own = Sitting(.passages, with: Settings(), .init(id: work.id, bars: 0..<work.sheet.bars.count, tempo: 60)), passage = own.reader.passages[0]
        var count = 0
        own.hand.change = { _, _, key, hit in
            count += 1
            return switch count % 9 {
            case 1: [Hit(key: key + 1, on: hit.on, off: hit.off)]
            case 3: [Hit(key: key, on: hit.on + 0.28, off: hit.off + 0.28)]
            case 4: [hit, Hit(key: key + 20, on: hit.on + 0.1, off: hit.on + 0.3)]
            case 6: []
            case 7: [Hit(key: key, on: hit.on - 0.2, off: hit.off - 0.3)]
            default: [hit]
            }
        }
        own.hand.go(Clock.now + 300) { own.reader.phase == .stopped }
        let scale = 0.05, rows = passage.piece.lines.enumerated().map { SightReader.Row(id: $0, passage: passage, line: $1, drawing: Drawing($1, of: passage.piece), edges: $1.edges) }, page = MusicRows(reader: own.reader)
        let told = Told(), names = rows.map { _ in UUID() }
        for (number, row) in rows.enumerated() {
            let wide = (row.drawing.heads.values.map(\.x).max() ?? 0) + 2000, width = scale * (Drawing.margin + wide), high = Double(row.line.height) * scale
            run.say("line \(number): " + row.reasons(scale).map { "\($0.slips) \($0.info) \($0.mark) \($0.staff) \(millimetre($0.left))-\(millimetre($0.right)) \($0.place.map(String.init) ?? "-")" }.joined(separator: "; "))
            run.say("  signs " + row.signs(scale, width).map { "\($0.slips.map(\.slip)) \(box($0.box))" }.joined(separator: "; ") + ", among \(row.obstacles(scale).count) \(digest(row.obstacles(scale).map(box)))")
            run.say("  heading \(page.hasHeading(row)), moved \(page.showsMoved(under: row)), count over \(page.countOff(over: row, in: rows) != nil), under \(page.countOff(under: row) != nil), wrong keys \(row.extras(colored: true).map { "\($0.key) at \(tenth($0.tick))" }) \(row.extras(colored: false).count)")
            run.say("  notes " + row.drawing.heads.keys.sorted().map { note in "\(note) \(row.look(of: note, colored: true).map { "\($0)" } ?? "none") \(row.look(of: note, colored: false).map { "\($0)" } ?? "none") \(row.middle(of: .init(note: note, tick: 0, staff: 0)).map { "\(tenth($0.x)) \(tenth($0.y))" } ?? "")" }.joined(separator: ", "))
            run.say("  keys " + [21, 40, 55, 60, 61, 79, 100, 108].map { key in (0...1).map { "\(key) \(row.placed(key, $0)) \(tenth(row.height(of: key, $0)))" }.joined(separator: " ") }.joined(separator: ", "))
            told.lines[names[number]] = (row, wide, CGRect(x: 50, y: 300 * Double(number), width: width, height: high))
            told.marked[names[number]] = told.lines[names[number]]
            for (x, y) in (0..<14).flatMap({ x in (0..<5).map { (50 + width * Double(x) / 13, 300 * Double(number) + high * (Double($0) / 3 - 0.16)) } }) {
                let point = CGPoint(x: x, y: y), before = told.open?.sign.box
                told.tap(point)
                let first = told.open.map { "\($0.sign.info)" } ?? "nothing"
                let place = told.place(point, among: [.init(note: nil, tick: 480, staff: 0)])
                run.say("  tap \(Int(x)) \(Int(y)): \(before == nil ? "" : "one was open, ")\(first); means \(place.map { "\($0.note.map(String.init) ?? "no note") \($0.tick) \($0.staff)" } ?? "nothing")")
            }
            if let open = told.open { told.move(open.line, .zero); run.say("  moved \(told.open?.frame == .zero)"); told.close() }
        }
        try run.compare("page \(name) that was played")
    }

    // MARK: What words mean

    /// A table of a few words, some in parts, each with its place by how frequent it is.
    private func table(_ words: [(String, UInt16, Float, [Int8])]) -> Data {
        var out = Data()
        func add<T>(_ value: T) { withUnsafeBytes(of: value) { out.append(contentsOf: $0) } }
        let sorted = words.sorted { Array($0.0.utf8).lexicographicallyPrecedes(Array($1.0.utf8)) }
        var text = Data(sorted.map { $0.0 + "\n" }.joined().utf8)
        while text.count % 4 != 0 { text.append(0) }
        add(UInt32(words.count)); add(UInt32(words[0].3.count)); add(UInt32(text.count))
        out.append(text)
        for own in sorted { add(own.1) }
        if words.count % 2 == 1 { add(UInt16(0)) }
        for own in sorted { add(own.2) }
        for own in sorted { for value in own.3 { add(value) } }
        return out
    }
    @Test func whatWordsMean() throws {
        var run = WholeRun()
        let data = table([("loud", 5, 1, [10, 0, 0]), ("soft", 9, 0.5, [0, 10, 0]), ("##er", 2, 0.1, [0, 0, 10]), ("lo", 30, 1, [1, 1, 0]), ("##ud", 31, 1, [2, 2, 2]), ("a", 1, 1, [0, 0, 0]), ("soften", 7, 2, [0, 9, 1]), ("b2", 8, 1, [5, 5, 5])])
        let own = try #require(Meaning(data))
        run.say("size \(own.size), words \(own.words.map { "\($0.0) \($0.1)" })")
        for word in ["loud", "louder", "soft", "softer", "soften", "softener", "lo", "loo", "a", "b2", "zoo", "", "er", "z", "ud", "lou"] { run.say("\"\(word)\": rank \(own.rank(word).map(String.init) ?? "none"), \(own.vector([word])?.map { thousandth(Double($0)) }.joined(separator: " ") ?? "nothing")") }
        for words in [["loud", "soft"], ["zoo", "loud"], [], ["a"]] { run.say("\(words): \(own.vector(words)?.map { thousandth(Double($0)) }.joined(separator: " ") ?? "nothing")") }
        for (name, bad) in [("empty", Data()), ("a head alone", data.prefix(12)), ("one byte more", data + [0]), ("one byte less", data.dropLast()), ("without the ends of its words", Data(data.map { $0 == 10 ? 11 : $0 }))] { run.say("\(name): \(Meaning(Data(bad)) == nil ? "none" : "a table")") }
        for text in ["", "one | tempo | faster | slower\none | volume | louder\n\ntwo | x\n three | y | z ", "a|b|c"] { run.say("\(Meaning.searches(text).sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.map { "\($0.about) \($0.words)" })" })") }
        try run.compare("page what words mean")
    }
}
