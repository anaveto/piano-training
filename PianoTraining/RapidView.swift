import SwiftUI

#if !RULES
/// Rapid fire by ear: the staff with what was played, and how long a question sounds and its answer may take.
struct RapidView: View {
    @State private var trainer: RapidTrainer
    @Stored var settings

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { _trainer = State(initialValue: RapidTrainer(player, statistics, course)) }

    var body: some View {
        TrainingView(title: Subject.rapid.title, trainer: trainer, settings: $settings, repeats: true) {
            RapidQuestion(trainer: trainer, settings: settings)
        } controls: {
            Pair { RapidAsks() }
            CourseView(course: trainer.course)
        }
    }
}

struct RapidQuestion: View {
    let trainer: RapidTrainer, settings: Settings

    private func color(_ mark: RapidTrainer.Mark) -> Color {
        switch mark { case .plain: .primary; case .right: settings.color(.right); case .wrong: settings.color(.wrong) }
    }

    var body: some View {
        let staff = trainer.staff
        VStack(spacing: 16) {
            NotationView(moments: staff.isEmpty ? [] : [staff.map(\.note)], room: trainer.room, size: Double(settings.staffSize) / 100, colors: staff.isEmpty ? [] : [staff.map { color($0.mark) }]).staffFirst()
            Prompt(trainer.prompt, trainer.isCorrect, isCheckUp: false, isOpen: trainer.canPass, pass: trainer.pass, skip: trainer.skip)
        }
    }
}
#endif

/// How long a question sounds, how long there is for its answer, and how long a round takes.
struct RapidAsks: Rowed {
    @Stored var settings
    private var first: Rapid { Settings.first.rapid }

    var rows: some Part {
        Seconds("Length of the question", "How long the note or the chord sounds. Shorter is harder.", usual: first.sound, $settings.rapid.sound, least: 0.1, most: 2)
        Seconds("Time to answer", "How long you have after the sound. Then the question comes once more, and after that the answer, for you to play.", usual: first.answer, $settings.rapid.answer, least: 0.5)
        Seconds(.nextAfter, usual: first.nextAfter, $settings.rapid.nextAfter, least: 0)
        Number("Length of a round", "So many minutes of questions, here and in Automatic practice.", usual: first.minutes, $settings.rapid.minutes, 1...30) { "\($0) min" }
    }
}
