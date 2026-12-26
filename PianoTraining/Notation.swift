import CoreText
import SwiftUI

/// Sheet music for a sequence of notes or chords, drawn with the Bravura music font.
struct NotationView: View {
    /// One entry per moment; the notes of an entry sound together.
    let moments: [[Written]]
    var room: StaffLayout.Room?
    /// Sharps at the clef, or flats below 0.
    var signature = 0
    /// 1 for as large as it is by itself.
    var size = 1.0

    var body: some View {
        Canvas { context, area in
            let layout = StaffLayout(moments: moments, room: room, signature: signature), fits = min(area.width / layout.width, area.height / layout.height)
            let scale = min(fits, min(fits, StaffLayout.largest) * size)
            context.translateBy(x: (area.width - layout.width * scale) / 2, y: (area.height - layout.height * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            context.fill(layout.lines, with: .foreground)
            context.fill(layout.glyphs, with: .foreground)
        }
        .accessibilityElement()
        .accessibilityLabel(moments.isEmpty ? "Empty staff" : "Sheet music")
    }
}

/// The drawing, in staff spaces (the distance between two staff lines); y grows downwards.
struct StaffLayout {
    private(set) var lines = Path()
    private(set) var glyphs = Path()
    private(set) var width = 0.0
    private(set) var height = 0.0

    /// Staves that stay as they are, whatever stands on them: for this many moments of one note each, all between
    /// two steps; `chords`: with room for more signs and for neighbouring notes.
    struct Room { let steps: ClosedRange<Int>, count: Int; var chords = false }

    /// Points to a staff space, at most.
    static let largest = 18.0
    private static let perRow = 8
    private static let head = 1.7
    /// In a `Room` each note has the space for a sign before it.
    private static let sign = [-1, 0, 1].map { Glyph.accidental($0).width + 0.2 }.max()!

    private struct Staff {
        let clef: Glyph
        let clefStep: Int
        let bottom: Int
        var top: Int { bottom + 8 }
        static let treble = Staff(clef: .gClef, clefStep: 32, bottom: 30)
        static let bass = Staff(clef: .fClef, clefStep: 24, bottom: 18)
    }

    init(moments: [[Written]], room: Room? = nil, signature: Int = 0) {
        let steps = moments.joined().map(\.step)
        guard let lowest = room?.steps.lowerBound ?? steps.min(), let highest = room?.steps.upperBound ?? steps.max() else { return }
        let staves: [Staff] = lowest >= 26 ? [.treble] : highest <= 30 ? [.bass] : [.treble, .bass]
        let count = room?.count ?? moments.count
        for start in stride(from: 0, to: count, by: Self.perRow) {
            if start > 0 { height += 2 }
            addRow(Array(moments.dropFirst(start).prefix(Self.perRow)), staves, lowest, highest,
                   places: room == nil ? nil : min(Self.perRow, count - start), isWide: room?.chords == true, signature)
        }
    }

    private mutating func addRow(_ moments: [[Written]], _ staves: [Staff], _ lowest: Int, _ highest: Int, places: Int?, isWide: Bool, _ signature: Int) {
        // Where each staff's bottom line is. Room: the clefs reach 1.5 spaces past the staff, ledger
        // notes further, and a sign up to 1.8 spaces past its note.
        var bottoms: [Double] = []
        let above = max(1.5, Double(highest - staves[0].top) / 2 + 1.8)
        bottoms.append(height + above + 4)
        if staves.count == 2 { bottoms.append(bottoms[0] + 10) }
        let below = max(1.7, Double(staves.last!.bottom - lowest) / 2 + 1.8)
        let end = bottoms.last! + below

        let left = staves.count == 2 ? 0.8 : 0
        for (staff, bottom) in zip(staves, bottoms) {
            add(staff.clef, x: left + 0.6, y: bottom - Double(staff.clefStep - staff.bottom) / 2)
        }
        // F C G D A E B, and backwards, where they stand in the upper staff; two steps lower in the lower one.
        let signs = signature > 0 ? [38, 35, 39, 36, 33, 37, 34].prefix(signature) : [34, 37, 33, 36, 32, 35, 31].prefix(-signature)
        var begin = left + 4.6
        for step in signs {
            for (staff, bottom) in zip(staves, bottoms) { add(.accidental(signature.signum()), x: begin - 0.6, y: bottom - Double(step - (staff.clef == .fClef ? 2 : 0) - 30) / 2) }
            begin += 1.05
        }
        let usual = Dictionary(uniqueKeysWithValues: signs.map { ($0 % 7, signature.signum()) })
        var x = begin
        let before = Self.sign * (isWide ? 2.5 : 1), slot = before + Self.head * (isWide ? 2 : 1) + 2, last = places.map { x + Double($0) * slot }
        var altered: [Int: Int] = [:]
        for (index, moment) in moments.enumerated() {
            var columns: [[Int]] = []
            var signs: [(glyph: Glyph, step: Int, column: Int)] = []
            for note in moment.sorted(by: { $0.step > $1.step }) where altered[note.step, default: usual[note.step % 7] ?? 0] != note.alter {
                altered[note.step] = note.alter
                let free = columns.firstIndex { $0.allSatisfy { abs($0 - note.step) >= 6 } } ?? columns.count
                if free == columns.count { columns.append([]) }
                columns[free].append(note.step)
                signs.append((.accidental(note.alter), note.step, free))
            }
            // Each column of accidentals is as wide as its widest sign; the first column stands next to the notes.
            let widths = columns.indices.map { column in signs.filter { $0.column == column }.map { $0.glyph.width + 0.2 }.max()! }
            x = places == nil ? x + widths.reduce(0, +) : begin + Double(index) * slot + before
            func place(_ step: Int) -> (staff: Staff, y: Double) {
                let index = staves.count == 2 && step < 28 ? 1 : 0
                return (staves[index], bottoms[index] - Double(step - staves[index].bottom) / 2)
            }
            for sign in signs {
                add(sign.glyph, x: x - widths[..<sign.column].reduce(0, +) - sign.glyph.width - 0.2, y: place(sign.step).y)
            }
            var previous: (step: Int, moved: Bool)?
            var moved = false
            for note in moment.sorted(by: { $0.step < $1.step }) {
                // Of two neighbouring notes the upper one goes to the right.
                let shift = previous.map { note.step - $0.step == 1 && !$0.moved } ?? false
                previous = (note.step, shift)
                moved = moved || shift
                let headX = x + (shift ? Self.head : 0)
                let (staff, y) = place(note.step)
                add(.wholeNote, x: headX, y: y)
                for line in stride(from: staff.top + 2, through: max(note.step, staff.top + 1), by: 2) {
                    addLine(x: headX - 0.4, width: Self.head + 0.8, y: place(note.step).y + Double(note.step - line) / 2)
                }
                for line in stride(from: staff.bottom - 2, through: min(note.step, staff.bottom - 1), by: -2) {
                    addLine(x: headX - 0.4, width: Self.head + 0.8, y: place(note.step).y + Double(note.step - line) / 2)
                }
            }
            x += Self.head * (moved ? 2 : 1) + 2
        }
        x = last ?? x

        for bottom in bottoms {
            for line in 0..<5 { addLine(x: left, width: x - left, y: bottom - Double(line)) }
        }
        if staves.count == 2 {
            lines.addRect(CGRect(x: left, y: bottoms[0] - 4, width: 0.16, height: bottoms[1] - bottoms[0] + 4))
        }
        width = max(width, x)
        height = end
    }

    private mutating func addLine(x: Double, width: Double, y: Double) {
        lines.addRect(CGRect(x: x, y: y - 0.065, width: width, height: 0.13))
    }

    private mutating func add(_ glyph: Glyph, x: Double, y: Double) {
        glyphs.addPath(glyph.path, transform: CGAffineTransform(translationX: x, y: y))
    }
}

enum Glyph: UInt16, CaseIterable {
    case gClef = 0xE050, fClef = 0xE062, wholeNote = 0xE0A2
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
        let engraved = [0xE000...0xE001, 0xE050...0xE07F, 0xE080...0xE08B, 0xE0A0...0xE0A4, 0xE1E7...0xE1E7, 0xE220...0xE222, 0xE240...0xE24F, 0xE260...0xE264, 0xE4A0...0xE4CF, 0xE4E1...0xE4EA,
                        0xE510...0xE51F, 0xE520...0xE54F, 0xE560...0xE59F, 0xE650...0xE65F, 0xE880...0xE88A, 0xEAA0...0xEAAF, 0xECA0...0xECB7, 0xED10...0xED15].joined().map(UInt16.init)
        return Dictionary(uniqueKeysWithValues: Set(allCases.map(\.rawValue) + engraved).compactMap { sign in
            var character = sign, glyph = CGGlyph()
            guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1) else { return nil }
            // The font's fingers are as small as in print, which is read from nearer.
            let scale = 0xED10...0xED15 ~= sign ? 1.5 : 1
            var flip = CGAffineTransform(scaleX: scale, y: -scale)
            return CTFontCreatePathForGlyph(font, glyph, &flip).map { (sign, Path($0)) }
        })
    }()

    static func path(_ code: UInt16) -> Path {
        if let path = paths[code] { return path }
        log.error("no sign \(String(code, radix: 16), privacy: .public)")
        return Path()
    }
}
