import SwiftUI

/// The page before Technique: what is practised and how. Each choice goes with every other one.
struct TechniqueView: View {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    @State private var settings = Settings.load()
    /// A finger pattern of one's own, as it is typed.
    @State private var typed = ""

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    private var own: Technique { settings.technique }
    /// Of what is chosen, at which tempo it was clean.
    private var fastest: String {
        let best = own.exercises.flatMap { own in own.keys.compactMap { key in Speeds.shared.best["\(own.id):\(key.rawValue)"].map { (name: own.drill.title(in: key), tempo: $0.tempo) } } }.sorted { $0.tempo > $1.tempo }
        return best.prefix(3).map { "\($0.name) \($0.tempo)" }.joined(separator: " · ") + (best.count > 3 ? " · and \(best.count - 3) more" : "")
    }
    private var pushed: [Technique.Exercise] { settings.autoTechnique || !own.pushes ? [] : own.exercises }
    private var hasExercises: Bool { settings.autoTechnique || (own.pushes ? pushed.contains { $0.climb(own.tempo, settings.push) != nil } : !own.list.isEmpty) }
    /// How many of what is chosen are put away until tomorrow.
    private var resting: Int { pushed.filter { $0.climb(own.tempo, settings.push) == nil }.count }
    /// The keys that are still at their wall.
    private var walls: [(name: String, keys: String)] {
        pushed.compactMap { own in
            guard let walls = Speeds.shared.walls[own.id] else { return nil }
            let keys = own.keys.compactMap { key in walls[key.rawValue].map { "\(own.name(key.rawValue)) \($0)" } }
            return keys.isEmpty ? nil : (own.drill.name, keys.joined(separator: " · "))
        }
    }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                Section {
                    Toggle("Automatic", isOn: $settings.autoTechnique).padding(.vertical, 6)
                    if settings.autoTechnique {
                        CourseView(course: course).padding(.vertical, 6)
                        if !course.levels.isEmpty {
                            LabeledContent("Your speed", value: course.levels.sorted { $0.value > $1.value }.compactMap { group, speed in Drill(group).map { "\($0.name) \(Int(speed))" } }.prefix(4).joined(separator: " · ") + " notes a minute")
                                .padding(.vertical, 6)
                        }
                        Toggle("Only what is chosen", isOn: $settings.technique.chosen).padding(.vertical, 6)
                    }
                }
                if !settings.autoTechnique || own.chosen { material }
                if !settings.autoTechnique { how }
                if !statistics.allTime(.technique).isEmpty {
                    Section("Errors by exercise") {
                        ErrorsView(subject: .technique, rows: settings.techniqueErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                Section("Beat") {
                    if !settings.autoTechnique {
                        LabeledContent("Tempo") {
                            Stepper("\(own.tempo) beats a minute", value: $settings.technique.tempo, in: 20...300, step: 2).fixedSize()
                        }
                        .padding(.vertical, 6)
                        Toggle("Free tempo: the music waits for each note", isOn: $settings.technique.isFree).padding(.vertical, 6)
                        Toggle("Push the speed", isOn: $settings.technique.pushes).disabled(own.isFree).padding(.vertical, 6)
                        if own.pushes, !own.isFree { Pushing(push: $settings.push) }
                        ForEach(walls, id: \.name) { wall in LabeledContent("\(wall.name): only these keys until past this tempo", value: wall.keys).padding(.vertical, 6) }
                        if !fastest.isEmpty { LabeledContent("Fastest clean", value: fastest).padding(.vertical, 6) }
                    }
                    Toggle("Metronome", isOn: $settings.metronome).padding(.vertical, 6)
                    LabeledContent("Wait between exercises") {
                        Stepper(counted(settings.gap, "beat"), value: $settings.gap, in: 0...64).fixedSize()
                    }
                    .padding(.vertical, 6)
                    Toggle("Wait also where the key stays the same", isOn: $settings.gapInKey).padding(.vertical, 6)
                    Toggle("Wait for the \(pedalNames[settings.pedal] ?? "") pedal to start", isOn: $settings.waitForPedal).padding(.vertical, 6)
                }
                Strictness(settings: $settings)
                Evenly(strict: $settings.strict)
                Section("Sheet music") {
                    Choice("Fingers", Technique.Fingers.allCases, $settings.technique.fingers, \.rawValue)
                    Toggle("Note colors", isOn: $settings.noteColors).padding(.vertical, 6)
                    Toggle("Leaps: the next note shows when the one before it was struck", isOn: $settings.technique.oneByOne).padding(.vertical, 6)
                }
            }
            .font(.title3)
            if resting > 0 { Text(hasExercises ? "\(resting) put away until tomorrow" : "All of it is put away until tomorrow.").font(.title3).foregroundStyle(.secondary) }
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
        .navigationTitle("Technique")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
            midi.pedal = settings.pedal
        }
        .toolbar { AboutButton(.technique, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .technique, color: settings.color(.wrong)) }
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
                            Chip(title: material.name, on: own.materials.contains(material.id)) { settings.technique.materials.formSymmetricDifference([material.id]) }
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
                VStack(alignment: .leading, spacing: 8) {
                    Text(group.rawValue).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], spacing: 8) {
                        ForEach(Drill.Form.allCases.filter { $0.group == group }, id: \.self) { form in
                            Chip(title: form.rawValue, on: own.forms.contains(form)) { settings.technique.forms.formSymmetricDifference([form]) }
                                .opacity(possible.contains(form) ? 1 : 0.35)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        } header: {
            Text("Played as")
        } footer: {
            Text("Chords: of a triad or seventh chord its inversions, of a scale with seven notes the seventh chord on every step. What is pale does not go with the notes chosen above; the left hand's patterns go with \u{201C}\(Material.Group.changes.rawValue)\u{201D} there.")
        }
        if own.forms.contains(.pattern) { patterns }
        if own.forms.contains(.reach) { leaps }
        if own.forms.contains(.orders) {
            Section("Four notes in every order") {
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
            }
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
                            Chip(title: kind.name.prefix(1).uppercased() + kind.name.dropFirst(), on: own.leaps.contains(kind)) { settings.technique.leaps.formSymmetricDifference([kind]) }
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Up to").foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(Leap.reaches, id: \.self) { reach in
                        let name = Leap.name(reach)
                        Chip(title: name.prefix(1).uppercased() + name.dropFirst(), on: own.reaches.contains(reach)) { settings.technique.reaches.formSymmetricDifference([reach]) }
                    }
                }
            }
            .padding(.vertical, 6)
            if own.drill.hands == 2 { Toggle("One hand after the other", isOn: $settings.technique.drill.leap.isApart).padding(.vertical, 6) }
        } header: {
            Text("Leaps")
        } footer: {
            Text("Other leaps each time, up and down, from every note of the key. With both hands each one has leaps of its own.")
        }
    }

    private var patterns: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], spacing: 8) {
                ForEach(Pattern.short + own.patterns.sorted().compactMap { id in Pattern.ready.contains { $0.id == id } ? nil : Pattern.named(id) } + Pattern.hanon) { pattern in
                    Chip(title: pattern.name, on: own.patterns.contains(pattern.id)) { settings.technique.patterns.formSymmetricDifference([pattern.id]) }
                }
            }
            .padding(.vertical, 6)
            HStack {
                TextField("Your own, such as 1 3 2 4", text: $typed).keyboardType(.numbersAndPunctuation).autocorrectionDisabled()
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
            Text("The notes of one place, counted from its lowest one, 1 to 9; then the same one step higher, and back down turned over. Hanon: \u{201C}The Virtuoso Pianist\u{201D}, numbers 1 to 30.")
        }
    }
    private var entered: Pattern? {
        let digits = typed.filter { !" ,-".contains($0) }
        return Pattern.named("p" + digits)
    }

    @ViewBuilder private var how: some View {
        Section {
            Menued("From key to key", Technique.Order.allCases, $settings.technique.order, \.rawValue)
            Menued("What stands on the page", Technique.Page.allCases, $settings.technique.page, \.rawValue)
            LabeledContent("Times in each key") { Stepper("\(own.times)", value: $settings.technique.times, in: 1...20).fixedSize() }.padding(.vertical, 6)
        }
        Section("How") {
            Choice("Hands", [2, 0, 1], $settings.technique.drill.hands) { ["Right", "Left", "Both"][$0] }
            if own.drill.hands == 2 { Menued("Together", Drill.Motion.allCases, $settings.technique.drill.motion, \.rawValue) }
            if own.forms.contains(where: \.isSplit) { Toggle("Chords in two parts: the second part first", isOn: $settings.technique.drill.turned).padding(.vertical, 6) }
            Choice("Octaves", [1, 2, 3, 4], $settings.technique.drill.octaves) { "\($0)" }
            LabeledContent("Begin and turn on") {
                Stepper(own.drill.start == 0 ? "the first note" : "note \(own.drill.start + 1)", value: $settings.technique.drill.start, in: 0...7).fixedSize()
            }
            .padding(.vertical, 6)
            Choice("Notes to a beat", Array(1...9), $settings.technique.drill.figure) { "\($0)" }
            Menued("Lengths", Drill.Lengths.allCases, $settings.technique.drill.lengths, \.rawValue)
            Swing(swing: $settings.technique.drill.swing)
            Choice("Each note or chord", [1, 2, 3, 4], $settings.technique.drill.repeats) { ["Once", "2 times", "3 times", "4 times"][$0 - 1] }
            Choice(own.drill.leftTouch == nil ? "Touch" : "Right hand's touch", Drill.Touch.allCases, $settings.technique.drill.touch, \.rawValue)
            if own.drill.hands == 2 {
                Menued("Left hand's touch", [nil] + Drill.Touch.allCases.map(Optional.some), $settings.technique.drill.leftTouch) { $0?.rawValue ?? "The same" }
            }
            Choice("Accent on every", [0, 2, 3, 4, 5], $settings.technique.drill.accent) { $0 == 0 ? "None" : $0 == 2 ? "2nd" : $0 == 3 ? "3rd" : "\($0)th" }
            Toggle("Another loudness each time", isOn: $settings.technique.changes).padding(.vertical, 6)
            if !own.changes { Shading(shade: $settings.technique.drill.shade) }
            if own.forms.contains(.held) { Choice("Finger that holds its key", [1, 2, 3, 4, 5], $settings.technique.drill.holder) { "\($0)" } }
            Menued("Only these fingers", ["", "12", "13", "23", "34", "45", "123", "1234", "12345", "345", "2345"], $settings.technique.drill.given) { $0.isEmpty ? "All" : $0.map(String.init).joined(separator: " ") }
        }
    }
}

/// The loudness that is asked for, from pp to ff, and how long each change takes.
struct Shading: View {
    @Binding var shade: Shade?

    private var own: Binding<Shade> { Binding { shade ?? Shade() } set: { shade = $0 } }

    var body: some View {
        Menued("Loudness", Drill.Loudness.allCases, Binding { shade?.shape ?? .free } set: { shape in
            if shape == .free { shade = nil } else { own.wrappedValue.shape = shape }
        }, \.rawValue)
        if let shade, !shade.shape.isVoice {
            Menued(shade.shape == .level ? "Level" : "Softest", Array(1...(shade.shape == .level ? 6 : 5)), own.low) { Shade.names[$0] ?? "" }
            if shade.shape != .level {
                Menued("Loudest", Array(2...6), own.high) { Shade.names[$0] ?? "" }
                if ![.right, .left].contains(shade.shape) { Menued(shade.shape == .echo ? "Each lasts" : "Each change lasts", Shade.lengths, own.beats) { $0 == 0 ? shade.shape == .echo ? "A bar" : "The whole exercise" : counted($0, "beat") } }
            }
        }
    }
}

/// One of several, in a menu, where they are too long for a row.
struct Menued<Value: Hashable>: View {
    let title: String, values: [Value]
    @Binding var chosen: Value
    let name: (Value) -> String

    init(_ title: String, _ values: [Value], _ chosen: Binding<Value>, _ name: @escaping (Value) -> String) { (self.title, self.values, _chosen, self.name) = (title, values, chosen, name) }

    var body: some View {
        Picker(title, selection: $chosen) { ForEach(values, id: \.self) { Text(name($0)) } }.pickerStyle(.menu).padding(.vertical, 6)
    }
}
