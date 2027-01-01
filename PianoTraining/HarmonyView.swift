import SwiftUI

#if !RULES
/// The page before Progressions: which ones, how their chords are laid out, in which keys, and what is seen.
struct HarmonyView: View {
    let player: Player
    let statistics: Statistics
    let course: Course, leads: Course
    /// "In a song", and the progressions that have one.
    @State private var sings = false
    @State private var sequences: [Together.Sequence] = []
    @Stored var settings

    init(_ player: Player, _ statistics: Statistics, _ course: Course, leads: Course) {
        (self.player, self.statistics, self.course, self.leads) = (player, statistics, course, leads)
    }

    private var own: Harmony { settings.harmony }
    /// Lead sheets with what is set on its page, at the tempo that it has reached.
    private var song: Settings {
        var own = settings
        if own.autoLeads { own.leads.tempo = Int(leads.tempo(harmony: LeadWay.position.rawValue).rounded()) }
        own.autoLeads = false
        return own
    }

    var body: some View {
        let start = settings.harmonyStart
        SetUpPage(player, statistics, course, $settings, errorsBy: "progression", isEmpty: start.isEmpty, note: start.note) {
            HarmonyStart(course: course)
            if LeadBook.isThere {
                Section {
                    Button { sings = true } label: {
                        LabeledContent { Text(sequences.first?.name(numbers: own.numbers) ?? "None of these is in a tune") } label: { Label("In a song", systemImage: "music.note.list") }.padding(.vertical, 6)
                    }
                    .disabled(sequences.isEmpty)
                } footer: { Text("A tune that has these chords, and you play them under it: eight bars first, then all of it.") }
            }
            if !settings.autoHarmony || own.chosen {
                HarmonyMaterial()
                StyleRows(chosen: $settings.harmony.rhythms, about: HarmonyMaterial.styles)
            }
            HarmonyWays()
        } more: { HarmonyBeat() }
        .navigationDestination(isPresented: $sings) { Same(SightReadingView(player, statistics, leads, song, waiting: settings.waitForPedal, for: sequences)) }
        .task(id: "\(settings.autoHarmony) \(own.groups) \(own.keys.map(\.rawValue).sorted()) \(sings)") {
            guard LeadBook.isThere, !sings else { return }
            sequences = Together.inSongs(Together.played(course, settings), leads.settings.leads)
        }
    }
}
#endif

/// What the left hand plays under the chords: what the voicing says, or an accompaniment that was taken from a piece.
struct OwnAccompaniments: Part {
    @Binding var chosen: String?
    /// Those that fit here.
    let all: [Accompaniment]
    /// Where it can come.
    let way: String
    let remove: (Accompaniment) -> Void

    private var words: Words { Words("Left hand in “\(way)”", "What the left hand has under the tune or the chords: the usual notes, or those of a piece it was taken from.") }
    var nodes: [Leaf] { all.isEmpty ? [] : [Leaf(words, also: all.map(\.name))] }

    #if !RULES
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
                    Button(role: .destructive) { remove(one) } label: { Text("Remove").foregroundStyle(.badText) }
                    .buttonStyle(.borderless)
                }
                .padding(.vertical, 6)
            }
        }
    }
    #endif
}

/// Which progressions, by their groups.
struct ProgressionPicker: View {
    @Binding var chosen: Set<String>
    let source: ChordSource

    static func nodes(_ source: ChordSource) -> [Leaf] { Progression.order(source).map { Leaf($0.title, also: [$0.name, $0.label, $0.group.rawValue].compactMap { $0 }) } }

    #if !RULES
    var body: some View {
        Section {
            ForEach(Progression.Group.allCases, id: \.self) { group in
                let row = ProgressionRow(group, source)
                VStack(alignment: .leading, spacing: 8) {
                    Beside { Text(group.rawValue).foregroundStyle(.secondary) } content: {
                        Button(row.button(chosen)) { chosen = row.turned(chosen) }
                        .buttonStyle(.borderless).accessibilityLabel("\(row.button(chosen)) of \(group.rawValue)")
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 8)], spacing: 8) {
                        ForEach(row.all) { progression in
                            Chip(title: progression.chip, on: chosen.contains(progression.id)) { chosen.formSymmetricDifference([progression.id]) }.spot(progression.title)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        } header: { Text("Progressions") } footer: { Text("In each group the most frequent ones first, counted in 136,000 songs of the collection Chordonomicon and the 1,186 jazz standards of iRb.") }
    }
    #endif
}

/// What the start page of Progressions begins with.
struct HarmonyStart: Rowed {
    let course: Course
    @Stored var settings
    private var own: Harmony { settings.harmony }

    var rows: some Part {
                Section {
                    AutomaticRows(course, isOn: $settings.autoHarmony, chosen: $settings.harmony.chosen)
                } footer: {
                    Text(settings.autoHarmony ? "From easy to hard, each in all keys. \(settings.listens ? "The app plays each one first. " : "")\(settings.showsNew ? "A new one shows its notes; later only the chord symbols." : "")" : "Every chosen progression with every chosen voicing that fits it, in all chosen keys.")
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
            Choice(.page, Harmony.Shown.allCases, $settings.harmony.shown) { $0 == .numerals && own.numbers ? "Numbers" : $0.rawValue }
            Choice("Rhythm of the chords", "Held: once, until the next chord. Quarter notes: on every beat. Charleston: long, then short off the beat. Broken: note by note.", Harmony.Pattern.allCases, $settings.harmony.pattern, \.rawValue)
            OwnAccompaniments(chosen: $settings.harmony.chosenOwn, all: own.fitting, way: Voicing.close.name) { settings.remove($0) }
            Menued(.order, Technique.Order.allCases, $settings.harmony.order, \.rawValue)
        } header: { Text("How") } footer: { Text("Without the notes only the first chord is written out.") }
        }
    }
}

/// The beat and the strictness on that page.
struct HarmonyBeat: Rowed {
    @Stored var settings
    private var own: Harmony { settings.harmony }
    private var hasBeat: Bool { own.hasBeat(settings.autoHarmony) }

    var rows: some Part {
                Section {
                    Toggle(.chordsFree, isOn: $settings.harmony.isFree).padding(.vertical, 6)
                    When(!settings.autoHarmony && hasBeat, settings.autoHarmony ? "Automatic" : "Free tempo", "off") { Tempo(.tempo, usual: nil, $settings.harmony.tempo, 20...300) { "\($0) quarter notes a minute" }.padding(.vertical, 6) }
                    When(hasBeat, "Free tempo", "off") {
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
                    Toggle(.bass, isOn: $settings.playsBass).padding(.vertical, 6)
                    Drums(settings: $settings)
                    }
                    Number("Rounds of a short progression", "How often you play a progression of up to four bars in a row. In Automatic practice you play it once.", usual: Settings.first.harmony.rounds, $settings.harmony.rounds, 1...8) { "\($0)" }.padding(.vertical, 6)
                    Toggle(.listen, isOn: $settings.listens).padding(.vertical, 6)
                    OnStart { Waits(settings: $settings) }
                } header: { Text("Beat") }
                OnStart { Strictness(settings: $settings, subject: .harmony) }
    }
}

/// Which progressions, voicings and keys.
struct HarmonyMaterial: View {
    static let styles = "Each progression that is chosen comes in each of these styles."
    @Stored var settings
    private var own: Harmony { settings.harmony }

    static func nodes(_ source: ChordSource) -> [Leaf] { ProgressionPicker.nodes(source) + Voicing.allCases.map { Leaf(Words($0.name, $0.details)) } + SightKeyPicker(keys: .constant([])).nodes }

    var body: some View {
        ProgressionPicker(chosen: $settings.harmony.progressions, source: settings.chordSource)
        Section {
            ForEach(Voicing.allCases, id: \.self) { voicing in
                Toggle(voicing.name, voicing.details, isOn: Binding { own.voicings.contains(voicing) } set: { _ in settings.harmony.voicings.formSymmetricDifference([voicing]) }).spot(voicing.name).padding(.vertical, 4)
            }
        } header: { Text("Voicings") } footer: { Text("The open chord is for triads. Shell, root with third and seventh, rootless, fourths, Drop 2 and upper structures are for chords with a seventh. Each chord comes in the position closest to the one before, and only that one is right. In close chords that share no note the hand goes against the bass; the info button of an exercise shows how.") }
        Section("Keys") { SightKeyPicker(keys: $settings.harmony.keys) }
    }
}
