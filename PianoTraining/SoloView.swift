import SwiftUI

/// The page before Improvisation: over which progressions, with which notes, in which keys.
struct SoloView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    @Stored var settings

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    private var own: Solo { settings.solo }
    private var hasExercises: Bool { settings.autoSolo || !own.list.isEmpty }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                SoloStart(course: course)
                if !settings.autoSolo || own.chosen { SoloMaterial() }
                SoloWays()
                if !statistics.allTime(.solo).isEmpty {
                    Section("Errors by progression") { ErrorsView(subject: .solo, rows: settings.soloErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6) }
                }
            }
            .font(.title3)
            StartButton(settings: settings, isDisabled: !hasExercises, isCovered: showsProgress || showsSettings) { (byPedal, started) = ($0, true) }
        }
        .onPaper()
        .navigationTitle("Improvisation")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            course.adopt(settings)
        }
        .toolbar { AboutButton(.solo, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsMenu(subject: course.subject) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .solo, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { Same(SoloPage(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal)) }
        .onAppear {
            // Another training may have changed them since this page was made.
            course.adopt(settings)
        }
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
            .toolbar { ToolbarItem(placement: .topBarLeading) { SoloAccuracy(trainer: trainer) } }
            .onAppear { trainer.enter() }
    }
}

struct SoloAccuracy: View {
    let trainer: Soloist

    var body: some View {
        if let accuracy = trainer.accuracy {
            Text(accuracy, format: .percent.precision(.fractionLength(0))).font(.title2.bold()).monospacedDigit().fixedSize()
                .accessibilityLabel("Accuracy \(accuracy.formatted(.percent.precision(.fractionLength(0))))")
        }
    }
}

/// The chords, the one that sounds marked, and a keyboard with the notes that fit.
struct SoloStage: View {
    @Environment(\.sign) private var sign
    let trainer: Soloist
    let settings: Settings
    @State private var plate: Plate?

    var body: some View {
        if let exercise = trainer.exercise {
            // Without a beat nothing marks a place. A line to copy is found by ear: neither the staff nor the keys tell it.
            let now = exercise.moment(at: place(exercise)), own = exercise.moments[now], isHidden = !exercise.line.isEmpty && !settings.solo.writes && exercise.stage(at: trainer.beat) != .own
            let isOn = trainer.phase == .playing && !trainer.asksDone, shows = trainer.shows && !trainer.asksDone && !isHidden
            VStack(spacing: 18) {
                VStack(spacing: 4) {
                    Text("\(exercise.way.name) in \(exercise.key.full)").font(.title.bold())
                    Text("\(exercise.progression.label) · \(trainer.tempo) quarter notes a minute").foregroundStyle(.secondary)
                    if settings.showsTask { Text(exercise.way.task).foregroundStyle(.secondary) }
                }
                .lineLimit(1).minimumScaleFactor(0.77)
                if let plate, exercise.line.isEmpty || settings.solo.writes {
                    // Four bars or so at a time; pale while the user plays a line of their own.
                    let bar = exercise.round > 0 ? Int(place(exercise) / 4) : 0, number = plate.engraving.lines.firstIndex { $0.contains(bar) } ?? 0
                    // Each as high as the highest, so that one stands there alone.
                    let room = Color.clear.aspectRatio(SheetLine.width / Double(plate.engraving.piece.lines.map(\.height).max() ?? 1), contentMode: .fit)
                    room.overlay { Lines(top: number, end: plate.engraving.lines.count, seconds: settings.scroll) { number in room.overlay { SheetLine(plate: plate, number: number) }.transaction { $0.animation = nil } } }
                        .clipped().frame(maxWidth: 760, maxHeight: 240)
                        .opacity(isOn && exercise.round > 0 && exercise.stage(at: trainer.beat) == .own ? 0.3 : 1)
                        .accessibilityElement().accessibilityLabel(exercise.line.isEmpty ? "Motif" : "Line")
                }
                chart(exercise, isOn ? now : nil)
                Text(line(exercise)).font(.title2.bold()).foregroundStyle(isOn && trainer.beat >= 0 && !exercise.isUsers(trainer.beat) ? Color.reading : .primary).lineLimit(1).minimumScaleFactor(0.5)
                    // It says nothing while the work waits. At the lower end the sign would take its height from the keys.
                    .frame(maxWidth: .infinity).overlay { sign?.fixedSize(horizontal: false, vertical: true) }.padding(.top, 8)
                Spacer(minLength: 0)
                KeysPicture(strong: shows ? exercise.way == .guide ? own.guide : own.tones : [], light: shows ? exercise.way == .tones ? [] : exercise.way == .guide ? own.scale : own.scale.subtracting(own.tones) : [],
                            pressed: trainer.pressed.mapValues { settings.color($0 ? .right : .wrong) }, sounding: isHidden ? [] : trainer.sounding)
                    .frame(maxHeight: 220)
                if trainer.phase != .stopped {
                    HStack(spacing: 20) {
                        SkipButton(course: trainer.course, isCheckUp: trainer.isCheckUp, action: trainer.skip)
                        if trainer.asksDone { DoneButton(pedal: settings.pedal, action: trainer.done) }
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
        }
    }

    /// The beat of the progression, also while the app plays it before the first bar.
    private func place(_ exercise: SoloExercise) -> Double {
        trainer.beat >= 0 ? trainer.beat : exercise.stage(at: trainer.beat) == .listen ? max(0, trainer.beat + exercise.lead) : 0
    }

    private func line(_ exercise: SoloExercise) -> String {
        switch trainer.phase {
        case .stopped, .ready: return " "
        case .said: return trainer.report ?? " "
        case .playing:
            if trainer.asksDone { return exercise.way == .fours ? "You play, as slowly as you like" : "Copy the line, as slowly as you like" }
            // What the sign of the turn says does not stand here again.
            switch exercise.stage(at: trainer.beat) {
            case .count: return trainer.takesTurns ? " " : "\(Int((-trainer.beat).rounded(.up)))"
            case .listen, .app: return " "
            case .copy: return "Copy the line" + (settings.solo.along ? ", the app plays along" : "")
            case .own where exercise.round > 0: return "Your own line now: keep going"
            case .own: return exercise.way == .fours ? " " : trainer.report ?? " "
            }
        }
    }

    /// One round of the progression, four bars in a row.
    private func chart(_ exercise: SoloExercise, _ now: Int?) -> some View {
        let count = exercise.progression.chords.count, bars = exercise.progression.bars, first = Array(exercise.moments.prefix(count).enumerated())
        return LazyVGrid(columns: Array(repeating: GridItem(spacing: 8), count: 4), spacing: 8) {
            ForEach(0..<bars, id: \.self) { bar in
                let from = Double(4 * bar), here = first.filter { $0.element.from < from + 4 && $0.element.to > from }
                HStack(spacing: 4) {
                    ForEach(here, id: \.offset) { index, own in
                        let isNow = now.map { $0 % count == index } == true && Int(max(0, trainer.beat) / 4) % bars == bar
                        Text(own.from >= from ? own.symbol : "–").font(.title.weight(isNow ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.4)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(isNow ? Color.button : Color.card, in: .rect(cornerRadius: 8))
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Chords")
        .accessibilityValue(now.map { exercise.moments[$0].symbol } ?? "")
    }
}

/// Four octaves of a keyboard from C3 on.
struct KeysPicture: View {
    let strong: Set<Int>, light: Set<Int>
    /// The keys that are down, in the colour of right or wrong.
    let pressed: [Int: Color]
    let sounding: Set<Int>
    private static let whites = (48...96).filter { [0, 2, 4, 5, 7, 9, 11].contains($0 % 12) }

    private func color(_ key: Int, isBlack: Bool) -> Color {
        if let own = pressed[key] { return own }
        if sounding.contains(key) { return Color(hex: 0xEBC38A) }
        // Each has to stand out from a white key and from a black one.
        if strong.contains(key % 12) { return Color(hex: isBlack ? 0xA3CCE0 : 0x7FA9BE) }
        if light.contains(key % 12) { return Color(hex: isBlack ? 0x6A8897 : 0xBFD8E3) }
        return Color(hex: isBlack ? 0x4A4640 : 0xFFFDF9)
    }

    var body: some View {
        Canvas { context, size in
            let width = size.width / Double(Self.whites.count)
            for (place, key) in Self.whites.enumerated() {
                let box = Path(roundedRect: CGRect(x: Double(place) * width, y: 0, width: width, height: size.height), cornerRadius: 3)
                context.fill(box, with: .color(color(key, isBlack: false)))
                context.stroke(box, with: .color(Color(white: 0.6)), lineWidth: 1)
                if key % 12 == 0 { context.draw(Text("C\(key / 12 - 1)").font(.footnote).foregroundStyle(.secondary), at: CGPoint(x: (Double(place) + 0.5) * width, y: size.height - 12)) }
            }
            for (place, key) in Self.whites.enumerated() where [0, 2, 5, 7, 9].contains(key % 12) && key < 96 {
                let box = Path(roundedRect: CGRect(x: (Double(place) + 0.68) * width, y: 0, width: 0.64 * width, height: 0.62 * size.height), cornerRadius: 3)
                context.fill(box, with: .color(color(key + 1, isBlack: true)))
                context.stroke(box, with: .color(Color(white: 0.3)), lineWidth: 1)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Keys that fit")
        .accessibilityValue(strong.sorted().map { "\($0)" }.joined(separator: " "))
    }
}

/// What the start page of Improvisation begins with.
struct SoloStart: Rowed {
    let course: Course
    @Stored var settings

    var rows: some Part {
                Section {
                    Toggle(.automatic, isOn: $settings.autoSolo).padding(.vertical, 6)
                    When(settings.autoSolo, "Automatic") {
                        OnStart { CourseView(course: course).padding(.vertical, 6) }
                        OnStart { Number(.target, usual: Settings.first.soloTarget, $settings.soloTarget, 10...100) { "\($0)% right" }.padding(.vertical, 6) }
                        Toggle(.chosen, isOn: $settings.solo.chosen).padding(.vertical, 6)
                    }
                } footer: {
                    Text("The app plays bass and chords, and you play over them: first a short line together with the app, then your own. It says how much of the line was right, whether you kept going, and how many notes fit; it gives no marks for taste." + (settings.autoSolo ? " The most frequent progressions first, each in all keys, from the notes of the chord to a motif that you carry through." : ""))
                }
    }
}

/// How the lines are played.
struct SoloWays: Rowed {
    @Stored var settings
    private var own: Solo { settings.solo }

    var rows: some Part {
                Section {
                    When(!settings.autoSolo, "Automatic", "off") {
                        Menued(.order, Technique.Order.allCases, $settings.solo.order, \.rawValue)
                        Tempo(.tempo, usual: nil, $settings.solo.tempo, 20...300) { "\($0) quarter notes a minute" }.padding(.vertical, 6)
                    }
                    Toggle(.listen, isOn: $settings.solo.listens).padding(.vertical, 6)
                    Number("Copy the line", "How often you play the line after the app, before a line of your own comes.", usual: Settings.first.solo.matches, $settings.solo.matches, 0...4) { $0 == 0 ? "not" : $0 == 1 ? "once" : "\($0) times" }.padding(.vertical, 6)
                    Toggle("App plays the line along", "The line sounds while you copy it. Off: only the chords and the bass sound.", isOn: $settings.solo.along).disabled(own.matches == 0)
                    Toggle("The line is on a staff", "You see the line to copy in notes, and its keys light up on the keyboard. Off: you only hear it.", isOn: $settings.solo.writes).padding(.vertical, 6)
                    Number("Then your own line", "How often the chords go round for a line that you make up. The app counts how many of its notes fit.", usual: Settings.first.solo.frees, $settings.solo.frees, own.matches == 0 ? 1...8 : 0...8) { $0 == 0 ? "not" : $0 == 1 ? "once round" : "\($0) times round" }.padding(.vertical, 6)
                    Number("A silence is a gap from", "A silence this long in your own line is called a gap afterwards. Higher is easier.", usual: Settings.first.solo.rest, $settings.solo.rest, 1...16) { "\($0) beats on" }.padding(.vertical, 6)
                    When(own.ways.contains(.fours) || settings.autoSolo, "Automatic") { Number("Trading fours in each key", "The app plays four bars, then you play four, in turns. After this many bars the next key comes.", usual: Settings.first.solo.bars, $settings.solo.bars, 8...64, step: 8) { "at least \($0) bars" }.padding(.vertical, 6) }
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

    static func nodes(_ own: Solo) -> [Leaf] { SoloWay.allCases.map { Leaf(Words($0.name, $0.details)) } + ProgressionPicker.nodes(own.source) + SightKeyPicker(keys: .constant([])).nodes }

    var body: some View {
        Section("What to play") {
            ForEach(SoloWay.allCases) { way in
                Toggle(way.name, way.details, isOn: Binding { own.ways.contains(way) } set: { _ in settings.solo.ways.formSymmetricDifference([way]) }).padding(.vertical, 4).spot(way.name)
            }
        }
        ProgressionPicker(chosen: $settings.solo.progressions, source: own.source)
        Section("Keys") { SightKeyPicker(keys: $settings.solo.keys) }
    
    }
}
