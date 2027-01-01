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
        let ranked = statistics.errors(subject, all: all, told: told, rows: rows)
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
            if ranked.isEmpty { Text(statistics.noErrors(subject, told: told)).font(.subheadline).foregroundStyle(.secondary) }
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
            let size = UIFont.size(.subheadline, min(type, Self.largest))
            name = UIFont.boldSystemFont(ofSize: size).widest(rows.map(\.name))
            number = UIFont.monospacedDigitSystemFont(ofSize: size, weight: .regular).widest(rows.map(\.tally.wrong))
            most = max(1, rows.map(\.tally.count).max() ?? 1)
        }
    }
    let name: String
    let tally: Tally
    let color: Color
    let table: Table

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
        .accessibilityLabel("\(name): \(tally.wrong) wrong")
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
    private var number: some View { Text(tally.wrong).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).frame(width: table.number, alignment: .trailing) }
}

extension UIFont {
    /// How large a style of text is.
    static func size(_ style: TextStyle, _ type: DynamicTypeSize) -> Double {
        preferredFont(forTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(type))).pointSize
    }
    /// The width of the widest of them in one line.
    func widest(_ texts: [String]) -> Double { texts.map { ($0 as NSString).size(withAttributes: [.font: self]).width.rounded(.up) + 1 }.max() ?? 0 }
    /// The same of their words: with less room than this one of them would break.
    func widestWord(_ texts: [String]) -> Double { widest(texts.flatMap { $0.split(separator: " ").map(String.init) }) }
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
    /// Of Sight reading, Chord notation and Notes and chords by ear, for what is known.
    var course: Course?
    @State private var chosen: String?

    var body: some View {
        let sums = AnswerSums(statistics: statistics, subject: subject, chosen: chosen), parts = sums.parts
        PaperList {
            Section {
                chart(sums.points).frame(height: 220).padding(.vertical, 8)
                Text(sums.total)
            } header: {
                // As written: the heading's capitals would make another chord of it.
                Text(sums.heading).textCase(chosen == nil ? .uppercase : nil)
            }
            if let course, subject == .keys, !course.curve.isEmpty { ReadingLevels(course: course) }
            if let course, subject == .chords { Section { LabeledContent("Reads the symbols of tunes", value: "up to level \(course.settings.symbolLevel(of: course.items(.known)))") } }
            if let course, subject == .notes { Section { LabeledContent("Chords of tunes known by ear", value: course.tuneChords) } }
            if !parts.isEmpty { Section("By what is asked") { rows(parts) } }
            Section("Most errors, all time") { rows(subject.ranked(statistics.allTime(subject))) }
        }
        .font(.title3)
        .navigationTitle(subject.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func rows(_ ranked: [(name: String, tally: Tally)]) -> some View {
        let table = TallyRow.Table(ranked, type)
        return ForEach(ranked, id: \.name) { row in
            Button { chosen = AnswerSums(statistics: statistics, subject: subject, chosen: chosen).tapped(row.name) } label: {
                TallyRow(name: row.name, tally: row.tally, color: color, table: table).padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            .listRowBackground(chosen == row.name ? Color.button.opacity(0.4) : Color.card)
        }
    }

    private func chart(_ points: [(day: Date, value: Double)]) -> some View {
        DayLine(name: "Right", points: points, range: 0...1, step: 0.25) { value, _ in value.formatted(.percent.precision(.fractionLength(0))) }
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
        let range = DayRange(points: points)
        Chart(points, id: \.day) { point in
            LineMark(x: .value("Day", point.day), y: .value(name, point.value))
            PointMark(x: .value("Day", point.day), y: .value(name, point.value))
                .annotation(position: .top) { if range.isNumbered { Text(text(point.value, false)).font(.footnote) } }
        }
        .chartXScale(domain: range.days, range: .plotDimension(startPadding: 24, endPadding: 40))
        .chartYScale(domain: self.range, range: .plotDimension(padding: 12))
        .chartYAxis { AxisMarks(values: .stride(by: step)) { mark in AxisGridLine(); AxisValueLabel { if let value = mark.as(Double.self) { Text(text(value, true)).font(.footnote) } } } }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 7)) { AxisGridLine(); AxisValueLabel(format: .dateTime.day().month()).font(.footnote) } }
    }
}

/// Sight reading: the level that is read on each day, and what is harder for the reader than its level says.
private struct ReadingLevels: View {
    let course: Course
    @State private var style: String?

    var body: some View {
        Section("Your level to read") {
            DayLine(name: "Level", points: course.points(style), range: Scale.reading.range, step: 3) { $0.formatted(.number.precision(.fractionLength($1 ? 0 : 1))) }
            .frame(height: 200).padding(.vertical, 8)
            Picker("Style", nil, selection: $style) {
                Text("All, on average").tag(String?.none)
                ForEach(course.styles, id: \.name) { Text($0.words).tag(String?.some($0.name)) }
            }
            .pickerStyle(.menu)
        }
        let differences = course.differences
        if !differences.isEmpty {
            Section {
                ForEach(differences, id: \.name) { LabeledContent($0.name.capitalizedFirst, value: $0.words) }
            } header: {
                Text("Harder or easier for you than their level")
            } footer: {
                Text("In levels, from the last \(course.extractsRead) extracts. The automatic mode goes by this.")
            }
        }
    }
}
