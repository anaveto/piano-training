import Charts
import SwiftUI

struct Card: ViewModifier {
    /// On its side the screen has little height.
    var isLow = false

    func body(content: Content) -> some View {
        content.padding(.horizontal, 20).padding(.vertical, isLow ? 12 : 20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.card, in: .rect(cornerRadius: 16))
    }
}

/// A card of the home screen: its title and the one number that matters; a tap on them opens the rest, and closes it.
struct HomeCard<Short: View, Content: View>: View {
    let title: String, value: String
    @Binding var isOpen: Bool
    /// What stands there while it is closed.
    @ViewBuilder let short: Short
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { isOpen.toggle() } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    // One under the other where they have no room beside each other: in a small window with large text their words broke.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(title).bold()
                            Spacer(minLength: 0)
                            Text(value).monospacedDigit().multilineTextAlignment(.trailing)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(title).bold()
                            Text(value).monospacedDigit()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    UnfoldSign(isOpen: isOpen)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(title): \(value)")
            .accessibilityValue(isOpen ? "expanded" : "collapsed")
            if isOpen { content } else { short }
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: 16))
        // What opens grows out of its card and does not fly over the others.
        .clipped()
    }
}

extension Settings {
    /// How parts of a page open, close and move.
    var moving: Animation? { motion > 0 ? .easeInOut(duration: motion) : nil }
}

/// The time of each of the last seven days; opened, how much of it each training had, today and in all of them, how far it is on the way to its target of today, and the ways to all the numbers.
struct WeekView: View {
    /// Of what was wrong.
    let wrong: Color
    @Environment(Statistics.self) private var statistics
    let courses: Courses
    let subjects: [Subject]
    @Binding var isOpen: Bool
    /// Of the names of a category with their times, where two of them stand beside each other.
    @ScaledMetric(relativeTo: .subheadline) private var wide = 345.0
    /// The least that a day needs in the row of seven.
    @ScaledMetric(relativeTo: .body) private var narrow = 37.0

    private var time: PracticeWeek { .init(statistics: statistics, subjects: subjects) }

    /// The check mark stands before the number, so that all numbers end under each other.
    private func checked(_ text: String, _ isReached: Bool, wraps: Bool = false) -> some View {
        HStack(spacing: 4) {
            if isReached { Image(systemName: "checkmark.circle.fill").foregroundStyle(.good) }
            Text(text)
        }
        .fixedSize(horizontal: !wraps, vertical: true)
    }

    /// How far it is on the way to its target of today.
    @ViewBuilder private func bar(_ subject: Subject) -> some View {
        if let way = time.way(subject) {
            GeometryReader { area in
                Capsule().fill(Color.track.opacity(0.6))
                    .overlay(alignment: .leading) { Capsule().fill(subject.color).frame(width: way > 0 ? max(area.size.height, area.size.width * way) : 0) }
            }
            .frame(height: 6).padding(.leading, 20).accessibilityHidden(true)
        }
    }

    private func title(_ subject: Subject) -> some View {
        HStack(spacing: 8) {
            Circle().fill(subject.color).frame(width: 12, height: 12)
            Text(subject.title).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
    }

    @ViewBuilder private func todays(_ subject: Subject, wraps: Bool = false) -> some View {
        if let today = time.today(subject), let spoken = time.spokenToday(subject) {
            checked(today, statistics.isReached(subject, on: .practice), wraps: wraps).accessibilityElement(children: .ignore).accessibilityLabel(spoken)
        } else { Text("–").accessibilityHidden(true) }
    }

    private func week(_ subject: Subject, _ days: [Date], wraps: Bool = false) -> some View {
        Text(time.sum([subject], days)).fixedSize(horizontal: !wraps, vertical: true).accessibilityLabel(time.spokenWeek(subject, days))
    }

    @ViewBuilder private func row(_ subject: Subject, _ days: [Date]) -> some View {
        GridRow {
            title(subject)
            todays(subject)
            week(subject, days)
        }
        .foregroundStyle(.primary)
        bar(subject)
    }

    /// Where a name has no room beside its times: over them, whole, in as many lines as it needs. `isBeside`: today and the week in one line, else each in its own.
    private func stacked(isBeside: Bool, _ days: [Date]) -> some View {
        func times(_ today: some View, _ week: some View) -> some View {
            let way = isBeside ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            return way {
                HStack(alignment: .firstTextBaseline, spacing: 8) { Text("Today").foregroundStyle(.secondary).accessibilityHidden(true); today }.frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .firstTextBaseline, spacing: 8) { Text("7 days").foregroundStyle(.secondary).accessibilityHidden(true); week }
            }
        }
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(Category.of(subjects)) { category in
                let own = category.among(subjects)
                VStack(alignment: .leading, spacing: 4) {
                    Text(category.rawValue).frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    times(Text(time.sum(own, [.practice])), Text(time.sum(own, days)))
                }
                .bold()
                ForEach(own) { subject in
                    VStack(alignment: .leading, spacing: 4) {
                        title(subject).frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity)
                        times(todays(subject, wraps: !isBeside), week(subject, days, wraps: !isBeside)).padding(.leading, 20)
                        bar(subject)
                    }
                }
            }
        }
        .monospacedDigit().lineLimit(nil).minimumScaleFactor(1)
    }

    /// The categories beside each other, each with its times over those of its trainings. Only a name gives way where it is narrow: the grid would make lines and numbers smaller though there is room.
    private func sums(_ count: Int, _ days: [Date]) -> some View {
        let all = Category.of(subjects)
        return HStack(alignment: .top, spacing: 24) {
            ForEach(0..<count, id: \.self) { column in
                Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 6) {
                    GridRow {
                        Color.clear.frame(maxWidth: .infinity).frame(height: 1)
                        Text("Today").fixedSize()
                        Text("7 days").fixedSize()
                    }
                    .foregroundStyle(.secondary).accessibilityHidden(true)
                    ForEach(Array(stride(from: column, to: all.count, by: count)), id: \.self) { index in
                        let own = all[index].among(subjects)
                        GridRow {
                            Text(all[index].rawValue).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                            Text(time.sum(own, [.practice])).fixedSize()
                            Text(time.sum(own, days)).fixedSize()
                        }
                        .bold().padding(.top, index < count ? 0 : 6)
                        ForEach(own) { row($0, days) }
                    }
                }
                // One alone needs what its names and times need.
                .monospacedDigit().frame(minWidth: 0, idealWidth: count > 1 ? wide : nil, maxWidth: .infinity)
            }
        }
    }

    private func one(_ day: Date, _ days: [Date], @ViewBuilder _ content: () -> some View) -> some View {
        content().accessibilityElement(children: .ignore).accessibilityLabel("\(time.name(day, days)): \(time.total(day))")
    }

    var body: some View {
        let days = Statistics.last(7), bars = time.bars(days)
        HomeCard(title: "Past 7 days", value: time.sum(subjects, days), isOpen: $isOpen) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    ForEach(days, id: \.self) { day in
                        one(day, days) {
                            VStack(spacing: 2) {
                                Text(time.name(day, days)).font(.subheadline).foregroundStyle(.secondary)
                                Text(time.total(day)).font(.body).monospacedDigit()
                            }
                            .lineLimit(1).minimumScaleFactor(0.5).frame(minWidth: 0, idealWidth: narrow, maxWidth: .infinity)
                        }
                    }
                }
                // Large text in a small window: under each other.
                VStack(spacing: 4) {
                    ForEach(days, id: \.self) { day in
                        one(day, days) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(time.name(day, days)).foregroundStyle(.secondary)
                                Spacer(minLength: 8)
                                Text(time.total(day)).monospacedDigit()
                            }
                            .font(.body)
                        }
                    }
                }
            }
        } content: {
            ViewThatFits(in: .horizontal) {
                sums(2, days)
                sums(1, days)
                stacked(isBeside: true, days)
                stacked(isBeside: false, days)
            }
            .font(.subheadline).lineLimit(1).minimumScaleFactor(0.6)
            Chart(bars.parts) { part in
                if bars.isStacked {
                    BarMark(x: .value("Day", Statistics.name(part.start)), y: .value("Minutes", part.seconds / 60), width: .ratio(0.6))
                        .foregroundStyle(part.subject.color.opacity(part.isFull ? 1 : 0.45))
                        .annotation(position: .overlay) {
                            if let number = bars.number(part) { Text(number).font(.caption).monospacedDigit() }
                        }
                } else {
                    BarMark(x: .value("Day", Statistics.name(part.start)), y: .value("Minutes", part.seconds / 60))
                        .position(by: .value("Training", part.subject.title))
                        .foregroundStyle(part.subject.color.opacity(part.isFull ? 1 : 0.45))
                        .annotation(position: .top, spacing: 2) {
                            if let number = bars.number(part) { Text(number).font(.caption).monospacedDigit() }
                        }
                }
            }
            .chartXScale(domain: days.map(Statistics.name))
            .minutes(upTo: bars.top)
            .chartXAxis {
                AxisMarks { mark in
                    AxisValueLabel(centered: true) {
                        if let day = mark.as(String.self).flatMap(Statistics.date) {
                            VStack(spacing: 2) {
                                Text(time.name(day, days)).bold()
                                Text(time.total(day)).foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                        }
                    }
                }
            }
            .frame(height: 260)
            if time.hasTargets {
                Text("Pale: less than the target of the day").font(.footnote).foregroundStyle(.secondary)
            }
            Flow(gap: 28, lines: 14) {
                NavigationLink { Same(SkillsPage(courses: courses)) } label: { Label("Skills", systemImage: "list.bullet") }
                NavigationLink { Same(StatisticsPage(wrong: wrong, courses: courses)) } label: { Label("Statistics", systemImage: "chart.bar.xaxis") }
            }
        }
    }
}

/// Everything about the practice: the time, by day or month, and for each training the answers and what is known.
struct StatisticsPage: OpenPage {
    nonisolated var page: String { "\(wrong)" }
    /// Of what was wrong.
    let wrong: Color

    @Environment(Statistics.self) private var statistics
    @Environment(\.dynamicTypeSize) private var type
    let courses: Courses
    @State private var span = PracticeSpan.month

    var body: some View {
        let days = span.days(statistics), parts = span.parts(days)
        PaperList {
            Section {
                Picker("Time", nil, selection: $span) { ForEach(PracticeSpan.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: max(210, 18 + UIFont.systemFont(ofSize: UIFont.size(.callout, type)).widestWord(Subject.there.map(\.title)))), alignment: .leading)], spacing: 6) {
                    ForEach(Subject.there) { subject in
                        HStack(spacing: 8) {
                            Circle().fill(subject.color).frame(width: 10, height: 10)
                            Text(subject.title).font(.callout).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                chart(parts).frame(height: 260).padding(.vertical, 8)
            }
            Section("Time") {
                ForEach(statistics.sums(days), id: \.name) { LabeledContent($0.name, value: $0.value) }
            }
            ForEach(Category.of(Subject.there)) { category in
                let own = category.among(Subject.there)
                Section {
                    ForEach(own) { subject in training(subject, days) }
                } header: {
                    HStack {
                        Text(category.rawValue)
                        Spacer()
                        Text(spoken(own.reduce(0) { $0 + statistics.seconds($1, days) })).monospacedDigit()
                    }
                }
            }
            Section(span.byMonth ? "By month" : "By day") {
                let shown = statistics.shown(parts)
                if shown.isEmpty { Text("No practice yet").foregroundStyle(.secondary) }
                ForEach(shown, id: \.start) { part in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(span.name(part.start))
                            Spacer()
                            Text(spoken(statistics.seconds(part.days))).bold()
                        }
                        // Over as many lines as it needs.
                        statistics.trained(part.days).reduce(Text("")) {
                            $0 + Text("●\u{00A0}").foregroundStyle($1.subject.color) + Text($1.words.replacingOccurrences(of: " ", with: "\u{00A0}") + "   ")
                        }
                        .font(.callout)
                    }
                    .monospacedDigit()
                }
            }
        }
        .font(.title3)
        .navigationTitle("Statistics")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func training(_ subject: Subject, _ days: [Date]) -> some View {
        let course = courses[subject], facts = statistics.facts(subject, days, course)
        return NavigationLink { Same(ProgressPage(subject: subject, color: wrong, course: course)) } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Circle().fill(subject.color).frame(width: 12, height: 12)
                    // Larger, "Improvisation" has no room beside the arrow in the narrowest window, and breaks.
                    Text(subject.title).bold().dynamicTypeSize(...DynamicTypeSize.accessibility2)
                }
                Facts(facts: facts)
            }
            .padding(.vertical, 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(subject.title): " + facts.map { "\($0.name) \($0.value)" }.joined(separator: ", "))
    }

    private func chart(_ parts: [(start: Date, days: [Date])]) -> some View {
        let step = span.step(parts.count)
        return Chart(parts.flatMap { part in Subject.there.map { BarPart(start: part.start, subject: $0, seconds: statistics.seconds($0, part.days)) } }) { part in
            BarMark(x: .value("Day", part.start, unit: step.unit), y: .value("Minutes", part.seconds / 60))
                .foregroundStyle(by: .value("Training", part.subject.title))
        }
        .chartForegroundStyleScale(domain: Subject.there.map(\.title), range: Subject.there.map(\.color))
        .minutes(upTo: span.top(parts, statistics))
        .chartXAxis {
            AxisMarks(values: .stride(by: step.unit, count: step.count)) {
                AxisGridLine()
                // One that has no room beside the one before is left out.
                AxisValueLabel(format: span.byMonth ? .dateTime.month(.abbreviated) : .dateTime.day().month(.abbreviated), centered: span != .month, collisionResolution: .greedy(minimumSpacing: 6))
            }
        }
        // All the names do not fit in one row: they stand above.
        .chartLegend(.hidden)
    }
}

/// What the page of all numbers says of one training: in columns, which stand under those of the training above; where a word would break in one, one after another in as many lines as they need.
private struct Facts: View {
    @Environment(\.dynamicTypeSize) private var type
    let facts: [(name: String, value: String)]

    var body: some View {
        let widest = max(UIFont.systemFont(ofSize: UIFont.size(.subheadline, type)).widestWord(facts.map(\.name)),
                         UIFont.monospacedDigitSystemFont(ofSize: UIFont.size(.title3, type), weight: .regular).widestWord(facts.map(\.value)))
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(facts, id: \.name) { one in
                    VStack(alignment: .leading, spacing: 2) { name(one.name); value(one.value) }
                        .frame(minWidth: widest, idealWidth: widest, maxWidth: .infinity, alignment: .leading)
                }
            }
            Flow(gap: 28, lines: 10) { ForEach(facts, id: \.name) { Fact(name: name($0.name), value: value($0.value), line: .firstTextBaseline) } }
        }
    }

    private func name(_ text: String) -> Text { Text(text).font(.subheadline).foregroundStyle(.secondary) }
    private func value(_ text: String) -> Text { Text(text).monospacedDigit() }
}

private extension View {
    /// The axis of a chart of minutes, with five lines at most.
    func minutes(upTo most: Double) -> some View {
        chartYScale(domain: 0...most)
            .chartYAxis { AxisMarks(values: .stride(by: Statistics.step(upTo: most))) { mark in AxisGridLine(); AxisValueLabel { if let minutes = mark.as(Double.self) { Text(spoken(minutes * 60)) } } } }
    }
}
