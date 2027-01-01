import SwiftUI

/// Of a session with one training: how long it has gone, how long it goes on, how much of it is done, and what all of today comes to.
/// All of it is time in which an exercise or a question was open.
struct WorkTime: Equatable {
    /// Seconds.
    var spent: Double, today: Double
    /// Seconds that are left, and the word before them: a block may end before its time, or go on until its last exercise is done.
    var left: Double?, word = ""
    /// 0 to 1.
    var share: Double?
    /// It goes on until what is worked on is done.
    var isEndless = false

    /// `seconds` of a block that ends at `limit`. `share`: of a check-up, which is over at 1; the time that is left goes by its pace then.
    static func block(_ seconds: Double, limit: Double, word: String, share: Double? = nil, today: Double) -> WorkTime {
        var own = WorkTime(spent: seconds, today: today, left: max(0, limit - seconds), word: word, share: share ?? min(1, seconds / limit))
        if let share, share >= 0.1, seconds >= 60, seconds * (1 - share) / share < own.left! { (own.left, own.word) = (seconds * (1 - share) / share, "about ") }
        return own
    }

    /// A training by itself ends when the player ends it; where the day has a target, that is the end it goes towards.
    static func alone(_ seconds: Double, today: Double, target: Double?) -> WorkTime {
        WorkTime(spent: seconds, today: today, left: target.map { max(0, $0 - today) }, share: target.map { min(1, today / $0) })
    }

    /// Rounded to the other side than what is spent, so that both together are the whole time.
    private func remaining(_ seconds: Double) -> String {
        let minutes = Int((seconds / 60 - 0.5).rounded(.up))
        return minutes > 0 ? "\(word)\(minutes) min left" : word.isEmpty ? "< 1 min left" : "\(word)1 min left"
    }

    var words: String { shorter[0] }

    /// All of it first, then with less and less for a narrow bar: the share follows from the times, and what is left is said longest.
    var shorter: [String] {
        let spent = spoken(spent.rounded(.down)) + " spent", left = left.flatMap { $0 > 0 ? remaining($0) : nil }, end = isEndless ? "ends with this exercise" : nil, today = spoken(today) + " today"
        return [[spent, left, share.map { "\(Int((100 * $0).rounded(.down)))% done" }, end, today], [spent, left, end, today], [spent, left], [left ?? spent]].map { $0.compactMap { $0 }.joined(separator: " · ") }
    }
}

/// The title of a training's page with its time below it, at the top of the page in every training, alone and in Automatic practice.
struct WorkTitle: View {
    let subject: Subject
    let practice: Practice?
    /// Of today, when the page opened.
    let before: Double

    var body: some View {
        VStack(spacing: 0) {
            Text(practice == nil ? subject.title : "Automatic practice").font(.headline)
            WorkMinutes(subject: subject, practice: practice, before: before)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }
}

/// The time by itself.
struct WorkMinutes: View {
    @Environment(Statistics.self) private var statistics
    let subject: Subject
    let practice: Practice?
    /// Of today, when the page opened.
    let before: Double

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            let today = statistics.today(subject), own = practice?.time(today) ?? .alone(today - before, today: today, target: statistics.target(subject))
            ViewThatFits(in: .horizontal) { ForEach(own.shorter.enumerated().map(\.offset), id: \.self) { Text(own.shorter[$0]) } }
                .font(.callout).monospacedDigit().foregroundStyle(.secondary).accessibilityElement(children: .ignore).accessibilityLabel(own.words)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
    }
}
