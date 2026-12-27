import SwiftUI

/// The page before Rhythm: read, echo, or two rhythms against each other, on any key or on notes.
struct RhythmView: View {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    @State private var settings = Settings.load()
    /// The metre that is being put together.
    @State private var metre: Metre?

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    private var own: Rhythm { settings.rhythm }
    private var hasExercises: Bool { settings.autoRhythm || (own.kind == .against || !own.skills.isEmpty) && (own.on == .tap || !own.keys.isEmpty) }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                Section {
                    Toggle("Automatic", isOn: $settings.autoRhythm).padding(.vertical, 6)
                    if settings.autoRhythm {
                        CourseView(course: course).padding(.vertical, 6)
                        if !course.levels.isEmpty {
                            LabeledContent("Your tempo", value: course.levels.sorted { $0.value > $1.value }.compactMap { item, tempo in Rhythm.name(item).map { "\($0) \(Int(tempo))" } }.prefix(4).joined(separator: " · "))
                                .padding(.vertical, 6)
                        }
                        LabeledContent("Target", value: "perfect, up to \(own.most) beats a minute").padding(.vertical, 6)
                        Toggle("Only what is chosen", isOn: $settings.rhythm.chosen).padding(.vertical, 6)
                    } else {
                        Choice("Exercise", Rhythm.Kind.allCases, $settings.rhythm.kind, \.rawValue)
                    }
                } footer: {
                    Text(settings.autoRhythm ? "Play what is written. Any key counts: the right hand's keys begin at middle C."
                        : own.kind == .read ? "Play what is written." : own.kind == .echo ? "Listen, then play the same. The notes appear as you play." : "Two rhythms at once, one in each hand.")
                }
                if settings.autoRhythm ? own.chosen : own.kind != .against { skills }
                if settings.autoRhythm, own.chosen { ratios }
                if !settings.autoRhythm {
                    if own.kind == .against { against } else { metres }
                    how
                }
                if !statistics.allTime(.rhythm).isEmpty {
                    Section("Errors by rhythm") {
                        ErrorsView(subject: .rhythm, rows: settings.rhythmErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                Section("Beat") {
                    if !settings.autoRhythm { Number("Tempo", $settings.rhythm.tempo, 20...300, step: 2) { "\($0) beats a minute" }.padding(.vertical, 6) }
                    Toggle("Metronome", isOn: $settings.metronome).padding(.vertical, 6)
                    Number("Swing eighths", $settings.rhythm.swing, 52...75) { "\($0) : \(100 - $0)" + ($0 == 67 ? ", as in triplets" : "") }.padding(.vertical, 6)
                    Number("Bars of an exercise", $settings.rhythm.bars, 1...16) { "\($0)" }.padding(.vertical, 6)
                    if settings.autoRhythm || own.kind != .echo { Toggle("Listen to each exercise first", isOn: $settings.rhythm.listens).padding(.vertical, 6) }
                    Number("Wait between exercises", $settings.gap, 0...64) { counted($0, "beat") }.padding(.vertical, 6)
                    Toggle("Wait for the \(pedalNames[settings.pedal] ?? "") pedal to start", isOn: $settings.waitForPedal).padding(.vertical, 6)
                }
                Section("Strictness") {
                    Number("Right up to", $settings.rhythm.timing, 10...200, step: 5) { "\($0) ms early or late" }.padding(.vertical, 6)
                    Toggle("Note length", isOn: $settings.rhythm.judgeLength).padding(.vertical, 6)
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
        .navigationTitle("Rhythm")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
            midi.pedal = settings.pedal
        }
        .toolbar { AboutButton(.rhythm, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .rhythm, color: settings.color(.wrong)) }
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

    @ViewBuilder private var skills: some View {
        Section("Rhythms") {
            HStack(spacing: 24) {
                Button("All") { settings.rhythm.skills = Set(Skill.all.map(\.id)) }
                Button("None") { settings.rhythm.skills = [] }
            }
            .buttonStyle(.borderless).padding(.vertical, 6)
            ForEach(Skill.Group.allCases, id: \.self) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(group.rawValue).foregroundStyle(.secondary)
                    chips(Skill.all.filter { $0.group == group }, width: 220, \.name, on: { own.skills.contains($0.id) }) { settings.rhythm.skills.formSymmetricDifference([$0.id]) }
                }
                .padding(.vertical, 6)
            }
        }
    }

    @ViewBuilder private var ratios: some View {
        Section("Polyrhythms, right against left") {
            chips(Ratio.ready, width: 130, \.name, on: { own.against.contains($0.id) }) { settings.rhythm.against.formSymmetricDifference([$0.id]) }.padding(.vertical, 6)
        }
    }

    @ViewBuilder private var metres: some View {
        Section {
            chips(Metre.common + own.own, width: 150, \.name, on: { own.metres.contains($0) }) { settings.rhythm.metres.formSymmetricDifference([$0]) }.padding(.vertical, 6)
            if let metre {
                HStack(spacing: 12) {
                    Text(metre.groups.isEmpty ? "Tap the groups" : metre.name).frame(minWidth: 200, alignment: .leading)
                    ForEach([2, 3, 4], id: \.self) { group in Button("+\(group)") { self.metre?.groups.append(group) }.buttonStyle(.bordered).disabled(metre.beats > 20) }
                    Picker("Each beat", selection: Binding { metre.unit } set: { self.metre?.unit = $0 }) { ForEach([4, 8, 16], id: \.self) { Text("/\($0)") } }.pickerStyle(.segmented).fixedSize()
                    Spacer()
                    Button("Cancel") { self.metre = nil }.buttonStyle(.borderless)
                    Button("Add") {
                        if !(Metre.common + own.own).contains(metre) { settings.rhythm.own.append(metre) }
                        settings.rhythm.metres.insert(metre)
                        self.metre = nil
                    }
                    .buttonStyle(.borderless).disabled(metre.groups.isEmpty)
                }
                .padding(.vertical, 6)
            } else {
                HStack(spacing: 24) {
                    Button("Another metre", systemImage: "plus") { metre = Metre([], 8) }
                    if !own.own.isEmpty {
                        Button("Remove your own ones", role: .destructive) {
                            settings.rhythm.metres.subtract(own.own)
                            settings.rhythm.own = []
                        }
                    }
                }
                .buttonStyle(.borderless).padding(.vertical, 6)
            }
        } header: { Text("Metres") } footer: { Text("With none chosen, each rhythm comes in the metres that it is usual in.") }
    }

    @ViewBuilder private var against: some View {
        Section {
            chips([(3, 2), (2, 3), (4, 3), (3, 4), (5, 3), (3, 5), (5, 4), (4, 5), (7, 4), (4, 7), (8, 3), (3, 8), (11, 12), (22, 12)].map { Ratio(right: $0, left: $1) }, width: 150, \.name,
                  on: { own.ratio.right == $0.right && own.ratio.left == $0.left }) { (settings.rhythm.ratio.right, settings.rhythm.ratio.left, settings.rhythm.ratio.beats) = ($0.right, $0.left, $0.right > 10 ? 4 : 1) }.padding(.vertical, 6)
            Number("Right hand", $settings.rhythm.ratio.right, 1...24) { $0 == 1 ? "1 note" : "\($0) notes" }.padding(.vertical, 6)
            Number("Left hand", $settings.rhythm.ratio.left, 1...24) { $0 == 1 ? "1 note" : "\($0) notes" }.padding(.vertical, 6)
            Choice("Over", [1, 2, 3, 4], $settings.rhythm.ratio.beats) { counted($0, "beat") }
            if let grid = own.ratio.grid { LabeledContent("Together", value: grid).padding(.vertical, 6) }
            Toggle("In turns with another one", isOn: $settings.rhythm.switches).padding(.vertical, 6)
            if own.switches {
                Number("Its right hand", $settings.rhythm.other.right, 1...24) { "\($0) notes" }.padding(.vertical, 6)
                Number("Its left hand", $settings.rhythm.other.left, 1...24) { "\($0) notes" }.padding(.vertical, 6)
            }
        } header: { Text("Right against left") } footer: { Text("B both hands, R right, L left, in equal parts of the time.") }
    }

    @ViewBuilder private var how: some View {
        Section("How") {
            if own.kind == .against {
                Choice("Hands", [Rhythm.Hands.right, .left, .both], $settings.rhythm.pair, \.rawValue)
            } else {
                Picker("Hands", selection: $settings.rhythm.hands) { ForEach(Rhythm.Hands.allCases, id: \.self) { Text($0.rawValue) } }.padding(.vertical, 6)
            }
            if own.chosenHands.alone != nil {
                Toggle(own.kind == .against ? "The app plays the other hand" : "The app plays the beat with the other hand", isOn: $settings.rhythm.accompanied).padding(.vertical, 6)
            }
            Choice("Played on", Rhythm.On.allCases, $settings.rhythm.on, \.rawValue)
        }
        if own.on != .tap { Section("Keys") { SightKeyPicker(keys: $settings.rhythm.keys) } }
    }

    private func chips<Item: Hashable>(_ items: [Item], width: CGFloat, _ name: @escaping (Item) -> String, on: @escaping (Item) -> Bool, tap: @escaping (Item) -> Void) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: 8)], spacing: 8) {
            ForEach(items, id: \.self) { item in Chip(title: name(item), on: on(item)) { tap(item) } }
        }
    }
}

/// One of a few values side by side.
struct Choice<Value: Hashable>: View {
    let title: String, values: [Value]
    @Binding var chosen: Value
    let name: (Value) -> String

    init(_ title: String, _ values: [Value], _ chosen: Binding<Value>, _ name: @escaping (Value) -> String) { (self.title, self.values, _chosen, self.name) = (title, values, chosen, name) }

    var body: some View {
        LabeledContent(title) {
            Picker(title, selection: $chosen) { ForEach(values, id: \.self) { Text(name($0)) } }.pickerStyle(.segmented).fixedSize()
        }
        .padding(.vertical, 6)
    }
}
