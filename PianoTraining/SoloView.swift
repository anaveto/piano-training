import SwiftUI

/// The page before Improvisation: over which progressions, with which notes, in which keys.
struct SoloView: View {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    @State private var settings = Settings.load()

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    private var own: Solo { settings.solo }
    private var hasExercises: Bool { settings.autoSolo || !own.list.isEmpty }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                Section {
                    Toggle("Automatic", isOn: $settings.autoSolo).padding(.vertical, 6)
                    if settings.autoSolo {
                        CourseView(course: course).padding(.vertical, 6)
                        Number("Target", $settings.soloTarget, 10...100) { "\($0) % right" }.padding(.vertical, 6)
                        Toggle("Only what is chosen", isOn: $settings.solo.chosen).padding(.vertical, 6)
                    }
                } footer: {
                    Text("The app plays bass and chords, and you play over them: first a short line together with the app, then your own. It says how much of the line was right, whether you kept going, and how many notes fit; it gives no marks for taste." + (settings.autoSolo ? " The most frequent progressions first, each in all keys, from the notes of the chord to a motif that you carry through." : ""))
                }
                if !settings.autoSolo || own.chosen { material }
                Section {
                    if !settings.autoSolo {
                        Menued("From key to key", Technique.Order.allCases, $settings.solo.order, \.rawValue)
                        Number("Tempo", $settings.solo.tempo, 20...300, step: 2) { "\($0) quarter notes a minute" }.padding(.vertical, 6)
                    }
                    Toggle("First the app plays a line alone", isOn: $settings.solo.listens).padding(.vertical, 6)
                    Number("Copy that line", $settings.solo.matches, 0...4) { $0 == 0 ? "not" : $0 == 1 ? "once" : "\($0) times" }.padding(.vertical, 6)
                    Toggle("The app plays it along", isOn: $settings.solo.along).disabled(own.matches == 0).padding(.vertical, 6)
                    Toggle("The line stands on a staff", isOn: $settings.solo.writes).padding(.vertical, 6)
                    Number("Then your own line", $settings.solo.frees, own.matches == 0 ? 1...8 : 0...8) { $0 == 0 ? "not" : $0 == 1 ? "once round" : "\($0) times round" }.padding(.vertical, 6)
                    Number("A silence is a gap from", $settings.solo.rest, 1...16) { "\($0) beats on" }.padding(.vertical, 6)
                    if own.ways.contains(.fours) || settings.autoSolo { Number("Trading fours in each key", $settings.solo.bars, 8...64, step: 8) { "at least \($0) bars" }.padding(.vertical, 6) }
                    Toggle("Show the notes that fit", isOn: $settings.solo.shows).padding(.vertical, 6)
                    Toggle("The app plays the chords", isOn: $settings.solo.chords).padding(.vertical, 6)
                    Toggle("The app plays the bass", isOn: $settings.solo.bass).padding(.vertical, 6)
                    Swing(swing: $settings.solo.swing)
                    Toggle("Metronome", isOn: $settings.metronome).padding(.vertical, 6)
                    Waits(settings: $settings)
                    Toggle("Wait for the \(pedalNames[settings.pedal] ?? "") pedal to start", isOn: $settings.waitForPedal).padding(.vertical, 6)
                } header: { Text("How") } footer: { Text("Swing holds for jazz and blues; there the metronome sounds on two and four, and on every beat where these are so slow that it ticks between them.") }
                if !statistics.allTime(.solo).isEmpty {
                    Section("Errors by progression") { ErrorsView(subject: .solo, rows: settings.soloErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6) }
                }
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
        .navigationTitle("Improvisation")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
            midi.pedal = settings.pedal
        }
        .toolbar { AboutButton(.solo, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .solo, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { SoloPage(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal) }
        .onAppear {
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
        Section("What to play") {
            ForEach(SoloWay.allCases) { way in
                Toggle(isOn: Binding { own.ways.contains(way) } set: { _ in settings.solo.ways.formSymmetricDifference([way]) }) {
                    Text(way.name)
                    Text(way.details).font(.callout).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
        ProgressionPicker(chosen: $settings.solo.progressions, source: own.source)
        Section("Keys") { SightKeyPicker(keys: $settings.solo.keys) }
    }
}

/// One key after the other.
struct SoloPage: View {
    @Environment(Midi.self) private var midi
    @Environment(Statistics.self) private var statistics
    @Environment(\.scenePhase) private var scenePhase
    @State private var trainer: Soloist
    private let settings: Settings
    private let waiting: Bool
    /// It was playing when the info button was touched.
    @State private var played = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Settings, waiting: Bool) {
        _trainer = State(initialValue: Soloist(player, statistics, course))
        (self.settings, self.waiting) = (settings, waiting)
    }

    private var ready: Bool { midi.connected != nil && scenePhase == .active }

    var body: some View {
        SoloStage(trainer: trainer, settings: settings)
            .padding(24)
            .background(Color.paper)
            .navigationTitle("Improvisation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SoloAccuracy(trainer: trainer)
                GuideButton(guide: trainer.guide) { opened in
                    if opened { (played, _) = (trainer.phase == .playing || trainer.phase == .said, trainer.phase == .ready ? () : trainer.toggle()) } else if played, trainer.phase == .ready { trainer.toggle() }
                }
                Button(trainer.phase == .ready ? "Begin" : "Pause", systemImage: trainer.phase == .ready ? "play.fill" : "pause.fill") { trainer.toggle() }.disabled(!ready)
            }
            .onAppear {
                trainer.enter()
                midi.pedal = settings.pedal
                midi.onKey = { note, down, time, velocity in
                    if down { statistics.notes.strike(note, velocity) }
                    trainer.key(note, down, at: time, velocity: velocity)
                    statistics.practise(.solo)
                }
                midi.onPedal = {
                    trainer.toggle()
                    statistics.practise(.solo)
                }
                UIApplication.shared.isIdleTimerDisabled = true
            }
            .onDisappear {
                midi.onKey = nil
                UIApplication.shared.isIdleTimerDisabled = false
                trainer.stop()
                statistics.rest()
            }
            .onChange(of: ready, initial: true) {
                ready ? trainer.start(settings, waiting: waiting) : trainer.stop()
                ready ? statistics.practise(.solo) : statistics.rest()
            }
    }
}

struct SoloAccuracy: View {
    let trainer: Soloist

    var body: some View {
        if let accuracy = trainer.accuracy {
            Text(accuracy, format: .percent.precision(.fractionLength(0))).font(.title2.bold()).monospacedDigit()
                .accessibilityLabel("Accuracy \(accuracy.formatted(.percent.precision(.fractionLength(0))))")
        }
    }
}

/// The chords, the one that sounds marked, and a keyboard with the notes that fit.
struct SoloStage: View {
    let trainer: Soloist
    let settings: Settings
    @State private var plate: Plate?

    var body: some View {
        if let exercise = trainer.exercise {
            let now = exercise.moment(at: place(exercise)), own = exercise.moments[now], isOn = trainer.phase == .playing
            VStack(spacing: 18) {
                VStack(spacing: 4) {
                    Text("\(exercise.way.name) in \(exercise.key.full)").font(.title.bold())
                    Text("\(exercise.progression.label) · \(trainer.tempo) quarter notes a minute").foregroundStyle(.secondary)
                    if settings.showsTask { Text(exercise.way.task).foregroundStyle(.secondary) }
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                if let plate, exercise.motif != nil || !exercise.line.isEmpty && settings.solo.writes {
                    // Four bars or so at a time; pale while the user plays a line of their own.
                    let bar = exercise.round > 0 ? Int(place(exercise) / 4) : 0, number = plate.engraving.lines.firstIndex { $0.contains(bar) } ?? 0
                    // Each as high as the highest, so that one stands there alone.
                    let room = Color.clear.aspectRatio(SheetLine.width / Double(plate.engraving.piece.lines.map(\.height).max() ?? 1), contentMode: .fit)
                    room.overlay { Lines(top: number, end: plate.engraving.lines.count, seconds: settings.scroll) { number in room.overlay { SheetLine(plate: plate, number: number) } } }
                        .frame(maxWidth: 760, maxHeight: 240).clipped()
                        .opacity(isOn && exercise.round > 0 && exercise.stage(at: trainer.beat) == .own ? 0.3 : 1)
                        .accessibilityElement().accessibilityLabel(exercise.line.isEmpty ? "Motif" : "Line")
                }
                chart(exercise, isOn ? now : nil)
                Text(line(exercise)).font(.title2.bold()).foregroundStyle(isOn && trainer.beat >= 0 && !exercise.isUsers(trainer.beat) ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary)).lineLimit(1).minimumScaleFactor(0.5)
                Spacer(minLength: 0)
                KeysPicture(strong: trainer.shows ? exercise.way == .guide ? own.guide : own.tones : [], light: trainer.shows ? exercise.way == .tones ? [] : exercise.way == .guide ? own.scale : own.scale.subtracting(own.tones) : [],
                            pressed: trainer.pressed.mapValues { settings.color($0 ? .right : .wrong) }, sounding: trainer.sounding)
                    .frame(maxHeight: 220)
                if trainer.phase != .stopped { PassButton(course: trainer.course, action: trainer.pass) }
            }
            .font(.title3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: "\(exercise.key.rawValue) \(exercise.motif?.steps ?? []) \(exercise.motif?.beats ?? []) \(exercise.line.map(\.key)) \(exercise.line.map(\.on))") {
                guard let sheet = exercise.written else { return plate = nil }
                plate = await Task.detached(priority: .userInitiated) { try? Plate(sheet) }.value
            }
        }
    }

    /// The beat of the progression, also while the app plays it before the first bar.
    private func place(_ exercise: SoloExercise) -> Double {
        trainer.beat >= 0 ? trainer.beat : exercise.round > 0 && exercise.lead > 4 ? max(0, trainer.beat + exercise.lead) : 0
    }

    private func line(_ exercise: SoloExercise) -> String {
        switch trainer.phase {
        case .stopped: return " "
        case .ready: return "\((pedalNames[settings.pedal] ?? "middle").capitalized) pedal to begin"
        case .said: return trainer.report ?? " "
        case .playing:
            // Counted down in the last bar before.
            let left = Int((-trainer.beat).rounded(.up)), count = trainer.beat < 0 && left <= 4 ? "\(left)" : nil
            switch exercise.stage(at: trainer.beat) {
            case .count: return count ?? " "
            case .listen: return "Listen" + (count.map { " · \($0)" } ?? "")
            case .copy: return "Copy the line" + (settings.solo.along ? ", the app plays along" : "")
            case .own where exercise.round > 0: return "Your own line now: keep going"
            case .own: return exercise.way == .fours ? "You play" : trainer.report ?? " "
            case .app: return "The app plays"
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
                if key % 12 == 0 { context.draw(Text("C\(key / 12 - 1)").font(.caption).foregroundStyle(.secondary), at: CGPoint(x: (Double(place) + 0.5) * width, y: size.height - 12)) }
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
