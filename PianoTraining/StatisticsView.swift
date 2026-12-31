import Charts
import SwiftUI

/// The notes, chords or keys with the most errors, in the session or since the first day.
struct ErrorsView: View {
    @Environment(Statistics.self) private var statistics
    @Environment(\.told) private var told
    @Environment(\.dynamicTypeSize) private var type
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
            let table = TallyRow.Table(Array(ranked), type)
            ForEach(ranked, id: \.name) { TallyRow(name: $0.name, tally: $0.tally, color: color, table: table) }
        }
        .frame(minHeight: 36 + Self.row * Double(rows), alignment: .top)
        // Its line of choices has no room for larger words, and the more height it takes the fewer rows there are.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onAppear { if fallsBack { own = statistics.session(subject).isEmpty } }
    }
}

/// A bar as long as the number of answers, its red part the wrong ones.
struct TallyRow: View {
    /// What all rows of one table have in common: the width of their names and of their numbers, and the longest bar.
    struct Table {
        /// A row is as high as this for every text: larger words would lie on the next one.
        static let largest = DynamicTypeSize.xxLarge
        let name: Double, number: Double, most: Int

        init(_ rows: [(name: String, tally: Tally)], _ type: DynamicTypeSize) {
            let size = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(min(type, Self.largest)))).pointSize
            func widest(_ words: [String], _ font: UIFont) -> Double { words.map { ($0 as NSString).size(withAttributes: [.font: font]).width.rounded(.up) + 1 }.max() ?? 0 }
            name = widest(rows.map(\.name), .boldSystemFont(ofSize: size))
            number = widest(rows.map { TallyRow.number($0.tally) }, .monospacedDigitSystemFont(ofSize: size, weight: .regular))
            most = max(1, rows.map(\.tally.count).max() ?? 1)
        }
    }
    let name: String
    let tally: Tally
    let color: Color
    let table: Table

    static func number(_ tally: Tally) -> String { "\(tally.errors.formatted(.number.precision(.fractionLength(0...1)))) of \(tally.count.formatted())" }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                Text(name).bold().lineLimit(1).frame(width: table.name, alignment: .leading)
                bar
                number
            }
            // Where a bar would have no room beside the name it stands below it.
            VStack(alignment: .leading, spacing: 2) {
                Text(name).bold().fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) { bar; number }
            }
        }
        .font(.subheadline)
        .dynamicTypeSize(...Table.largest)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(Self.number(tally)) wrong")
    }

    private var bar: some View {
        GeometryReader { area in
            HStack(spacing: 0) {
                color.frame(width: area.size.width * tally.errors / Double(table.most))
                Color.track.frame(width: area.size.width * tally.points / Double(table.most))
            }
            .clipShape(.rect(cornerRadius: 4))
        }
        .frame(minWidth: 80, idealWidth: 80, maxWidth: .infinity).frame(height: 20)
    }
    private var number: some View { Text(Self.number(tally)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).frame(width: table.number, alignment: .trailing) }
}

/// The progress of a training above its own page.
struct ProgressSheet: View {
    @Environment(\.dismiss) private var dismiss
    let subject: Subject
    let color: Color
    var course: Course?

    var body: some View { NavigationStack { ProgressPage(subject: subject, color: color, course: course).toolbar { Button("Done") { dismiss() } } } }
}

/// The share of right answers on each day, of all or of one note, chord or key, and all of them with their errors.
struct ProgressPage: OpenPage {
    @Environment(Statistics.self) private var statistics
    @Environment(\.dynamicTypeSize) private var type
    let subject: Subject
    nonisolated var page: String { subject.rawValue }
    let color: Color
    /// Of Sight reading and Chord notation, for the levels.
    var course: Course?
    @State private var chosen: String?

    var body: some View {
        let ranked = subject.ranked(statistics.allTime(subject))
        let total = sum(statistics.allTime(subject))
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
            if let course, subject == .chords { Section { LabeledContent("Reads the symbols of tunes", value: "up to level \(course.settings.symbolLevel(of: course.items(.known)))") } }
            let parts = subject == .theory ? Quiz.Kind.Part.allCases.map { (name: $0.rawValue, tally: sum(statistics.allTime(subject), of: $0.rawValue)) }.filter { $0.tally.count > 0 } : []
            if !parts.isEmpty { Section("By what is asked") { rows(parts) } }
            Section("Most errors, all time") { rows(ranked) }
        }
        .font(.title3)
        .navigationTitle(subject.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// What one row counts; all of them without one. A part of Theory has the questions of several.
    private func sum(_ tallies: [String: Tally], of name: String? = nil) -> Tally {
        let name = name ?? chosen
        if let part = name.flatMap(Quiz.Kind.Part.init) { return tallies.filter { Quiz.kind($0.key)?.part == part }.values.reduce(Tally(), +) }
        return subject.ranked(tallies).filter { name == nil || $0.name == name }.reduce(Tally()) { $0 + $1.tally }
    }

    private func rows(_ ranked: [(name: String, tally: Tally)]) -> some View {
        let table = TallyRow.Table(ranked, type)
        return ForEach(ranked, id: \.name) { row in
            Button { chosen = chosen == row.name ? nil : row.name } label: {
                TallyRow(name: row.name, tally: row.tally, color: color, table: table).padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            .listRowBackground(chosen == row.name ? Color.button.opacity(0.4) : Color.card)
        }
    }

    private var chart: some View {
        let points: [(day: Date, value: Double)] = statistics.history(subject).compactMap { day, tallies in
            let sum = self.sum(tallies)
            return sum.count == 0 ? nil : (day, sum.points / Double(sum.count))
        }
        return DayLine(name: "Right", points: points, range: 0...1, step: 0.25) { value, _ in value.formatted(.percent.precision(.fractionLength(0))) }
    }
}

/// One value for each day that has one, as a line; up to ten have their number beside them.
private struct DayLine: View {
    let name: String
    let points: [(day: Date, value: Double)]
    let range: ClosedRange<Double>, step: Double
    /// Of a value, or beside a line of the chart.
    let text: (_ value: Double, _ isLine: Bool) -> String

    var body: some View {
        let now = Calendar.current.startOfDay(for: .practice), week = Calendar.current.date(byAdding: .day, value: -6, to: now)!
        Chart(points, id: \.day) { point in
            LineMark(x: .value("Day", point.day), y: .value(name, point.value))
            PointMark(x: .value("Day", point.day), y: .value(name, point.value))
                .annotation(position: .top) { if points.count <= 10 { Text(text(point.value, false)).font(.footnote) } }
        }
        .chartXScale(domain: min(points.first?.day ?? week, week)...now.addingTimeInterval(43200), range: .plotDimension(startPadding: 24, endPadding: 40))
        .chartYScale(domain: range, range: .plotDimension(padding: 12))
        .chartYAxis { AxisMarks(values: .stride(by: step)) { mark in AxisGridLine(); AxisValueLabel { if let value = mark.as(Double.self) { Text(text(value, true)).font(.footnote) } } } }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 7)) { AxisGridLine(); AxisValueLabel(format: .dateTime.day().month()).font(.footnote) } }
    }
}

/// Sight reading: the level that is read on each day, and what is harder for the reader than its level says.
private struct ReadingLevels: View {
    let course: Course
    @State private var style: String?

    private var points: [(day: Date, value: Double)] {
        let first = DateComponents(calendar: .current, year: 2026, month: 1, day: 1).date!
        return course.curve.compactMap { own in
            let level = style.map { own.levels[$0] } ?? own.reader ?? (own.levels.isEmpty ? nil : own.levels.values.reduce(0, +) / Double(own.levels.count))
            return level.map { (Calendar.current.date(byAdding: .day, value: own.day, to: first)!, Scale.reading.level($0)) }
        }
    }

    var body: some View {
        Section("Your level to read") {
            DayLine(name: "Level", points: points, range: Scale.reading.range, step: 3) { $0.formatted(.number.precision(.fractionLength($1 ? 0 : 1))) }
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
