import Charts
import SwiftUI

/// The notes, chords or keys with the most errors, in the session or since the first day.
struct ErrorsView: View {
    @Environment(Statistics.self) private var statistics
    let subject: Subject
    let rows: Int
    /// Of the bars: the one that is set for wrong notes.
    let color: Color
    @Binding var showsProgress: Bool
    /// Begin with all time when there is no session yet.
    var fallsBack = false
    @State private var all = false

    var body: some View {
        let ranked = subject.ranked(all ? statistics.allTime(subject) : statistics.session(subject)).filter { $0.tally.errors > 0 }.prefix(rows)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                Text("Most errors").font(.headline)
                Spacer(minLength: 0)
                Picker("Time", selection: $all) {
                    Text("Session").tag(false)
                    Text("All time").tag(true)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Button { showsProgress = true } label: {
                    Image(systemName: "chart.line.uptrend.xyaxis").font(.title3).frame(width: 44, height: 32).contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Progress")
            }
            if ranked.isEmpty { Text("No errors yet").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(ranked, id: \.name) { TallyRow(name: $0.name, tally: $0.tally, color: color, hasLongNames: ![.notes, .chords, .keys].contains(subject), most: ranked.map(\.tally.count).max()!) }
        }
        .frame(height: 36 + 28 * Double(rows), alignment: .top)
        .onAppear { if fallsBack { all = statistics.session(subject).isEmpty } }
    }
}

/// A bar as long as the number of answers, its red part the wrong ones.
struct TallyRow: View {
    let name: String
    let tally: Tally
    let color: Color
    var hasLongNames = false
    let most: Int

    var body: some View {
        let wrong = tally.errors.formatted(.number.precision(.fractionLength(0...1)))
        GeometryReader { area in
            let words = hasLongNames ? max(72, area.size.width * 0.4) : 72, room = max(0, area.size.width - words - 120)
            HStack(spacing: 12) {
                Text(name).bold().lineLimit(1).minimumScaleFactor(0.6).frame(width: words, alignment: .leading)
                HStack(spacing: 0) {
                    color.frame(width: room * tally.errors / Double(most))
                    Color.track.frame(width: room * tally.points / Double(most))
                }
                .clipShape(.rect(cornerRadius: 4))
                .frame(width: room, alignment: .leading)
                Text("\(wrong) of \(tally.count)").monospacedDigit().foregroundStyle(.secondary).frame(width: 96, alignment: .trailing)
            }
        }
        .font(.subheadline)
        .frame(height: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(wrong) of \(tally.count) wrong")
    }
}

/// The share of right answers on each day, of all or of one note, chord or key, and all of them with their errors.
struct ProgressSheet: View {
    @Environment(Statistics.self) private var statistics
    @Environment(\.dismiss) private var dismiss
    let subject: Subject
    let color: Color
    @State private var chosen: String?

    var body: some View {
        let ranked = subject.ranked(statistics.allTime(subject))
        let total = ranked.filter { chosen == nil || $0.name == chosen }.reduce(Tally()) { $0 + $1.tally }
        NavigationStack {
            PaperList {
                Section {
                    chart.frame(height: 220).padding(.vertical, 8)
                    Text(total.count == 0 ? "No answers yet"
                         : "All time: \((total.points / Double(total.count)).formatted(.percent.precision(.fractionLength(0)))) right of \(total.count)")
                } header: {
                    // As written: the heading's capitals would make another chord of it.
                    Text("Right by day" + (chosen.map { ": \($0)" } ?? "")).textCase(nil)
                }
                Section("Most errors, all time") {
                    ForEach(ranked, id: \.name) { row in
                        Button { chosen = chosen == row.name ? nil : row.name } label: {
                            TallyRow(name: row.name, tally: row.tally, color: color, hasLongNames: ![.notes, .chords, .keys].contains(subject), most: ranked.map(\.tally.count).max()!).padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(chosen == row.name ? Color.button.opacity(0.4) : Color.card)
                    }
                }
            }
            .navigationTitle(subject.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    private var chart: some View {
        let points: [(day: Date, share: Double)] = statistics.history(subject).compactMap { day, tallies in
            let sum = subject.ranked(tallies).filter { chosen == nil || $0.name == chosen }.reduce(Tally()) { $0 + $1.tally }
            return sum.count == 0 ? nil : (day, sum.points / Double(sum.count))
        }
        let now = Calendar.current.startOfDay(for: .now), week = Calendar.current.date(byAdding: .day, value: -6, to: now)!
        return Chart(points, id: \.day) { point in
            LineMark(x: .value("Day", point.day), y: .value("Right", point.share))
            PointMark(x: .value("Day", point.day), y: .value("Right", point.share))
                .annotation(position: .top) {
                    if points.count <= 10 { Text(point.share, format: .percent.precision(.fractionLength(0))).font(.caption) }
                }
        }
        .chartXScale(domain: min(points.first?.day ?? week, week)...now.addingTimeInterval(43200), range: .plotDimension(padding: 24))
        .chartYScale(domain: 0...1, range: .plotDimension(padding: 12))
        .chartYAxis { AxisMarks(format: .percent.precision(.fractionLength(0)), values: [0, 0.25, 0.5, 0.75, 1]) }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 7)) { AxisGridLine(); AxisValueLabel(format: .dateTime.day().month()) } }
    }
}
