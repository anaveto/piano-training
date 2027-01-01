import SwiftUI

/// Over a line of music, where it goes back for a repeat, or on at another place of the page: from which bar.
struct WayMarks: View {
    static func height(_ type: DynamicTypeSize) -> Double { 30 * type.marks }
    @Environment(\.dynamicTypeSize) private var type
    let ways: [Passage.Way]
    let line: Piece.Line
    let width: Double

    /// Nothing where the line has none.
    init?(_ row: SightReader.Row, width: Double) {
        ways = row.passage.ways.filter { $0.start >= row.line.start && $0.start < row.line.end }
        (line, self.width) = (row.line, width)
        if ways.isEmpty { return nil }
    }

    var body: some View {
        Canvas { context, size in
            let scale = size.width / (Drawing.margin + width)
            var from = 0.0
            func text(_ way: Passage.Way, _ size: Double) -> GraphicsContext.ResolvedText {
                context.resolve(Text("\(Image(systemName: way.isBack ? "arrow.uturn.backward" : "arrow.right")) \(way.name)").font(.system(size: size, weight: .semibold)))
            }
            func wide(_ text: GraphicsContext.ResolvedText) -> Double { text.measure(in: CGSize(width: 10_000, height: 100)).width }
            // Smaller where all of them would not stand beside each other.
            let one = 19 * type.marks, letters = min(one, one * (size.width - 28 * Double(ways.count)) / ways.reduce(0) { $0 + wide(text($1, one)) }), height = Self.height(type)
            for way in ways {
                let text = text(way, letters)
                let wide = wide(text) + 20, x = max(from, min((Drawing.margin + Self.left(way, line)) * scale, size.width - wide))
                context.fill(Path(roundedRect: CGRect(x: x, y: 1, width: wide, height: height - 2), cornerRadius: 8), with: .color(.way))
                context.draw(text, at: CGPoint(x: x + 10, y: height / 2), anchor: .leading)
                from = x + wide + 8
            }
        }
        .frame(height: Self.height(type))
        .accessibilityElement()
        .accessibilityLabel(ways.map(\.name).joined(separator: ", "))
    }

    /// The bar line before it, at the beginning of a line its clef.
    private static func left(_ way: Passage.Way, _ line: Piece.Line) -> Double { way.start <= line.start ? 0 : line.edges.last { $0 < line.x(Double(way.start)) } ?? 0 }

    /// The ground under these bars in a line of the music.
    static func grounds(_ row: SightReader.Row) -> [CGRect] {
        let line = row.line
        guard let top = line.staves.first, let bottom = line.staves.last, let end = line.edges.last else { return [] }
        return row.passage.ways.filter { $0.start < line.end && $0.end > line.start }.map { way in
            let left = left(way, line), right = way.end >= line.end ? end : line.edges.last { $0 < line.x(Double(way.end)) } ?? end
            return CGRect(x: left, y: Double(top) - 2 * Drawing.space, width: right - left, height: Double(bottom - top) + 8 * Drawing.space)
        }
    }
}
