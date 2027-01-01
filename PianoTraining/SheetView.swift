import SwiftUI

/// One line of a sheet that can be touched: which bar, and which note is nearest.
struct SheetLine: View {
    static let width = PlateLine.width
    /// So many heads of notes, each a space high, are as high as a line is wide.
    static let heads = width / Drawing.space

    let plate: Plate
    let number: Int
    /// The colour behind a bar, and the notes that are chosen.
    var tint: (Int) -> Color? = { _ in nil }
    var chosen: Set<Int> = [], hidden: Set<Int> = [], colors: [Int: Color] = [:]
    /// Where the bar that moves stands, in ticks, at a time.
    var position: ((Date) -> Double?)?
    var cursor = Cursor.notes
    var tap: ((Engraving.Spot?, Int) -> Void)?
    /// Notes are written next: a tap anywhere on the staff of an empty bar means its rest, not the bar.
    var fillsRests = false

    fileprivate var own: PlateLine { PlateLine(plate: plate, number: number) }
    private var line: Piece.Line { own.line }
    fileprivate var bars: Range<Int> { own.bars }

    var body: some View {
        let height = Double(line.height)
        GeometryReader { area in
            let scale = area.size.width / Self.width
            Canvas { context, _ in
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: Drawing.margin, y: 0)
                for bar in bars {
                    guard let color = tint(bar) else { continue }
                    context.fill(Path(roundedRect: own.box(bar), cornerRadius: Drawing.space / 2), with: .color(color))
                }
                plate.drawings[number].draw(in: context) { hidden.contains($0) ? nil : chosen.contains($0) ? .color(.accentColor) : colors[$0].map { .color($0) } ?? .foreground }
            }
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { value in
                let hit = own.tapped(value.location, width: area.size.width, fillsRests: fillsRests)
                tap?(hit.spot, hit.bar)
            }, isEnabled: tap != nil)
            .overlay {
                if let position {
                    MovingBar(line: line, width: Self.width) { date in own.cursor(position(date), cursor) }
                }
            }
        }
        .aspectRatio(Self.width / height, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Line \(number + 1), bars \(bars.lowerBound + 1) to \(bars.upperBound)")
    }

    /// The note at a place of the view, or the nearest one within so many spaces, and the bar.
    func hit(_ place: CGPoint, width: Double, reach: Double) -> (spot: Engraving.Spot?, bar: Int) { own.hit(place, width: width, reach: reach) }

    /// A line whose bars can be chosen (BarChoice.swift): each from above the upper staff to below the lower one.
    func stands(in places: BarPlaces) -> some View {
        stands(in: places, own.boxes)
    }

    /// The number of each bar above it: a tap chooses the bar. On a page to read, without a choice, they stand as in print.
    struct Numbers: View {
        let line: SheetLine
        var shown = BarNumbers.bars, chosen: Range<Int>?
        /// As printed editions number them.
        let name: (Int) -> Int
        var choose: ((Int) -> Void)?
        static let height = 28.0

        private var printed: [Int] { line.own.printed(shown, name) }

        var body: some View {
            if let choose { buttons(choose) } else if !printed.isEmpty {
                GeometryReader { area in
                    ForEach(printed, id: \.self) { bar in
                        Text("\(name(bar))").font(.footnote.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                            .offset(x: ((bar == line.bars.lowerBound ? 0 : line.own.span(bar).lowerBound) + Drawing.margin) * area.size.width / SheetLine.width)
                    }
                }
                .frame(height: 16)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("bar numbers")
            }
        }

        private func buttons(_ choose: @escaping (Int) -> Void) -> some View {
            GeometryReader { area in
                let scale = area.size.width / SheetLine.width
                ZStack(alignment: .topLeading) {
                    Color.clear
                    ForEach(line.bars, id: \.self) { bar in
                        let span = line.own.span(bar), isIn = chosen?.contains(bar) == true
                        Text(PlateLine.label(name(bar))).lineLimit(1).font(.footnote.monospacedDigit().weight(isIn ? .bold : .regular)).foregroundStyle(isIn ? Color.primary : .secondary)
                            .padding(.leading, 6).frame(width: max(24, (span.upperBound - span.lowerBound) * scale - 3), height: area.size.height, alignment: .leading)
                            .background(isIn ? Color.button : Color.track.opacity(0.35), in: .rect(cornerRadius: 5))
                            .offset(x: (span.lowerBound + Drawing.margin) * scale)
                    }
                }
                .contentShape(.rect)
                .gesture(SpatialTapGesture().onEnded { value in choose(line.own.bar(at: value.location.x / scale - Drawing.margin)) })
            }
            .frame(height: Self.height)
            // The bars themselves have their names (BarChoice.swift).
            .accessibilityHidden(true)
        }
    }
}
