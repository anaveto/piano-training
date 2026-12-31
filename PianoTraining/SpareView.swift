import SwiftUI

/// The page before Leaving notes out: how far it is, or which step comes and how hard its music is.
struct SpareView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @Stored var settings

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
            SpareStart(course: course)
            Section("Keys") { SightKeyPicker(keys: $settings.spare.keys) }
        } more: { SpareBeat() }
    }
}

/// What the start page of Leaving notes out begins with.
struct SpareStart: Rowed {
    let course: Course
    @Stored var settings

    var rows: some Part {
        Section {
            Toggle(.automatic, isOn: $settings.autoSpare).padding(.vertical, 6)
            Menued(Words("Music", settings.spare.music.about), SpareMusic.allCases, $settings.spare.music, \.rawValue)
            Page("What to read", "The books, pieces and kinds of music that come.", detail: settings.spare.reading.name(settings.readings), entries: { ReadingView.nodes }) { ReadingView(settings: $settings, course: course) }
            When(settings.autoSpare, "Automatic") { OnStart { CourseView(course: course).padding(.vertical, 6) } }
            When(!settings.autoSpare, "Automatic", "off") {
                Menued(Words("What you have to play", settings.spare.step.task(isAlone: settings.spare.isFree, sings: settings.spare.options.sings)), SpareStep.allCases, $settings.spare.step, \.name).padding(.vertical, 6)
                Levels(.levels, .reading, $settings.spare.levelLow, $settings.spare.levelHigh).padding(.vertical, 6)
            }
        } footer: {
            Text(settings.autoSpare ? "Music that is too hard to read at sight, played in time. Black notes count, and you may leave out the grey ones. Each step gives you less help and harder music. The level follows yours in “Sight reading”."
                 : "Black notes count, and you may leave out the grey ones.")
                + Text(settings.spare.reading == Reading() ? "" : " If what you chose to read has nothing for a step, such as songs for “With a singer”, that step takes its pages from everything.")
        }
    }
}

/// The beat, what the app plays with it and the sheet music on that page.
struct SpareBeat: Rowed {
    @Stored var settings

    var rows: some Part {
        Section {
            Choice(Words(Words.free.name, "No beat: you play each page as you like and say when you are done. The app plays nothing with you, and the pages do not count for the next step."), [false, true], $settings.spare.isFree) { $0 ? "Free tempo" : "In time" }
            ReadingTempo()
            OnStart { Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6) }
            OnStart { MetronomeBeatVolume().padding(.vertical, 6) }
            OnStart { MetronomeSubdivisionVolume().padding(.vertical, 6) }
            OnStart { KeyboardBeatSoundRow().padding(.vertical, 6) }
            OnStart { KeyboardSubdivisionSoundRow().padding(.vertical, 6) }
            OnStart { IPadBeatSoundRow().padding(.vertical, 6) }
            OnStart { IPadSubdivisionSoundRow().padding(.vertical, 6) }
            OnStart { MetronomeListenTempoRow().padding(.vertical, 6) }
            OnStart { MetronomeListenTimeSignatureRow().padding(.vertical, 6) }
            OnStart { MetronomeListenRow().padding(.vertical, 6) }
            Toggle(.listen, isOn: $settings.spare.listens).padding(.vertical, 6)
            OnStart { Waits(settings: $settings) }
        } header: { Text("Beat") } footer: { Text("The tempo is the same as in “Sight reading”.") }
        OptionsSection(options: $settings.spare.options, metronome: settings.metronome, isFree: settings.spare.isFree)
        OnStart { Section("Sheet music") { NoteColors(settings: $settings) } }
    }
}
