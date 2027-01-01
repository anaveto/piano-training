import Foundation
import Observation

/// A loudness that is asked for over an exercise: one level, or changes of some length and degree.
struct Shade: Hashable, Codable {
    var shape = Drill.Loudness.level
    /// The levels of Piece.Sign: 1 is pp, 6 is ff. `low` is that of a single level.
    var low = 2, high = 5
    /// Quarters that one change or one level lasts, again and again; 0: as long as the exercise.
    var beats = 0

    static let names = [1: "pp", 2: "p", 3: "mp", 4: "mf", 5: "f", 6: "ff"]
    static let lengths = [0, 1, 2, 4, 8, 16]

    /// The same in every version of the app.
    var id: String { "\(shape):\(low)-\(shape == .level ? low : high):\(beats)" }

    var name: String {
        let from = Self.names[low] ?? "", to = Self.names[high] ?? "", each = beats == 0 ? "" : ", each over \(beats) beat\(beats == 1 ? "" : "s")"
        return switch shape {
        case .free: "free"
        case .level: from
        case .growing: "crescendo \(from) to \(to)" + each
        case .fading: "diminuendo \(to) to \(from)" + each
        case .arch: "from \(from) to \(to) and back" + each
        case .bowl: "from \(to) to \(from) and back" + each
        case .echo: "\(to) and \(from) in turn" + (beats == 0 ? "" : ", every \(beats) beat\(beats == 1 ? "" : "s")")
        case .right: "right hand \(to), left hand \(from)"
        case .left: "left hand \(to), right hand \(from)"
        case .top: "the highest note of each chord louder"
        case .bottom: "the lowest note of each chord louder"
        }
    }

    /// What is asked for from tick to tick, for both hands. `last`: where the last note begins.
    func stretches(_ ticks: Int, last: Int, bar: Int) -> [Expression.Stretch] {
        let low = Double(low), high = Double(high), quarter = Piece.quarter
        var out: [Expression.Stretch] = []
        func add(_ start: Int, _ end: Int, _ from: Double, _ to: Double) { if end > start { out.append(.init(start: start, end: end, from: from, to: to)) } }
        switch shape {
        case .free, .right, .left, .top, .bottom: break
        case .level: add(0, ticks, low, low)
        case .growing, .fading:
            let (from, to) = shape == .growing ? (low, high) : (high, low)
            guard beats > 0 else {
                // The last beat has the level that it leads to.
                let end = max(quarter, last / quarter * quarter)
                add(0, end, from, to)
                add(end, ticks, to, to)
                break
            }
            for start in stride(from: 0, to: ticks, by: beats * quarter) {
                let end = start + (beats - 1) * quarter
                guard end + quarter <= ticks else { add(start, ticks, from, from); break }
                add(start, end, from, to)
                add(end, end + quarter, to, to)
            }
        case .arch, .bowl:
            let (from, to) = shape == .arch ? (low, high) : (high, low)
            guard beats > 0 else {
                let turn = ticks > 2 * bar ? ticks / 2 / bar * bar : ticks / 2 / quarter * quarter, end = max(turn, last / quarter * quarter)
                add(0, turn, from, to)
                add(turn, end, to, from)
                add(max(turn, end), ticks, end > turn ? from : to, end > turn ? from : to)
                break
            }
            for (place, start) in stride(from: 0, to: ticks, by: beats * quarter).enumerated() {
                let end = start + beats * quarter, (a, b) = place % 2 == 0 ? (from, to) : (to, from)
                guard end <= ticks else { add(start, ticks, a, a); break }
                add(start, end, a, b)
            }
        case .echo:
            let length = beats > 0 ? beats * quarter : bar
            for (place, start) in stride(from: 0, to: ticks, by: length).enumerated() { add(start, min(ticks, start + length), place % 2 == 0 ? high : low, place % 2 == 0 ? high : low) }
        }
        // A change that ends with the exercise reaches its level a beat before, so that it can be written; one of a single beat is left out.
        if let last = out.last, !last.isEven, last.end == ticks {
            out.removeLast()
            let end = last.end - quarter
            add(last.start, end, last.from, last.to)
            add(max(last.start, end), ticks, end > last.start ? last.to : last.from, end > last.start ? last.to : last.from)
        }
        return out
    }

    /// The same as signs: a level where it begins, and after each hairpin the one that it leads to.
    func signs(_ ticks: Int, last: Int, bar: Int) -> [Piece.Sign] {
        if [.right, .left].contains(shape) {
            return (0...1).map { Piece.Sign(kind: .level(Double((shape == .right) == ($0 == 0) ? high : low)), staff: $0, start: 0, end: 0) }
        }
        var out: [Piece.Sign] = [], before: Expression.Stretch?
        for own in stretches(ticks, last: last, bar: bar) {
            if before == nil || !before!.isEven || before!.to != own.from { out.append(.init(kind: .level(own.from), staff: 0, start: own.start, end: own.start)) }
            if !own.isEven { out.append(.init(kind: own.to > own.from ? .louder : .softer, staff: 0, start: own.start, end: own.end)) }
            before = own
        }
        return out
    }

    /// Whether each change has enough notes, and the exercise enough of them. `chords`: a hand plays several notes at once, nearly always.
    func fits(_ ticks: Int, notesPerBeat: Double, hands: Int, chords: Bool) -> Bool {
        let whole = Double(ticks) / Double(Piece.quarter)
        return switch shape {
        case .free, .level: true
        case .right, .left: hands == 2
        case .top, .bottom: chords
        case .echo: whole >= Double(beats == 0 ? 8 : 2 * beats) && Double(beats == 0 ? 4 : beats) * notesPerBeat >= 3
        case .growing, .fading: beats == 0 ? whole * notesPerBeat >= 7 : beats > 1 && whole >= Double(2 * beats) && Double(beats) * notesPerBeat >= 4
        case .arch, .bowl: beats == 0 ? whole * notesPerBeat >= 12 : whole >= Double(2 * beats) && Double(beats) * notesPerBeat >= 4
        }
    }
}

extension Drill {
    var shade: Shade? {
        get { loudness == .free ? nil : Shade(shape: loudness, low: softest, high: loudest, beats: changes) }
        set { (loudness, softest, loudest, changes) = newValue.map { ($0.shape, $0.low, $0.high, $0.beats) } ?? (.free, 2, 5, 0) }
    }
}

/// How each way of shading goes: the next one to train, from one level and long changes to short and wide ones. Those that went wrong
/// come soon, those that went well after some days.
@MainActor @Observable
final class Shades {
    struct Mark: Codable, Equatable { var streak = 0, tries = 0, right = 0.0, last = 0 }

    /// The checks set one that is not kept.
    static var shared = Shades()
    static let all: [Shade] = [
        Shade(low: 2), Shade(low: 5), Shade(shape: .growing), Shade(shape: .fading), Shade(low: 4), Shade(shape: .arch), Shade(low: 3), Shade(shape: .echo),
        Shade(shape: .bowl), Shade(low: 1), Shade(low: 6), Shade(shape: .right), Shade(shape: .left), Shade(shape: .top), Shade(shape: .growing, low: 1, high: 6), Shade(shape: .fading, low: 1, high: 6),
        Shade(shape: .arch, beats: 4), Shade(shape: .growing, low: 2, high: 3), Shade(shape: .fading, low: 4, high: 5), Shade(shape: .bottom), Shade(shape: .growing, beats: 4), Shade(shape: .fading, beats: 4),
        Shade(shape: .echo, low: 1, high: 6, beats: 4), Shade(shape: .arch, beats: 2), Shade(shape: .echo, beats: 2), Shade(shape: .growing, low: 4, high: 6), Shade(shape: .fading, low: 1, high: 3),
        Shade(shape: .arch, low: 1, high: 6, beats: 4), Shade(shape: .growing, low: 1, high: 6, beats: 8), Shade(shape: .fading, low: 1, high: 6, beats: 8), Shade(shape: .arch, low: 3, high: 4, beats: 4),
        Shade(shape: .right, low: 1, high: 6), Shade(shape: .left, low: 1, high: 6), Shade(shape: .echo, beats: 1), Shade(shape: .arch, beats: 1)]
    /// Days until one comes again after so many right ones in a row, and the new ones that stand open.
    private static let days = [0, 0, 1, 3, 7, 14], open = 4

    private(set) var marks: [String: Mark]
    /// The checks set another day.
    @ObservationIgnored var today: () -> Int = { Date.days(since: 1970) }
    @ObservationIgnored private let isKept: Bool
    @ObservationIgnored private var before = ""
    /// The one that comes next, whatever else has its turn.
    @ObservationIgnored private var wanted: String?

    init(isKept: Bool = true) {
        self.isKept = isKept
        marks = isKept ? Kept.list("shades", "kinds of loudness") : [:]
    }

    /// The next one that goes with the exercise, or nothing where none does.
    func next(_ fits: (Shade) -> Bool) -> Shade? {
        if let own = Self.all.first(where: { $0.id == wanted }), fits(own) {
            (wanted, before) = (nil, own.id)
            return own
        }
        let day = today()
        // New ones come in order, a few at a time.
        let begun = Self.all.filter { marks[$0.id] != nil }, weak = begun.filter { marks[$0.id]!.streak < 2 }.count
        let new = Self.all.filter { marks[$0.id] == nil && fits($0) }.prefix(max(weak == 0 ? 1 : 0, Self.open - weak))
        func due(_ shade: Shade) -> Double {
            guard let mark = marks[shade.id] else { return 0.5 }
            let wait = Double(Self.days[min(mark.streak, Self.days.count - 1)])
            return mark.streak == 0 ? 2 : (Double(day - mark.last) - wait) / max(1, wait) - (mark.streak == 1 ? 0 : 0.2)
        }
        let all = (begun + new).filter { fits($0) && $0.id != before }.map { ($0, due($0) + .random(in: 0..<0.3)) }
        let next = all.max { $0.1 < $1.1 }?.0 ?? (begun + new).first(where: fits)
        before = next?.id ?? ""
        return next
    }

    /// Too easy: it is firm, and the next one of the list has its turn. Too hard: it begins anew after the one before it. What comes; nothing at the ends.
    func say(_ level: Level, _ shade: Shade) -> Shade? {
        guard let place = Self.all.firstIndex(of: shade) else { return nil }
        let day = today(), isEasy = level == .easy, next = isEasy ? Self.all[(place + 1)...].first { marks[$0.id]?.streak ?? 0 < 2 } : place > 0 ? Self.all[place - 1] : nil
        var mark = marks[shade.id] ?? Mark()
        (mark.streak, mark.last) = (isEasy ? Self.days.count - 1 : 0, day)
        marks[shade.id] = isEasy || next == nil ? mark : nil
        if !isEasy, let next { marks[next.id, default: Mark()].streak = 0 }
        wanted = next?.id
        keep()
        return next
    }
    /// The way back to how all of it stood.
    func remember() -> () -> Void {
        let old = marks
        return { [weak self] in
            self?.marks = old
            self?.keep()
        }
    }
    private func keep() { if isKept { Kept.set(marks, "shades") } }

    func played(_ shade: Shade, right: Int, of count: Int) {
        guard count > 0 else { return }
        var mark = marks[shade.id] ?? Mark()
        (mark.streak, mark.tries, mark.right, mark.last) = (right == count ? mark.streak + 1 : 0, mark.tries + 1, mark.right + Double(right) / Double(count), today())
        marks[shade.id] = mark
        keep()
    }
}

extension Piece {
    private static let glyphs = [0.0: 0xE52A, 1: 0xE52B, 2: 0xE520, 3: 0xE52C, 4: 0xE52D, 5: 0xE522, 6: 0xE52F, 7: 0xE530]

    /// The same with signs for the loudness: between the staves where there is room on the whole line, else below them.
    func shaded(_ shade: Shade) -> Piece {
        let last = notes.filter { $0.key > 0 }.map(\.start).max() ?? 0, new = shade.signs(ticks, last: last, bar: bar), space = Engraver.space
        let own = lines.map { line -> Line in
            var levels: [(x: Int, staff: Int, code: Int)] = [], wedges: [(from: Int, to: Int, begins: Double, ends: Double)] = []
            for sign in new {
                if case .level(let level) = sign.kind {
                    if sign.start >= line.start, sign.start < line.end { levels.append((Int(line.x(Double(sign.start))) - space / 4, sign.staff, Self.glyphs[level]!)) }
                } else if sign.start < line.end, sign.end > line.start {
                    // One that goes on in the next line is open there already.
                    let from = max(sign.start, line.start), to = min(sign.end, line.end), up = sign.kind == .louder
                    func open(_ tick: Int) -> Double { let part = Double(tick - sign.start) / Double(sign.end - sign.start); return up ? part : 1 - part }
                    wedges.append((Int(line.x(Double(from))) + (from == sign.start ? 2 * space : 0), Int(line.x(Double(to))) - space * 3 / 4, open(from), open(to)))
                }
            }
            if levels.isEmpty, wedges.isEmpty { return line }
            wedges = wedges.filter { $0.to > $0.from + space }
            // What stands where the signs would, but for the bar lines.
            let boxes = line.glyphs.map { CGRect(x: $0.x, y: $0.y - space / 2, width: space * 5 / 4, height: space) }
                + line.strokes.filter { !($0.note == -1 && $0.x1 == $0.x2 && abs($0.y2 - $0.y1) > 6 * space) }.map { CGRect(x: min($0.x1, $0.x2), y: min($0.y1, $0.y2), width: abs($0.x2 - $0.x1) + 1, height: abs($0.y2 - $0.y1) + 1) }
                + line.shapes.map { shape in shape.points.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: CGSize(width: 1, height: 1))) } }
            func isFree(_ y: Int) -> Bool {
                let all = levels.map { CGRect(x: $0.x, y: y - space, width: space * 9 / 4, height: 2 * space) } + wedges.map { CGRect(x: $0.from, y: y - space * 4 / 5, width: $0.to - $0.from, height: space * 8 / 5) }
                return !all.contains { own in boxes.contains { $0.intersects(own) } }
            }
            let areApart = Set(levels.map(\.staff)).count > 1, top = line.staves[0] + 4 * space, bottom = line.staves[min(1, line.staves.count - 1)], middle = (top + bottom) / 2
            let places = stride(from: 0, through: max(0, (bottom - top) / 2 - space), by: space / 2).flatMap { [middle + $0, middle - $0] }
            let between = areApart || line.staves.count < 2 ? nil : places.first(where: isFree), y = between ?? line.height + space
            var glyphs = line.glyphs, shapes = line.shapes, height = line.height + (between == nil ? 2 * space + space / 2 : 0), down = 0
            for level in levels where !areApart { glyphs.append(Glyph(note: -1, code: level.code, x: level.x, y: y + space / 3)) }
            if areApart {
                // Each hand's own: above the upper staff and below the lower one.
                (down, height) = (2 * space + space / 2, height + 2 * space + space / 2)
                for level in levels { glyphs.append(Glyph(note: -1, code: level.code, x: level.x, y: level.staff == 0 ? -space / 2 : y + space / 3)) }
            }
            for wedge in wedges {
                let half = 0.6 * Double(space), thick = 0.08 * Double(space)
                for side in [-1.0, 1] {
                    let a = Double(y) + side * half * wedge.begins, b = Double(y) + side * half * wedge.ends
                    shapes.append(Shape(note: -1, curved: false, points: [CGPoint(x: Double(wedge.from), y: a - thick), CGPoint(x: Double(wedge.to), y: b - thick), CGPoint(x: Double(wedge.to), y: b + thick), CGPoint(x: Double(wedge.from), y: a + thick)]))
                }
            }
            return Line(start: line.start, end: line.end, height: height, staves: line.staves.map { $0 + down }, columns: line.columns, glyphs: glyphs.map { Glyph(note: $0.note, code: $0.code, x: $0.x, y: $0.y + down) },
                        strokes: line.strokes.map { Stroke(note: $0.note, x1: $0.x1, y1: $0.y1 + down, x2: $0.x2, y2: $0.y2 + down, width: $0.width) },
                        shapes: shapes.map { Shape(note: $0.note, curved: $0.curved, points: $0.points.map { CGPoint(x: $0.x, y: $0.y + CGFloat(down)) }) }, words: line.words.map { $0.moved(down) })
        }
        return Piece(exercise: exercise, key: key, beats: beats, unit: unit, upbeat: upbeat, ticks: ticks, notes: notes, lines: own, signs: (signs + new).sorted { $0.start < $1.start }, sung: sung, swings: swings, isEither: isEither, counted: counted)
    }

    /// Notes and chords that a hand has in a beat, on average.
    var density: Double { Double((0...1).map { staff in Set(notes.filter { $0.staff == staff && $0.key > 0 }.map(\.start)).count }.max() ?? 0) * Double(Self.quarter) / Double(max(1, ticks)) }
    /// Four of five times that a hand strikes it strikes several keys, in one hand at least.
    var hasChords: Bool {
        (0...1).contains { staff in
            let all = Dictionary(grouping: notes.filter { $0.staff == staff && $0.key > 0 && $0.end > $0.start }, by: \.start).values
            return all.count > 3 && 5 * all.filter { Set($0.map(\.key)).count > 1 }.count >= 4 * all.count
        }
    }
    /// It asks for a loudness of its own.
    var hasLevels: Bool { signs.contains { ![.down, .up].contains($0.kind) } }
}
