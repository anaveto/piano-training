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

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    private var own: Technique { settings.technique }
    private var hasExercises: Bool { settings.autoTechnique || !own.list.isEmpty }

    var body: some View {
        VStack(spacing: 24) {
            List {
                Section {
                    Toggle("Automatic", isOn: $settings.autoTechnique).padding(.vertical, 6)
                    if settings.autoTechnique {
                        CourseView(course: course).padding(.vertical, 6)
                        if !course.levels.isEmpty {
                            LabeledContent("Your speed", value: course.levels.sorted { $0.value > $1.value }.prefix(4).compactMap { group, speed in Drill(group).map { "\($0.name) \(Int(speed))" } }.joined(separator: " · ") + " notes a minute")
                                .padding(.vertical, 6)
                        }
                        Number("Target", $settings.techniqueTarget, 10...100) { "\($0) % right" }.padding(.vertical, 6)
                        Toggle("Only what is chosen", isOn: $settings.technique.chosen).padding(.vertical, 6)
                    }
                }
                if !settings.autoTechnique || own.chosen { material }
                if !settings.autoTechnique { how }
                if !statistics.allTime(.technique).isEmpty {
                    Section("Errors by exercise") {
                        ErrorsView(subject: .technique, rows: settings.techniqueErrors, showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                Section("Beat") {
                    if !settings.autoTechnique {
                        LabeledContent("Tempo") {
                            Stepper("\(own.tempo) beats a minute", value: $settings.technique.tempo, in: 20...300, step: 2).fixedSize()
                        }
                        .padding(.vertical, 6)
                    }
                    Toggle("Metronome", isOn: $settings.metronome).padding(.vertical, 6)
                    LabeledContent("Wait between exercises") {
                        Stepper("\(settings.gap) beats", value: $settings.gap, in: 0...64).fixedSize()
                    }
                    .padding(.vertical, 6)
                    Toggle("Wait also where the key stays the same", isOn: $settings.gapInKey).padding(.vertical, 6)
                    Toggle("Wait for the \(pedalNames[settings.pedal] ?? "") pedal to start", isOn: $settings.waitForPedal).padding(.vertical, 6)
                }
                Strictness(settings: $settings)
                Section("Sheet music") {
                    choice("Fingers", Technique.Fingers.allCases, $settings.technique.fingers, \.rawValue)
                    Toggle("Note colors", isOn: $settings.noteColors).padding(.vertical, 6)
                }
            }
            .font(.title3)
            Button {
                byPedal = false
                started = true
            } label: {
                Text("Start").font(.title).frame(maxWidth: 400).padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!hasExercises)
            .padding(.bottom, 48)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Technique")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
            midi.pedal = settings.pedal
        }
        .toolbar { SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .technique) }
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
            HStack(spacing: 8) {
                ForEach(Drill.Form.allCases, id: \.self) { form in
                    Chip(title: form.rawValue, on: own.forms.contains(form)) { settings.technique.forms.formSymmetricDifference([form]) }
                }
            }
            .padding(.vertical, 6)
        } header: {
            Text("Played as")
        } footer: {
            Text("Chords: of a triad or seventh chord its inversions, of a scale with seven notes the seventh chord on every step.")
        }
        Section("Keys") { SightKeyPicker(keys: $settings.technique.keys) }
    }

    @ViewBuilder private var how: some View {
        Section {
            choice("From key to key", Technique.Order.allCases, $settings.technique.order, \.rawValue)
            LabeledContent("Times in each key") { Stepper("\(own.times)", value: $settings.technique.times, in: 1...20).fixedSize() }.padding(.vertical, 6)
        }
        Section("How") {
            choice("Hands", [2, 0, 1], $settings.technique.drill.hands) { ["Right", "Left", "Both"][$0] }
            if own.drill.hands == 2 { choice("Together", Drill.Motion.allCases, $settings.technique.drill.motion, \.rawValue) }
            choice("Octaves", [1, 2, 3, 4], $settings.technique.drill.octaves) { "\($0)" }
            LabeledContent("Begin and turn on") {
                Stepper(own.drill.start == 0 ? "the first note" : "note \(own.drill.start + 1)", value: $settings.technique.drill.start, in: 0...7).fixedSize()
            }
            .padding(.vertical, 6)
            choice("Notes to a beat", [1, 2, 3, 4, 6, 8], $settings.technique.drill.figure) { "\($0)" }
            choice("Touch", Drill.Touch.allCases, $settings.technique.drill.touch, \.rawValue)
            choice("Accent on every", [0, 2, 3, 4, 5], $settings.technique.drill.accent) { $0 == 0 ? "None" : $0 == 2 ? "2nd" : $0 == 3 ? "3rd" : "\($0)th" }
        }
    }

    private func choice<Value: Hashable>(_ title: String, _ values: [Value], _ chosen: Binding<Value>, _ name: @escaping (Value) -> String) -> some View {
        LabeledContent(title) {
            Picker(title, selection: chosen) { ForEach(values, id: \.self) { Text(name($0)) } }.pickerStyle(.segmented).fixedSize()
        }
        .padding(.vertical, 6)
    }
}
