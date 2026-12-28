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
        SetUpPage(player, statistics, course, $settings, errorsBy: "step", isEmpty: settings.spare.keys.isEmpty || settings.spare.reading.chosen?.isEmpty == true) {
            Section {
                Toggle(.automatic, isOn: $settings.autoSpare).padding(.vertical, 6)
                Menued(Words("Music", settings.spare.music.about), SpareMusic.allCases, $settings.spare.music, \.rawValue)
                NavigationLink { ReadingView(settings: $settings, course: course) } label: {
                    LabeledContent("What to read", value: settings.spare.reading.name(settings.readings)).padding(.vertical, 6)
                }
                if settings.autoSpare {
                    CourseView(course: course).padding(.vertical, 6)
                } else {
                    Menued(Words("What you have to play", settings.spare.step.task(isAlone: settings.spare.isFree, sings: settings.spare.options.sings)), SpareStep.allCases, $settings.spare.step, \.name).padding(.vertical, 6)
                    Levels(.levels, .reading, $settings.spare.levelLow, $settings.spare.levelHigh).padding(.vertical, 6)
                }
            } footer: {
                Text(settings.autoSpare ? "Music that is too hard to read at sight, played in time. Black notes count, and you may leave out the grey ones. Each step gives you less help and harder music. The level follows yours in “Sight reading”."
                     : "Black notes count, and you may leave out the grey ones.")
                    + Text(settings.spare.reading == Reading() ? "" : " If what you chose to read has nothing for a step, such as songs for “With a singer”, that step takes its pages from everything.")
            }
            Section("Keys") { SightKeyPicker(keys: $settings.spare.keys) }
        } more: {
            Section {
                Picker("Beat", nil, selection: $settings.spare.isFree) {
                    Text("In time").tag(false)
                    Text("Free tempo").tag(true)
                }
                .pickerStyle(.segmented).padding(.vertical, 6)
                Explanation(about: "\(Words.free.name): the music waits for each note that counts. The app plays nothing with you, and the pages do not count for the next step.").padding(.vertical, 6)
                Number(.tempo, usual: nil, $settings.tempo, 20...240, step: 2) { "\($0) beats a minute" }.padding(.vertical, 6)
                Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6)
                Toggle(.listen, isOn: $settings.spare.listens).padding(.vertical, 6)
                Waits(settings: $settings)
            } header: { Text("Beat") } footer: { Text("The tempo is the same as in “Sight reading”.") }
            OptionsSection(options: $settings.spare.options, metronome: settings.metronome)
            Section("Sheet music") { NoteColors(settings: $settings) }
        }
    }
}
