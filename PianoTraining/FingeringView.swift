import SwiftUI

#if !RULES
/// The page before Fingering: which stages.
struct FingeringView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @Stored private var settings
    @State private var looks = false
    @State private var look = Look.kept

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    var body: some View {
        SetUpPage(player, statistics, course, $settings, errorsBy: "stage", isEmpty: settings.fingersStart.isEmpty, isCovered: looks) {
            FingerStart(course: course)
            Section {
                NavigationLink { Same(FingerList(player: player, statistics: statistics, course: course)) } label: { Text("List of passages") }.padding(.vertical, 6)
            } footer: { Text("Every passage behind each stage, and those whose fingers you found. A tap plays one.") }
        } more: {
            Section("Beat") { Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6) }
            Section("Can the camera see your fingers?") {
                Text(look.map { "\($0.at.formatted(date: .abbreviated, time: .omitted)): \($0.text) \($0.sense)" } ?? Look.guess)
                Button(look == nil ? "Look once" : "Look again") { looks = true }
            }
        }
        .sheet(isPresented: $looks, onDismiss: { look = Look.kept }) { LookPage() }
    }
}
#endif

/// What the start page of Fingering begins with.
struct FingerStart: Rowed {
    let course: Course
    @Stored var settings

    var rows: some Part {
        Section {
            Toggle(.automatic, isOn: $settings.autoFingers).padding(.vertical, 6)
            When(settings.autoFingers, "Automatic") { OnStart { CourseView(course: course).padding(.vertical, 6) } }
        } footer: {
            Text("Short passages from real pieces. You find your own fingers and tell them to the app on five keys. Then you see another way, from the printed score or from the app, play both slowly and faster, and keep the one that goes better. On later days you play it without numbers, until it runs.")
        }
        When(!settings.autoFingers, "Automatic", "off") {
            Section("What to find fingers for") {
                Each(Fingering.stagesThere) { stage in
                    Toggle(stage.name, stage.task, isOn: Binding { settings.fingering.stages.contains(stage) } set: { _ in settings.fingering.stages.formSymmetricDifference([stage]) }).padding(.vertical, 4)
                }
            }
            FingerRows()
        }
    }
}

/// Where the player chooses: which hand plays, how fast a passage is done, and in which keys.
private struct FingerRows: Rowed {
    @Stored var settings
    /// The stop before the first one stands for the tempo of the app.
    private static let tempos = Stops(noneOr: 20...300)

    var rows: some Part {
        Section("How") {
            Choice("Hands", "Both: as the passage is written, for one hand or for two.", [2, 0, 1], $settings.fingering.hands) { ["Right", "Left", "Both"][$0] }
            Number(Words("Tempo", "At which a passage is done. It begins slower."), Binding { max(10, settings.fingering.beats) } set: { settings.fingering.beats = $0 < 20 ? 0 : $0 }, Self.tempos) { $0 < 20 ? "as fast as your scales go" : "\($0) quarter notes a minute" }.padding(.vertical, 6)
        }
        Section { SightKeyPicker(keys: $settings.fingering.keys) } header: { Text("Keys") } footer: {
            Text("A passage in another key is moved to one of these, major to major and minor to minor. Its printed fingers are left out then: they are meant for the key in which it is written. With none chosen it stays in its own key.")
        }
    }
}

#if !RULES
/// The passages behind the stages, and those whose fingers were found: a tap plays one of them.
private struct FingerList: OpenPage {
    /// A new one with each tap.
    private struct Pick: Hashable {
        let id = UUID(), line: Fingering.Line
        static func == (one: Pick, other: Pick) -> Bool { one.id == other.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    let player: Player, statistics: Statistics, course: Course
    @Stored var settings
    /// Nothing for those that were found, of all stages.
    @State private var stage: Fingering.Stage?
    @State private var search = ""
    @State private var rows: [Fingering.Listed] = []
    @State private var owns: [Fingering.Listed] = []
    @State private var picked: Pick?
    /// Why the one that was tapped does not open.
    @State private var refusal: String?

    init(player: Player, statistics: Statistics, course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
        let own = Store.shared.settings.fingering.stages
        _stage = State(initialValue: Fingering.stagesThere.first(where: own.contains) ?? Fingering.stagesThere.first)
    }

    private struct Shown: Equatable { let stage: Fingering.Stage?, own: Fingering, pick: UUID? }

    var body: some View {
        // By source, bar and hand: a tap on one of these plays it without numbers.
        let found = Set(Fingering.Shelf.shared.all.values.filter { $0.isMoved != true }.map { "\($0.source)/\($0.from)/\($0.hand ?? 2)" })
        PaperList {
            Section {
                Menued("Passages", "Those that you found come back without numbers, up to their tempo.", Fingering.stagesThere + [nil], $stage) { $0?.name ?? "All whose fingers you found" }
            } footer: { if let refusal { Text(refusal) } }
            FingerRows()
            if !owns.isEmpty { Section("Your own pieces") { list(owns, found) } }
            let some = rows.filter(isWanted)
            Section(counted(some.count, "passage")) { list(some, found) }
        }
        .font(.title3)
        .navigationTitle("Passages")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Title or composer")
        .task(id: Shown(stage: stage, own: settings.fingering, pick: picked?.id)) {
            guard picked == nil else { return }
            (rows, owns) = (stage.map { settings.fingering.listed($0) } ?? Fingering.found(), [])
            guard stage == .page else { return }
            // Each bar of them is looked at, a piece at a time.
            for work in Pieces.shared.all where !work.isAside {
                await Task.yield()
                if Task.isCancelled { return }
                owns += settings.fingering.listed(work)
            }
        }
        .navigationDestination(item: $picked) { pick in
            let own = byHand(pick.line.stage)
            Same(Walls(player, statistics, course, own, waiting: own.waitForPedal, item: Fingering.Shelf.shared.item(of: pick.line), pick: pick.id) { waits, ask in FingerPage(player, statistics, course, own, waiting: waits, pick: pick.line, ask: ask) })
        }
    }

    /// After it come others of its stage.
    private func byHand(_ stage: Fingering.Stage) -> Settings {
        var own = settings
        (own.autoFingers, own.fingering.stages) = (false, [stage])
        return own
    }

    private func isWanted(_ one: Fingering.Listed) -> Bool { search.isEmpty || title(one).localizedStandardContains(search) }

    private func list(_ all: [Fingering.Listed], _ found: Set<String>) -> some View {
        ForEach(all.filter(isWanted)) { one in
            Button {
                let line = settings.fingering.line(one)
                refusal = line.map { settings.room.lacks($0.ends).map(settings.room.needs) } ?? "This passage is not there any more: its piece was changed or deleted."
                if refusal == nil { picked = line.map { Pick(line: $0) } }
            } label: {
                HStack {
                    VStack(alignment: .leading) {
                        Text(title(one)).foregroundStyle(Color.primary)
                        Text(about(one)).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isFound(one, found) { Image(systemName: "checkmark").bold().foregroundStyle(Color.accentColor).accessibilityLabel("found") }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    private func title(_ one: Fingering.Listed) -> String {
        switch one {
        case .row(let row, _): Library.shared.title(row.extract)
        case .own(let work, let bars): "\(work.title), \(work.sheet.name(bars))"
        case .found(_, let found): found.title ?? Library.shared.index(of: found.source).map { Library.shared.title($0) } ?? found.source
        }
    }
    private func about(_ one: Fingering.Listed) -> String {
        let own = settings.fingering, hands = ["right hand", "left hand", "both hands"]
        switch one {
        case .row(let row, _):
            let isMoved = !own.keys.contains(row.key) && own.keys.contains { $0.isMinor == row.key.isMinor }
            return [hands[hand(row) ?? 2], (isMoved ? "moved from " : "in ") + row.key.name, level(row), row.printed.isEmpty || isMoved ? nil : "with printed fingers"].compactMap { $0 }.joined(separator: " · ")
        case .own: return own.alone.map { hands[$0] } ?? "as it is written"
        case .found(let item, let found): return [Fingering.split(item)?.stage.name, hands[found.hand ?? 2], "\(found.tempo) quarter notes a minute"].compactMap { $0 }.joined(separator: " · ")
        }
    }
    /// That of the hand that plays, where the extract has it.
    private func level(_ row: RhythmBook.Row) -> String {
        let hand = hand(row), library = Library.shared, isOwn = hand.map { library.hasLevel(row.extract, hand: $0) } == true
        return Scale.words(isOwn ? library.level(row.extract, sharps: row.key.sharps, hand: hand) : row.level, hand, isOwn: isOwn)
    }
    private func hand(_ row: RhythmBook.Row) -> Int? { row.hands == 3 ? settings.fingering.alone : row.hands - 1 }
    private func isFound(_ one: Fingering.Listed, _ found: Set<String>) -> Bool {
        switch one {
        case .row(let row, _): found.contains("\(row.id)/\(row.from)/\(hand(row) ?? 2)")
        case .own(let work, let bars): found.contains { $0.hasPrefix("own/\(work.id)/\(bars.lowerBound)/\(bars.lowerBound)/") }
        case .found: true
        }
    }
}

/// One passage after the other. `pick`: the one that was chosen in the list comes first, and no other one by itself.
struct FingerPage: View {
    @State private var trainer: Fingerer
    private let settings: Settings
    private let waiting: Bool
    private let ask: StopButton.Ask

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Settings, waiting: Bool, pick: Fingering.Line? = nil, ask: @escaping StopButton.Ask) {
        _trainer = State(initialValue: Fingerer(player, statistics, course, pick))
        (self.settings, self.waiting, self.ask) = (settings, waiting, ask)
    }

    var body: some View {
        // What is empty never appears, and the trainer would never start.
        ZStack { FingerStage(trainer: trainer, settings: settings) }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .work(trainer, settings, waiting: waiting) { trainer.start(settings, waiting: $0) }
            .onPaper()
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
                    Text(line.title + (trainer.free.map { " · " + $0 } ?? "")).foregroundStyle(.secondary)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                TimingBar(engine: trainer)
                if let octaves = trainer.octaves { Text(octaves).font(.title2.bold()) }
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
        } else if trainer.isEmpty { Text(settings.room.isWhole ? "There are no passages for this." : settings.room.nothing + ".").font(.title2) }
    }

    private static let hands = ["right", "left"]

    private func task(_ line: Fingering.Line) -> String {
        switch trainer.phase {
        case .stopped: return " "
        case .find: return line.stage.task + (trainer.divides ? " A tap on a note gives it to the other hand." : "") + " Nothing counts yet."
        case .tell(let hand): return "\(Self.hands[hand].capitalized) hand: which fingers were they? Play them on C D E F G, \(hand == 0 ? "the thumb" : "the little finger") on C."
        case .reach(let hand, let low, let high):
            let moment = line.moments[hand].first { $0.keys.contains(low) && $0.keys.contains(high) }
            func name(_ key: Int) -> String { moment?.name(key, line.sharps) ?? Fingering.name(key, line.sharps) }
            return "Can your \(Self.hands[hand]) hand hold \(name(low)) and \(name(high)) at once? Hold the two keys, in any octave."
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
                FingerSheet(line: line, plate: plate, numbers: trainer.numbers ?? [[], []], passage: trainer.passage, settings: settings, isMoving: trainer.beat != nil, verdict: settings.asksVerdict(.fingers) ? trainer.verdict : nil,
                            take: trainer.divides ? { trainer.move($0.hand, $0.moment, $1) } : nil)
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
            VStack(spacing: 14) {
                Buttons {
                    Button("Tell my fingers") { trainer.tell() }.buttonStyle(.main)
                }
                leave
                if let refusal = trainer.refusal { Text(refusal).font(.callout).foregroundStyle(.secondary) }
            }
        case .tell(let hand):
            VStack(spacing: 14) {
                FiveKeys(hand: hand, open: trainer.telling?.open ?? []) { trainer.tell(finger: $0) }
                Buttons {
                    Button("That’s it") { trainer.confirm() }.buttonStyle(.main).disabled(trainer.telling?.isDone != true)
                    Button("Once more") { trainer.tellAgain() }.buttonStyle(.tall).disabled(trainer.telling?.fingers.isEmpty != false)
                }
                another
                Text(trainer.telling?.isDone == true ? "Is it right? A tap on a note corrects its finger. A black key says yes, too." : "A tap on a note corrects its finger.").font(.callout).foregroundStyle(.secondary)
            }
        case .reach(let hand, let low, let high):
            VStack(spacing: 14) {
                KeysPicture(strong: [], light: [], pressed: Dictionary(uniqueKeysWithValues: Self.shown(low, high).map { ($0, Color.button) }), sounding: []).frame(maxWidth: 700, maxHeight: 130)
                Buttons {
                    Button("Too wide for my \(Self.hands[hand]) hand") { trainer.measured(isHeld: false) }.buttonStyle(.main)
                }
                another
                Text("Nothing is wrong with that: the app then looks for ways round it. If it hurts, stop.").font(.callout).foregroundStyle(.secondary)
            }
        case .answer:
            if let answer = trainer.answer {
                VStack(spacing: 14) {
                    Text(showsLoose ? Fingering.looseText : answer.text).multilineTextAlignment(.center).frame(maxWidth: 800).fixedSize(horizontal: false, vertical: true)
                    Buttons {
                        Button((showsLoose ? answer.loose : answer.other) == nil ? "Play it at speed" : "Play both ways") { trainer.compare(loose: showsLoose) }.buttonStyle(.main)
                        if answer.loose != nil { Button(showsLoose ? "With stretching" : "Without stretching") { showsLoose.toggle() }.buttonStyle(.tall) }
                        if !trainer.groups.isEmpty { Button("In groups first") { trainer.inGroups() }.buttonStyle(.tall) }
                        Button("Other fingers") { trainer.tell() }.buttonStyle(.tall)
                    }
                    another
                }
            }
        case .groups:
            VStack(spacing: 10) {
                Button("Enough of that") { trainer.leaveGroups() }.buttonStyle(.tall)
                another
            }
        case .compare, .play:
            VStack(spacing: 10) {
                // The count before the music.
                if trainer.asksDone { DoneButton(keys: settings[act: .done], action: trainer.done) } else { Text(trainer.beat.map { $0 < 0 ? "\(-$0)" : " " } ?? " ").font(.largeTitle.bold()).monospacedDigit() }
                if let trial = trainer.trial, trainer.phase == .compare { Text("Round \(min(trial.number + 1, trial.rounds.count)) of \(trial.rounds.count)").foregroundStyle(.secondary) }
                // While the player's own verdict is asked for its buttons stand there.
                if !trainer.verdict.isOpen {
                    Buttons {
                        if trainer.phase == .play, !trainer.isShown, !trainer.isPlacing { Button("Show my fingers") { trainer.show() }.buttonStyle(.tall) }
                        if trainer.phase == .play, !trainer.isPlacing { Button("Other fingers") { trainer.tell() }.buttonStyle(.tall) }
                    }
                    leave
                }
            }
        case .said:
            Buttons {
                Button("Next passage") { trainer.next() }.buttonStyle(.main)
                if trainer.repeats { Button("Once more") { trainer.again() }.buttonStyle(.tall) }
            }
        }
    }
    private var leave: some View { LeaveButtons(trainer.isPlacing ? "I can’t play this" : "Another passage") { trainer.skip($0) } }
    /// In a check-up what was begun is told to its end.
    @ViewBuilder private var another: some View { if !trainer.isPlacing { leave } }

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
    /// The one key of it that was tapped, too.
    var take: ((Place, Int) -> Void)?
    @State private var drawn: Plate?
    /// What the other hand takes.
    private static let moved = Color(hex: 0x5F7F9B)

    private struct Shown: Equatable { let source: String, moved: [Fingering.Moved], numbers: Fingering.Numbers, brackets: [Plate.Bracket], arrows: [Plate.Arrow] }

    var body: some View {
        let lines = drawn?.engraving.piece.lines ?? []
        VStack(spacing: 0) {
            if let drawn {
                let notes = Set(chosen.flatMap(notes)), colors = colors
                ForEach(lines.indices, id: \.self) { number in
                    SheetLine(plate: drawn, number: number, chosen: notes, colors: colors, position: position,
                              cursor: settings?.cursor ?? .notes, tap: tap == nil && take == nil ? nil : { spot, _ in if let (place, key) = spot.flatMap(place) { tap?(place); take?(place, key) } })
                        .overlay {
                            if let verdict, verdict.isOpen, let passage, let settings { RoundMarks(row: .init(id: number, passage: passage, line: lines[number], drawing: drawn.drawings[number], edges: drawn.edges[number]), verdict: verdict, settings: settings) }
                        }
                }
            }
        }
        .aspectRatio(SheetLine.width / Double(max(1, lines.reduce(0) { $0 + $1.height })), contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: Shown(source: line.id, moved: line.moved, numbers: numbers, brackets: brackets, arrows: arrows), initial: true) { drawn = plate.numbered(rows, groups: brackets, arrows: arrows) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Passage")
        .accessibilityValue(line.hands.map { hand in numbers[hand].map { $0.map(String.init).joined() }.joined(separator: " ") }.joined(separator: ", ") + (line.moved.isEmpty ? "" : ", \(counted(line.moved.count, "note")) in the other hand"))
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
        return all.indices.filter { hand(all[$0]) == place.hand && all[$0].start == moment.tick && moment.keys.contains(all[$0].key) }
    }
    private func hand(_ note: Piece.Note) -> Int { line.moved.contains { $0.holds(note) } ? 1 - note.staff : note.staff }
    private func place(_ spot: Engraving.Spot) -> (Place, Int)? {
        guard let note = plate.notes(spot).min().map({ plate.engraving.piece.notes[$0] }), note.key > 0 else { return nil }
        let hand = hand(note)
        return line.moments[hand].lastIndex { $0.tick <= note.start && $0.keys.contains(note.key) }.map { (Place(hand, $0), note.key) }
    }

    private var position: ((Date) -> Double?)? {
        guard isMoving, settings?.showsBar == true, let passage else { return nil }
        let begins = Double(part?.begins ?? 0)
        return { _ in now < passage.start ? nil : passage.written((now - passage.start) / passage.pace) + begins }
    }

    private var colors: [Int: Color] {
        let all = plate.engraving.piece.notes, moved = line.moved.isEmpty ? [:] : Dictionary(uniqueKeysWithValues: all.indices.filter { note in line.moved.contains { $0.holds(all[note]) } }.map { ($0, Self.moved) })
        guard let passage, let settings, settings.noteColors || verdict != nil else { return moved }
        return moved.merging((part?.notes ?? Array(all.indices)).enumerated().compactMap { note, own in passage.shown(note).map { (own, settings.color($0)) } }) { $1 }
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
#endif
