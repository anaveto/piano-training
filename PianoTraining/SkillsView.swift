import SwiftUI

/// The weakest area; opened, the five weakest, and why each of them is one.
struct WeakestView: View {
    let courses: Courses
    let settings: Settings
    @Binding var isOpen: Bool

    var body: some View {
        let all = Practice.weakest(courses.all(settings), 5)
        HomeCard(title: "Weakest area", value: all.first?.title ?? "–", isOpen: $isOpen) {} content: {
            ForEach(all, id: \.id) { own in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Circle().fill(own.subject.color).frame(width: 12, height: 12)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(own.title)
                        Text(own.reason).font(.callout).foregroundStyle(.secondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .accessibilityElement(children: .combine)
            }
            NavigationLink { Same(SkillsPage(courses: courses)) } label: { Label("Skills", systemImage: "list.bullet") }.accessibilityIdentifier("Skills of the weakest")
        }
    }
}

/// The map: each ability with how well it goes, how sure that is, and when it was played last; what changed this week; the check-ups.
struct SkillsPage: OpenPage {
    @Environment(Statistics.self) private var statistics
    let courses: Courses
    /// Trainings of which all is shown.
    @State private var open: Set<Subject> = []
    @State private var placing = 0

    private let subjects = Subject.there.filter { ![.passages, .performing].contains($0) }

    var body: some View {
        let report = SkillMap.shared.report, notices = SkillMap.shared.notices(statistics, Set(courses.all(Store.shared.settings).keys))
        PaperList {
            if !notices.isEmpty {
                Section("Needs attention") {
                    ForEach(notices) { notice in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Circle().fill(notice.subject.color).frame(width: 12, height: 12)
                            Text(notice.id == notice.subject.rawValue ? "\(notice.subject.title): \(notice.text.prefix(1).lowercased())\(notice.text.dropFirst())" : notice.text)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if report.lines.isEmpty {
                Text(SkillMap.shared.isRead ? "Nothing was played yet. What you play in any training fills this page." : "Reading…").foregroundStyle(.secondary)
            }
            if !report.gaps.isEmpty {
                Section {
                    ForEach(report.gaps) { gap in
                        LabeledContent { Text("\(SkillReport.percent(gap.share)), otherwise \(SkillReport.percent(gap.rest))").monospacedDigit() } label: { name(gap.ability, "\(gap.count) \(gap.ability.unit)") }
                    }
                } header: { Text("Gaps") } footer: { Text("Clearly worse than the rest of the same training in the past 4 weeks. The automatic modes work on these more often.") }
            }
            if !report.moved.isEmpty || !report.stuck.isEmpty {
                Section {
                    ForEach(report.moved) { change($0, $0.now > $0.before ? ("arrow.up.right", .good) : ("arrow.down.right", .fair)) }
                    ForEach(report.stuck) { change($0, ("arrow.right", .reading)) }
                } header: { Text("This week") } footer: { Text("Arrows up and down: the past 7 days against the three weeks before. Arrows to the side: below 75% and no better for two weeks.") }
            }
            ForEach(subjects) { subject in
                let lines = report.lines.filter { $0.ability.subject == subject }, shown = open.contains(subject) ? lines : Array(lines.prefix(5))
                Section {
                    ForEach(shown) { line($0) }
                    if lines.count > 5 { Button(open.contains(subject) ? "Fewer" : "All \(lines.count)") { open.formSymmetricDifference([subject]) } }
                    checkUp(courses[subject])
                } header: {
                    HStack(spacing: 8) {
                        Circle().fill(subject.color).frame(width: 12, height: 12)
                        Text(subject.title)
                    }
                }
            }
            Section {} footer: { Text("Per cent right in the past 4 weeks; ± how far off it may be by chance. The weakest come first.") }
        }
        .font(.title3)
        .navigationTitle("Skills")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { SkillMap.shared.refresh() }
    }

    private func name(_ ability: Ability, _ more: String) -> some View {
        HStack(spacing: 10) {
            Circle().fill(ability.subject.color).frame(width: 12, height: 12)
            Text(ability.name)
            Text(more).foregroundStyle(.secondary)
        }
    }

    private func change(_ change: SkillReport.Change, _ sign: (image: String, color: Color)) -> some View {
        LabeledContent {
            HStack(spacing: 8) {
                Text("\(SkillReport.percent(change.before)) → \(SkillReport.percent(change.now))").monospacedDigit()
                Image(systemName: sign.image).foregroundStyle(sign.color)
            }
        } label: { name(change.ability, "\(change.count) \(change.ability.unit)") }
    }

    private func line(_ line: SkillReport.Line) -> some View {
        let name = Text(line.ability.name)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { name.frame(maxWidth: .infinity, alignment: .leading); numbers(line, 120) }.lineLimit(1)
            // Large text or a small window: the name whole over its numbers.
            VStack(alignment: .leading, spacing: 6) { name; HStack(spacing: 16) { numbers(line, nil) } }
            VStack(alignment: .leading, spacing: 6) { name; numbers(line, nil) }
        }
        .accessibilityElement(children: .combine)
    }

    /// `wide`: of each number, where they stand under those of the line before.
    @ViewBuilder private func numbers(_ line: SkillReport.Line, _ wide: CGFloat?) -> some View {
        if line.count > 0 {
            Capsule().fill(Color.track.opacity(0.6)).frame(width: 160, height: 10)
                .overlay(alignment: .leading) { Capsule().fill(line.ability.subject.color.opacity(line.isSure ? 1 : 0.35)).frame(width: max(10, 160 * line.share)) }
            Text(line.isSure ? "\(SkillReport.percent(line.share)) ± \(Int((100 * line.margin).rounded(.up)))" : "\(line.count) \(line.count == 1 ? String(line.ability.unit.dropLast()) : line.ability.unit)").minimumScaleFactor(0.77).frame(width: wide, alignment: .trailing).monospacedDigit()
        }
        Text(line.away == 0 ? "today" : line.away == 1 ? "yesterday" : "\(line.away) days ago").foregroundStyle(.secondary).minimumScaleFactor(0.77).frame(width: wide, alignment: .trailing)
    }

    /// Finds the level again. It runs when the training begins the next time, and Automatic practice takes it first.
    private func checkUp(_ course: Course) -> some View {
        HStack {
            Text(course.waitsForKeys ? "The check-up waits for a keyboard with more keys" : course.isPlacing ? "The check-up comes first the next time" : course.awaitsPlacement ? "Begins with a check-up" : "Check-up: finds the level in a few minutes").foregroundStyle(.secondary)
            Spacer()
            if course.waitsForKeys {} else if course.isPlacing { Button("Leave it out") { course.leaveCheckUp(); placing += 1 } } else if !course.awaitsPlacement { Button("Check up") { course.startCheckUp(); placing += 1 } }
        }
        .id(placing)
        .buttonStyle(.tall)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Check-up \(course.subject.title)")
    }
}
