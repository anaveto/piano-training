import SwiftUI

/// The page before Playing with others: which step, how hard, and what stands on the page.
struct OthersView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    @State private var settings = Settings.load()

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    private var own: Others { settings.others }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                Section {
                    Toggle(.automatic, isOn: $settings.autoOthers).padding(.vertical, 6)
                    if settings.autoOthers { CourseView(course: course).padding(.vertical, 6) } else {
                        Menued(Words("What you practise", own.step.details), OthersStep.allCases, $settings.others.step, \.name).padding(.vertical, 6)
                        Number("Stage", "Each step has three: less help, and a smaller distance.", usual: nil, $settings.others.stage, 1...3) { "\($0): \(own.step.stage($0))" }.padding(.vertical, 6)
                        if own.step != .band {
                            Picker("How hard the music is", "As in Sight reading. The next piece is the one that comes nearest.", selection: $settings.others.level) { ForEach(Array(stride(from: 1.0, through: 9.0, by: 0.5)), id: \.self) { Text("Level \($0.formatted())").tag($0) } }.pickerStyle(.menu).padding(.vertical, 6)
                        }
                        Number(.tempo, usual: nil, $settings.others.share, 40...120, step: 5) { "\($0)% of the tempo on the page" }.padding(.vertical, 6)
                    }
                } footer: {
                    Text("The app plays the other part: a singer, the second player at the piano, a band. It never stops for a mistake. Afterwards it says how far apart your notes were, in thousandths of a second. Two good players are usually 30 to 50 apart.")
                }
                Section {
                    Toggle("The other part on the page", "Its notes stand above yours, as in real piano parts of songs.", isOn: $settings.others.voice).padding(.vertical, 6)
                    Toggle("Sign for the breath", "A circle that fills in the beat before the singer comes in. It stands for the breath that you would see and hear.", isOn: $settings.others.breath).padding(.vertical, 6)
                    Toggle("Mark the place", "A bar moves with the music. It makes it easier not to get lost, and you listen less.", isOn: $settings.others.cursor).padding(.vertical, 6)
                    Toggle("Metronome while you play", "Only where the other part keeps one tempo. Off: you hear the beat from the other part, as in real life.", isOn: $settings.others.clicks).padding(.vertical, 6)
                    if settings.autoOthers ? own.steps.contains(.band) : own.step == .band { Drums(settings: $settings) }
                    Waits(settings: $settings)
                } header: { Text("How") }
                if !statistics.allTime(.others).isEmpty {
                    Section("Errors by step") { ErrorsView(subject: .others, rows: settings.othersErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6) }
                }
            }
            .font(.title3)
            StartButton(settings: settings, isDisabled: false, isCovered: showsProgress || showsSettings) { (byPedal, started) = ($0, true) }
        }
        .background(Color.paper)
        .navigationTitle(Subject.others.title)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
        }
        .toolbar { AboutButton(.others, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .others, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { OthersPage(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal) }
        .onAppear {
            // Another training may have changed them since this page was made.
            settings = .load()
        }
    }
}

/// One piece after the other.
struct OthersPage: View {
    @State private var trainer: Duettist
    private let settings: Settings
    private let waiting: Bool

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Settings, waiting: Bool) {
        _trainer = State(initialValue: Duettist(player, statistics, course))
        (self.settings, self.waiting) = (settings, waiting)
    }

    var body: some View {
        ZStack { OthersStage(trainer: trainer, settings: settings) }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .work(trainer, settings, waiting: waiting) { trainer.start(settings, waiting: $0) }
            .background(Color.paper)
            .navigationTitle(Subject.others.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { OthersAccuracy(trainer: trainer) } }
            .onAppear { trainer.enter() }
    }
}

struct OthersAccuracy: View {
    let trainer: Duettist

    var body: some View {
        if let accuracy = trainer.accuracy {
            Text(accuracy, format: .percent.precision(.fractionLength(0))).font(.title2.bold()).monospacedDigit()
                .accessibilityLabel("Together \(accuracy.formatted(.percent.precision(.fractionLength(0))))")
        }
    }
}

/// The music with the partner's staff above it, what is covered or asked for, and the sign for the breath.
struct OthersStage: View {
    @Environment(\.sign) private var sign
    let trainer: Duettist
    let settings: Settings
    @State private var plate: Plate?

    var body: some View {
        if let exercise = trainer.exercise {
            let isOn = trainer.phase == .playing, panel = trainer.verdict.isOpen && sign?.verdict != nil
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text(exercise.title).font(.title.bold())
                    Text("\(exercise.step.name) · \(exercise.step.stage(exercise.stage)) · \(Int(exercise.tempo.rounded())) quarter notes a minute\(trainer.isTrial ? " · try it once, nothing counts" : "")").foregroundStyle(.secondary)
                    if settings.showsTask { Text(task(exercise)).foregroundStyle(.secondary) }
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                HStack(spacing: 16) {
                    BreathSign(span: trainer.breath)
                    Text(line(exercise)).font(.title2.bold()).foregroundStyle(isOn && trainer.isLeading ? Color.accentColor : .primary).lineLimit(1).minimumScaleFactor(0.5)
                        .accessibilityIdentifier("state")
                    BreathSign(span: nil)
                }
                .frame(height: 48)
                if let plate {
                    GeometryReader { area in music(plate, exercise, area.size) }
                } else { Spacer(minLength: 0) }
                // Nothing of how it went before the player's own verdict.
                Text(trainer.phase == .said && !trainer.verdict.isAsking ? trainer.report ?? " " : " ").font(.title3.bold()).foregroundStyle(trainer.isGood ? settings.color(.right) : .primary).lineLimit(trainer.asks ? 3 : 2).minimumScaleFactor(0.6).multilineTextAlignment(.center)
                    // It says nothing while the work waits.
                    .frame(maxWidth: .infinity, minHeight: trainer.asks ? 84 : 56).overlay { if !panel { sign?.fixedSize(horizontal: false, vertical: true) } }
                    .accessibilityIdentifier("report")
                // Its room is there from the beginning on, so that the music stays where it is.
                if trainer.asks || panel { Color.clear.frame(height: 72).overlay { if panel, let sign { sign.clipShape(.rect(cornerRadius: 16)) } } }
                if trainer.phase != .stopped { PassButton(course: trainer.course, action: trainer.pass).opacity(sign == nil ? 1 : 0) }
            }
            .font(.title3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: "\(exercise.mark) \(exercise.title) \(exercise.stage) \(settings.others.voice)") {
                let (sheet, above) = (exercise.sheet, settings.others.voice ? exercise.above : nil)
                plate = await Task.detached(priority: .userInitiated) { () -> Plate? in
                    if let above {
                        do { return try Plate(sheet, above: above) } catch { log.notice("without the other staff: \(sheet.title, privacy: .public): \(error, privacy: .public)") }
                    }
                    do { return try Plate(sheet) } catch {
                        log.error("not drawn: \(sheet.title, privacy: .public), \(sheet.bars.count) bars: \(error, privacy: .public)")
                        return nil
                    }
                }.value
            }
        }
    }

    /// The lines that fit, the one that is played among them.
    private func music(_ plate: Plate, _ exercise: OthersExercise, _ size: CGSize) -> some View {
        let lines = plate.engraving.lines, now = lines.firstIndex { $0.contains(trainer.bar) } ?? 0, room = 34.0
        let high = Double(plate.engraving.piece.lines.map(\.height).max() ?? 1), own = size.width * high / SheetLine.width + room
        // As wide as the page, but for a sheet that could not show two of its lines then.
        let width = lines.count > 1 && 2 * own > size.height ? max(0.62 * size.width, size.width * (size.height / 2 - room) / (own - room)) : size.width, tall = width * high / SheetLine.width + room
        let fit = max(1, Int(size.height / tall)), top = min(max(0, lines.count - fit), now), verdict = trainer.verdict
        func row(_ number: Int) -> some View {
            VStack(spacing: 0) {
                notes(plate, exercise, number, width / SheetLine.width).frame(width: width, height: room)
                SheetLine(plate: plate, number: number, tint: { bar in tint(plate, exercise, bar) }, position: settings.others.cursor && trainer.phase == .playing ? { _ in trainer.position(ProcessInfo.processInfo.systemUptime) } : nil,
                          tap: verdict.stage == .marking ? { _, bar in verdict.mark(exercise.place(plate.begins[bar])) } : nil)
                    .frame(width: width)
                    .accessibilityValue(verdict.isAsking ? "not judged yet" : said(lines[number]))
            }
            .frame(maxWidth: .infinity)
            .frame(height: tall, alignment: .top)
            .transaction { $0.animation = nil }
        }
        return ZStack(alignment: .top) {
            // In the player's own verdict every bar can be reached.
            if verdict.isOpen, lines.count > fit {
                ScrollView { VStack(spacing: 0) { ForEach(lines.indices, id: \.self) { row($0) } } }.defaultScrollAnchor(.bottom)
            } else {
                Lines(top: top, end: lines.count, seconds: settings.scroll) { row($0) }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipped()
        .accessibilityElement(children: .contain).accessibilityLabel("Music")
    }

    /// What the app found in these bars, for one who does not see the colours.
    private func said(_ bars: Range<Int>) -> String {
        bars.compactMap { bar in trainer.faults[bar].map { "bar \(bar + 1) \($0 == .wrong ? "red" : "yellow")" } }.joined(separator: ", ")
    }

    /// Red and yellow where the app found something in the player's own verdict; else grey over what is covered, and green where the user leads or has bars of their own.
    private func tint(_ plate: Plate, _ exercise: OthersExercise, _ bar: Int) -> Color? {
        let tick = plate.begins[bar]
        if let fault = trainer.faults[bar] { return settings.color(fault).opacity(0.35) }
        if exercise.covered.contains(where: { $0.contains(tick) }) {
            // In the last stage it is covered only a bar before it comes.
            return exercise.stage < 3 || trainer.phase == .playing && trainer.countdown == nil && trainer.bar + 1 >= bar || trainer.phase == .said ? Color.gray.opacity(0.45) : nil
        }
        if exercise.solos.contains(where: { $0.contains(Double(tick)) }) { return Subject.others.color.opacity(0.35) }
        if exercise.step == .turns, exercise.stage < 3 || exercise.words.isEmpty || tick < (exercise.leads.first?.upperBound).map({ $0.isFinite ? Int($0) : .max }) ?? 0, exercise.leads(at: Double(tick)) { return Subject.others.color.opacity(0.3) }
        return nil
    }

    /// Words and chord symbols above the staff.
    private func notes(_ plate: Plate, _ exercise: OthersExercise, _ number: Int, _ scale: Double) -> some View {
        let line = plate.engraving.piece.lines[number], bars = plate.engraving.lines[number], from = plate.begins[bars.lowerBound], to = plate.begins[bars.upperBound]
        return ZStack(alignment: .bottomLeading) {
            Color.clear
            // The bars that the player marked.
            ForEach(bars.filter { trainer.verdict.marks.contains(exercise.place(plate.begins[$0])) }, id: \.self) { bar in
                let span = SheetLine(plate: plate, number: number).span(bar)
                Capsule().fill(MarksView.color).frame(width: max(8, (span.upperBound - span.lowerBound) * scale - 6), height: 5).offset(x: (Drawing.margin + span.lowerBound) * scale + 3)
            }
            ForEach(exercise.words.filter { from <= $0.tick && $0.tick < to }, id: \.self) { word in
                Text(word.text).font(word.text == "𝄐" ? .custom("Bravura", size: 30) : .title3.italic().bold()).foregroundStyle(exercise.asks.isEmpty && exercise.step != .turns && exercise.step != .band ? Color.primary : Color.accentColor).fixedSize()
                    .offset(x: (Drawing.margin + Double(line.x(Double(word.tick)))) * scale - 6, y: exercise.symbols.isEmpty ? 0 : -14)
            }
            ForEach(exercise.symbols.filter { from <= $0.tick && $0.tick < to }, id: \.self) { symbol in
                Text(symbol.text).font(.title3.bold()).fixedSize().offset(x: (Drawing.margin + Double(line.x(Double(symbol.tick)))) * scale - 6, y: 4)
            }
        }
    }

    private func task(_ exercise: OthersExercise) -> String {
        exercise.step == .entries && exercise.from < 0 ? "Count, and come in with the first bar on the page." : exercise.step.details
    }

    private func line(_ exercise: OthersExercise) -> String {
        switch trainer.phase {
        case .stopped, .ready: return " "
        case .said: return trainer.isGood && !trainer.verdict.isAsking ? "Well together" : " "
        case .playing:
            if let left = trainer.countdown { return "\(left)" }
            if let surprise = trainer.surprise { return surprise }
            if exercise.cues.first == exercise.moments.first?.tick, !trainer.isAttended { return "Begin: \(exercise.partner) waits for you" }
            // The bars before the page are counted.
            if exercise.from < 0, let place = trainer.waiting {
                return exercise.stage < 3 ? "\(exercise.partner.prefix(1).uppercased())\(exercise.partner.dropFirst()) alone: bar \(place.bar) of \(place.of)" : "Come in after \(place.of) bars"
            }
            return switch exercise.step {
            case .leads: "You lead"
            case .turns where exercise.stage < 3: trainer.isLeading ? "You lead" : "\(exercise.partner.prefix(1).uppercased())\(exercise.partner.dropFirst()) leads"
            case .band where exercise.solos.contains { $0.contains(Double(plate?.begins[min(trainer.bar, (plate?.begins.count ?? 1) - 1)] ?? 0)) }: "Your own four bars"
            default: " "
            }
        }
    }
}

/// A circle that fills in the beat before the partner comes in: the breath that a pianist sees and hears.
struct BreathSign: View {
    /// From the breath to the first note, by the host clock.
    let span: ClosedRange<Double>?

    var body: some View {
        ZStack {
            if let span {
                TimelineView(.animation) { _ in
                    let share = min(1, max(0, (ProcessInfo.processInfo.systemUptime - span.lowerBound) / max(0.05, span.upperBound - span.lowerBound)))
                    ZStack {
                        Circle().stroke(Subject.others.color, lineWidth: 3)
                        Circle().fill(Subject.others.color).scaleEffect(share)
                    }
                }
                .accessibilityElement().accessibilityLabel("Breath")
            }
        }
        .frame(width: 44, height: 44)
    }
}
