import SwiftUI

/// The page before Progressions: which ones, how their chords are laid out, in which keys, and what is seen.
struct HarmonyView: View {
    @Environment(Midi.self) private var midi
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

    private var own: Harmony { settings.harmony }
    private var hasExercises: Bool { settings.autoHarmony || !own.list.isEmpty }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                Section {
                    Toggle("Automatic", isOn: $settings.autoHarmony).padding(.vertical, 6)
                    if settings.autoHarmony {
                        CourseView(course: course).padding(.vertical, 6)
                        Number("Target", $settings.harmonyTarget, 10...100) { "\($0) % right" }.padding(.vertical, 6)
                        Toggle("Only what is chosen", isOn: $settings.harmony.chosen).padding(.vertical, 6)
                    }
                } footer: {
                    Text(settings.autoHarmony ? "From easy to hard, each in all keys. \(settings.harmony.listens ? "Each is played to you first. " : "")\(settings.harmony.showsNew ? "A new one shows its notes; then only the chord symbols are there." : "")" : "Every chosen progression with every chosen voicing that suits it, in all chosen keys.")
                }
                if !settings.autoHarmony || own.chosen { material }
                if !settings.autoHarmony { how }
                if !statistics.allTime(.harmony).isEmpty {
                    Section("Errors by progression") {
                        ErrorsView(subject: .harmony, rows: settings.harmonyErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                Section {
                    if !settings.autoHarmony { Number("Tempo", $settings.harmony.tempo, 20...300, step: 2) { "\($0) quarter notes a minute" }.padding(.vertical, 6) }
                    Toggle("Metronome", isOn: $settings.metronome).padding(.vertical, 6)
                    Toggle("The app plays the bass where the voicing has no root", isOn: $settings.harmony.bass).padding(.vertical, 6)
                    Number("Rounds of a short progression", $settings.harmony.rounds, 1...8) { "\($0)" }.padding(.vertical, 6)
                    Toggle("Listen to each exercise first", isOn: $settings.harmony.listens).padding(.vertical, 6)
                    Number("Wait between exercises", $settings.gap, 0...64) { counted($0, "beat") }.padding(.vertical, 6)
                    Toggle("Wait for the \(pedalNames[settings.pedal] ?? "") pedal to start", isOn: $settings.waitForPedal).padding(.vertical, 6)
                } header: { Text("Beat") }
                Section("Strictness") {
                    Number("Right up to", $settings.harmony.timing, 10...300, step: 10) { "\($0) ms early or late" }.padding(.vertical, 6)
                    Toggle("Note length", isOn: $settings.harmony.judgeLength).padding(.vertical, 6)
                    Toggle("The octave has to be right, also without the notes", isOn: $settings.harmony.exact).padding(.vertical, 6)
                }
                Section("Sheet music") { Toggle("Note colors", isOn: $settings.noteColors).padding(.vertical, 6) }
            }
            .font(.title3)
            Button {
                byPedal = false
                started = true
            } label: {
                Text("Start").font(.title).frame(maxWidth: 400).padding(.vertical, 12)
            }
            .buttonStyle(.main)
            .disabled(!hasExercises)
            .padding(.bottom, 48)
        }
        .background(Color.paper)
        .navigationTitle("Progressions")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
            midi.pedal = settings.pedal
        }
        .toolbar { AboutButton(.harmony, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .harmony, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal) }
        .onAppear {
            // Another training may have changed them since this page was made.
            settings = .load()
            midi.pedal = settings.pedal
            midi.onPedal = {
                guard hasExercises, !showsProgress, !showsSettings else { return }
                byPedal = true
                started = true
            }
        }
    }

    @ViewBuilder private var material: some View {
        ProgressionPicker(chosen: $settings.harmony.progressions, source: own.source)
        Section {
            ForEach(Voicing.allCases, id: \.self) { voicing in
                Toggle(isOn: Binding { own.voicings.contains(voicing) } set: { _ in settings.harmony.voicings.formSymmetricDifference([voicing]) }) {
                    Text(voicing.name)
                    Text(voicing.details).font(.callout).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        } header: { Text("Voicings") } footer: { Text("Shell, rootless, fourths and Drop 2 are for chords with a seventh, the open chord for triads. Each chord comes in the position that is nearest to the one before.") }
        Section("Keys") { SightKeyPicker(keys: $settings.harmony.keys) }
    }

    @ViewBuilder private var how: some View {
        Section {
            Choice("Shown", Harmony.Shown.allCases, $settings.harmony.shown, \.rawValue)
            Choice("Played", Harmony.Pattern.allCases, $settings.harmony.pattern, \.rawValue)
            OwnAccompaniments(own: $settings.harmony.own, chosen: $settings.harmony.chosenOwn, all: own.fitting, way: Voicing.close.name)
            Menued("From key to key", Technique.Order.allCases, $settings.harmony.order, \.rawValue)
        } header: { Text("How") } footer: { Text("Without the notes only the first chord is written out. The others appear after they were due.") }
    }
}

/// What the left hand plays under the chords: what the voicing says, or an accompaniment that was taken from a piece.
struct OwnAccompaniments: View {
    @Binding var own: [Accompaniment]
    @Binding var chosen: String?
    /// Those that fit here.
    let all: [Accompaniment]
    /// Where it can come.
    let way: String

    var body: some View {
        if !all.isEmpty {
            Picker("Left hand in “\(way)”", selection: $chosen) {
                Text("The usual one").tag(String?.none)
                ForEach(all) { Text("As in \($0.name)").tag(Optional($0.id)) }
            }
            .padding(.vertical, 6)
            ForEach(all) { one in
                LabeledContent("From \(one.name)") {
                    Button("Remove", role: .destructive) {
                        own.removeAll { $0.id == one.id }
                        if chosen == one.id { chosen = nil }
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.vertical, 6)
            }
        }
    }
}

/// Which progressions, by their groups.
struct ProgressionPicker: View {
    @Binding var chosen: Set<String>
    let source: ChordSource

    var body: some View {
        Section {
            ForEach(Progression.Group.allCases, id: \.self) { group in
                let all = Progression.order(source).filter { $0.group == group }, some = all.filter { chosen.contains($0.id) }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(group.rawValue).foregroundStyle(.secondary)
                        Spacer()
                        Button(some.count == all.count ? "None" : "All") {
                            let ids = Set(all.map(\.id))
                            if some.count == all.count { chosen.subtract(ids) } else { chosen.formUnion(ids) }
                        }
                        .buttonStyle(.borderless).accessibilityLabel("\(some.count == all.count ? "None" : "All") of \(group.rawValue)")
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 8)], spacing: 8) {
                        ForEach(all) { progression in
                            // The numerals of a long one do not fit beside its name.
                            Chip(title: progression.title.count > 24 ? progression.name ?? progression.title : progression.label, on: chosen.contains(progression.id)) { chosen.formSymmetricDifference([progression.id]) }
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        } header: { Text("Progressions") } footer: { Text("In each group the most frequent ones first, counted in 136,000 songs and 1,186 jazz standards.") }
    }
}
