import Charts
import SwiftUI

/// The notes, chords or keys with the most errors, in the session or since the first day.
struct ErrorsView: View {
    @Environment(Statistics.self) private var statistics
    @Environment(\.told) private var told
    let subject: Subject
    let rows: Int
    /// Of the bars: the one that is set for wrong notes.
    let color: Color
    @Binding var showsProgress: Bool
    /// Begin with all time when there is no session yet.
    var fallsBack = false
    /// Where the page keeps the choice between the session and all time.
    var showsAll: Binding<Bool>?
    @State private var own = false
    /// The height of a row and of the space before it.
    static let row = 28.0

    private var all: Bool { (showsAll ?? $own).wrappedValue }

    var body: some View {
        let ranked = subject.ranked(all ? told?.all ?? statistics.allTime(subject) : told?.session ?? statistics.session(subject)).filter { $0.tally.errors > 0 }.prefix(rows)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                Text("Most errors").font(.headline).lineLimit(1).minimumScaleFactor(0.5)
                Spacer(minLength: 0)
                Picker("Time", nil, selection: showsAll ?? $own) {
                    Text("Session").tag(false)
                    Text("All time").tag(true)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Button { showsProgress = true } label: {
                    Image(systemName: "chart.line.uptrend.xyaxis").font(.title3).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.borderless).padding(.vertical, -6)
                .accessibilityLabel("Progress")
            }
            if ranked.isEmpty { Text(told != nil && told?.session != statistics.session(subject) ? "Shown in a pause: here they would tell the answer" : "No errors yet").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(ranked, id: \.name) { TallyRow(name: $0.name, tally: $0.tally, color: color, hasLongNames: subject.hasLongNames(ranked.map(\.name)), most: ranked.map(\.tally.count).max()!) }
        }
        .frame(minHeight: 36 + Self.row * Double(rows), alignment: .top)
        // Its line of choices has no room for larger words, and the more height it takes the fewer rows there are.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onAppear { if fallsBack { own = statistics.session(subject).isEmpty } }
    }
}

private extension Subject {
    /// Notes, chords and keys have short ones; Notes and chords by ear has both.
    func hasLongNames(_ names: [String]) -> Bool { self == .notes ? names.contains { $0.count > 3 } : ![.chords, .keys].contains(self) }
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
            let words = hasLongNames ? max(96, area.size.width * 0.4) : 96, room = max(0, area.size.width - words - 120)
            HStack(spacing: 12) {
                Text(name).bold().lineLimit(1).minimumScaleFactor(0.87).frame(width: words, alignment: .leading)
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
        // A row is as high as this for every text: larger words would lie on the next one.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
    /// Of Sight reading, for the levels.
    var course: Course?
    @State private var chosen: String?

    var body: some View {
        let ranked = subject.ranked(statistics.allTime(subject))
        let total = sum(statistics.allTime(subject))
        NavigationStack {
            PaperList {
                Section {
                    chart.frame(height: 220).padding(.vertical, 8)
                    Text(total.count == 0 ? "No answers yet"
                         : "All time: \((total.points / Double(total.count)).formatted(.percent.precision(.fractionLength(0)))) right of \(total.count)")
                } header: {
                    // As written: the heading's capitals would make another chord of it.
                    Text("Right by day" + (chosen.map { ": \($0)" } ?? "")).textCase(chosen == nil ? .uppercase : nil)
                }
                if let course, subject == .keys, !course.curve.isEmpty { ReadingLevels(course: course) }
                let parts = subject == .theory ? Quiz.Kind.Part.allCases.map { (name: $0.rawValue, tally: sum(statistics.allTime(subject), of: $0.rawValue)) }.filter { $0.tally.count > 0 } : []
                if !parts.isEmpty { Section("By what is asked") { rows(parts) } }
                Section("Most errors, all time") { rows(ranked) }
            }
            .font(.title3)
            .navigationTitle(subject.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    /// What one row counts; all of them without one. A part of Theory has the questions of several.
    private func sum(_ tallies: [String: Tally], of name: String? = nil) -> Tally {
        let name = name ?? chosen
        if let part = name.flatMap(Quiz.Kind.Part.init) { return tallies.filter { Quiz.kind($0.key)?.part == part }.values.reduce(Tally(), +) }
        return subject.ranked(tallies).filter { name == nil || $0.name == name }.reduce(Tally()) { $0 + $1.tally }
    }

    private func rows(_ ranked: [(name: String, tally: Tally)]) -> some View {
        ForEach(ranked, id: \.name) { row in
            Button { chosen = chosen == row.name ? nil : row.name } label: {
                TallyRow(name: row.name, tally: row.tally, color: color, hasLongNames: subject.hasLongNames(ranked.map(\.name)), most: ranked.map(\.tally.count).max()!).padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            .listRowBackground(chosen == row.name ? Color.button.opacity(0.4) : Color.card)
        }
    }

    private var chart: some View {
        let points: [(day: Date, share: Double)] = statistics.history(subject).compactMap { day, tallies in
            let sum = self.sum(tallies)
            return sum.count == 0 ? nil : (day, sum.points / Double(sum.count))
        }
        let now = Calendar.current.startOfDay(for: .practice), week = Calendar.current.date(byAdding: .day, value: -6, to: now)!
        return Chart(points, id: \.day) { point in
            LineMark(x: .value("Day", point.day), y: .value("Right", point.share))
            PointMark(x: .value("Day", point.day), y: .value("Right", point.share))
                .annotation(position: .top) {
                    if points.count <= 10 { Text(point.share, format: .percent.precision(.fractionLength(0))).font(.footnote) }
                }
        }
        .chartXScale(domain: min(points.first?.day ?? week, week)...now.addingTimeInterval(43200), range: .plotDimension(startPadding: 24, endPadding: 40))
        .chartYScale(domain: 0...1, range: .plotDimension(padding: 12))
        .chartYAxis { AxisMarks(values: [0, 0.25, 0.5, 0.75, 1]) { AxisGridLine(); AxisValueLabel(format: FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0))).font(.footnote) } }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 7)) { AxisGridLine(); AxisValueLabel(format: .dateTime.day().month()).font(.footnote) } }
    }
}

/// Sight reading: the level that is read on each day, and what is harder for the reader than its level says.
private struct ReadingLevels: View {
    let course: Course
    @State private var style: String?

    private struct Point: Identifiable { let id: Date, level: Double }

    private var points: [Point] {
        let first = DateComponents(calendar: .current, year: 2026, month: 1, day: 1).date!
        return course.curve.compactMap { own in
            let level = style.map { own.levels[$0] } ?? own.reader ?? (own.levels.isEmpty ? nil : own.levels.values.reduce(0, +) / Double(own.levels.count))
            return level.map { Point(id: Calendar.current.date(byAdding: .day, value: own.day, to: first)!, level: Scale.reading.level($0)) }
        }
    }

    var body: some View {
        let points = points, now = Calendar.current.startOfDay(for: .practice), week = Calendar.current.date(byAdding: .day, value: -6, to: now)!
        Section("Your level to read") {
            Chart(points) { point in
                LineMark(x: .value("Day", point.id), y: .value("Level", point.level))
                PointMark(x: .value("Day", point.id), y: .value("Level", point.level))
                    .annotation(position: .top) { if points.count <= 10 { Text(point.level, format: .number.precision(.fractionLength(1))).font(.footnote) } }
            }
            .chartXScale(domain: min(points.first?.id ?? week, week)...now.addingTimeInterval(43200), range: .plotDimension(startPadding: 24, endPadding: 40))
            .chartYScale(domain: Scale.reading.range, range: .plotDimension(padding: 12))
            .chartYAxis { AxisMarks(values: .stride(by: 3)) { AxisGridLine(); AxisValueLabel().font(.footnote) } }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 7)) { AxisGridLine(); AxisValueLabel(format: .dateTime.day().month()).font(.footnote) } }
            .frame(height: 200).padding(.vertical, 8)
            Picker("Style", nil, selection: $style) {
                Text("All, on average").tag(String?.none)
                ForEach(course.levels.keys.sorted(), id: \.self) { own in Text("\(own), \(Scale.reading.number(course.levels[own]!))").tag(String?.some(own)) }
            }
            .pickerStyle(.menu)
        }
        if let fit = course.fit, !gaps(fit).isEmpty {
            Section {
                ForEach(gaps(fit), id: \.name) { gap in
                    LabeledContent(gap.name.capitalizedFirst, value: "\(abs(steps(gap.off)).formatted(.number.precision(.fractionLength(1)))) \(gap.off > 0 ? "harder" : "easier"), \(gap.count) extracts")
                }
            } header: {
                Text("Harder or easier for you than their level")
            } footer: {
                Text("In levels, from the last \(course.extractsRead) extracts. The automatic mode goes by this.")
            }
        }
    }

    /// On the scale, from the level that is read now.
    private func steps(_ off: Double) -> Double {
        let now = course.reader ?? 1
        return Scale.reading.level(now + max(0, off)) - Scale.reading.level(now + min(0, off))
    }

    /// What makes a difference and was met often enough.
    private func gaps(_ fit: Fit) -> [(name: String, off: Double, count: Int)] {
        zip(Library.difficulties + ["seven signs in the key"], zip(fit.weights, fit.counts)).map { ($0, $1.0, $1.1) }.filter { abs($0.1) >= 0.15 && $0.2 >= 10 }.sorted { $0.1 > $1.1 }
    }
}
