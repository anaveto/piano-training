import SwiftUI

/// The page before Rhythm: read, echo, or two rhythms against each other, on any key or on notes.
struct RhythmView: View {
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

    private var own: Rhythm { settings.rhythm }
    private var hasExercises: Bool { settings.autoRhythm || (own.kind == .against || !own.skills.isEmpty) && (own.on == .tap || !own.keys.isEmpty) && (own.kind == .echo || resting < own.works.count) }
    /// How many of what is chosen are put away until tomorrow.
    private var resting: Int { settings.autoRhythm || own.kind == .echo ? 0 : own.works.filter { $0.climb(own.tempo, settings.push) == nil }.count }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                RhythmStart(course: course)
                RhythmMaterial()
                RhythmWays()
                if !statistics.allTime(.rhythm).isEmpty {
                    Section("Errors by rhythm") {
                        ErrorsView(subject: .rhythm, rows: settings.rhythmErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                RhythmBeat()
            }
            .font(.title3)
            Resting(count: resting, isAll: !hasExercises)
            StartButton(settings: settings, isDisabled: !hasExercises, isCovered: showsProgress || showsSettings) { (byPedal, started) = ($0, true) }
        }
        .onPaper()
        .navigationTitle("Rhythm")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            course.adopt(settings)
        }
        .toolbar { AboutButton(.rhythm, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsMenu(subject: course.subject) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .rhythm, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { Same(SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal)) }
        .onAppear {
            // Another training may have changed them since this page was made.
            course.adopt(settings)
        }
    }
}

/// What the start page of Rhythm begins with.
struct RhythmStart: Rowed {
    let course: Course
    @Stored var settings
    private var own: Rhythm { settings.rhythm }

    var rows: some Part {
                Section {
                    Toggle(.automatic, isOn: $settings.autoRhythm).padding(.vertical, 6)
                    When(settings.autoRhythm, "Automatic") {
                        OnStart { CourseView(course: course).padding(.vertical, 6) }
                        OnStart { if !course.levels.isEmpty {
                            LabeledContent("Your tempo", value: course.levels.sorted { $0.value > $1.value }.compactMap { item, tempo in Rhythm.name(item).map { "\($0) \(Int(tempo))" } }.prefix(4).joined(separator: " · "))
                                .padding(.vertical, 6)
                        } }
                        OnStart { LabeledContent("Target", value: "perfect, up to \(own.most) quarter notes a minute").padding(.vertical, 6) }
                        Toggle(.chosen, isOn: $settings.rhythm.chosen).padding(.vertical, 6)
                    }
                    When(!settings.autoRhythm, "Automatic", "off") {
                        Choice("Exercise", "Read: play what is written. Echo: listen, then play the same. Polyrhythm: two rhythms at once, one in each hand.", Rhythm.Kind.allCases, $settings.rhythm.kind, \.rawValue)
                    }
                } footer: {
                    if settings.autoRhythm { Text("Play what is written. Any key counts: the right hand's keys begin at \(keyNames[own.split % 12])\(own.split / 12 - 1).") } else if own.kind == .echo { Text("The page shows only what you played, and whether it was right.") }
                }
    }
}

/// How a chosen rhythm is played.
struct RhythmWays: Rowed {
    @Stored var settings
    private var own: Rhythm { settings.rhythm }

    var rows: some Part {
        When(!settings.autoRhythm && own.kind == .against, "Exercise", "at Polyrhythm, without “Automatic”") {
        Section {
            Aside { chips([(3, 2), (2, 3), (4, 3), (3, 4), (5, 3), (3, 5), (5, 4), (4, 5), (7, 4), (4, 7), (8, 3), (3, 8), (11, 12), (22, 12)].map { Ratio(right: $0, left: $1) }, width: 150, \.name,
                  on: { own.ratio.right == $0.right && own.ratio.left == $0.left }) { (settings.rhythm.ratio.right, settings.rhythm.ratio.left, settings.rhythm.ratio.beats) = ($0.right, $0.left, $0.right > 10 ? 4 : 1) }.padding(.vertical, 6) }
            Number("Right hand", "How many even notes this hand plays against those of the other one.", usual: nil, $settings.rhythm.ratio.right, 1...24) { $0 == 1 ? "1 note" : "\($0) notes" }.padding(.vertical, 6)
            Number("Left hand", "How many even notes this hand plays against those of the other one.", usual: nil, $settings.rhythm.ratio.left, 1...24) { $0 == 1 ? "1 note" : "\($0) notes" }.padding(.vertical, 6)
            Choice("Together in", "The number of beats in which both hands play all their notes and meet again.", [1, 2, 3, 4], $settings.rhythm.ratio.beats) { counted($0, "beat") }
            Aside { if let grid = own.ratio.grid { LabeledContent("Together", value: grid).padding(.vertical, 6) } }
            Toggle("In turns with another one", "Two polyrhythms follow each other, such as 3 against 2 and 4 against 3.", isOn: $settings.rhythm.switches).padding(.vertical, 6)
            When(own.switches, "In turns with another one") {
                Number("Its right hand", "How many even notes the right hand plays in the second one.", usual: nil, $settings.rhythm.other.right, 1...24) { "\($0) notes" }.padding(.vertical, 6)
                Number("Its left hand", "How many even notes the left hand plays in the second one.", usual: nil, $settings.rhythm.other.left, 1...24) { "\($0) notes" }.padding(.vertical, 6)
            }
        } header: { Text("Right against left") } footer: { Text("B both hands, R right, L left, in equal parts of the time.") }
        }
        When(!settings.autoRhythm, "Automatic", "off") {
        Section("How") {
            if own.kind == .against {
                Choice("Hands", "Which hand plays its part of the rhythm.", [Rhythm.Hands.right, .left, .both], $settings.rhythm.pair, \.rawValue)
            } else {
                Menued("Hands", "Which hand plays the rhythm, and whether the other one keeps the beat.", Rhythm.Hands.allCases, $settings.rhythm.hands, \.rawValue)
            }
            When(own.chosenHands.alone != nil, "Hands", "at one hand") {
                Toggle(own.kind == .against ? .otherHand : Words(Words.otherHand.name, "The app plays the beat with the hand that you do not use."), isOn: $settings.rhythm.accompanied).padding(.vertical, 6)
            }
            Choice("Played on", "Any key: only the rhythm counts. The others: the written notes have to be right, too.", Rhythm.On.allCases, $settings.rhythm.on, \.rawValue)
        }
        When(own.on != .tap, "Played on", "other than any key") { Section("Keys") { SightKeyPicker(keys: $settings.rhythm.keys) } }
        }
    }
}

/// The beat and the strictness on that page.
struct RhythmBeat: Rowed {
    @Stored var settings
    private var own: Rhythm { settings.rhythm }

    var rows: some Part {
                Section("Beat") {
                    When(!settings.autoRhythm, "Automatic", "off") { Tempo(Words.tempo.name, "In 6/8, 9/8 and 12/8: dotted quarter notes.", usual: nil, $settings.rhythm.tempo, 20...300) { "\($0) quarter notes a minute" }.padding(.vertical, 6) }
                    When(!settings.echoes, "Exercise", "other than Echo") { OnStart { Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6) } }
                    When(settings.echoes, "Exercise", "at Echo") { OnStart { Toggle(.earMetronome, isOn: $settings.earMetronome).padding(.vertical, 6) } }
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
                    Number(.swing, usual: nil, $settings.rhythm.swing, 52...75) { "\($0) : \(100 - $0)" + ($0 == 67 ? ", as in triplets" : "") }.padding(.vertical, 6)
                    Number("Bars of an exercise", "How long one exercise is.", usual: nil, $settings.rhythm.bars, 1...16) { "\($0)" }.padding(.vertical, 6)
                    When(settings.autoRhythm || own.kind != .echo, "Exercise", "other than Echo") { Toggle(.listen, isOn: $settings.rhythm.listens).padding(.vertical, 6) }
                    OnStart { When(!settings.autoRhythm && own.kind == .echo, "Exercise", "Echo") { OnceEach(settings: $settings) } }
                    OnStart { Waits(settings: $settings) }
                }
                Section("Strictness") {
                    OnStart { Number(.timing, usual: Settings.first.rhythm.timing, $settings.rhythm.timing, 10...200, step: 5) { "\($0) ms early or late" }.padding(.vertical, 6) }
                    OnStart { Toggle(.noteLength, isOn: $settings.rhythm.judgeLength).padding(.vertical, 6) }
                }
                Section("Sheet music") { NoteColors(settings: $settings) }
    }
}

@MainActor private func chips<Item: Hashable>(_ items: [Item], width: CGFloat, _ name: @escaping (Item) -> String, on: @escaping (Item) -> Bool, tap: @escaping (Item) -> Void) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: 8)], spacing: 8) {
            ForEach(items, id: \.self) { item in Chip(title: name(item), on: on(item)) { tap(item) }.spot(name(item)) }
        }
    }

/// Which rhythms, polyrhythms and metres; `isAll`: also those that do not come as things are.
struct RhythmMaterial: View {
    @Stored var settings
    var isAll = false
    /// The metre that is being put together.
    @State private var metre: Metre?
    private var own: Rhythm { settings.rhythm }

    static func nodes(_ own: Rhythm) -> [Leaf] {
        Skill.all.map { Leaf(Words($0.name, $0.about), also: [$0.group.rawValue]) } + Ratio.ready.map { Leaf(Words($0.name, $0.about), also: ["Polyrhythm"]) } + (Metre.common + own.own).map { Leaf($0.name, also: ["Metre"]) }
    }

    var body: some View {
        if isAll || (settings.autoRhythm ? own.chosen : own.kind != .against) { skills }
        if isAll || settings.autoRhythm && own.chosen { ratios }
        if isAll || !settings.autoRhythm && own.kind != .against { metres }
    }

    @ViewBuilder private var skills: some View {
        Section {
            HStack(spacing: 24) {
                Button("All") { settings.rhythm.skills = Set(Skill.all.map(\.id)) }
                Button("None") { settings.rhythm.skills = [] }
            }
            .buttonStyle(.borderless).padding(.vertical, 6)
        } header: { Text("Rhythms") }
        ForEach(Skill.Group.allCases, id: \.self) { group in
            Section(group.rawValue) {
                ForEach(Skill.all.filter { $0.group == group }) { skill in
                    Toggle(skill.name, skill.about, isOn: Binding { own.skills.contains(skill.id) } set: { _ in settings.rhythm.skills.formSymmetricDifference([skill.id]) }).spot(skill.name)
                }
            }
        }
    }

    @ViewBuilder private var ratios: some View {
        Section {
            chips(Ratio.ready, width: 130, \.name, on: { own.against.contains($0.id) }) { settings.rhythm.against.formSymmetricDifference([$0.id]) }.padding(.vertical, 6)
        } header: { Text("Polyrhythms, right against left") } footer: { Text("3 against 2: \(Ratio().about).") }
    }

    @ViewBuilder private var metres: some View {
        Section {
            chips(Metre.common + own.own, width: 150, \.name, on: { own.metres.contains($0) }) { settings.rhythm.metres.formSymmetricDifference([$0]) }.padding(.vertical, 6)
            if let metre {
                HStack(spacing: 12) {
                    Text(metre.groups.isEmpty ? "Tap the groups" : metre.name).frame(minWidth: 200, alignment: .leading)
                    ForEach([2, 3, 4], id: \.self) { group in Button("+\(group)") { self.metre?.groups.append(group) }.buttonStyle(.tall).disabled(metre.beats > 20) }
                    Picker("Each beat", nil, selection: Binding { metre.unit } set: { self.metre?.unit = $0 }) { ForEach([4, 8, 16], id: \.self) { Text("/\($0)") } }.pickerStyle(.segmented).fixedSize()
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
                        Button(role: .destructive) {
                            settings.rhythm.metres.subtract(own.own)
                            settings.rhythm.own = []
                        } label: { Text("Remove your own ones").foregroundStyle(.badText) }
                    }
                }
                .buttonStyle(.borderless).padding(.vertical, 6)
            }
        } header: { Text("Metres") } footer: { Text("With none chosen, each rhythm comes in its usual metres.") }
    }
}
