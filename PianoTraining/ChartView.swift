import SwiftUI

/// A song as a page of numbers, as bands write it: four bars to a line, a number for each bar; those that share a bar are underlined, and where they do not share it evenly, each has as many strokes as beats. The bar that is played is
/// marked, and each takes its colour once it is over. The key is said before the start, and no more while it goes on.
struct ChartView: View {
    let row: SightReader.Row
    let reader: SightReader
    let settings: Settings

    static let line = 60.0, head = 48.0
    /// The bars of its lines, as far as they begin in this line of the music, which nobody sees.
    static func lines(_ row: SightReader.Row) -> [Range<Int>] {
        let chart = row.passage.tapping?.chart ?? []
        return stride(from: 0, to: chart.count, by: 4).filter { Double(chart[$0].tick) >= Double(row.line.start) && Double(chart[$0].tick) < Double(row.line.end) }.map { $0..<min($0 + 4, chart.count) }
    }
    /// How high it is, with the key above it.
    static func height(_ row: SightReader.Row) -> Double { line * Double(lines(row).count) + (row.line.start == 0 ? head : 0) }

    private var passage: Passage { row.passage }
    private var chart: [(tick: Int, names: [String], chords: [String], strokes: [Int])] { passage.tapping?.chart ?? [] }
    private var colored: Bool { settings.noteColors || settings.asksVerdict(reader.course.subject) }

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.05, paused: reader.phase != .playing)) { timeline in
            // The date makes each frame a new one.
            let _ = timeline.date, now = reader.tick(of: passage)
            VStack(alignment: .leading, spacing: 0) {
                if row.line.start == 0 {
                    Text("In \(passage.piece.key.name), \(passage.piece.beats)/\(passage.piece.unit)").font(.title.bold()).frame(height: Self.head).opacity(now == nil || passage.tapping?.isHeard == true ? 1 : 0)
                }
                ForEach(Self.lines(row), id: \.lowerBound) { bars in
                    HStack(spacing: 0) {
                        ForEach(0..<4, id: \.self) { place in
                            if bars.contains(bars.lowerBound + place) { bar(bars.lowerBound + place, now) } else { Color.clear }
                        }
                    }
                    .frame(height: Self.line)
                }
            }
        }
    }

    private func end(_ bar: Int) -> Int { bar + 1 < chart.count ? chart[bar + 1].tick : passage.piece.ticks }

    private func bar(_ bar: Int, _ now: Double?) -> some View {
        let own = chart[bar], isNow = settings.showsBar && now.map { $0 >= Double(own.tick) && $0 < Double(end(bar)) } == true, mark = self.mark(bar)
        return VStack(spacing: 1) {
            HStack(spacing: 18) { 
                ForEach(own.names.indices, id: \.self) { place in
                    Text(own.names[place]).overlay(alignment: .top) {
                        if own.strokes.indices.contains(place) { HStack(spacing: 4) { ForEach(0..<own.strokes[place], id: \.self) { _ in Rectangle().frame(width: 1.5, height: 6) } }.fixedSize() }
                    }
                }
            }
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(mark.map(settings.color) ?? Color.primary)
                .lineLimit(1).minimumScaleFactor(0.4)
                .overlay(alignment: .bottom) { if own.names.count > 1 { Rectangle().fill(Color.primary).frame(height: 1.5).offset(y: 1) } }
            // What was meant, where it did not go well.
            Text(mark == nil || mark == .right ? " " : own.chords.joined(separator: "  ")).font(.system(size: 15)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.5)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(isNow ? Color.accentColor.opacity(0.22) : .clear, in: .rect(cornerRadius: 8))
        .overlay(alignment: .leading) { Rectangle().fill(Color.track).frame(width: 1.5, height: 34) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bar \(bar + 1): " + own.names.indices.map { own.strokes.isEmpty ? own.names[$0] : "\(own.names[$0]) for \(counted(own.strokes[$0], "beat"))" }.joined(separator: ", "))
        .accessibilityValue(mark.map { $0 == .right ? "right" : $0 == .off ? "partly right" : "wrong" } ?? "")
    }

    /// The colour of a bar that is over: green with every note right, red with less than half of them.
    private func mark(_ bar: Int) -> Mark? {
        guard colored else { return nil }
        let from = chart[bar].tick, to = end(bar), notes = passage.piece.notes.indices.filter { passage.piece.notes[$0].key > 0 && passage.piece.notes[$0].start >= from && passage.piece.notes[$0].start < to }
        let marks = notes.compactMap { passage.shown($0) }
        guard !marks.isEmpty, marks.count == notes.count else { return nil }
        let right = marks.filter { $0 == .right }.count, isClean = !passage.extras.contains { $0.tick >= Double(from) && $0.tick < Double(to) }
        return right == marks.count && isClean ? .right : 2 * marks.filter { $0 == .wrong }.count > marks.count ? .wrong : .off
    }
}
