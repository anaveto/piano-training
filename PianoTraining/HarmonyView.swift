import SwiftUI

/// The page before Progressions: which ones, how their chords are laid out, in which keys, and what is seen.
struct HarmonyView: View {
    let player: Player
    let statistics: Statistics
    let course: Course, leads: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    /// "In a song", and the progressions that have one.
    @State private var sings = false
    @State private var sequences: [Together.Sequence] = []
    @State private var settings = Settings.load()

    init(_ player: Player, _ statistics: Statistics, _ course: Course, leads: Course) {
        (self.player, self.statistics, self.course, self.leads) = (player, statistics, course, leads)
    }

    private var own: Harmony { settings.harmony }
    private var hasExercises: Bool { settings.autoHarmony || !own.list.isEmpty }
    /// Lead sheets with what is set on its page, at the tempo that it has reached.
    private var song: Settings {
        var own = settings
        if own.autoLeads { own.leads.tempo = Int(leads.tempo(harmony: LeadWay.position.rawValue).rounded()) }
        own.autoLeads = false
        return own
    }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                Section {
                    Toggle(.automatic, isOn: $settings.autoHarmony).padding(.vertical, 6)
                    if settings.autoHarmony {
                        CourseView(course: course).padding(.vertical, 6)
                        Number(.target, usual: Settings.first.harmonyTarget, $settings.harmonyTarget, 10...100) { "\($0)% right" }.padding(.vertical, 6)
                        Toggle(.chosen, isOn: $settings.harmony.chosen).padding(.vertical, 6)
                    }
                } footer: {
                    Text(settings.autoHarmony ? "From easy to hard, each in all keys. \(settings.harmony.listens ? "The app plays each one first. " : "")\(settings.harmony.showsNew ? "A new one shows its notes; later only the chord symbols." : "")" : "Every chosen progression with every chosen voicing that fits it, in all chosen keys.")
                }
                if LeadBook.isThere {
                    Section {
                        Button { sings = true } label: {
                            LabeledContent { Text(sequences.first?.name(numbers: own.numbers) ?? "None of these is in a tune") } label: { Label("In a song", systemImage: "music.note.list") }.padding(.vertical, 6)
                        }
                        .disabled(sequences.isEmpty)
                    } footer: { Text("A tune that has these chords, and you play them under it: eight bars first, then all of it.") }
                }
                if !settings.autoHarmony || own.chosen { material }
                if !settings.autoHarmony { how }
                if !statistics.allTime(.harmony).isEmpty {
                    Section("Errors by progression") {
                        ErrorsView(subject: .harmony, rows: settings.harmonyErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                Section {
                    if !settings.autoHarmony { Number(.tempo, usual: nil, $settings.harmony.tempo, 20...300, step: 2) { "\($0) quarter notes a minute" }.padding(.vertical, 6) }
                    Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6)
                    Toggle(.bass, isOn: $settings.harmony.bass).padding(.vertical, 6)
                    Number("Rounds of a short progression", "How often you play a progression of up to four bars in a row.", usual: Settings.first.harmony.rounds, $settings.harmony.rounds, 1...8) { "\($0)" }.padding(.vertical, 6)
                    Toggle(.listen, isOn: $settings.harmony.listens).padding(.vertical, 6)
                    Waits(settings: $settings)
                } header: { Text("Beat") }
                Section("Strictness") {
                    Number(.timing, usual: Settings.first.harmony.timing, $settings.harmony.timing, 10...300, step: 10) { "\($0) ms early or late" }.padding(.vertical, 6)
                    Toggle(.noteLength, isOn: $settings.harmony.judgeLength).padding(.vertical, 6)
                    Toggle(.octave, isOn: $settings.harmony.exact).padding(.vertical, 6)
                }
                Section("Sheet music") { NoteColors(settings: $settings) }
            }
            .font(.title3)
            StartButton(settings: settings, isDisabled: !hasExercises, isCovered: showsProgress || showsSettings) { (byPedal, started) = ($0, true) }
        }
        .background(Color.paper)
        .navigationTitle("Progressions")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
        }
        .toolbar { AboutButton(.harmony, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .harmony, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal) }
        .navigationDestination(isPresented: $sings) { SightReadingView(player, statistics, leads, song, waiting: settings.waitForPedal, for: sequences) }
        .task(id: "\(settings.autoHarmony) \(own.groups) \(own.keys.map(\.rawValue).sorted()) \(sings || started)") {
            guard LeadBook.isThere, !sings, !started else { return }
            sequences = Together.inSongs(Together.played(course, settings), leads.settings.leads)
        }
        .onAppear {
            // Another training may have changed them since this page was made.
            settings = .load()
        }
    }

    @ViewBuilder private var material: some View {
        ProgressionPicker(chosen: $settings.harmony.progressions, source: own.source)
        Section {
            ForEach(Voicing.allCases, id: \.self) { voicing in
                Toggle(voicing.name, voicing.details, isOn: Binding { own.voicings.contains(voicing) } set: { _ in settings.harmony.voicings.formSymmetricDifference([voicing]) }).padding(.vertical, 4)
            }
        } header: { Text("Voicings") } footer: { Text("Shell, rootless, fourths and Drop 2 are for chords with a seventh, the open chord for triads. Each chord comes in the position closest to the one before.") }
        Section("Keys") { SightKeyPicker(keys: $settings.harmony.keys) }
    }

    @ViewBuilder private var how: some View {
        Section {
            Choice(.page, Harmony.Shown.allCases, $settings.harmony.shown) { $0 == .numerals && settings.harmony.numbers ? "Numbers" : $0.rawValue }
            Choice("Rhythm of the chords", "Held: once, until the next chord. Quarter notes: on every beat. Charleston: long, then short off the beat. Broken: note by note.", Harmony.Pattern.allCases, $settings.harmony.pattern, \.rawValue)
            OwnAccompaniments(own: $settings.harmony.own, chosen: $settings.harmony.chosenOwn, all: own.fitting, way: Voicing.close.name)
            Menued(.order, Technique.Order.allCases, $settings.harmony.order, \.rawValue)
        } header: { Text("How") } footer: { Text("Without the notes only the first chord is written out.") }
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
            Picker("Left hand in “\(way)”", "What the left hand has under the tune or the chords: the usual notes, or those of a piece it was taken from.", selection: $chosen) {
                Text("The usual one").tag(String?.none)
                ForEach(all) { Text("As in \($0.name)").tag(Optional($0.id)) }
            }
            .pickerStyle(.menu)
            .padding(.vertical, 6)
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
