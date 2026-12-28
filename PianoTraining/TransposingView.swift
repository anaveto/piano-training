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
                    Toggle(.automatic, isOn: $settings.autoTransposing).padding(.vertical, 6)
                    if settings.autoTransposing {
                        CourseView(course: course).padding(.vertical, 6)
                        Number(.target, usual: Settings.first.transposingTarget, $settings.transposingTarget, 10...100) { "\($0)% right" }.padding(.vertical, 6)
                        Toggle(.chosen, isOn: $settings.transposing.chosen).padding(.vertical, 6)
                    }
                } footer: {
                    Text("The page stays in its key and you play it in another one: the line above the music says in which, and how far up or down that is. The music is new each time" + (settings.autoTransposing ? "; only the first step moves tunes that you have played before." : "."))
                }
                if !settings.autoTransposing || own.chosen {
                    music
                    distances
                }
                Section("How") {
                    if !settings.autoTransposing { Choice("Hands", nil, Transposing.Hands.allCases, $settings.transposing.hands, \.rawValue) }
                    Number("Exercises per key and distance", "How many exercises follow each other before the key and the distance change. In a check-up they change each time.", usual: Settings.first.transposing.perKey, $settings.transposing.perKey, 1...20) { "\($0) in a row" }.padding(.vertical, 6)
                    if Transposing.Kind.there.contains(.leads) {
                        Menued("Chords of a lead sheet", "What your left hand plays from the chord symbols. Whether the app plays the bass and whether the octave has to be right is set in Lead sheets.", LeadWay.allCases.filter { $0.group == .tune && !$0.isWritten }, $settings.transposing.chords, \.name)
                    }
                }
                if !statistics.allTime(.transposing).isEmpty {
                    Section("Errors by music and distance") {
                        ErrorsView(subject: .transposing, rows: settings.transposingErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                Section("Beat") {
                    if !settings.autoTransposing { Number(.tempo, usual: nil, $settings.transposing.tempo, 20...240, step: 2) { "\($0) quarter notes a minute" }.padding(.vertical, 6) }
                    Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6)
                    Waits(settings: $settings)
                }
                Strictness(settings: $settings)
                Section("Sheet music") { NoteColors(settings: $settings) }
            }
            .font(.title3)
            StartButton(settings: settings, isDisabled: settings.autoTransposing ? course.isEmpty : own.list.isEmpty, isCovered: showsProgress || showsSettings) { (byPedal, started) = ($0, true) }
        }
        .background(Color.paper)
        .navigationTitle("Transposing at sight")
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
                Toggle(kind.name, kind.details, isOn: Binding { own.music.contains(kind) } set: { _ in settings.transposing.music.formSymmetricDifference([kind]) }).padding(.vertical, 6)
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
            Choice("Up or down", "Whether you play higher or lower than what is written.", Transposing.Way.allCases, $settings.transposing.way, \.rawValue)
            Number("Sharps or flats, at most", "In the key of the page and in the key that you play. Fewer is easier.", usual: Settings.first.transposing.signs, $settings.transposing.signs, 1...6) { "\($0)" }.padding(.vertical, 6)
        } header: { Text("How far") } footer: {
            Text("A part for a wind instrument goes only down: a whole step or a minor third for a clarinet, a fifth for a horn, a major sixth for a saxophone.")
        }
    }
}
