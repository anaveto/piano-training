import Foundation

/// What the page of the skills says of each ability, and how much of each training is shown (SkillsView.swift).
@MainActor struct SkillRows {
    let report: SkillReport
    /// Trainings of which all is shown.
    var open: Set<Subject> = []
    /// The user's own pieces are no ability, nor is a recital; what rapid fire asks is shown in its own lists.
    static let subjects = Subject.there.filter(\.hasCheckUp)
    static let few = 5

    private func all(_ subject: Subject) -> [SkillReport.Line] { report.lines.filter { $0.ability.subject == subject } }
    func lines(_ subject: Subject) -> [SkillReport.Line] { open.contains(subject) ? all(subject) : Array(all(subject).prefix(Self.few)) }
    func button(_ subject: Subject) -> String? { all(subject).count > Self.few ? open.contains(subject) ? "Fewer" : "All \(all(subject).count)" : nil }

    func empty(isRead: Bool) -> String? { report.lines.isEmpty ? isRead ? "Nothing was played yet. What you play in any training fills this page." : "Reading…" : nil }
}

extension SkillReport.Notice {
    /// One about a whole training names it.
    var line: String { id == subject.rawValue ? "\(subject.title): \(text.prefix(1).lowercased())\(text.dropFirst())" : text }
}

extension SkillReport.Gap {
    var shares: String { "\(SkillReport.percent(share)), otherwise \(SkillReport.percent(rest))" }
    var counted: String { "\(count) \(ability.unit)" }
}

extension SkillReport.Change {
    var shares: String { "\(SkillReport.percent(before)) → \(SkillReport.percent(now))" }
    var counted: String { "\(count) \(ability.unit)" }
    var isBetter: Bool { now > before }
}

extension SkillReport.Line {
    /// How well it goes, once enough was played to say it; until then how much that was.
    var numbers: String? {
        guard count > 0 else { return nil }
        return isSure ? "\(SkillReport.percent(share)) ± \(Int((100 * margin).rounded(.up)))" : "\(count) \(count == 1 ? String(ability.unit.dropLast()) : ability.unit)"
    }
    var when: String { away == 0 ? "today" : away == 1 ? "yesterday" : "\(away) days ago" }
}

extension Course {
    /// The check-up finds the level again. It runs when the training begins the next time, and Automatic practice takes it first.
    var checkUp: (says: String, button: String?) {
        if waitsForKeys { return ("The check-up waits for a keyboard with more keys", nil) }
        if isPlacing { return ("The check-up comes first the next time", "Leave it out") }
        return awaitsPlacement ? ("Begins with a check-up", nil) : ("Check-up: finds the level in a few minutes", "Check up")
    }
    func turnCheckUp() { if isPlacing { leaveCheckUp() } else { startCheckUp() } }
}
