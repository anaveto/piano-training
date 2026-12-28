import SwiftUI

/// The page before Leaving notes out: how far it is, or which step comes and how hard its music is.
struct SpareView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var settings = Settings.load()

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    var body: some View {
        if !Library.shared.extracts.isEmpty { setup } else {
            ContentUnavailableView("No exercises", systemImage: "music.note.list", description: Text("This copy of the app was built without them: see “Exercises” in README.md."))
        }
    }

    private var setup: some View {
        SetUpPage(player, statistics, course, $settings, errorsBy: "step", isEmpty: false) {
            Section {
                Toggle(.automatic, isOn: $settings.autoSpare).padding(.vertical, 6)
                Menued(Words("Music", settings.spare.music.about), SpareMusic.allCases, $settings.spare.music, \.rawValue)
                if settings.autoSpare {
                    CourseView(course: course).padding(.vertical, 6)
                } else {
                    Menued(Words("What you have to play", settings.spare.step.task), SpareStep.allCases, $settings.spare.step, \.name).padding(.vertical, 6)
                    Levels(.levels, .reading, $settings.spare.levelLow, $settings.spare.levelHigh).padding(.vertical, 6)
                }
            } footer: {
                Text(settings.autoSpare ? "Music that is too hard to read at sight, played in time. Black notes count, and you may leave out the grey ones. Each step gives you less help and harder music. The level follows yours in “Sight reading”."
                     : "Black notes count, and you may leave out the grey ones.")
            }
        } more: {
            Section {
                Number(.tempo, usual: nil, $settings.tempo, 20...240, step: 2) { "\($0) beats a minute" }.padding(.vertical, 6)
                Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6)
                Waits(settings: $settings)
            } header: { Text("Beat") } footer: { Text("The tempo is the same as in “Sight reading”.") }
            Section("Sheet music") { NoteColors(settings: $settings) }
        }
    }
}
