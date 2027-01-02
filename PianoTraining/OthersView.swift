import SwiftUI

#if !RULES
/// The page before Playing with others: which step, how hard, and what stands on the page.
struct OthersView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @Stored private var settings

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    var body: some View {
        let isEmpty = settings.othersStart.isEmpty
        SetUpPage(player, statistics, course, $settings, errorsBy: "step", isEmpty: isEmpty) {
            if isEmpty { Section { Text("No music fits all of your choices.").foregroundStyle(.secondary) } }
            OthersStart(course: course)
        } more: {
            OthersMusic()
            OthersWays()
        }
    }
}
#endif

/// What the start page of Playing with others begins with.
struct OthersStart: Rowed {
    let course: Course
    @Stored var settings

    var rows: some Part {
        let own = settings.others
        Section {
            Toggle(.automatic, isOn: $settings.autoOthers).padding(.vertical, 6)
            When(settings.autoOthers, "Automatic") { OnStart { CourseView(course: course).padding(.vertical, 6) } }
            When(!settings.autoOthers, "Automatic", "off") {
                Menued(Words("What you practise", own.step.details), OthersStep.allCases, $settings.others.step, \.name)
                Number("Stage", "Each step has three: less help, and a smaller distance.", usual: nil, $settings.others.stage, 1...3) { "\($0): \(own.step.stage($0))" }.padding(.vertical, 6)
                Only(own.step != .band) {
                    Menued("How hard the music is", "As in Sight reading. The next piece is one of those that come nearest.", Array(stride(from: 1.0, through: 9.0, by: 0.5)), $settings.others.level) { "Level \($0.formatted())" }
                }
                Number(.tempo, usual: nil, $settings.others.share, 40...120, step: 5) { "\($0)% of the tempo on the page" }.padding(.vertical, 6)
            }
        } footer: {
            Text("The app plays the other part: a singer, the second player at the piano, a band. It never stops for a mistake. Afterwards it says how far apart your notes were, in thousandths of a second. Two good players are usually 30 to 50 apart.")
        }
    }
}

private extension Settings {
    /// The band can come.
    var hasBand: Bool { autoOthers ? others.steps.contains(.band) : others.step == .band }
}

/// Who can play with the user: as many beside each other as have room for their names, four on the whole iPad.
struct PartnerChips: View {
    @Binding var chosen: Set<Partner>
    @ScaledMetric private var least: CGFloat = 160

    #if !RULES
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: least), spacing: 6)], spacing: 6) {
            ForEach(Partner.allCases) { partner in Chip(title: partner.name, on: chosen.contains(partner)) { chosen.formSymmetricDifference([partner]) } }
        }
    }
    #endif
}

/// Who plays, and which music.
struct OthersMusic: Rowed {
    @Stored var settings

    var rows: some Part {
        let own = settings.others
        Section {
            Setting(Words("Who plays with you", nil), also: Partner.allCases.map(\.name)) {
                PartnerChips(chosen: $settings.others.partners).padding(.vertical, 6)
            }
            Only(settings.hasBand) { Menued("Style of the band", nil, [nil] + Others.styles.map { Style.Kind?.some($0.kind) }, $settings.others.style) { $0?.rawValue ?? "As the song has it" } }
        } header: { Text("Who plays with you") } footer: { Text("Where none is chosen, the step says who: a singer for most of them. Steps without music for your choice are left out.") }
        Section {
            Only(settings.autoOthers || own.step != .band) {
                Page("Pieces", "The pieces that come while this choice stands.", detail: Self.detail(own.pieces), searches: true, entries: { Self.leaves(Self.pieces(own)) }) { MusicChoice(title: "Pieces", all: { Self.pieces(settings.others) }, chosen: $settings.others.pieces) }
            }
            Only(settings.hasBand) {
                Page("Tunes for the band", "The tunes that come while this choice stands.", detail: Self.detail(own.tunes), searches: true, entries: { Self.leaves(Self.tunes) }) { MusicChoice(title: "Tunes for the band", all: { Self.tunes }, chosen: $settings.others.tunes) }
            }
            Menued("Length", "“Things go wrong” has at least 8 bars. A tune of the band that is not there as a whole has the bars that are there.", Others.lengths, $settings.others.bars, Others.length)
            Menued("Your part", "With the tune you are the singer or the player, and the app is at the piano.", Others.Part.allCases, $settings.others.part, \.name)
        } header: { Text("Which music") } footer: { Text("Where nothing is chosen, the app chooses by step and level.") }
        Section {
            Setting(Words("Keys", nil), also: (-7...7).map(Leads.signs)) { SignPicker(keys: $settings.others.keys) }
        } header: { Text("Keys") } footer: { Text("By their signs. Where none is chosen, all of them come. Where too little music stands in your keys, other music is moved into them.") }
    }

    private static func detail(_ chosen: Set<String>) -> String { chosen.isEmpty ? "All" : "\(chosen.count) chosen" }
    private static func leaves(_ rows: [MusicChoice.Row]) -> [Leaf] { rows.map { Leaf($0.title, also: $0.about.filter { !$0.isEmpty }) } }
    private static func pieces(_ own: Others) -> [MusicChoice.Row] {
        var open = own
        open.pieces = []
        return Duets.shared.pieces.filter { open.takes($0) || own.pieces.contains($0.id) }.map { piece in
            .init(id: piece.id, title: piece.heading, about: [piece.composer, piece.group.name, piece.cuts.map(\.level).min().map { "from level \($0.formatted())" } ?? ""])
        }
    }
    private static var tunes: [MusicChoice.Row] { LeadBook.shared.tunes.map { .init(id: $0.id, title: $0.title, about: [$0.by, $0.year ?? ""]) } }
}

/// What stands on the page and what is heard with it.
struct OthersWays: Rowed {
    @Stored var settings

    var rows: some Part {
        Section("How") {
            Toggle("The other part on the page", "Its notes stand above yours, as in real piano parts of songs.", isOn: $settings.others.voice).padding(.vertical, 6)
            Toggle("Sign for the breath", "A circle that fills in the beat before the singer comes in. It stands for the breath that you would see and hear.", isOn: $settings.others.breath).padding(.vertical, 6)
            Toggle("Mark the place", "A bar moves with the music. It makes it easier not to get lost, and you listen less.", isOn: $settings.others.cursor).padding(.vertical, 6)
            Toggle("Metronome while you play", "Only where the other part keeps one tempo. Off: you hear the beat from the other part, as in real life.", isOn: $settings.others.clicks).padding(.vertical, 6)
            Only(settings.hasBand) { Drums(settings: $settings) }
            OnStart { Waits(settings: $settings) }
        }
    }
}

/// Which music comes: single pieces or tunes; all where none is chosen.
struct MusicChoice: View {
    struct Row: Identifiable { let id: String, title: String, about: [String] }
    let title: String, all: () -> [Row]
    @Binding var chosen: Set<String>
    @State private var search = ""
    @State private var rows: [Row] = []

    #if !RULES
    var body: some View {
        let found = rows.filter { row in search.isEmpty || row.title.localizedStandardContains(search) || row.about.contains { $0.localizedStandardContains(search) } }
        PaperList {
            Section {
                if !chosen.isEmpty { Button("Clear the choice: all come") { chosen = [] }.padding(.vertical, 6) }
                ForEach(found) { row in
                    Button { chosen.formSymmetricDifference([row.id]) } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(row.title).foregroundStyle(Color.primary)
                                Text(row.about.filter { !$0.isEmpty }.joined(separator: ", ")).font(.callout).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if chosen.contains(row.id) { Image(systemName: "checkmark").bold().foregroundStyle(Color.accentColor) }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .spot(row.title)
                    .accessibilityAddTraits(chosen.contains(row.id) ? .isSelected : [])
                }
            } header: { Text("\(found.count) to choose from") }
        }
        .font(.title3)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Title or composer")
        // Thousands: only once, and only for who opens the page.
        .onAppear { if rows.isEmpty { rows = all().sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } } }
    }
    #endif
}

#if !RULES
/// One piece after the other.
struct OthersPage: OpenPage {
    @State private var trainer: Duettist
    private let settings: Settings
    private let waiting: Bool

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Settings, waiting: Bool) {
        _trainer = State(initialValue: Duettist(player, statistics, course))
        (self.settings, self.waiting) = (settings, waiting)
    }

    nonisolated static func == (one: Self, other: Self) -> Bool { one.waiting == other.waiting && one.settings == other.settings }

    var body: some View {
        ZStack { OthersStage(trainer: trainer, settings: settings) }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .work(trainer, settings, waiting: waiting) { trainer.start(settings, waiting: $0) }
            .onPaper()
            .navigationTitle(Subject.others.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { ScoreText(share: trainer.accuracy) } }
            .onAppear { trainer.enter() }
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
                    Text("\(exercise.step.name) · \(exercise.step.stage(exercise.stage))").foregroundStyle(.secondary)
                    if settings.showsTask { Text(task(exercise)).foregroundStyle(.secondary) }
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                TimingBar(engine: trainer)
                if let octaves = trainer.octaves { Text(octaves).font(.title2.bold()) }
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
                if trainer.phase != .stopped {
                    // Their room stays there while the player says how it went.
                    Buttons {
                        LeaveButtons(trainer.isCheckUp ? "I can’t play this" : nil) { trainer.skip($0) }
                        if !trainer.isCheckUp {
                            Group {
                                Button("Once more", action: trainer.again)
                                Button("Next", action: trainer.next)
                            }
                            .buttonStyle(.tall).opacity(trainer.isOpen ? 1 : 0).disabled(!trainer.isOpen)
                        }
                    }
                    .opacity(sign == nil ? 1 : 0).disabled(sign != nil)
                }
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
        } else if trainer.isEmpty { Text(settings.room.isWhole ? "There is no music for this." : settings.room.nothing + ".").font(.title2) }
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
                Lines(top: top, end: lines.count, now: now, count: lines.count, seconds: settings.scroll, high: { _ in tall }) { row($0) }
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
                let span = PlateLine(plate: plate, number: number).span(bar)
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
            if exercise.waitsForStart, !trainer.isAttended { return "Begin: \(exercise.partner) waits for you" }
            if exercise.isLoose { return "\(exercise.partner.prefix(1).uppercased())\(exercise.partner.dropFirst()) waits for each note" }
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
#endif
