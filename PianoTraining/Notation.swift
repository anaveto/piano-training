import CoreText
import SwiftUI

/// Sheet music for a sequence of notes or chords, drawn with the Bravura music font.
struct NotationView: View {
    /// One entry per moment; the notes of an entry sound together.
    let moments: [[Written]]
    var room: StaffLayout.Room?
    /// Sharps at the clef, or flats below 0.
    var signature = 0
    /// One staff with this clef; else those that the notes need.
    var clef: Clef?
    /// 1 for as large as it is by itself.
    var size = 1.0
    /// Of each note; none: all as the rest.
    var colors: [[Color]] = []

    var body: some View {
        Canvas { context, area in
            let (layout, scale, origin) = placed(in: area)
            context.translateBy(x: origin.x, y: origin.y)
            context.scaleBy(x: scale, y: scale)
            context.fill(layout.lines, with: .foreground)
            context.fill(layout.glyphs, with: .foreground)
            for note in layout.notes { context.fill(note.path, with: colors.indices.contains(note.moment) ? .color(colors[note.moment][note.number]) : .foreground) }
        }
        .accessibilityElement()
        .accessibilityLabel(moments.isEmpty ? "Empty staff" : "Sheet music")
    }

    /// The drawing, points to a staff space, and where its upper left corner stands.
    func placed(in area: CGSize) -> (layout: StaffLayout, scale: Double, origin: CGPoint) {
        let layout = StaffLayout.fitting(moments, room, signature, clef, in: area), fits = layout.scale(in: area), scale = min(fits, min(fits, StaffLayout.largest) * size)
        return (layout, scale, CGPoint(x: (area.width - layout.width * scale) / 2, y: (area.height - layout.height * scale) / 2))
    }
}

private extension Clef {
    var sign: Glyph { self == .treble ? .gClef : self == .bass ? .fClef : .cClef }
    /// The note that it names.
    var step: Int { self == .treble ? 32 : self == .bass ? 24 : 28 }
}

/// The drawing, in staff spaces (the distance between two staff lines); y grows downwards.
struct StaffLayout {
    private(set) var lines = Path()
    private(set) var glyphs = Path()
    /// The heads, each with its sign.
    private(set) var notes: [(moment: Int, number: Int, path: Path)] = []
    private(set) var width = 0.0
    private(set) var height = 0.0
    /// Where each note's head is, moment by moment.
    private(set) var heads: [[CGRect]] = []

    /// Staves that stay as they are while the notes on them change: for this many moments of one note each, all between
    /// two steps; `chords`: with room for more signs and for neighbouring notes, `signs` beside each other. What needs more room than that gets it.
    struct Room {
        let steps: ClosedRange<Int>, count: Int; var chords = false, signs = 2.5
        /// Both staves, for every key that a keyboard can send and the signs of all black ones, five beside each other: they stand still, but where one staff holds its middle and an end of the piano at once.
        static let all = Room(steps: -7...67, count: 1, chords: true, signs: 6)
    }

    /// Points to a staff space, at most.
    static let largest = 18.0
    /// Points to a staff space; where the notes would get smaller they go on in another row.
    static let least = 11.0
    /// Notes beyond the third ledger line stand an octave nearer, under or over an octave line.
    private static let high = 45, low = 11
    private static let head = 1.7
    /// In a `Room` each note has the space for a sign before it.
    private static let sign = [-1, 0, 1].map { Glyph.accidental($0).width + 0.2 }.max()!

    /// In as few rows as can be read well.
    static func fitting(_ moments: [[Written]], _ room: Room?, _ signature: Int, _ clef: Clef?, in area: CGSize) -> StaffLayout {
        let count = max(room?.count ?? 0, moments.count, 1)
        var best = StaffLayout(moments: moments, room: room, signature: signature, clef: clef)
        for rows in 2...max(2, (count + 1) / 2) where best.scale(in: area) < least {
            let next = StaffLayout(moments: moments, room: room, signature: signature, clef: clef, perRow: (count + rows - 1) / rows)
            if next.scale(in: area) > best.scale(in: area) { best = next }
        }
        return best
    }

    func scale(in area: CGSize) -> Double { width > 0 && height > 0 ? min(area.width / width, area.height / height) : 0 }

    init(moments: [[Written]], room: Room? = nil, signature: Int = 0, clef: Clef? = nil, perRow: Int = .max) {
        let steps = moments.joined().map(\.step) + (room.map { [$0.steps.lowerBound, $0.steps.upperBound] } ?? [])
        guard var lowest = steps.min(), var highest = steps.max() else { return }
        let staves: [Clef] = clef.map { [$0] } ?? (lowest >= 26 ? [.treble] : highest <= 30 ? [.bass] : [.treble, .bass])
        // How far each moment is moved on each staff, in octaves, and where its notes stand then. A clef that is asked for has its notes in their place.
        var lines = moments.map { _ in staves.map { _ in 0 } }, placed = moments
        if clef == nil {
            for (index, moment) in moments.enumerated() {
                for staff in staves.indices {
                    let isLow = staves.count == 2 ? staff == 1 : staves[0] == .bass, own = moment.indices.filter { staves.count == 1 || (moment[$0].step < 28) == isLow }
                    // There is no sign for four.
                    let octaves = min(3, max(-3, OctaveLine.up(own.map { moment[$0].step - (isLow ? 18 : 30) }, isUpper: !isLow, beyond: 3)))
                    if octaves == 0 { continue }
                    lines[index][staff] = octaves
                    for note in own { placed[index][note].step -= 7 * octaves }
                }
            }
            lowest = min(max(lowest, Self.low), placed.joined().map(\.step).min() ?? .max)
            highest = max(min(highest, Self.high), placed.joined().map(\.step).max() ?? 0)
        }
        let hasLines = (above: clef == nil && steps.max()! > Self.high, below: clef == nil && steps.min()! < Self.low)
        // 15ma is wider than a note with the space after it.
        let gap = max(2, hasLines.above ? Self.octaveSign(min(3, (steps.max()! - Self.high + 6) / 7)).boundingRect.maxX + 0.8 - Self.head : 0)
        let count = max(room?.count ?? 0, moments.count)
        for start in stride(from: 0, to: count, by: min(perRow, count)) {
            if start > 0 { height += 2 }
            addRow(Array(placed.dropFirst(start).prefix(perRow)), Array(lines.dropFirst(start).prefix(perRow)), staves, lowest, highest, hasLines,
                   places: room == nil ? nil : min(perRow, count - start), signs: room?.chords == true ? room?.signs : nil, gap, signature, from: start)
        }
    }

    private mutating func addRow(_ moments: [[Written]], _ octaves: [[Int]], _ staves: [Clef], _ lowest: Int, _ highest: Int, _ hasLines: (above: Bool, below: Bool),
                                 places: Int?, signs wide: Double?, _ gap: Double, _ signature: Int, from start: Int) {
        // Where each staff's bottom line is. Room: the clefs reach 1.5 spaces past the staff, ledger
        // notes further, and a sign up to 1.8 spaces past its note.
        var bottoms: [Double] = []
        let above = max(1.5, Double(highest - staves[0].bottom - 8) / 2 + 1.8) + (hasLines.above ? 2.2 : 0)
        bottoms.append(height + above + 4)
        if staves.count == 2 { bottoms.append(bottoms[0] + 10) }
        let below = max(1.7, Double(staves.last!.bottom - lowest) / 2 + 1.8) + (hasLines.below ? 2.2 : 0)
        let end = bottoms.last! + below

        let left = staves.count == 2 ? 0.8 : 0
        for (staff, bottom) in zip(staves, bottoms) {
            add(staff.sign, x: left + 0.6, y: bottom - Double(staff.step - staff.bottom) / 2)
        }
        var begin = left + 4.6
        for index in 0..<abs(signature) {
            for (staff, bottom) in zip(staves, bottoms) { add(.accidental(signature.signum()), x: begin - 0.6, y: bottom - Double(staff.signs(signature)[index]) / 2) }
            begin += 1.05
        }
        let usual = Dictionary(uniqueKeysWithValues: staves[0].signs(signature).map { ((staves[0].bottom + $0) % 7, signature.signum()) })
        var x = begin
        let before = Self.sign * (wide ?? 1), slot = before + Self.head * (wide == nil ? 1 : 2) + gap, last = places.map { x + Double($0) * slot }
        var altered: [Int: Int] = [:], spans: [(from: Double, to: Double)] = []
        for (index, moment) in moments.enumerated() {
            // Under an octave line the same place is another note.
            if index > 0, octaves[index] != octaves[index - 1] { altered = [:] }
            var columns: [[Int]] = []
            var signs: [(glyph: Glyph, step: Int, column: Int, number: Int)] = [], own = moment.map { _ in Path() }
            for (number, note) in moment.enumerated().sorted(by: { $0.element.step > $1.element.step }) where altered[note.step, default: usual[note.letter] ?? 0] != note.alter {
                altered[note.step] = note.alter
                let free = columns.firstIndex { $0.allSatisfy { abs($0 - note.step) >= 6 } } ?? columns.count
                if free == columns.count { columns.append([]) }
                columns[free].append(note.step)
                signs.append((.accidental(note.alter), note.step, free, number))
            }
            // Each column of accidentals is as wide as its widest sign; the first column stands next to the notes.
            let widths = columns.indices.map { column in signs.filter { $0.column == column }.map { $0.glyph.width + 0.2 }.max()! }
            x = places == nil ? x + widths.reduce(0, +) : begin + Double(index) * slot + before
            func place(_ step: Int) -> (staff: Clef, y: Double) {
                let index = staves.count == 2 && step < 28 ? 1 : 0
                return (staves[index], bottoms[index] - Double(step - staves[index].bottom) / 2)
            }
            for sign in signs {
                own[sign.number].addPath(sign.glyph.path, transform: CGAffineTransform(translationX: x - widths[..<sign.column].reduce(0, +) - sign.glyph.width - 0.2, y: place(sign.step).y))
            }
            var previous: (step: Int, moved: Bool)?
            var moved = false
            heads.append(moment.map { _ in .zero })
            for (number, note) in moment.enumerated().sorted(by: { $0.element.step < $1.element.step }) {
                // Of two neighbouring notes the upper one goes to the right, and so does one of two in the same place, as D♭ and D♯.
                let shift = previous.map { note.step - $0.step <= 1 && !$0.moved } ?? false
                previous = (note.step, shift)
                moved = moved || shift
                let headX = x + (shift ? Self.head : 0)
                let (staff, y) = place(note.step)
                own[number].addPath(Glyph.wholeNote.path, transform: CGAffineTransform(translationX: headX, y: y))
                heads[heads.count - 1][number] = CGRect(x: headX, y: y - 0.5, width: Self.head, height: 1)
                for line in stride(from: staff.bottom + 10, through: max(note.step, staff.bottom + 9), by: 2) {
                    addLine(x: headX - 0.4, width: Self.head + 0.8, y: place(note.step).y + Double(note.step - line) / 2)
                }
                for line in stride(from: staff.bottom - 2, through: min(note.step, staff.bottom - 1), by: -2) {
                    addLine(x: headX - 0.4, width: Self.head + 0.8, y: place(note.step).y + Double(note.step - line) / 2)
                }
            }
            for (number, path) in own.enumerated() { notes.append((start + index, number, path)) }
            spans.append((x, x + Self.head * (moved ? 2 : 1)))
            x += Self.head * (moved ? 2 : 1) + gap
        }
        x = last ?? x
        for staff in staves.indices {
            var first = 0
            while first < octaves.count {
                let own = octaves[first][staff], end = octaves[first...].firstIndex { $0[staff] != own } ?? octaves.count
                if own != 0 { addOctaves(own, from: spans[first].from, to: spans[end - 1].to, y: own > 0 ? bottoms[staff] - 4 - above + 2.6 : bottoms[staff] + below - 0.6) }
                first = end
            }
        }

        for bottom in bottoms {
            for line in 0..<5 { addLine(x: left, width: x - left, y: bottom - Double(line)) }
        }
        if staves.count == 2 {
            lines.addRect(CGRect(x: left, y: bottoms[0] - 4, width: 0.16, height: bottoms[1] - bottoms[0] + 4))
        }
        width = max(width, x)
        height = end
    }

    private static func octaveSign(_ octaves: Int) -> Path { Glyph.path([1: 0xE511, 2: 0xE515, 3: 0xE518, -2: 0xE51D, -3: 0xE51E][octaves] ?? 0xE51C) }

    /// 8va, 15ma and 22ma above the notes, 8vb, 15mb and 22mb below them, with a broken line as far as they reach.
    private mutating func addOctaves(_ octaves: Int, from: Double, to: Double, y: Double) {
        let sign = Self.octaveSign(octaves), middle = y - 0.8
        glyphs.addPath(sign, transform: CGAffineTransform(translationX: from - 0.4, y: y))
        var at = from + sign.boundingRect.maxX
        while at < to {
            lines.addRect(CGRect(x: at, y: middle, width: min(0.7, to - at), height: 0.13))
            at += 1.2
        }
        if to > from + sign.boundingRect.maxX { lines.addRect(CGRect(x: to, y: octaves > 0 ? middle : middle - 0.9, width: 0.13, height: 1.03)) }
    }

    private mutating func addLine(x: Double, width: Double, y: Double) {
        lines.addRect(CGRect(x: x, y: y - 0.065, width: width, height: 0.13))
    }

    private mutating func add(_ glyph: Glyph, x: Double, y: Double) {
        glyphs.addPath(glyph.path, transform: CGAffineTransform(translationX: x, y: y))
    }
}

enum Glyph: UInt16, CaseIterable {
    case gClef = 0xE050, fClef = 0xE062, cClef = 0xE05C, wholeNote = 0xE0A2
    case flat = 0xE260, natural = 0xE261, sharp = 0xE262, doubleSharp = 0xE263, doubleFlat = 0xE264

    static func accidental(_ alter: Int) -> Glyph {
        [.doubleFlat, .flat, .natural, .sharp, .doubleSharp][alter + 2]
    }

    var path: Path { Self.paths[rawValue]! }
    var width: Double { path.boundingRect.maxX }

    /// Read once, at the start of the app: reading the font takes too long between two quick notes.
    /// Besides the signs above, those of the engraved exercises: clefs, figures, note heads, flags, articulation, rests, octaves,
    /// dynamics, ornaments, pedal, numbers of triplets, rolled chords.
    static let paths: [UInt16: Path] = {
        let url = Bundle.main.url(forResource: "Bravura", withExtension: "otf")!
        let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as! [CTFontDescriptor]
        // An em of a music font is four staff spaces.
        let font = CTFontCreateWithFontDescriptor(descriptors[0], 4, nil)
        let engraved = [0xE000...0xE001, 0xE030...0xE033, 0xE040...0xE049, 0xE050...0xE07F, 0xE080...0xE08B, 0xE0A0...0xE0A4, 0xE1E7...0xE1E7, 0xE220...0xE224, 0xE240...0xE24F, 0xE260...0xE264, 0xE4A0...0xE4D5, 0xE4E1...0xE4EA,
                        0xE510...0xE51F, 0xE520...0xE54F, 0xE560...0xE59F, 0xE650...0xE65F, 0xE672...0xE673, 0xE880...0xE88A, 0xEAA0...0xEAAF, 0xECA0...0xECB7, 0xED10...0xED15].joined().map(UInt16.init)
        return Dictionary(uniqueKeysWithValues: Set(allCases.map(\.rawValue) + engraved).compactMap { sign in
            var character = sign, glyph = CGGlyph()
            guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1) else { return nil }
            // The font's fingers are as small as in print, which is read from nearer.
            let scale = 0xED10...0xED15 ~= sign ? 1.5 : 1
            var flip = CGAffineTransform(scaleX: scale, y: -scale)
            return CTFontCreatePathForGlyph(font, glyph, &flip).map { (sign, Path($0)) }
        })
    }()

    /// Words beside the music, one part after the other, in the units of their sizes.
    static func text(_ word: Piece.Word) -> Path {
        var all = Path(), x = 0.0
        for part in word.parts {
            let name = part.isBold && part.isItalic ? "TimesNewRomanPS-BoldItalicMT" : part.isBold ? "TimesNewRomanPS-BoldMT" : part.isItalic ? "TimesNewRomanPS-ItalicMT" : "TimesNewRomanPSMT"
            let font = part.isMusic ? CTFontCreateWithFontDescriptor(music, part.size, nil) : CTFontCreateWithName(name as CFString, part.size, nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: part.text, attributes: [.init(kCTFontAttributeName as String): font]))
            for run in CTLineGetGlyphRuns(line) as! [CTRun] {
                let count = CTRunGetGlyphCount(run), own = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] as! CTFont
                var glyphs = [CGGlyph](repeating: 0, count: count), places = [CGPoint](repeating: .zero, count: count)
                CTRunGetGlyphs(run, CFRange(), &glyphs)
                CTRunGetPositions(run, CFRange(), &places)
                for (glyph, place) in zip(glyphs, places) {
                    var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: x + place.x, ty: 0)
                    if let path = CTFontCreatePathForGlyph(own, glyph, &flip) { all.addPath(Path(path)) }
                }
            }
            x += CTLineGetTypographicBounds(line, nil, nil, nil)
        }
        return all.applying(CGAffineTransform(translationX: Double(word.x) - word.anchor * x, y: Double(word.y)))
    }
    private static let music = (CTFontManagerCreateFontDescriptorsFromURL(Bundle.main.url(forResource: "Bravura", withExtension: "otf")! as CFURL) as! [CTFontDescriptor])[0]

    static func path(_ code: UInt16) -> Path {
        if let path = paths[code] { return path }
        log.error("no sign \(String(code, radix: 16), privacy: .public)")
        return Path()
    }
}
