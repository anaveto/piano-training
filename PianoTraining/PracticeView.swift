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
                            Text(value).monospacedDigit()
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(title).bold()
                            Text(value).monospacedDigit()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.secondary).rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(title): \(value)")
            .accessibilityValue(isOpen ? "open" : "closed")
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

/// One training in one bar. Its time has to stand in the chart's data: a chart is drawn again when its data changes, not when what it reads does.
private struct BarPart: Identifiable {
    let start: Date, subject: Subject, seconds: Double
    var isFull = true
    var id: String { "\(start.timeIntervalSince1970) \(subject.rawValue)" }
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

    private func name(_ day: Date, _ days: [Date]) -> String { day == days.last ? "Today" : day.formatted(.dateTime.weekday(.abbreviated)) }

    /// "1:25 h": "1 h 25 min" would touch its neighbour.
    private func total(_ day: Date) -> String {
        let sum = subjects.reduce(0) { $0 + statistics.seconds($1, on: day) }, minutes = Int((sum / 60).rounded())
        return sum == 0 ? "–" : sum < 3570 ? spoken(sum) : "\(minutes / 60):\(String(format: "%02d", minutes % 60)) h"
    }

    /// Whole minutes that are full: a target is not reached before it is.
    private func today(_ subject: Subject) -> String? {
        let seconds = statistics.seconds(subject, on: .practice)
        return statistics.target(subject).map { "\(Int(seconds / 60)) of \(Int($0 / 60)) min" } ?? (seconds > 0 ? spoken(seconds) : nil)
    }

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
        if let target = statistics.target(subject) {
            let seconds = statistics.seconds(subject, on: .practice)
            GeometryReader { area in
                Capsule().fill(Color.track.opacity(0.6))
                    .overlay(alignment: .leading) { Capsule().fill(subject.color).frame(width: seconds > 0 ? max(area.size.height, area.size.width * min(1, seconds / target)) : 0) }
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
        let isReached = statistics.isReached(subject, on: .practice)
        if let today = today(subject) {
            checked(today, isReached, wraps: wraps).accessibilityElement(children: .ignore).accessibilityLabel("Today \(subject.title): \(today)\(isReached ? ", reached" : "")")
        } else { Text("–").accessibilityHidden(true) }
    }

    private func sum(_ own: [Subject], _ days: [Date]) -> String { spoken(own.reduce(0) { all, subject in days.reduce(all) { $0 + statistics.seconds(subject, on: $1) } }) }

    private func week(_ subject: Subject, _ days: [Date], wraps: Bool = false) -> some View {
        let sum = sum([subject], days)
        return Text(sum).fixedSize(horizontal: !wraps, vertical: true).accessibilityLabel("7 days \(subject.title): \(sum)")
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
                    times(Text(sum(own, [.practice])), Text(sum(own, days)))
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
                            Text(sum(own, [.practice])).fixedSize()
                            Text(sum(own, days)).fixedSize()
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
        content().accessibilityElement(children: .ignore).accessibilityLabel("\(name(day, days)): \(total(day))")
    }

    var body: some View {
        let days = Statistics.last(7), practised = subjects.filter { subject in days.contains { statistics.seconds(subject, on: $0) > 0 } }
        // Side by side there is room for the numbers of four trainings a day; more stand on each other.
        let isStacked = practised.count > 4
        let most = isStacked ? days.map { day in subjects.reduce(0) { $0 + statistics.seconds($1, on: day) } }.max()! : days.flatMap { day in subjects.map { statistics.seconds($0, on: day) } }.max()!
        let parts = days.flatMap { day in
            (isStacked ? practised : subjects).map { subject in
                BarPart(start: day, subject: subject, seconds: statistics.seconds(subject, on: day), isFull: statistics.target(subject) == nil || statistics.isReached(subject, on: day))
            }
        }
        HomeCard(title: "Past 7 days", value: spoken(days.reduce(0) { all, day in subjects.reduce(all) { $0 + statistics.seconds($1, on: day) } }), isOpen: $isOpen) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    ForEach(days, id: \.self) { day in
                        one(day, days) {
                            VStack(spacing: 2) {
                                Text(name(day, days)).font(.subheadline).foregroundStyle(.secondary)
                                Text(total(day)).font(.body).monospacedDigit()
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
                                Text(name(day, days)).foregroundStyle(.secondary)
                                Spacer(minLength: 8)
                                Text(total(day)).monospacedDigit()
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
            Chart(parts) { part in
                let seconds = part.seconds
                if isStacked {
                    BarMark(x: .value("Day", Statistics.name(part.start)), y: .value("Minutes", seconds / 60), width: .ratio(0.6))
                        .foregroundStyle(part.subject.color.opacity(part.isFull ? 1 : 0.45))
                        .annotation(position: .overlay) {
                            // Where the part is high enough for it.
                            if seconds > 0.15 * max(600, most) { Text("\(Int((seconds / 60).rounded()))").font(.caption).monospacedDigit() }
                        }
                } else {
                    BarMark(x: .value("Day", Statistics.name(part.start)), y: .value("Minutes", seconds / 60))
                        .position(by: .value("Training", part.subject.title))
                        .foregroundStyle(part.subject.color.opacity(part.isFull ? 1 : 0.45))
                        .annotation(position: .top, spacing: 2) {
                            if seconds > 0 { Text(seconds < 30 ? "<1" : "\(Int((seconds / 60).rounded()))").font(.caption).monospacedDigit() }
                        }
                }
            }
            .chartXScale(domain: days.map(Statistics.name))
            .chartYScale(domain: 0...max(10, most / 60 * 1.12))
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) { mark in AxisGridLine(); AxisValueLabel { if let minutes = mark.as(Int.self) { Text("\(minutes) min") } } } }
            .chartXAxis {
                AxisMarks { mark in
                    AxisValueLabel(centered: true) {
                        if let day = mark.as(String.self).flatMap(Statistics.date) {
                            VStack(spacing: 2) {
                                Text(name(day, days)).bold()
                                Text(total(day)).foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                        }
                    }
                }
            }
            .frame(height: 260)
            if Subject.there.contains(where: { statistics.target($0) != nil }) {
                Text("Pale: less than the target of the day").font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 28) {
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
    enum Span: String, CaseIterable { case week = "7 days", month = "30 days", year = "12 months", all = "All time" }

    @Environment(Statistics.self) private var statistics
    let courses: Courses
    @State private var span = Span.month
    @State private var detail: Subject?

    private var byMonth: Bool { span == .year || span == .all }

    private var days: [Date] {
        switch span {
        case .week: return Statistics.last(7)
        case .month: return Statistics.last(30)
        case .year:
            let today = Statistics.last(1)[0], month = Calendar.current.dateInterval(of: .month, for: today)!.start
            return stretch(Calendar.current.date(byAdding: .month, value: -11, to: month)!, today)
        case .all: return stretch(statistics.practised.first ?? Statistics.last(1)[0], Statistics.last(1)[0])
        }
    }

    private func stretch(_ first: Date, _ last: Date) -> [Date] {
        Statistics.last(max(1, 1 + Calendar.current.dateComponents([.day], from: first, to: last).day!), now: last)
    }

    /// The days, or their months with the days in them.
    private func parts(_ days: [Date]) -> [(start: Date, days: [Date])] {
        guard byMonth else { return days.map { ($0, [$0]) } }
        return Dictionary(grouping: days) { Calendar.current.dateInterval(of: .month, for: $0)!.start }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    private func seconds(_ subject: Subject, _ days: [Date]) -> Double { days.reduce(0) { $0 + statistics.seconds(subject, on: $1) } }

    var body: some View {
        let days = days, parts = parts(days), all = Set(days), practised = statistics.practised.filter(all.contains)
        let sums = days.map { day in Subject.there.reduce(0) { $0 + statistics.seconds($1, on: day) } }, total = sums.reduce(0, +)
        let timed = sums.filter { $0 > 0 }.count, streak = statistics.streak()
        PaperList {
            Section {
                Picker("Time", nil, selection: $span) { ForEach(Span.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), alignment: .leading)], spacing: 6) {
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
                LabeledContent("In all", value: spoken(total))
                LabeledContent("Days with practice", value: "\(practised.count) of \(days.count)")
                LabeledContent("On average, on a day with practice", value: spoken(timed == 0 ? 0 : total / Double(timed)))
                LabeledContent("The most in one day", value: spoken(sums.max() ?? 0))
                LabeledContent("Days in a row", value: "\(streak.now) now, \(streak.longest) at most")
            }
            ForEach(Category.of(Subject.there)) { category in
                let own = category.among(Subject.there)
                Section {
                    ForEach(own) { subject in training(subject, days, all) }
                } header: {
                    HStack {
                        Text(category.rawValue)
                        Spacer()
                        Text(spoken(own.reduce(0) { $0 + seconds($1, days) })).monospacedDigit()
                    }
                }
            }
            Section(byMonth ? "By month" : "By day") {
                let shown = parts.reversed().filter { part in Subject.there.contains { seconds($0, part.days) > 0 } }
                if shown.isEmpty { Text("No practice yet").foregroundStyle(.secondary) }
                ForEach(shown, id: \.start) { part in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(part.start.formatted(byMonth ? .dateTime.month(.wide).year() : .dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                            Spacer()
                            Text(spoken(Subject.there.reduce(0) { $0 + seconds($1, part.days) })).bold()
                        }
                        // Only what was practised, over as many lines as it needs.
                        Subject.there.filter { seconds($0, part.days) > 0 }.reduce(Text("")) {
                            $0 + Text("●\u{00A0}").foregroundStyle($1.color) + Text("\($1.title) \(spoken(seconds($1, part.days)))".replacingOccurrences(of: " ", with: "\u{00A0}") + "   ")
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
        .sheet(item: $detail) { ProgressSheet(subject: $0, color: wrong, course: courses[$0]) }
    }

    private func training(_ subject: Subject, _ days: [Date], _ all: Set<Date>) -> some View {
        let tally = statistics.history(subject).filter { all.contains($0.day) }.flatMap(\.tallies.values).reduce(Tally(), +)
        let reached = days.filter { statistics.isReached(subject, on: $0) }.count
        let course = courses[subject]
        let facts = [("Time", spoken(seconds(subject, days))), ("Target reached", statistics.target(subject) == nil ? "–" : reached == 1 ? "1 day" : "\(reached) days"),
                     ([.notes, .chords, .byEar, .theory].contains(subject) ? "Answers" : "Notes", "\(tally.count)"),
                     ("Right", tally.count == 0 ? "–" : (tally.points / Double(tally.count)).formatted(.percent.precision(.fractionLength(0)))),
                     ("Known now", course.standing)]
        return Button { detail = subject } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Circle().fill(subject.color).frame(width: 12, height: 12)
                    Text(subject.title).bold()
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
                }
                HStack(alignment: .top, spacing: 12) {
                    ForEach(facts, id: \.0) { name, value in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name).font(.subheadline).foregroundStyle(.secondary)
                            Text(value).monospacedDigit()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .minimumScaleFactor(0.7)
            }
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(subject.title): " + facts.map { "\($0) \($1)" }.joined(separator: ", "))
    }

    private func chart(_ parts: [(start: Date, days: [Date])]) -> some View {
        let most = parts.map { part in Subject.there.reduce(0) { $0 + seconds($1, part.days) } / 60 }.max() ?? 0
        let step = [1.0, 5, 10, 15, 30, 60, 120, 300, 600, 1200].first { most / $0 <= 5 } ?? 3000
        return Chart(parts.flatMap { part in Subject.there.map { BarPart(start: part.start, subject: $0, seconds: seconds($0, part.days)) } }) { part in
            BarMark(x: .value("Day", part.start, unit: byMonth ? .month : .day), y: .value("Minutes", part.seconds / 60))
                .foregroundStyle(by: .value("Training", part.subject.title))
        }
        .chartForegroundStyleScale(domain: Subject.there.map(\.title), range: Subject.there.map(\.color))
        .chartYScale(domain: 0...max(5, most))
        .chartYAxis { AxisMarks(values: .stride(by: step)) { mark in AxisGridLine(); AxisValueLabel { if let minutes = mark.as(Double.self) { Text(spoken(minutes * 60)) } } } }
        .chartXAxis {
            AxisMarks(values: byMonth ? .stride(by: .month, count: max(1, parts.count / 12)) : .stride(by: .day, count: span == .week ? 1 : 5)) {
                AxisGridLine()
                AxisValueLabel(format: byMonth ? .dateTime.month(.abbreviated) : .dateTime.day().month(.abbreviated), centered: span != .month)
            }
        }
        // All eleven names do not fit in one row: they stand above.
        .chartLegend(.hidden)
    }
}
