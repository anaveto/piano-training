import SwiftUI

/// The page before Leaving notes out: how far it is, or which step comes and how hard its music is.
struct SpareView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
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
        VStack(spacing: 24) {
            PaperList {
                Section {
                    Toggle(.automatic, isOn: $settings.autoSpare).padding(.vertical, 6)
                    if settings.autoSpare {
                        CourseView(course: course).padding(.vertical, 6)
                        Number(.target, usual: Settings.first.spareTarget, $settings.spareTarget, 10...100) { "\($0)% of what counts" }.padding(.vertical, 6)
                    } else {
                        Menued(Words("What you have to play", settings.spare.step.task), SpareStep.allCases, $settings.spare.step, \.name).padding(.vertical, 6)
                        Levels(.levels, .reading, $settings.spare.levelLow, $settings.spare.levelHigh).padding(.vertical, 6)
                    }
                } footer: {
                    Text(settings.autoSpare ? "Music that is too hard to read at sight, played in time. Black notes count, and you may leave out the grey ones. Each step gives you less help and harder music. The level follows yours in “Sight reading”."
                         : "Black notes count, and you may leave out the grey ones.")
                }
                if !statistics.allTime(.spare).isEmpty {
                    Section("Errors by step") {
                        ErrorsView(subject: .spare, rows: settings.spareErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                Section {
                    Number(.tempo, usual: nil, $settings.tempo, 20...240, step: 2) { "\($0) beats a minute" }.padding(.vertical, 6)
                    Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6)
                    Waits(settings: $settings)
                } header: { Text("Beat") } footer: { Text("The tempo is the same as in “Sight reading”.") }
                Section("Sheet music") { NoteColors(settings: $settings) }
            }
            .font(.title3)
            StartButton(settings: settings, isDisabled: false, isCovered: showsProgress || showsSettings) { (byPedal, started) = ($0, true) }
        }
        .background(Color.paper)
        .navigationTitle(Subject.spare.title)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
        }
        .toolbar { AboutButton(.spare, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .spare, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal) }
        .onAppear {
            // Another training may have changed them since this page was made.
            settings = .load()
        }
    }
}
