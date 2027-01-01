import Foundation

// What is drawn and heard, in words, for the whole runs: lengths in spaces of the staff.

/// Some lines as one number, where all of them would fill the kept text. Reckoned here, as Swift's own numbers differ from program to program.
func digest(_ lines: [String]) -> String {
    var own: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in lines.joined(separator: "\n").utf8 { own = (own ^ UInt64(byte)) &* 0x100_0000_01b3 }
    return "\(lines.count) lines \(String(own, radix: 16))"
}

/// From the units of the engraving to spaces, to a tenth.
func tenth(_ value: some BinaryInteger) -> String { tenth(Double(value)) }
func tenth(_ value: Double) -> String { plain((value / 18).rounded() / 10) }
func thousandth(_ value: Double) -> String { plain((value * 1000).rounded() / 1000) }
func thousandth(_ box: CGRect) -> String { [box.minX, box.minY, box.width, box.height].map { thousandth($0) }.joined(separator: " ") }
/// Without a minus before nothing.
private func plain(_ value: Double) -> String { value == 0 ? "0" : value == value.rounded() && abs(value) < 1e9 ? "\(Int(value))" : "\(value)" }

extension Node {
    /// Each bar and what stands in it, a thing on each line.
    var lines: [String] {
        if name == "measure" { return [Node(name, attributes).short] + children.map { "  " + $0.short } }
        return children.contains { ["part", "measure"].contains($0.name) } ? [Node(name, attributes).short] + children.flatMap(\.lines) : [short]
    }
}

extension Piece.Note {
    var inFull: String {
        "\(start)+\(end - start):\(key) \(staff).\(voice) \(touch)" + (row.map { " row \($0)" } ?? "") + (last.map { " last \($0)" } ?? "") + (marks.contains(.accent) ? " accent" : "") + (marks.contains(.fermata) ? " fermata" : "")
            + (ornament.map { " above \($0.above.sorted()) below \($0.below.sorted()) \($0.order)" } ?? "")
    }
}

extension Piece.Line {
    private func box(_ points: [CGPoint]) -> String { "\(tenth(points.map { Double($0.x) }.min() ?? 0)),\(tenth(points.map { Double($0.y) }.min() ?? 0)) to \(tenth(points.map { Double($0.x) }.max() ?? 0)),\(tenth(points.map { Double($0.y) }.max() ?? 0))" }
    /// Signs, strokes, curves and words, those of a note together.
    var inFull: [String] {
        var of: [Int: [String]] = [:]
        for own in glyphs { of[own.note, default: []].append("\(String(own.code, radix: 16))@\(tenth(own.x)),\(tenth(own.y))") }
        // The lines of the staves are as long as the line.
        for own in strokes where !(own.note == -1 && own.y1 == own.y2 && own.x2 - own.x1 > 9000) { of[own.note, default: []].append("|\(tenth(own.x1)),\(tenth(own.y1))-\(own.x1 == own.x2 ? "" : tenth(own.x2)),\(own.y1 == own.y2 ? "" : tenth(own.y2))*\(own.width)") }
        for own in shapes { of[own.note, default: []].append("\(own.curved ? "curve" : "area") \(own.points.count) \(box(own.points))") }
        return ["from \(start) to \(end), \(tenth(height)) high, staves \(staves.map { tenth($0) }.joined(separator: " ")), edges \(edges.map { tenth($0) }.joined(separator: " "))", "columns " + columns.map { "\($0.tick):\(tenth($0.x))" }.joined(separator: " ")]
            + of.sorted { $0.key < $1.key }.map { "\($0.key): " + $0.value.joined(separator: " ") }
            + words.map { own in "word \(tenth(own.x)),\(tenth(own.y)) \(own.anchor) " + own.parts.map { "\"\($0.text)\" \($0.size)\($0.isMusic ? " music" : "")\($0.isBold ? " bold" : "")\($0.isItalic ? " italic" : "")" }.joined(separator: " + ") }
    }
    var inShort: String { "\(start) to \(end), \(tenth(height)) high, staves \(staves.map { tenth($0) }.joined(separator: " ")), \(glyphs.count) signs, \(strokes.count) strokes, \(shapes.count) curves, \(words.count) words, \(digest(inFull))" }
}

extension Piece {
    /// Without its lines.
    var head: String {
        "\(key.name) \(beats)/\(unit), exercise \(exercise), upbeat \(upbeat), \(ticks) long\(isEither ? ", even or swung" : ""), swings \(swings.map { "\($0.tick):\($0.unit)\($0.isMark ? "" : " unmarked")" }), counted \(counted.map { "\($0.start) \($0.metre.name)" }), "
            + "signs \(signs.map { "\($0.kind) \($0.staff) \($0.start)-\($0.end)" }), extras \(extras.map { "\($0.keys.sorted()) \($0.start)-\($0.end)" })\(sung.isEmpty ? "" : ", sung \(sung.map { "\($0.key) \($0.start)-\($0.end)" })")"
    }
    var inFull: [String] { [head] + notes.enumerated().map { "note \($0.offset): \($0.element.inFull)" } + lines.enumerated().flatMap { ["line \($0.offset)"] + $0.element.inFull } }
}

extension Engraving {
    var inFull: [String] {
        ["lines \(lines), missing \(missing.sorted()), reasons \(reasons.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }), unread \(unread.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" })",
         "spots " + spots.map { "\($0.bar).\($0.voice).\($0.event)\($0.pitch.map { ".\($0)" } ?? "")" }.joined(separator: " ")] + piece.inFull
    }
}
