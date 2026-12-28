import SwiftUI

/// The page before Fingering: which stages.
struct FingeringView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    @State private var settings = Settings.load()

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    private var hasExercises: Bool { settings.autoFingers || !settings.fingering.stages.isEmpty }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                Section {
                    Toggle(.automatic, isOn: $settings.autoFingers).padding(.vertical, 6)
                    if settings.autoFingers { CourseView(course: course).padding(.vertical, 6) }
                } footer: {
                    Text("Short passages from real pieces. You find your own fingers and tell them to the app on five keys. Then you see another way, from the printed score or from the app, play both slowly and faster, and keep the one that goes better. On later days you play it without numbers, until it runs.")
                }
                if !settings.autoFingers {
                    Section("What to find fingers for") {
                        ForEach(Fingering.stagesThere) { stage in
                            Toggle(stage.name, stage.task, isOn: Binding { settings.fingering.stages.contains(stage) } set: { _ in settings.fingering.stages.formSymmetricDifference([stage]) }).padding(.vertical, 4)
                        }
                    }
                }
                Section("How") {
                    Number("Done at", "A passage is done when it runs at this speed.", usual: Settings.first.fingering.goal, $settings.fingering.goal, 60...900, step: 20) { "\($0) notes a minute" }.padding(.vertical, 6)
                    Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6)
                }
                if !statistics.allTime(.fingers).isEmpty {
                    Section("Errors by stage") { ErrorsView(subject: .fingers, rows: settings.fingerErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6) }
                }
            }
            .font(.title3)
            StartButton(settings: settings, isDisabled: !hasExercises, isCovered: showsProgress || showsSettings) { (byPedal, started) = ($0, true) }
        }
        .background(Color.paper)
        .navigationTitle(Subject.fingers.title)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
        }
        .toolbar { AboutButton(.fingers, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .fingers, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) {
            Walls(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal) { waits, ask in FingerPage(player, statistics, course, settings, waiting: waits, ask: ask) }
        }
        .onAppear { settings = .load() }
    }
}

/// One passage after the other.
struct FingerPage: View {
    @State private var trainer: Fingerer
    private let settings: Settings
    private let waiting: Bool
    private let ask: StopButton.Ask

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Settings, waiting: Bool, ask: @escaping StopButton.Ask) {
        _trainer = State(initialValue: Fingerer(player, statistics, course))
        (self.settings, self.waiting, self.ask) = (settings, waiting, ask)
    }

    var body: some View {
        // What is empty never appears, and the trainer would never start.
        ZStack { FingerStage(trainer: trainer, settings: settings) }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .work(trainer, settings, waiting: waiting) { trainer.start(settings, waiting: $0) }
            .background(Color.paper)
            .navigationTitle(Subject.fingers.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { StopButton(stands: trainer.stands, ask: ask) }
            .onAppear { trainer.enter() }
    }
}

/// The passage, what there is to do with it, and the buttons for that.
struct FingerStage: View {
    @Environment(\.sign) private var sign
    let trainer: Fingerer
    let settings: Settings
    /// The way without stretching stands on the page in place of the other one.
    @State private var showsLoose = false
    /// What the page says of a sign beside a note, and where a tap means a mistake.
    @State private var why = Told()

    var body: some View {
        if let line = trainer.line {
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text(line.stage.name + (line.hand.map { $0 == 0 ? " · right hand" : " · left hand" } ?? "")).font(.title.bold())
                    Text(line.title + (isAtSpeed ? " · \(trainer.tempo) quarter notes a minute" : "")).foregroundStyle(.secondary)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                if settings.showsTask || trainer.phase != .find { Text(task(line)).font(.title2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
                music(line).frame(maxWidth: 1000, maxHeight: .infinity)
                    .tellsWhy(why, settings) { point in
                        guard trainer.verdict.stage == .marking else { return false }
                        if let place = why.place(point, among: trainer.verdict.marks) { trainer.verdict.mark(place) }
                        return true
                    }
                    .onChange(of: trainer.verdict.isOpen) { why.close() }
                // While it waits the sign for the pedal stands where the buttons are.
                ZStack {
                    controls(line).opacity(sign == nil ? 1 : 0).disabled(sign != nil).accessibilityHidden(sign != nil)
                    sign
                }
            }
            .font(.title3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: line) { showsLoose = false }
        } else if trainer.isEmpty { Text("There are no passages for this.").font(.title2) }
    }

    private var isAtSpeed: Bool { [.compare, .play].contains(trainer.phase) }
    private static let hands = ["right", "left"]

    private func task(_ line: Fingering.Line) -> String {
        switch trainer.phase {
        case .stopped: return " "
        case .find: return line.stage.task + " Nothing counts yet."
        case .tell(let hand): return "\(Self.hands[hand].capitalized) hand: which fingers were they? Play them on C D E F G, \(hand == 0 ? "the thumb" : "the little finger") on C."
        case .reach(let hand, let low, let high): return "Can your \(Self.hands[hand]) hand hold \(Fingering.name(low, line.sharps)) and \(Fingering.name(high, line.sharps)) at once? Hold the two keys, in any octave."
        case .answer: return trainer.answer.map { showsLoose ? "Without stretching" : $0.title } ?? " "
        case .groups: return trainer.walk?.isJoined == true ? "Now all of it, with no gap between the groups." : "Group by group. The music waits for each note."
        case .compare: return trainer.isResting ? trainer.report ?? " " : trainer.trial?.next?.way == 1 ? trainer.takesLoose ? "Now without stretching" : "Now the other way" : "Now your fingers"
        case .play: return trainer.verdict.isOpen ? " " : trainer.report ?? (trainer.isShown ? "The fingers that you found." : "The fingers that you found, from memory.")
        case .said: return trainer.report ?? " "
        }
    }

    // MARK: The music

    @ViewBuilder private func music(_ line: Fingering.Line) -> some View {
        if let plate = trainer.plate {
            switch trainer.phase {
            case .answer:
                let other = showsLoose ? trainer.answer?.loose : trainer.answer?.other
                VStack(spacing: 8) {
                    if other != nil { Text("Yours").foregroundStyle(.secondary) }
                    FingerSheet(line: line, plate: plate, numbers: trainer.told, chosen: other.map { differing(line, trainer.told, $0) } ?? [])
                    if let other {
                        Text(showsLoose ? "Without stretching" : trainer.answer?.isPrinted == true ? "In the printed score" : "Another way").foregroundStyle(.secondary)
                        FingerSheet(line: line, plate: plate, numbers: other, chosen: differing(line, other, trainer.told))
                    }
                }
            case .tell(let hand):
                let telling = trainer.telling
                FingerSheet(line: line, plate: plate, numbers: told(line, hand), chosen: telling?.now.map { [Place(hand, $0)] } ?? []) { place in if place.hand == hand { trainer.mend(place.moment) } }
            case .groups:
                let hand = line.hands[0], walk = trainer.walk
                FingerSheet(line: line, plate: plate, numbers: trainer.told, chosen: walk.map { [Place(hand, $0.at)] } ?? [], brackets: walk?.groups.map { .init(staff: hand, from: line.moments[hand][$0.lowerBound].tick, to: line.moments[hand][$0.upperBound - 1].tick) } ?? [])
            default:
                FingerSheet(line: line, plate: plate, numbers: trainer.numbers ?? [[], []], passage: trainer.passage, settings: settings, isMoving: trainer.beat != nil, verdict: settings.asksVerdict(.fingers) ? trainer.verdict : nil)
            }
        } else { ProgressView() }
    }

    typealias Place = FingerSheet.Place

    /// What was told so far.
    private func told(_ line: Fingering.Line, _ hand: Int) -> Fingering.Numbers {
        var out = trainer.told
        out[hand] = trainer.telling?.fingers ?? []
        return out
    }

    private func differing(_ line: Fingering.Line, _ own: Fingering.Numbers, _ other: Fingering.Numbers) -> Set<Place> {
        Set(line.hands.flatMap { hand in zip(own[hand], other[hand]).enumerated().filter { _, pair in zip(pair.0, pair.1).contains { $0 > 0 && $1 > 0 && $0 != $1 } }.map { Place(hand, $0.offset) } })
    }

    // MARK: The buttons

    @ViewBuilder private func controls(_ line: Fingering.Line) -> some View {
        switch trainer.phase {
        case .stopped: EmptyView()
        case .find:
            Buttons {
                Button("Tell my fingers") { trainer.tell() }.buttonStyle(.main)
                if !trainer.course.isPlacing { Button("Another passage") { trainer.leaveOut() }.buttonStyle(.tall) }
                PassButton(course: trainer.course, action: trainer.pass)
            }
        case .tell(let hand):
            VStack(spacing: 14) {
                FiveKeys(hand: hand, open: trainer.telling?.open ?? []) { trainer.tell(finger: $0) }
                Buttons {
                    Button("That’s it") { trainer.confirm() }.buttonStyle(.main).disabled(trainer.telling?.isDone != true)
                    Button("Once more") { trainer.tellAgain() }.buttonStyle(.tall).disabled(trainer.telling?.fingers.isEmpty != false)
                }
                Text(trainer.telling?.isDone == true ? "Is it right? A tap on a note corrects its finger. A black key says yes, too." : "A tap on a note corrects its finger.").font(.callout).foregroundStyle(.secondary)
            }
        case .reach(let hand, let low, let high):
            VStack(spacing: 14) {
                KeysPicture(strong: [], light: [], pressed: Dictionary(uniqueKeysWithValues: Self.shown(low, high).map { ($0, Color.button) }), sounding: []).frame(maxWidth: 700, maxHeight: 130)
                Button("Too wide for my \(Self.hands[hand]) hand") { trainer.measured(isHeld: false) }.buttonStyle(.main)
                Text("Nothing is wrong with that: the app then looks for ways round it. If it hurts, stop.").font(.callout).foregroundStyle(.secondary)
            }
        case .answer:
            if let answer = trainer.answer {
                VStack(spacing: 14) {
                    Text(showsLoose ? Fingering.looseText : answer.text).multilineTextAlignment(.center).frame(maxWidth: 800).fixedSize(horizontal: false, vertical: true)
                    Buttons {
                        Button((showsLoose ? answer.loose : answer.other) == nil ? "Play it at speed" : "Play both ways") { trainer.compare(loose: showsLoose) }.buttonStyle(.main)
                        if answer.loose != nil { Button(showsLoose ? "Back" : "Without stretching") { showsLoose.toggle() }.buttonStyle(.tall) }
                        if !trainer.groups.isEmpty { Button("In groups first") { trainer.inGroups() }.buttonStyle(.tall) }
                        Button("Other fingers") { trainer.tell() }.buttonStyle(.tall)
                    }
                }
            }
        case .groups: Button("Enough of that") { trainer.leaveGroups() }.buttonStyle(.tall)
        case .compare, .play:
            VStack(spacing: 10) {
                // The count before the music.
                Text(trainer.beat.map { $0 < 0 ? "\(-$0)" : " " } ?? " ").font(.largeTitle.bold()).monospacedDigit()
                if let trial = trainer.trial, trainer.phase == .compare { Text("Round \(min(trial.number + 1, trial.rounds.count)) of \(trial.rounds.count)").foregroundStyle(.secondary) }
                if trainer.phase == .play, !trainer.isShown, !trainer.course.isPlacing { Button("Show my fingers") { trainer.show() }.buttonStyle(.tall) }
                PassButton(course: trainer.course, action: trainer.pass)
            }
        case .said: Button("Next passage") { trainer.next() }.buttonStyle(.main)
        }
    }

    /// Within the picture of the keyboard, which begins at C3.
    private static func shown(_ low: Int, _ high: Int) -> [Int] {
        let up = low < 48 ? (59 - low) / 12 * 12 : 0
        return [low + up, high + up]
    }
}

/// Beside each other, or below where they have no room.
struct Buttons<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { content }.fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 10) { content }
        }
    }
}

/// The five keys on which a finger is told, as they lie under the hand; they can be tapped, too.
struct FiveKeys: View {
    let hand: Int
    /// Told already of the notes that sound together.
    let open: [Int]
    let tell: (Int) -> Void
    private static let width = 62.0

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<5) { place in
                let finger = hand == 0 ? place + 1 : 5 - place
                Button { tell(finger) } label: {
                    VStack(spacing: 2) {
                        Spacer()
                        Text("\(finger)").font(.title2.bold())
                        Text(["C", "D", "E", "F", "G"][place]).font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 6).frame(width: Self.width, height: 118).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .background(open.contains(finger) ? Color.button : Color(hex: 0xFFFDF9))
                .border(Color(white: 0.6), width: 0.5)
                .accessibilityLabel("Finger \(finger) on \(["C", "D", "E", "F", "G"][place])")
            }
        }
        .overlay(alignment: .topLeading) {
            ForEach([1, 2, 4], id: \.self) { edge in
                Rectangle().fill(Color(hex: 0x4A4640)).frame(width: 0.6 * Self.width, height: 58).offset(x: (Double(edge) - 0.3) * Self.width)
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// The lines of a passage with fingers above the right hand and below the left one, as large as there is room for.
struct FingerSheet: View {
    /// What a hand strikes at one moment.
    struct Place: Hashable {
        let hand: Int, moment: Int
        init(_ hand: Int, _ moment: Int) { (self.hand, self.moment) = (hand, moment) }
    }

    let line: Fingering.Line
    let plate: Plate
    let numbers: Fingering.Numbers
    var chosen: Set<Place> = []
    var brackets: [Plate.Bracket] = [], arrows: [Plate.Arrow] = []
    /// At speed: its colours, and where the music is. `part`: it is only some of the notes of the page, and begins there at a tick.
    var passage: Passage?
    var part: (notes: [Int], begins: Int)?
    var settings: Settings?
    var isMoving = false
    /// Where the player's own verdict comes first: the marks, and then what the app heard, with its reasons.
    var verdict: OwnVerdict?
    var tap: ((Place) -> Void)?
    @State private var drawn: Plate?

    private struct Shown: Equatable { let source: String, numbers: Fingering.Numbers, brackets: [Plate.Bracket], arrows: [Plate.Arrow] }

    var body: some View {
        let lines = drawn?.engraving.piece.lines ?? []
        VStack(spacing: 0) {
            if let drawn {
                let notes = Set(chosen.flatMap(notes)), colors = colors
                ForEach(lines.indices, id: \.self) { number in
                    SheetLine(plate: drawn, number: number, chosen: notes, colors: colors, position: position,
                              cursor: settings?.cursor ?? .notes, tap: tap.map { tap in { spot, _ in if let place = spot.flatMap(place) { tap(place) } } })
                        .overlay {
                            if let verdict, verdict.isOpen, let passage, let settings { RoundMarks(row: .init(id: number, passage: passage, line: lines[number], drawing: drawn.drawings[number], edges: drawn.edges[number]), verdict: verdict, settings: settings) }
                        }
                }
            }
        }
        .aspectRatio(SheetLine.width / Double(max(1, lines.reduce(0) { $0 + $1.height })), contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: Shown(source: "\(line.source) \(line.from) \(line.hand ?? 2)", numbers: numbers, brackets: brackets, arrows: arrows), initial: true) { drawn = plate.numbered(rows, groups: brackets, arrows: arrows) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Passage")
        .accessibilityValue(line.hands.map { hand in numbers[hand].map { $0.map(String.init).joined() }.joined(separator: " ") }.joined(separator: ", "))
    }

    /// Every note has its room, so that nothing moves when a number comes.
    private var rows: [(staff: Int, tick: Int, fingers: [Int])] {
        line.hands.flatMap { hand in
            line.moments[hand].enumerated().map { place, moment in (hand, moment.tick, numbers[hand].indices.contains(place) ? numbers[hand][place] : Array(repeating: 0, count: moment.keys.count)) }
        }
    }

    private func notes(_ place: Place) -> [Int] {
        guard line.moments[place.hand].indices.contains(place.moment) else { return [] }
        let moment = line.moments[place.hand][place.moment], all = plate.engraving.piece.notes
        return all.indices.filter { all[$0].staff == place.hand && all[$0].start == moment.tick && moment.keys.contains(all[$0].key) }
    }
    private func place(_ spot: Engraving.Spot) -> Place? {
        guard let note = plate.notes(spot).min().map({ plate.engraving.piece.notes[$0] }), note.key > 0 else { return nil }
        return line.moments[note.staff].lastIndex { $0.tick <= note.start && $0.keys.contains(note.key) }.map { Place(note.staff, $0) }
    }

    private var position: ((Date) -> Double?)? {
        guard isMoving, settings?.showsBar == true, let passage else { return nil }
        let begins = Double(part?.begins ?? 0)
        return { _ in now < passage.start ? nil : passage.written((now - passage.start) / passage.pace) + begins }
    }

    private var colors: [Int: Color] {
        guard let passage, let settings, settings.noteColors || verdict != nil else { return [:] }
        return Dictionary(uniqueKeysWithValues: (part?.notes ?? Array(plate.engraving.piece.notes.indices)).enumerated().compactMap { note, own in passage.shown(note).map { (own, settings.color($0)) } })
    }
}

/// Over a line of music, while the player's own verdict is open: the marks, and beside them what the app heard.
private struct RoundMarks: View {
    let row: SightReader.Row
    let verdict: OwnVerdict
    let settings: Settings
    private static let width = SheetLine.width - Drawing.margin

    var body: some View {
        if verdict.stage == .told {
            Canvas { context, size in
                context.scaleBy(x: size.width / SheetLine.width, y: size.width / SheetLine.width)
                context.translateBy(x: Drawing.margin, y: 0)
                for extra in row.passage.extras where extra.tick >= Double(row.line.start) && extra.tick < Double(row.line.end) {
                    row.drawing.paths(of: extra, in: row).forEach { context.fill($0, with: .color(settings.color(.wrong))) }
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
            ReasonsView(row: row, width: Self.width, settings: settings)
        }
        MarksView(row: row, width: Self.width, marks: verdict.marks)
    }
}
