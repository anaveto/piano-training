import SwiftUI

#if !RULES
/// The page before Rhythm: read, echo, or two rhythms against each other, on any key or on notes.
struct RhythmView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @Stored var settings

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    var body: some View {
        let start = settings.rhythmStart
        SetUpPage(player, statistics, course, $settings, errorsBy: "rhythm", isEmpty: start.isEmpty, note: start.note) {
            RhythmStart(course: course)
            RhythmMaterial()
            RhythmWays(level: course.pieceLevel)
        } more: { RhythmBeat() }
    }
}
#endif

/// What the start page of Rhythm begins with.
struct RhythmStart: Rowed {
    let course: Course
    @Stored var settings
    private var own: Rhythm { settings.rhythm }
    /// On few keys both hands have some.
    private var split: Int { settings.room.isWhole ? own.split : settings.room.split(own.split) }

    var rows: some Part {
                Section {
                    AutomaticRows(course, isOn: $settings.autoRhythm, chosen: $settings.rhythm.chosen) {
                        if !course.levels.isEmpty {
                            LabeledContent("Your tempo", value: course.levels.sorted { $0.value > $1.value }.compactMap { item, tempo in Rhythm.name(item).map { "\($0) \(Int(tempo))" } }.prefix(4).joined(separator: " · "))
                                .padding(.vertical, 6)
                        }
                        LabeledContent("Target", value: "perfect, up to \(own.most) beats a minute").padding(.vertical, 6)
                    }
                    When(!settings.autoRhythm, "Automatic", "off") {
                        Choice("Exercise", "Read: play what is written. Echo: listen, then play the same. Polyrhythm: two rhythms at once, one in each hand.", Rhythm.Kind.allCases, $settings.rhythm.kind, \.rawValue)
                    }
                } footer: {
                    if settings.autoRhythm { Text("Play what is written. Where only a rhythm is written, any key counts: the right hand's keys begin at \(keyNames[split % 12])\(split / 12 - 1).") } else if own.kind == .echo { Text("The page shows only what you played, and whether it was right.") }
                }
    }
}

/// How a chosen rhythm is played.
struct RhythmWays: Rowed {
    /// How hard the real pieces are by itself.
    let level: Double
    @Stored var settings
    private var own: Rhythm { settings.rhythm }
    private var isReal: Bool { own.on == .pieces }

    var rows: some Part {
        When(!settings.autoRhythm && own.kind == .against, "Exercise", "at Polyrhythm, without “Automatic”") {
        Section {
            Aside { chips(Rhythm.pairs, width: 150, \.name, on: own.isOn) { settings.rhythm.take($0) }.padding(.vertical, 6) }
            Number("Right hand", "How many even notes this hand plays against those of the other one.", usual: nil, $settings.rhythm.ratio.right, 1...24) { $0 == 1 ? "1 note" : "\($0) notes" }.padding(.vertical, 6)
            Number("Left hand", "How many even notes this hand plays against those of the other one.", usual: nil, $settings.rhythm.ratio.left, 1...24) { $0 == 1 ? "1 note" : "\($0) notes" }.padding(.vertical, 6)
            When(!isReal, "Played on", "other than real pieces") { Choice("Together in", "The number of beats in which both hands play all their notes and meet again.", [1, 2, 3, 4], $settings.rhythm.ratio.beats) { counted($0, "beat") } }
            Aside { if let grid = own.ratio.grid { LabeledContent("Together", value: grid).padding(.vertical, 6) } }
            When(!isReal, "Played on", "other than real pieces") {
                Toggle("In turns with another one", "Two polyrhythms follow each other, such as 3 against 2 and 4 against 3.", isOn: $settings.rhythm.switches).padding(.vertical, 6)
                When(own.switches, "In turns with another one") {
                    Number("Its right hand", "How many even notes the right hand plays in the second one.", usual: nil, $settings.rhythm.other.right, 1...24) { "\($0) notes" }.padding(.vertical, 6)
                    Number("Its left hand", "How many even notes the left hand plays in the second one.", usual: nil, $settings.rhythm.other.left, 1...24) { "\($0) notes" }.padding(.vertical, 6)
                }
            }
        } header: { Text("Right against left") } footer: { Text("B both hands, R right, L left, in equal parts of the time.") }
        }
        When(!settings.autoRhythm, "Automatic", "off") {
        Section {
            if own.kind == .against {
                Choice("Hands", "Which hand plays its part of the rhythm.", [Rhythm.Hands.right, .left, .both], $settings.rhythm.pair, \.rawValue)
            } else {
                let hands = isReal ? Binding { own.handsInPiece } set: { settings.rhythm.hands = $0 } : $settings.rhythm.hands
                Menued("Hands", isReal ? "Which hand plays the rhythm." : "Which hand plays the rhythm, and whether the other one keeps the beat.", isReal ? [.right, .left, .both] : Rhythm.Hands.allCases, hands, \.rawValue)
            }
            When(!isReal, "Played on", "other than real pieces") {
                When(own.chosenHands.alone != nil, "Hands", "at one hand") {
                    Toggle(own.kind == .against ? .otherHand : Words(Words.otherHand.name, "The app plays the beat with the hand that you do not use."), isOn: $settings.rhythm.accompanied).padding(.vertical, 6)
                }
            }
            Choice("Played on", "Any key: only the rhythm counts. The others: the written notes have to be right, too. In real pieces the app plays the hand that you do not use.", Rhythm.On.allCases, $settings.rhythm.on, \.rawValue)
            When(isReal, "Played on", "at real pieces") { Number("How hard", "1: the easiest pieces with the rhythm. 10: the hardest.", usual: nil, $settings.rhythm.level, 0...10) { $0 == 0 ? "as in Automatic: \(Int(level.rounded()))" : "\($0)" }.padding(.vertical, 6) }
        } header: { Text("How") } footer: { if let lacking = own.lacking { Text(lacking) } }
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
                    When(!settings.autoRhythm, "Automatic", "off") { Tempo(Words.tempo.name, "A beat is a quarter; in 3/8, 6/8, 9/8 and 12/8 a dotted quarter.", usual: nil, $settings.rhythm.tempo, 20...300) { "\($0) beats a minute" }.padding(.vertical, 6) }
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
                    Number(.swing, usual: nil, $settings.rhythm.swing, 52...75, spins: true) { "\($0) : \(100 - $0)" + ($0 == 67 ? ", as in triplets" : "") }.padding(.vertical, 6)
                    Number("Bars of an exercise", "How long one exercise is.", usual: nil, $settings.rhythm.bars, 1...16) { "\($0)" }.padding(.vertical, 6)
                    When(settings.autoRhythm || own.kind != .echo, "Exercise", "other than Echo") { Toggle(.listen, isOn: $settings.listens).padding(.vertical, 6) }
                    OnStart { When(settings.autoRhythm || own.kind == .echo || own.on == .pieces, "Played on", "at real pieces, or at Echo") { OnceEach(settings: $settings) } }
                    OnStart { Waits(settings: $settings) }
                }
                OnStart { Strictness(settings: $settings, subject: .rhythm) }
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
    @State private var leaves = false
    private var own: Rhythm { settings.rhythm }

    static func nodes(_ own: Rhythm) -> [Leaf] {
        Skill.all.map { Leaf(Words($0.name, $0.about), also: [$0.group.rawValue]) } + Ratio.ready.map { Leaf(Words($0.name, $0.about), also: ["Polyrhythm"]) } + own.allMetres.map { Leaf($0.name, also: ["Metre"]) }
    }

    #if !RULES
    var body: some View {
        let lists = settings.rhythmLists(isAll: isAll)
        if lists.skills { skills }
        if lists.ratios { ratios }
        if lists.metres { metres }
    }
    #endif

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

    #if !RULES
    /// The new metre as far as it is written, and what is added to it.
    @ViewBuilder private func groups(_ metre: Metre) -> some View {
        Text(metre.draft).frame(minWidth: 200, alignment: .leading)
        ForEach([2, 3, 4], id: \.self) { group in Button("+\(group)") { self.metre?.groups.append(group) }.buttonStyle(.tall).disabled(metre.isFull) }
        Picker("Lower number", nil, selection: Binding { metre.unit } set: { self.metre?.unit = $0 }) { ForEach([4, 8, 16], id: \.self) { Text("/\($0)") } }.pickerStyle(.segmented).fixedSize()
    }
    @ViewBuilder private func ends(_ metre: Metre) -> some View {
        Button("Cancel") { self.metre = nil }.buttonStyle(.borderless)
        Button("Add") {
            settings.rhythm.add(metre)
            self.metre = nil
        }
        .buttonStyle(.borderless).disabled(metre.groups.isEmpty)
    }

    @ViewBuilder private var metres: some View {
        Section {
            chips(own.allMetres, width: 150, \.name, on: { own.metres.contains($0) }) { settings.rhythm.metres.formSymmetricDifference([$0]) }.padding(.vertical, 6)
            if let metre {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        groups(metre)
                        Spacer(minLength: 0)
                        ends(metre)
                    }
                    Flow(gap: 12) { groups(metre); ends(metre) }
                }
                .padding(.vertical, 6)
            } else {
                Flow(gap: 24) {
                    // No Label: in a list its words keep to the width that the list gives them, here one letter.
                    Button { metre = Metre([], 8) } label: { HStack(spacing: 6) { Image(systemName: "plus"); Text("Another metre") } }.accessibilityLabel("Another metre")
                    if !own.own.isEmpty {
                        Button("Remove your own ones", role: .destructive) { leaves = true }.foregroundStyle(.badText)
                            .confirmationDialog("Remove your own metres?", isPresented: $leaves, titleVisibility: .visible) {
                                Button("Remove", role: .destructive) { settings.rhythm.removeOwn() }
                            }
                    }
                }
                .buttonStyle(.borderless).padding(.vertical, 6)
            }
        } header: { Text("Metres") } footer: { Text("With none chosen, each rhythm comes in its usual metres.") }
    }
    #endif
}
