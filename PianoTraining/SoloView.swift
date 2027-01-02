import SwiftUI

#if !RULES
/// The page before Improvisation: over which progressions, with which notes, in which keys.
struct SoloView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @Stored var settings

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    private var own: Solo { settings.solo }

    var body: some View {
        SetUpPage(player, statistics, course, $settings, errorsBy: "progression", isEmpty: settings.soloStart.isEmpty) {
            SoloStart(course: course)
            if !settings.autoSolo || own.chosen { SoloMaterial() }
        } more: { SoloWays() }
    }
}

/// Which songs come; all where none is chosen.
struct SongsPage: OpenPage {
    @Binding var chosen: Set<String>
    @State private var search = ""

    var body: some View {
        let found = Songs.all.filter { search.isEmpty || $0.title.localizedStandardContains(search) }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        PaperList {
            Section {
                if !chosen.isEmpty { Button("Choose none, so that all come") { chosen = [] }.padding(.vertical, 6) }
                ForEach(found, id: \.id) { song in
                    Button { chosen.formSymmetricDifference([song.id]) } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(song.title).foregroundStyle(Color.primary)
                                Text("\(song.key.full), \(song.bars) bars").font(.callout).foregroundStyle(Color.secondary)
                            }
                            Spacer()
                            if chosen.contains(song.id) { Image(systemName: "checkmark").bold() }
                        }
                    }
                    .accessibilityAddTraits(chosen.contains(song.id) ? .isSelected : [])
                }
            } header: { Text("\(found.count) song\(found.count == 1 ? "" : "s")") } footer: { Text("The others of the tunes in Lead sheets have no whole song.") }
        }
        .font(.title3)
        .navigationTitle("Songs")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Title")
    }
}

/// One key after the other.
struct SoloPage: OpenPage {
    @State private var trainer: Soloist
    private let settings: Settings
    private let waiting: Bool

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Settings, waiting: Bool) {
        _trainer = State(initialValue: Soloist(player, statistics, course))
        (self.settings, self.waiting) = (settings, waiting)
    }

    nonisolated static func == (one: Self, other: Self) -> Bool { one.waiting == other.waiting && one.settings == other.settings }

    var body: some View {
        SoloStage(trainer: trainer, settings: settings)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .work(trainer, settings, waiting: waiting) { trainer.start(settings, waiting: $0) }
            .onPaper()
            .navigationTitle("Improvisation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { ScoreText(share: trainer.accuracy) } }
            .onAppear { trainer.enter() }
    }
}

/// The chords, the one that sounds marked, and a keyboard with the notes that fit.
struct SoloStage: View {
    @Environment(\.sign) private var sign
    @Environment(\.goOn) private var goOn
    let trainer: Soloist
    let settings: Settings
    @State private var plate: Plate?
    private static let held = Color(hex: 0xB3A4C8), ring = Color(hex: 0x4E7F98)

    // There is nothing to show before the trainer starts, and what is empty never appears: then it would never start.
    var body: some View { ZStack { exercise } }

    @ViewBuilder private var exercise: some View {
        if let exercise = trainer.exercise {
            let look = SoloLook(trainer: trainer, settings: settings, exercise: exercise), fitting = look.fitting, panel = trainer.verdict.isOpen && sign?.verdict != nil, text = look.text
            VStack(spacing: 18) {
                VStack(spacing: 4) {
                    Text(look.title).font(.title.bold())
                    Text(look.about).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.77)
                TimingBar(engine: trainer)
                if let plate, settings.solo.writes {
                    // Four bars or so at a time; pale while the user plays a line of their own.
                    let bar = look.bar, number = plate.engraving.lines.firstIndex { $0.contains(bar) } ?? 0
                    // Each as high as the highest, so that one stands there alone.
                    let room = Color.clear.aspectRatio(SheetLine.width / Double(plate.engraving.piece.lines.map(\.height).max() ?? 1), contentMode: .fit)
                    // What is played from memory is not there then; its room stays.
                    if look.isHidden { room.frame(maxWidth: 760, maxHeight: 240) } else { room.overlay { Lines(top: number, end: plate.engraving.lines.count, now: number, count: plate.engraving.lines.count, seconds: settings.scroll, high: { _ in 240 }) { number in room.overlay { SheetLine(plate: plate, number: number) }.transaction { $0.animation = nil } } }
                        .clipped().frame(maxWidth: 760, maxHeight: 240)
                        .opacity(look.isPale ? 0.3 : 1)
                        .accessibilityElement().accessibilityLabel(exercise.tune == nil ? "Line" : "Tune")
                    }
                }
                chart(look)
                Text(text).font(.title2.bold()).multilineTextAlignment(.center).lineLimit(look.lines).minimumScaleFactor(0.5)
                    // It says nothing while the work waits. At the lower end the sign would take its height from the keys.
                    .frame(maxWidth: .infinity).overlay { if !panel { sign?.fixedSize(horizontal: false, vertical: true) } }.overlay(alignment: .leading) { CountBadge(left: look.left) }.padding(.top, 8)
                    // Above the keys, which come after it: a long one in a small window reaches over their upper end.
                    .zIndex(1)
                if let own = trainer.repeated { Button("Once more in \(own.key.name)", systemImage: "arrow.counterclockwise") { look.onceMore { goOn() } } }
                // Between the chords, which are tapped, and the keyboard, which gives it its height.
                if panel, let sign { sign.clipShape(.rect(cornerRadius: 16)) }
                Spacer(minLength: 0)
                KeysPicture(strong: fitting.strong, light: fitting.light,
                            // Whether a key fits is not said before the player's own verdict.
                            pressed: trainer.pressed.mapValues { look.tellsKeys ? settings.color($0) : Self.held }, sounding: look.sounding)
                    .frame(maxHeight: 220)
                if look.canSkip {
                    HStack(spacing: 20) {
                        LeaveButtons(course: trainer.course, isCheckUp: trainer.isCheckUp) { look.skip($0) { goOn() } }
                        if let done = look.done { DoneButton(keys: done.keys, isPedal: done.isPedal, action: trainer.done) }
                    }
                }
            }
            .font(.title3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: "\(exercise.key.rawValue) \(exercise.motif?.steps ?? []) \(exercise.motif?.beats ?? []) \(exercise.line.map(\.key)) \(exercise.line.map(\.on))") {
                guard let sheet = exercise.written else { return plate = nil }
                plate = await Task.detached(priority: .userInitiated) { () -> Plate? in
                do { return try Plate(sheet) } catch {
                    log.error("not drawn: \(sheet.title), \(sheet.bars.count) bars: \(error)")
                    return nil
                }
            }.value
            }
        } else if let said = trainer.report ?? trainer.gone {
            // No exercise lies there: why, and in a pause how it goes on.
            VStack(spacing: 24) {
                Text(said).font(.title2.bold()).multilineTextAlignment(.center)
                sign
            }
        }
    }

    /// One round of the progression, or of the song, four bars in a row; of a long one the row that is played stands at the top. In the player's own verdict
    /// all of it can be scrolled, and a tap on a chord marks what was played over it, in whichever round.
    private func chart(_ look: SoloLook) -> some View {
        let chart = look.chart, isOpen = trainer.verdict.isOpen, (rows, seen, top) = look.rows
        return Color.clear.frame(height: 60 * Double(seen) - 8).overlay {
            if isOpen, rows > seen {
                ScrollView { VStack(spacing: 0) { ForEach(0..<rows, id: \.self) { row(chart, $0) } } }
            } else {
                Lines(top: top, end: rows, now: top, count: rows, seconds: settings.scroll, high: { _ in 60 }) { row(chart, $0) }
            }
        }
        .clipped()
        .accessibilityElement(children: isOpen ? .contain : .combine)
        .accessibilityLabel("Chords")
        .accessibilityValue(look.now)
    }

    private func row(_ chart: [[SoloLook.Cell]], _ row: Int) -> some View {
        let verdict = trainer.verdict
        return HStack(spacing: 8) {
            ForEach(4 * row..<4 * row + 4, id: \.self) { bar in
                let here = bar < chart.count ? chart[bar] : []
                HStack(spacing: 4) {
                    ForEach(here) { own in
                        Text(own.symbol).font(.title.weight(own.isNow ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.4)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(own.fault.map { settings.color($0) } ?? (own.isNow ? Color.button : Color.card), in: .rect(cornerRadius: 8))
                            .overlay { if own.isMarked { RoundedRectangle(cornerRadius: 8).strokeBorder(Self.ring, lineWidth: 2.5) } }
                            .contentShape(.rect)
                            .onTapGesture { verdict.mark(own.place) }
                            .allowsHitTesting(verdict.stage == .marking)
                            .accessibilityAddTraits(verdict.stage == .marking ? .isButton : [])
                            .accessibilityAddTraits(own.isMarked ? .isSelected : [])
                            .accessibilityValue(own.said)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 60, alignment: .top)
    }
}

/// Four octaves of a keyboard from C3 on.
struct KeysPicture: View {
    let strong: Set<Int>, light: Set<Int>
    /// The keys that are down, in the colour of what they count for.
    let pressed: [Int: Color]
    let sounding: Set<Int>
    private var keys: KeysLook { .init(strong: strong, light: light, pressed: Set(pressed.keys), sounding: sounding) }

    private func color(_ key: Int, isBlack: Bool) -> Color {
        switch keys.look(key) {
        case .pressed: pressed[key]!
        case .sounding: Color(hex: 0xEBC38A)
        // Each has to stand out from a white key and from a black one.
        case .strong: Color(hex: isBlack ? 0xA3CCE0 : 0x7FA9BE)
        case .light: Color(hex: isBlack ? 0x6A8897 : 0xBFD8E3)
        case .plain: Color(hex: isBlack ? 0x4A4640 : 0xFFFDF9)
        }
    }

    var body: some View {
        Canvas { context, size in
            let width = size.width / Double(KeysLook.whites.count)
            for (place, key) in KeysLook.whites.enumerated() {
                let box = Path(roundedRect: CGRect(x: Double(place) * width, y: 0, width: width, height: size.height), cornerRadius: 3)
                context.fill(box, with: .color(color(key, isBlack: false)))
                context.stroke(box, with: .color(Color(white: 0.6)), lineWidth: 1)
                if key % 12 == 0 { context.draw(Text("C\(key / 12 - 1)").font(.footnote).foregroundStyle(.secondary), at: CGPoint(x: (Double(place) + 0.5) * width, y: size.height - 12)) }
            }
            for (place, key) in KeysLook.blacks {
                let box = Path(roundedRect: CGRect(x: (Double(place) + 0.68) * width, y: 0, width: 0.64 * width, height: 0.62 * size.height), cornerRadius: 3)
                context.fill(box, with: .color(color(key, isBlack: true)))
                context.stroke(box, with: .color(Color(white: 0.3)), lineWidth: 1)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Keys that fit")
        .accessibilityValue(strong.sorted().map { "\($0)" }.joined(separator: " "))
    }
}
#endif

/// What the start page of Improvisation begins with.
struct SoloStart: Rowed {
    let course: Course
    @Stored var settings

    var rows: some Part {
                Section {
                    AutomaticRows(course, isOn: $settings.autoSolo, chosen: $settings.solo.chosen)
                } footer: {
                    Text("The app plays bass and chords, and a short idea over them. First you play it back; then you change one thing of it, play one like it, and at last your own. It says what was right of the copy, whether you kept going, and how many notes fit; it gives no marks for taste." + (Songs.all.isEmpty ? "" : " Later you change tunes, and improvise over whole songs.") + (settings.autoSolo ? " The most frequent progressions first, each in all keys, from the notes of the chord to a motif that you carry through." : ""))
                }
    }
}

/// How the lines are played.
struct SoloWays: Rowed {
    @Stored var settings
    private var own: Solo { settings.solo }
    /// What is done with an idea; nothing: as it goes.
    private var goal: SoloStep? { settings.autoSolo ? own.always : own.goal }
    private var isOwn: Bool { goal == nil || goal == .own }

    var rows: some Part {
                Section {
                    When(!settings.autoSolo, "Automatic", "off") {
                        Menued(.order, Technique.Order.allCases, $settings.solo.order, \.rawValue)
                        Tempo(.tempo, usual: nil, $settings.solo.tempo, 20...300) { "\($0) quarter notes a minute" }.padding(.vertical, 6)
                    }
                    When(settings.autoSolo, "Automatic") {
                        Menued("What you do with each idea", "As it goes: over new chords you copy it, then you change one thing of it, then you play one like it, and once that goes well you play your own. Or always the same.", [nil] + SoloStep.allCases.map(Optional.some), $settings.solo.always) { $0?.name ?? "As it goes" }
                    }
                    When(!settings.autoSolo, "Automatic", "off") {
                        Menued("What you do with an idea", "Each time you first play back what the app plays. Then you copy it alone, change one thing of it, play one like it, or play your own.", SoloStep.allCases, $settings.solo.goal, \.name)
                        When(own.ways.contains(.tones), SoloWay.tones.name) {
                            Number("Notes of each chord", "Only for Chord tones: how many different notes of a chord the ideas have, and yours too.", usual: Settings.first.solo.notes, $settings.solo.notes, 1...3) { ["one", "two", "all"][$0 - 1] }.padding(.vertical, 6)
                        }
                    }
                    // Neither on a staff nor played along the line is heard first in any case.
                    Toggle(Words.listen.name, "The app plays the line to copy once before you play it. Off: you copy it from the staff, or together with the app; where it does neither, you hear it first all the same.",
                           isOn: own.isUnseen(goal ?? .copy) ? .constant(true) : $settings.solo.listens).disabled(own.isUnseen(goal ?? .copy)).padding(.vertical, 6)
                    When(isOwn, "What you do with an idea", "“\(SoloStep.own.name)”") { Number("Copy the line", "How often you play the line after the app, before a line of your own comes.", usual: Settings.first.solo.matches, $settings.solo.matches, 0...4) { $0 == 0 ? "not" : $0 == 1 ? "once" : "\($0) times" }.padding(.vertical, 6) }
                    Toggle("App plays the line along", "The line sounds the first time you copy it. Off: only the chords and the bass sound.", isOn: $settings.solo.along).disabled(goal == .own && own.matches == 0).padding(.vertical, 6)
                    Toggle("The line is on a staff", "You see the line to copy in notes, and its keys light up on the keyboard. Off: you only hear it. In the automatic mode it goes away while you play.", isOn: $settings.solo.writes).padding(.vertical, 6)
                    When(isOwn, "What you do with an idea", "“\(SoloStep.own.name)”") { Number("Then your own line", "How often the chords go round for a line that you make up. The app counts how many of its notes fit.", usual: Settings.first.solo.frees, $settings.solo.frees, own.matches == 0 ? 1...8 : 0...8) { $0 == 0 ? "not" : $0 == 1 ? "once round" : "\($0) times round" }.padding(.vertical, 6) }
                    Number("A silence is a gap from", "A silence this long in your own line is called a gap afterwards. Higher is easier.", usual: Settings.first.solo.rest, $settings.solo.rest, 1...16) { "\($0) beats on" }.padding(.vertical, 6)
                    When(!settings.autoSolo && !own.ways.isDisjoint(with: [.half, .varied]), SoloWay.half.name) {
                        Menued("Of a tune", "How much of it you play and change.", [8, 16, 0], $settings.solo.length) { $0 == 0 ? "All of it" : "\($0) bars" }
                    }
                    When(isOwn && (own.ways.contains(.fours) || settings.autoSolo), "Automatic") { Number("Trading fours in each key", "The app plays four bars, then you play four, in turns. After this many bars the next key comes.", usual: Settings.first.solo.bars, $settings.solo.bars, 8...64, step: 8) { "at least \($0) bars" }.padding(.vertical, 6) }
                    Toggle("Show the notes that fit", "The keys that go with each chord are marked on the keyboard on the page.", isOn: $settings.solo.shows).padding(.vertical, 6)
                    Toggle("App plays the chords", "The chords sound under your line. Off: you keep them in mind.", isOn: $settings.solo.chords).padding(.vertical, 6)
                    Toggle("App plays the bass", "A bass line sounds under the chords.", isOn: $settings.solo.bass).padding(.vertical, 6)
                    Swing(swing: $settings.solo.swing)
                    OnStart { Toggle(.earMetronome, isOn: $settings.earMetronome).padding(.vertical, 6) }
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
                    OnStart { OnceEach(settings: $settings) }
                    OnStart { Waits(settings: $settings) }
                } header: { Text("How") } footer: { Text("Swing is for jazz and blues; there the metronome ticks on two and four, and on every beat when they are so slow that it ticks in between.") }
    }
}

/// What is played over which progressions, in which keys.
struct SoloMaterial: View {
    @Stored var settings
    private var own: Solo { settings.solo }

    static func nodes(_ source: ChordSource) -> [Leaf] { SoloWay.there.map { Leaf(Words($0.name, $0.details)) } + ProgressionPicker.nodes(source) + SightKeyPicker(keys: .constant([])).nodes }

    #if !RULES
    var body: some View {
        Section("What to play") {
            ForEach(SoloWay.there) { way in
                Toggle(way.name, way.details, isOn: Binding { own.ways.contains(way) } set: { _ in settings.solo.ways.formSymmetricDifference([way]) }).padding(.vertical, 4).spot(way.name)
            }
        }
        if own.ways.contains(where: \.isOnSongs) {
            Section {
                NavigationLink {
                    Same(SongsPage(chosen: $settings.solo.songs))
                } label: {
                    LabeledContent("Songs") { Text(own.songs.isEmpty ? "All" : "\(own.songs.count) chosen") }.padding(.vertical, 6)
                }
                SignPicker(keys: $settings.solo.songKeys)
            } footer: { Text(own.songKeys.isEmpty ? "The keys of the songs, by their signs. None: each song in its own key, if that one is among the keys below." : "Every song in each of these keys; a song in minor comes in the minor key.") }
        }
        ProgressionPicker(chosen: $settings.solo.progressions, source: settings.chordSource)
        Section("Keys") { SightKeyPicker(keys: $settings.solo.keys) }
    }
    #endif
}
