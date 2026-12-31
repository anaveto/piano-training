import SwiftUI

/// The page before Progressions: which ones, how their chords are laid out, in which keys, and what is seen.
struct HarmonyView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    @Stored var settings

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    private var own: Harmony { settings.harmony }
    private var hasExercises: Bool { settings.autoHarmony || own.works.contains { $0.climb(own.tempo, settings.push) != nil } }
    /// How many of what is chosen are put away until tomorrow.
    private var resting: Int { settings.autoHarmony ? 0 : own.works.filter { $0.climb(own.tempo, settings.push) == nil }.count }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                HarmonyStart(course: course)
                if !settings.autoHarmony || own.chosen { HarmonyMaterial() }
                HarmonyWays()
                if !statistics.allTime(.harmony).isEmpty {
                    Section("Errors by progression") {
                        ErrorsView(subject: .harmony, rows: settings.harmonyErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                HarmonyBeat()
            }
            .font(.title3)
            Resting(count: resting, isAll: !hasExercises)
            StartButton(settings: settings, isDisabled: !hasExercises, isCovered: showsProgress || showsSettings) { (byPedal, started) = ($0, true) }
        }
        .onPaper()
        .navigationTitle("Progressions")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            course.adopt(settings)
        }
        .toolbar { AboutButton(.harmony, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsMenu(subject: course.subject) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .harmony, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { Same(SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal)) }
        .onAppear {
            // Another training may have changed them since this page was made.
            course.adopt(settings)
        }
    }
}

/// What the left hand plays under the chords: what the voicing says, or an accompaniment that was taken from a piece.
struct OwnAccompaniments: Part {
    @Binding var own: [Accompaniment]
    @Binding var chosen: String?
    /// Those that fit here.
    let all: [Accompaniment]
    /// Where it can come.
    let way: String

    private var words: Words { Words("Left hand in “\(way)”", "What the left hand has under the tune or the chords: the usual notes, or those of a piece it was taken from.") }
    var nodes: [Leaf] { all.isEmpty ? [] : [Leaf(words, also: all.map(\.name))] }

    var body: some View {
        if !all.isEmpty {
            Picker(words, selection: $chosen) {
                Text("The usual one").tag(String?.none)
                ForEach(all) { Text("As in \($0.name)").tag(Optional($0.id)) }
            }
            .pickerStyle(.menu)
            .padding(.vertical, 6).spot(words.name)
            ForEach(all) { one in
                LabeledContent("From \(one.name)") {
                    Button(role: .destructive) {
                        own.removeAll { $0.id == one.id }
                        if chosen == one.id { chosen = nil }
                    } label: { Text("Remove").foregroundStyle(.badText) }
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

    static func nodes(_ source: ChordSource) -> [Leaf] { Progression.order(source).map { Leaf($0.title, also: [$0.name, $0.label, $0.group.rawValue].compactMap { $0 }) } }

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
                            Chip(title: progression.title.count > 24 ? progression.name ?? progression.title : progression.label, on: chosen.contains(progression.id)) { chosen.formSymmetricDifference([progression.id]) }.spot(progression.title)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        } header: { Text("Progressions") } footer: { Text("In each group the most frequent ones first, counted in 136,000 songs and 1,186 jazz standards.") }
    }
}

/// What the start page of Progressions begins with.
struct HarmonyStart: Rowed {
    let course: Course
    @Stored var settings
    private var own: Harmony { settings.harmony }

    var rows: some Part {
                Section {
                    Toggle(.automatic, isOn: $settings.autoHarmony).padding(.vertical, 6)
                    When(settings.autoHarmony, "Automatic") {
                        OnStart { CourseView(course: course).padding(.vertical, 6) }
                        OnStart { Number(.target, usual: Settings.first.harmonyTarget, $settings.harmonyTarget, 10...100) { "\($0)% right" }.padding(.vertical, 6) }
                        Toggle(.chosen, isOn: $settings.harmony.chosen).padding(.vertical, 6)
                    }
                } footer: {
                    Text(settings.autoHarmony ? "From easy to hard, each in all keys. \(settings.harmony.listens ? "The app plays each one first. " : "")\(settings.harmony.showsNew ? "A new one shows its notes; later only the chord symbols." : "")" : "Every chosen progression with every chosen voicing that fits it, in all chosen keys.")
                }
    }
}

/// How chosen progressions are played.
struct HarmonyWays: Rowed {
    @Stored var settings
    private var own: Harmony { settings.harmony }

    var rows: some Part {
        When(!settings.autoHarmony, "Automatic", "off") {
        Section {
            Choice(.page, Harmony.Shown.allCases, $settings.harmony.shown, \.rawValue)
            Choice("Rhythm of the chords", "Held: once, until the next chord. Quarter notes: on every beat. Charleston: long, then short off the beat. Broken: note by note.", Harmony.Pattern.allCases, $settings.harmony.pattern, \.rawValue)
            OwnAccompaniments(own: $settings.harmony.own, chosen: $settings.harmony.chosenOwn, all: own.fitting, way: Voicing.close.name)
            Menued(.order, Technique.Order.allCases, $settings.harmony.order, \.rawValue)
        } header: { Text("How") } footer: { Text("Without the notes only the first chord is written out.") }
    
        }
    }
}

/// The beat and the strictness on that page.
struct HarmonyBeat: Rowed {
    @Stored var settings

    var rows: some Part {
                Section {
                    When(!settings.autoHarmony, "Automatic", "off") { Tempo(.tempo, usual: nil, $settings.harmony.tempo, 20...300) { "\($0) quarter notes a minute" }.padding(.vertical, 6) }
                    OnStart { Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6) }
                    OnStart { MetronomeBeatVolume().padding(.vertical, 6) }
                    OnStart { MetronomeSubdivisionVolume().padding(.vertical, 6) }
                    OnStart { SameSoundRow().padding(.vertical, 6) }
                    OnStart { KeyboardBeatSoundRow().padding(.vertical, 6) }
                    OnStart { KeyboardSubdivisionSoundRow().padding(.vertical, 6) }
                    OnStart { IPadBeatSoundRow().padding(.vertical, 6) }
                    OnStart { IPadSubdivisionSoundRow().padding(.vertical, 6) }
                    OnStart { HiddenSoundsRow().padding(.vertical, 6) }
                    OnStart { MetronomeListenTempoRow().padding(.vertical, 6) }
                    OnStart { MetronomeListenTimeSignatureRow().padding(.vertical, 6) }
                    OnStart { MetronomeListenRow().padding(.vertical, 6) }
                    Toggle(.bass, isOn: $settings.harmony.bass).padding(.vertical, 6)
                    Number("Rounds of a short progression", "How often you play a progression of up to four bars in a row. In Automatic practice you play it once.", usual: Settings.first.harmony.rounds, $settings.harmony.rounds, 1...8) { "\($0)" }.padding(.vertical, 6)
                    Toggle(.listen, isOn: $settings.harmony.listens).padding(.vertical, 6)
                    OnStart { Waits(settings: $settings) }
                } header: { Text("Beat") }
                Section("Strictness") {
                    OnStart { Number(.timing, usual: Settings.first.harmony.timing, $settings.harmony.timing, 10...300, step: 10) { "\($0) ms early or late" }.padding(.vertical, 6) }
                    OnStart { Toggle(.noteLength, isOn: $settings.harmony.judgeLength).padding(.vertical, 6) }
                    OnStart { Toggle(.octave, isOn: $settings.harmony.exact).padding(.vertical, 6) }
                }
                Section("Sheet music") { NoteColors(settings: $settings) }
    }
}

/// Which progressions, voicings and keys.
struct HarmonyMaterial: View {
    @Stored var settings
    private var own: Harmony { settings.harmony }

    static func nodes(_ own: Harmony) -> [Leaf] { ProgressionPicker.nodes(own.source) + Voicing.allCases.map { Leaf(Words($0.name, $0.details)) } + SightKeyPicker(keys: .constant([])).nodes }

    var body: some View {
        ProgressionPicker(chosen: $settings.harmony.progressions, source: own.source)
        Section {
            ForEach(Voicing.allCases, id: \.self) { voicing in
                Toggle(voicing.name, voicing.details, isOn: Binding { own.voicings.contains(voicing) } set: { _ in settings.harmony.voicings.formSymmetricDifference([voicing]) }).spot(voicing.name).padding(.vertical, 4)
            }
        } header: { Text("Voicings") } footer: { Text("Shell, rootless, fourths and Drop 2 are for chords with a seventh, the open chord for triads. Each chord comes in the position closest to the one before, and only that one is right.") }
        Section("Keys") { SightKeyPicker(keys: $settings.harmony.keys) }
    
    }
}
