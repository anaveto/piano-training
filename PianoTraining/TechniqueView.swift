import SwiftUI

/// The page before Technique: what is practised and how. Each choice goes with every other one.
struct TechniqueView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    /// Among which the exercises from the user's own music are practised (FewBarsView.swift).
    let passages: Course
    @Environment(Midi.self) private var midi
    @State private var made = OwnExercises()
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    @Stored var settings
    /// A finger pattern of one's own, as it is typed.

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ passages: Course) {
        (self.player, self.statistics, self.course, self.passages) = (player, statistics, course, passages)
    }

    private var own: Technique { settings.technique }
    /// Of what is chosen, at which tempo it was clean.
    private var fastest: String {
        let best = own.exercises.flatMap { own in own.keys.compactMap { key in Speeds.shared.best["\(own.id):\(key.rawValue)"].map { (name: own.drill.title(in: key), tempo: $0.tempo) } } }.sorted { $0.tempo > $1.tempo }
        return best.prefix(3).map { "\($0.name) \($0.tempo)" }.joined(separator: " · ") + (best.count > 3 ? " · and \(best.count - 3) more" : "")
    }
    private var pushed: [Technique.Exercise] { settings.autoTechnique || own.isFree ? [] : own.exercises }
    private var hasExercises: Bool { settings.autoTechnique || (own.isFree ? !own.list.isEmpty : pushed.contains { $0.climb(own, settings.push) != nil }) }
    /// How many of what is chosen are put away until tomorrow.
    private var resting: Int { pushed.filter { $0.climb(own, settings.push) == nil }.count }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                OwnExercisesRows(own: made, course: passages, settings: settings)
                TechniqueStart(course: course)
                if !settings.autoTechnique || own.chosen { TechniqueMaterial() }
                TechniqueWays()
                if !statistics.allTime(.technique).isEmpty {
                    Section("Errors by exercise") {
                        ErrorsView(subject: .technique, rows: settings.techniqueErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                Section {
                    if !settings.autoTechnique {
                        TechniqueTempo()
                        if !own.isFree { Pushing(push: $settings.push).padding(.vertical, 6) }
                        if !fastest.isEmpty { LabeledContent("Fastest clean", value: fastest).padding(.vertical, 6) }
                    }
                    Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6)
                    MetronomeBeatVolume().padding(.vertical, 6)
                    MetronomeSubdivisionVolume().padding(.vertical, 6)
                    SameSoundRow().padding(.vertical, 6)
                    KeyboardBeatSoundRow().padding(.vertical, 6)
                    KeyboardSubdivisionSoundRow().padding(.vertical, 6)
                    IPadBeatSoundRow().padding(.vertical, 6)
                    IPadSubdivisionSoundRow().padding(.vertical, 6)
                    HiddenSoundsRow().padding(.vertical, 6)
                    MetronomeListenTempoRow().padding(.vertical, 6)
                    MetronomeListenTimeSignatureRow().padding(.vertical, 6)
                    MetronomeListenRow().padding(.vertical, 6)
                    Waits(settings: $settings)
                } header: { Text("Beat") } footer: { if !settings.autoTechnique, !own.isFree { Text(Pushing.about) } }
                Strictness(settings: $settings)
                Evenly(strict: $settings.strict)
                TechniqueDynamics()
                TechniqueSheet()
            }
            .font(.title3)
            Resting(count: resting, isAll: !hasExercises)
            StartButton(settings: settings, isDisabled: !hasExercises || midi.connected == nil, isCovered: showsProgress || showsSettings || made.isCovered) { (byPedal, started) = ($0, true) }
        }
        .onPaper()
        .navigationTitle(Subject.technique.title)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            course.adopt(settings)
        }
        .toolbar { AboutButton(.technique, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsMenu(subject: course.subject) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .technique, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { Same(SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal)) }
        .modifier(OwnExercisesPages(own: made, player: player, statistics: statistics, course: passages, settings: settings))
        .onAppear {
            // Another training may have changed them since this page was made.
            course.adopt(settings)
        }
    }
}

/// The loudness that is asked for, from pp to ff, and how long each change takes.
struct Shading: Rowed {
    @Binding var shade: Shade?

    private var own: Binding<Shade> { Binding { shade ?? Shade() } set: { shade = $0 } }

    var rows: some Part {
        Menued("Loudness", "How loud to play, such as p all through or a crescendo. Free: no loudness is asked for, or in “Learn a piece” the one in the music.", Drill.Loudness.allCases, Binding { shade?.shape ?? .free } set: { shape in
            if shape == .free { shade = nil } else { own.wrappedValue.shape = shape }
        }, \.name)
        let shade = shade ?? Shade()
        When(self.shade != nil && !shade.shape.isVoice, "Loudness") {
            Menued(shade.shape == .level ? "How loud" : "Softest", shade.shape == .level ? "The sign for the whole exercise, from very soft to very loud." : "The sign at the softest place, or for the softer hand.", Array(1...(shade.shape == .level ? 6 : 5)), own.low) { Shade.names[$0] ?? "" }
            When(shade.shape != .level, "Loudness", "changing") {
                Menued("Loudest", "The sign at the loudest place, or for the louder hand.", Array(2...6), own.high) { Shade.names[$0] ?? "" }
                Only(![.right, .left].contains(shade.shape)) { Menued(shade.shape == .echo ? "Each lasts" : "Each change lasts", shade.shape == .echo ? "How long the loud and the soft part each take." : "How long one crescendo or diminuendo takes.", Shade.lengths, own.beats) { $0 == 0 ? shade.shape == .echo ? "A bar" : "The whole exercise" : counted($0, "beat") } }
            }
        }
    }
}

/// What the start page of Scales and exercises begins with.
struct TechniqueStart: Rowed {
    let course: Course
    @Stored var settings

    var rows: some Part {
                Section {
                    Toggle(.automatic, isOn: $settings.autoTechnique).padding(.vertical, 6)
                    When(settings.autoTechnique, "Automatic") {
                        OnStart { CourseView(course: course).padding(.vertical, 6) }
                        OnStart { if !course.levels.isEmpty {
                            LabeledContent("Your speed", value: course.levels.sorted { $0.value > $1.value }.compactMap { group, speed in Drill(group).map { "\($0.name) \(Int(speed))" } }.prefix(4).joined(separator: " · ") + " notes a minute")
                                .padding(.vertical, 6)
                        } }
                        Toggle(.chosen, isOn: $settings.technique.chosen).padding(.vertical, 6)
                    }
                }
    }
}

/// The tempo of chosen exercises.
struct TechniqueTempo: Rowed {
    @Stored var settings
    private var own: Technique { settings.technique }

    var rows: some Part {
        When(!settings.autoTechnique, "Automatic", "off") {
                        Tempo(.tempo, usual: nil, $settings.technique.tempo, 20...300) { "\($0) quarter notes a minute" }.padding(.vertical, 6)
                        Toggle(.free, isOn: $settings.technique.isFree).padding(.vertical, 6)
                        Toggle(.pushes, isOn: $settings.technique.pushes).disabled(own.isFree)
        }
    }
}

/// Whether the loudness counts.
struct TechniqueDynamics: Rowed {
    @Stored var settings

    var rows: some Part {
        Section { Choice("Dynamics", "What happens when you play louder or softer than the signs ask for.", [Options.Judged.shown, .counted], $settings.technique.dynamics, \.rawValue) } header: { Text("Expression") } footer: { Text(OptionsSection.about) }
    }
}

/// What stands beside the notes.
struct TechniqueSheet: Rowed {
    @Stored var settings

    var rows: some Part {
                Section("Sheet music") {
                    Choice("Finger numbers", "Which notes have the number of the finger beside them.", Technique.Fingers.allCases, $settings.technique.fingers, \.rawValue)
                    OnStart { NoteColors(settings: $settings) }
                    Toggle("Leaps: hide the next note", "The next note appears only when you have played the one before it. Your hand has to find it at once.", isOn: $settings.technique.oneByOne).padding(.vertical, 6)
                }
    }
}

/// Which notes, played as what, in which keys.
struct TechniqueMaterial: View {
    @Stored var settings
    @State private var typed = ""
    private static let apart = Words("One hand after the other", "The hands leap in turns, two bars each. Off: both at the same time, which is harder; the widest leaps come in turns in any case, the keyboard has no room for them.")
    private var own: Technique { settings.technique }

    static func nodes(_ own: Technique) -> [Leaf] {
        func needs(_ form: Drill.Form, _ leaves: [Leaf]) -> [Leaf] { own.forms.contains(form) ? leaves : leaves.map { $0.needing(form.rawValue, "chosen") } }
        return Material.all.map { Leaf($0.name, also: [$0.group.rawValue]) } + Drill.Form.allCases.map { Leaf(Words($0.rawValue, $0.about), also: [$0.group.rawValue]) }
            + needs(.pattern, patterns(own).map { Leaf($0.name, also: ["Finger patterns"]) })
            + needs(.reach, Leap.Kind.allCases.map { Leaf(big($0.name), also: ["Leaps"]) } + Leap.reaches.map { Leaf(big(Leap.name($0)), also: ["Leaps"]) } + [Leaf(apart)]) + SightKeyPicker(keys: .constant([])).nodes
    }

    private static func patterns(_ own: Technique) -> [Pattern] { Pattern.short + own.patterns.sorted().compactMap { id in Pattern.ready.contains { $0.id == id } ? nil : Pattern.named(id) } + Pattern.hanon }
    private static func big(_ name: String) -> String { name.prefix(1).uppercased() + name.dropFirst() }

    var body: some View {
        Section {
            HStack(spacing: 24) {
                Button("All") { settings.technique.materials = Set(Material.all.map(\.id)) }
                Button("None") { settings.technique.materials = [] }
            }
            .buttonStyle(.borderless).padding(.vertical, 6)
            ForEach(Material.Group.allCases, id: \.self) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(group.rawValue).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], spacing: 8) {
                        ForEach(Material.all.filter { $0.group == group }) { material in
                            Chip(title: material.name, on: own.materials.contains(material.id)) { settings.technique.materials.formSymmetricDifference([material.id]) }.spot(material.name)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        } header: {
            Text("Notes")
        }
        Section {
            ForEach(Drill.Form.Group.allCases, id: \.self) { group in
                Text(group.rawValue).foregroundStyle(.secondary)
                ForEach(Drill.Form.allCases.filter { $0.group == group }, id: \.self) { form in
                    Toggle(form.rawValue, form.about, isOn: Binding { own.forms.contains(form) } set: { _ in settings.technique.forms.formSymmetricDifference([form]) }).spot(form.rawValue)
                        .opacity(possible.contains(form) ? 1 : 0.35)
                }
            }
        } header: {
            Text("Played as")
        } footer: {
            Text("Chords: the inversions of a triad or a seventh chord, or the seventh chord on every step of a seven-note scale. Pale ones do not go with the notes chosen above; left-hand patterns go with \u{201C}\(Material.Group.changes.rawValue)\u{201D} there.")
        }
        if own.forms.contains(.pattern) { patterns }
        if own.forms.contains(.reach) { leaps }
        if own.forms.contains(.orders) {
            Section {
                HStack(spacing: 8) {
                    ForEach(1...8, id: \.self) { note in
                        Chip(title: "\(note)", on: own.drill.four.contains(note)) {
                            // Always four: the one that was chosen first makes room.
                            guard !own.drill.four.contains(note) else { return }
                            settings.technique.drill.four = Array((own.drill.four + [note]).suffix(4))
                        }
                    }
                }
                .padding(.vertical, 6)
            } header: { Text("Four notes in every order") } footer: { Text("Which four notes of the scale you play in all their 24 orders.") }
        }
        Section("Keys") { SightKeyPicker(keys: $settings.technique.keys) }
    }

    /// Forms that go with at least one of the chosen materials.
    private var possible: Set<Drill.Form> { Set(Material.all.filter { own.materials.contains($0.id) }.flatMap(Drill.forms)) }

    private var leaps: some View {
        Section {
            ForEach([false, true], id: \.self) { isFind in
                VStack(alignment: .leading, spacing: 8) {
                    Text(isFind ? "Find the place, from off the keys" : "From place to place").foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 8)], spacing: 8) {
                        ForEach(Leap.Kind.allCases.filter { $0.isFind == isFind }, id: \.self) { kind in
                            Chip(title: Self.big(kind.name), on: own.leaps.contains(kind)) { settings.technique.leaps.formSymmetricDifference([kind]) }.spot(Self.big(kind.name))
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Up to").foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 8)], spacing: 8) {
                    ForEach(Leap.reaches, id: \.self) { reach in
                        Chip(title: Self.big(Leap.name(reach)), on: own.reaches.contains(reach)) { settings.technique.reaches.formSymmetricDifference([reach]) }.spot(Self.big(Leap.name(reach)))
                    }
                }
            }
            .padding(.vertical, 6)
            if own.drill.hands == 2 { Toggle(Self.apart, isOn: $settings.technique.drill.leap.isApart).padding(.vertical, 6).spot(Self.apart.name) }
        } header: {
            Text("Leaps")
        } footer: {
            Text("From one position to another and back, the same two for four bars. Both hands go outwards and back in mirror image.")
        }
    }

    private var patterns: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], spacing: 8) {
                ForEach(Self.patterns(own)) { pattern in
                    Chip(title: pattern.name, on: own.patterns.contains(pattern.id)) { settings.technique.patterns.formSymmetricDifference([pattern.id]) }.spot(pattern.name)
                }
            }
            .padding(.vertical, 6)
            HStack {
                Typed("Your own, such as 1 3 2 4", nil, text: $typed).keyboardType(.numbersAndPunctuation).autocorrectionDisabled()
                Button("Add") {
                    if let entered { settings.technique.patterns.insert(entered.id) }
                    typed = ""
                }
                .disabled(entered == nil)
            }
            .padding(.vertical, 6)
        } header: {
            Text("Finger patterns")
        } footer: {
            Text("The notes of one position, counted from the lowest, 1 to 9; then the same a step higher, and mirrored on the way down. Hanon: \u{201C}The Virtuoso Pianist\u{201D}, numbers 1 to 30.")
        }
    }
    private var entered: Pattern? {
        let digits = typed.filter { !" ,-".contains($0) }
        return Pattern.named("p" + digits)
    }
}

/// How chosen exercises are played.
struct TechniqueWays: Rowed {
    @Stored var settings
    private var own: Technique { settings.technique }
    private var touch: String { "Legato joins the notes, staccato keeps them short, two-note slurs join them in pairs, rolled chords go up note by note." }

    var rows: some Part {
        When(!settings.autoTechnique, "Automatic", "off") {
        Section {
            Menued(.order, Technique.Order.allCases, $settings.technique.order, \.rawValue)
            Menued(.page, Technique.Page.allCases, $settings.technique.page, \.rawValue)
            When(own.isFree, "Free tempo") { Number("Times in each key", "How often an exercise comes in one key before the next key.", usual: nil, $settings.technique.times, 1...20) { "\($0)" }.padding(.vertical, 6) }
        }
        Section("How") {
            Choice("Hands", "Which hand plays the exercise.", [2, 0, 1], $settings.technique.drill.hands) { ["Right", "Left", "Both"][$0] }
            When(own.drill.hands == 2, "Hands", "at both") { Menued("Hands together", "How the hands go side by side: at some distance, against each other, crossed, or the left one with chords.", Drill.Motion.allCases, $settings.technique.drill.motion, \.rawValue) }
            When(own.forms.contains(where: \.isSplit), "Notes and ways of playing", "at chords in two parts") { Toggle("Chords in two parts: the second part first", "Where a chord is played in two parts, they come the other way round.", isOn: $settings.technique.drill.turned).padding(.vertical, 6) }
            Choice("Octaves", "How many octaves it goes up before it turns round.", [1, 2, 3, 4], $settings.technique.drill.octaves) { "\($0)" }
            Number("Begin and turn on", "The scale or the chord begins and turns round on this note of it, not on the first one.", usual: nil, $settings.technique.drill.start, 0...7) { $0 == 0 ? "the first note" : "note \($0 + 1)" }.padding(.vertical, 6)
            Choice("Notes to a beat", "How fast the notes are: 1 is quarter notes, 2 eighths, 3 triplets, 4 sixteenths.", Array(1...9), $settings.technique.drill.figure) { "\($0)" }
            Menued("Long and short notes", "Even notes, or long and short ones in turn, as practice for even fingers.", Drill.Lengths.allCases, $settings.technique.drill.lengths, \.rawValue)
            Swing(swing: $settings.technique.drill.swing)
            Choice("Each note or chord", "How often each one is struck before the next.", [1, 2, 3, 4], $settings.technique.drill.repeats) { ["Once", "2 times", "3 times", "4 times"][$0 - 1] }
            Choice(own.drill.leftTouch == nil ? "Touch" : "Right hand's touch", touch, Drill.Touch.allCases, $settings.technique.drill.touch, \.rawValue)
            When(own.drill.hands == 2, "Hands", "at both") {
                Menued("Left hand's touch", touch, [nil] + Drill.Touch.allCases.map(Optional.some), $settings.technique.drill.leftTouch) { $0?.rawValue ?? "The same" }
            }
            Choice("Accent on every", "Which note you strike harder than the others, such as every third one.", [0, 2, 3, 4, 5], $settings.technique.drill.accent) { $0 == 0 ? "None" : $0 == 2 ? "2nd" : $0 == 3 ? "3rd" : "\($0)th" }
            Toggle("Another loudness each time", "The app chooses the loudness for each exercise. What went worst comes most often.", isOn: $settings.technique.changes).padding(.vertical, 6)
            When(!own.changes, "Another loudness each time", "off") { Shading(shade: $settings.technique.drill.shade) }
            When(own.forms.contains(.held), "Notes and ways of playing", "at “\(Drill.Form.held.rawValue)”") { Choice("Finger that holds its key", "This finger keeps its key down while the others play.", [1, 2, 3, 4, 5], $settings.technique.drill.holder) { "\($0)" } }
            Menued("Only these fingers", "These fingers alone play the exercise, again and again in this order.", ["", "12", "13", "23", "34", "45", "123", "1234", "12345", "345", "2345"], $settings.technique.drill.given) { $0.isEmpty ? "All" : $0.map(String.init).joined(separator: " ") }
        }
        }
    }
}
