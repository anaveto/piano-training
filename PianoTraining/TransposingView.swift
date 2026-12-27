import SwiftUI

/// The page before Transposition: which music, how far, and in which keys.
struct TransposingView: View {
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

    private var own: Transposing { settings.transposing }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                Section {
                    Switch("Automatic", "The app chooses what comes next, by what went right and wrong before. Off: only what is chosen on this page.", isOn: $settings.autoTransposing)
                    if settings.autoTransposing {
                        CourseView(course: course).padding(.vertical, 6)
                        Number("Target", $settings.transposingTarget, 10...100, about: "With fewer right notes the music gets easier and slower, with more harder and faster.") { "\($0) % right" }.padding(.vertical, 6)
                        Switch("Only what is chosen", "The app keeps to what is ticked below. Off: it goes through everything, from easy to hard.", isOn: $settings.transposing.chosen)
                    }
                } footer: {
                    Text("The page stays in its key, and is played in another one: the line above the music says in which, and how far up or down that is. Each time other music comes, that nobody could know by heart; only the first step moves tunes that you have played before.")
                }
                if !settings.autoTransposing || own.chosen {
                    music
                    distances
                }
                Section("How") {
                    if !settings.autoTransposing { Choice("Hands", Transposing.Hands.allCases, $settings.transposing.hands, \.rawValue) }
                    Number("The same key and distance", $settings.transposing.perKey, 1...20, about: "So many exercises follow each other before the key and the distance change. In a check-up they change each time.") { $0 == 1 ? "1 exercise" : "\($0) in a row" }.padding(.vertical, 6)
                    if Transposing.Kind.there.contains(.leads) {
                        Menued("Chords of a lead sheet", LeadWay.allCases.filter { $0.group == .tune && !$0.isWritten }, $settings.transposing.chords, \.name)
                    }
                }
                if !statistics.allTime(.transposing).isEmpty {
                    Section("Errors by music and distance") {
                        ErrorsView(subject: .transposing, rows: settings.transposingErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                Section("Beat") {
                    if !settings.autoTransposing { Number("Tempo", $settings.transposing.tempo, 20...240, step: 2) { "\($0) quarter notes a minute" }.padding(.vertical, 6) }
                    Toggle("Metronome", isOn: $settings.metronome).padding(.vertical, 6)
                    Waits(settings: $settings)
                }
                Strictness(settings: $settings)
                Section("Sheet music") { NoteColors(settings: $settings) }
            }
            .font(.title3)
            StartButton(settings: settings, isDisabled: settings.autoTransposing ? course.isEmpty : own.list.isEmpty, isCovered: showsProgress || showsSettings) { (byPedal, started) = ($0, true) }
        }
        .background(Color.paper)
        .navigationTitle("Transposition")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
        }
        .toolbar { AboutButton(.transposing, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .transposing, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal) }
        .onAppear {
            // Another training may have changed them since this page was made.
            settings = .load()
        }
    }

    private var music: some View {
        Section("Music") {
            ForEach(Transposing.Kind.there) { kind in
                Switch(kind.name, kind.details, isOn: Binding { own.music.contains(kind) } set: { _ in settings.transposing.music.formSymmetricDifference([kind]) })
            }
        }
    }

    private var distances: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], spacing: 8) {
                ForEach(1...9, id: \.self) { far in
                    let name = Options.distances[far]
                    Chip(title: name.prefix(1).uppercased() + name.dropFirst(), on: own.far.contains(far)) { settings.transposing.far.formSymmetricDifference([far]) }
                }
            }
            .padding(.vertical, 6)
            Choice("Up or down", Transposing.Way.allCases, $settings.transposing.way, \.rawValue)
            Number("Sharps or flats, at most", $settings.transposing.signs, 1...6, about: "In the key of the page and in the key that is played.") { "\($0)" }.padding(.vertical, 6)
        } header: { Text("How far") } footer: {
            Text("A part for a wind instrument goes only down: a whole step or a minor third for a clarinet, a fifth for a horn, a major sixth for a saxophone.")
        }
    }
}

/// A switch with what it does under its name.
struct Switch: View {
    let title: String, about: String
    @Binding var isOn: Bool

    init(_ title: String, _ about: String, isOn: Binding<Bool>) { (self.title, self.about, _isOn) = (title, about, isOn) }

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title)
            Text(about).font(.callout).foregroundStyle(.secondary)
        }
        .accessibilityLabel(title).accessibilityHint(about)
        .padding(.vertical, 6)
    }
}
