import SwiftUI

/// The exercises of a training whose speed is pushed, and before them what one at a wall has today (Wall.swift). On the page of an exercise the trial can be asked for.
struct Walls<Exercises: View>: OpenPage {
    private struct Stop: Identifiable { let id = UUID(), own: Walled, wall: Wall, isAsked: Bool }
    /// `between`: one page has let go of the keys before the next one takes them.
    private enum Showing { case opening, wall(Stop), between(Stop?), exercises }

    private let player: Player, statistics: Statistics, course: Course, settings: Settings, practice: Practice?, subject: Subject, waiting: Bool, item: String?, pick: UUID?, anyway: Bool
    private let exercises: (Bool, @escaping StopButton.Ask) -> Exercises
    @State private var showing = Showing.opening
    /// Whether the page waits for the pedal: only the first one.
    @State private var waits: Bool

    /// `item`: the passage of Fingering that was chosen by hand, with the tap that chose it. `anyway`: the exercises come also where they had their turn today; it makes another page, as what `exercises` holds is not seen from here.
    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ settings: Settings, waiting: Bool, practice: Practice? = nil, item: String? = nil, pick: UUID? = nil, anyway: Bool = false, @ViewBuilder exercises: @escaping (_ waits: Bool, _ ask: @escaping StopButton.Ask) -> Exercises) {
        (self.player, self.statistics, self.course, self.settings, self.practice, self.exercises) = (player, statistics, course, settings, practice, exercises)
        (subject, self.waiting, self.item, self.pick, self.anyway) = (course.subject, waiting, item, pick, anyway)
        _waits = State(initialValue: waiting)
    }

    nonisolated static func == (one: Self, other: Self) -> Bool { one.subject == other.subject && one.waiting == other.waiting && one.practice === other.practice && one.pick == other.pick && one.anyway == other.anyway && one.settings == other.settings }

    /// Its music is made only when the page opens.
    private func open() {
        let isAutomatic = switch course.subject { case .technique: settings.autoTechnique; case .fingers: settings.autoFingers; case .rhythm: settings.autoRhythm; case .harmony: settings.autoHarmony; default: true }
        let id = item.map(Course.id(fingers:)) ?? "", picked = Speeds.shared.stops[id].flatMap { settings.wall.isOn && $0.isDue(course.today()) ? (id: id, wall: $0) : nil }
        let due = isAutomatic ? course.wallTurn : picked, own = due.flatMap { course.walled($0.id, $0.wall) }
        if let due, own == nil { log.error("wall without music: \(due.id, privacy: .public)") }
        showing = own.map { .wall(Stop(own: $0, wall: due!.wall, isAsked: false)) } ?? .exercises
    }

    var body: some View {
        ZStack {
            switch showing {
            case .opening: Color.paper.task { open() }
            case .wall(let stop): WallPage(Waller(player, statistics, course, stop.own, stop.wall, isAsked: stop.isAsked), settings, waiting: waits, practice: practice) { (waits, showing) = (false, .between(nil)) }.id(stop.id)
            case .between(let next): Color.paper.task { showing = next.map { .wall($0) } ?? .exercises }
            case .exercises: exercises(waits) { id, key, tempo in
                let wall = course.asked(id, key, tempo)
                guard let own = course.walled(id, wall) else { return log.error("no trial: \(id, privacy: .public)") }
                (waits, showing) = (false, .between(Stop(own: own, wall: wall, isAsked: true)))
            }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// “Where does it stop?”, at any time on the page of an exercise whose speed is pushed.
struct StopButton: View {
    /// The exercise in the record of the speeds, its key, and the tempo of the moment.
    typealias Ask = (String, Int, Int) -> Void
    let stands: (id: String, key: Int, tempo: Int)?
    let ask: Ask?

    var body: some View {
        if let ask, let stands { Button("Where does it stop?", systemImage: "gauge.with.needle") { ask(stands.id, stands.key, stands.tempo) } }
    }
}

private struct WallPage: View {
    @State private var waller: Waller
    private let settings: Settings, waiting: Bool, practice: Practice?
    private let done: () -> Void

    init(_ waller: Waller, _ settings: Settings, waiting: Bool, practice: Practice?, done: @escaping () -> Void) {
        _waller = State(initialValue: waller)
        (self.settings, self.waiting, self.practice, self.done) = (settings, waiting, practice, done)
    }

    var body: some View {
        ZStack { WallStage(waller: waller, settings: settings) }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .work(waller, settings, waiting: waiting, practice: practice) { waller.start(settings, waiting: $0) }
            .onPaper()
            .navigationTitle(practice != nil ? "Automatic practice" : waller.course.subject.title)
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: waller.isDone) { if waller.isDone { done() } }
    }
}

/// The exercise with the place marked in it, what is said of it, and what there is to do.
struct WallStage: View {
    @Environment(\.sign) private var sign
    let waller: Waller
    let settings: Settings

    private var line: Fingering.Line { waller.line }
    private static let hands = ["right", "left"]

    var body: some View {
        VStack(spacing: 14) {
            Text(line.title).font(.title.bold()).lineLimit(1).minimumScaleFactor(0.6)
            TimingBar(engine: waller)
            if let octaves = waller.octaves { Text(octaves).font(.title2.bold()) }
            Text(words).font(.title2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 900)
            music.frame(maxWidth: 1000, maxHeight: .infinity)
            if waller.phase == .change { change }
            ZStack {
                controls.opacity(sign == nil ? 1 : 0).disabled(sign != nil).accessibilityHidden(sign != nil)
                sign
            }
        }
        .font(.title3)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var words: String {
        switch waller.phase {
        case .stopped: return " "
        case .notice: return waller.notice
        case .trial:
            if waller.isResting { return waller.report ?? " " }
            guard let trial = waller.trial, let next = trial.next else { return " " }
            let each = waller.own.isLeap ? "Each leap by itself" : !waller.own.chords.isEmpty ? "Each change of chords by itself" : waller.own.bars != nil ? "Each group by itself, up to the next strong beat" : "Each group by itself, up to the first note of the next one"
            return next.hand.map { "Now this group with the \(Self.hands[$0]) hand alone." } ?? each + ", a little faster than your limit."
        case .answer: return waller.answer
        case .tell: return "\(Self.hands[waller.hand].capitalized) hand: which fingers do you take there? Play them on C D E F G, \(waller.hand == 0 ? "the thumb" : "the little finger") on C."
        case .change: return waller.wall.change == 0 ? "Try it in another way" : "Something else to try"
        case .ways: return waller.isResting ? waller.report ?? " " : waller.both?.next?.way == 1 ? "Now the new way: \(waller.words ?? "")" : "Now your way, as up to now"
        case .place: return waller.report ?? "Only the place that stopped you, from slow to faster than before" + (waller.wall.words.map { ": \($0)." } ?? ".")
        case .said: return waller.report ?? " "
        }
    }

    // MARK: The music

    @ViewBuilder private var music: some View {
        if let plate = waller.plate {
            switch waller.phase {
            case .answer: FingerSheet(line: line, plate: plate, numbers: waller.fingers, brackets: waller.wall.answer == .all ? [] : brackets([waller.place]), arrows: arrows)
            case .tell:
                let telling = waller.telling, first = waller.moments.lowerBound
                FingerSheet(line: line, plate: plate, numbers: told, chosen: telling?.now.map { [.init(waller.hand, first + $0)] } ?? [], brackets: brackets([waller.place])) { if $0.hand == waller.hand { waller.mend($0.moment) } }
            case .change: FingerSheet(line: line, plate: plate, numbers: waller.change?.fingers ?? waller.fingers, chosen: together, brackets: brackets(waller.groups), arrows: arrows)
            case .trial, .ways, .place:
                let isNew = waller.phase == .ways && waller.both?.next?.way == 1
                FingerSheet(line: line, plate: plate, numbers: isNew ? waller.change?.fingers ?? waller.fingers : waller.fingers, brackets: isNew ? brackets(waller.groups) : waller.next.map { brackets([$0.ticks], $0.hand) } ?? [],
                            passage: waller.passage, part: waller.part, settings: settings, isMoving: waller.beat != nil)
            default: FingerSheet(line: line, plate: plate, numbers: waller.fingers)
            }
        } else { ProgressView() }
    }

    /// Of one hand, or of each that plays there.
    private func brackets(_ groups: [ClosedRange<Int>], _ hand: Int? = nil) -> [Plate.Bracket] {
        let side = hand ?? waller.wall.side.flatMap { $0 < 2 && waller.phase != .trial ? $0 : nil }
        return line.hands.filter { side == nil || $0 == side }.flatMap { staff in
            groups.compactMap { group in
                let ticks = line.moments[staff].map(\.tick).filter(group.contains)
                return ticks.isEmpty ? nil : .init(staff: staff, from: ticks[0], to: ticks.last!)
            }
        }
    }
    private var arrows: [Plate.Arrow] { waller.marked.map { [.init(staff: waller.hand, tick: $0)] } ?? [] }
    /// The notes that both hands strike at once.
    private var together: Set<FingerSheet.Place> {
        guard waller.change?.kind == .together else { return [] }
        let both = Set(line.moments[0].map(\.tick)).intersection(line.moments[1].map(\.tick)).filter(waller.place.contains)
        return Set([0, 1].flatMap { hand in line.moments[hand].indices.filter { both.contains(line.moments[hand][$0].tick) }.map { .init(hand, $0) } })
    }
    private var told: Fingering.Numbers {
        var out = waller.fingers
        for (moment, own) in zip(waller.moments, waller.telling?.fingers ?? []) { out[waller.hand][moment] = own }
        return out
    }

    // MARK: The change

    @ViewBuilder private var change: some View {
        if let change = waller.change {
            HStack(alignment: .top, spacing: 24) {
                if change.kind.isDrawn {
                    HandDrawing(motion: .init(Array(line.moments[waller.hand][waller.shown]), drawn(change), waller.hand, at: (waller.wall.at ?? 0) - waller.shown.lowerBound, change.kind, tempo: Double(waller.tempo) / 2)).frame(width: 330, height: 250)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(change.fingers == nil ? (waller.wall.answer == .all ? "In all of it: " : "") + change.kind.change : "Other fingers there: \(waller.words ?? ""). They stand on the page.").bold()
                    ForEach(Array(change.kind.steps.enumerated()), id: \.offset) { Text("\($0.offset + 1). \($0.element)") }
                    Text("Aim for this: " + change.kind.sign.prefix(1).lowercased() + change.kind.sign.dropFirst())
                    Text("The app hears the result, not the movement. If it hurts, stop and rest.").foregroundStyle(.secondary)
                    Link("Read more: " + change.kind.source.name, destination: change.kind.source.page).font(.callout)
                }
                .font(.body).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 560, alignment: .leading)
            }
        }
    }
    /// The hand is drawn with the fingers that are known, else with those that the app would take.
    private func drawn(_ change: Wall.Change) -> [[Int]] {
        let own = (change.fingers ?? waller.fingers)[waller.hand], way = own[waller.shown].joined().contains(0) ? settings.fingering.solve(line)[waller.hand] : own
        return Array(way[waller.shown])
    }

    // MARK: The buttons

    @ViewBuilder private var controls: some View {
        switch waller.phase {
        case .stopped: EmptyView()
        case .notice:
            Buttons {
                Button("Find the place") { waller.test() }.buttonStyle(.main)
                Button("Not now") { waller.later() }.buttonStyle(.tall)
            }
        case .answer:
            Buttons {
                if waller.wall.step == .ways {
                    Button("What to change") { waller.proceed() }.buttonStyle(.main)
                    Button("Not now") { waller.later() }.buttonStyle(.tall)
                } else { Button("Go on") { waller.leave() }.buttonStyle(.main) }
            }
        case .tell:
            VStack(spacing: 14) {
                FiveKeys(hand: waller.hand, open: waller.telling?.open ?? []) { waller.tell(finger: $0) }
                Buttons {
                    Button("That’s it") { waller.confirm() }.buttonStyle(.main).disabled(waller.telling?.isDone != true)
                    Button("Once more") { waller.tellAgain() }.buttonStyle(.tall).disabled(waller.telling?.fingers.isEmpty != false)
                }
            }
        case .change:
            Buttons {
                Button("Play both ways") { waller.compare() }.buttonStyle(.main)
                if !waller.choices.isEmpty {
                    Menu { ForEach(waller.choices, id: \.index) { choice in Button(choice.name) { waller.choose(choice.index) } } } label: { Text("Something else").frame(minHeight: 30) }.menuStyle(.button).buttonStyle(.bordered)
                }
                Button("Not now") { waller.later() }.buttonStyle(.tall)
            }
        case .trial, .ways, .place:
            VStack(spacing: 10) {
                if waller.asksDone { DoneButton(keys: settings[act: .done], isPedal: !waller.awaitsNotes, action: waller.done) } else { Text(waller.beat.map { $0 < 0 ? "\(-$0)" : " " } ?? " ").font(.largeTitle.bold()).monospacedDigit() }
                Text(counted).foregroundStyle(.secondary)
                LeaveButtons("Not now") { waller.skip($0) }
            }
        case .said:
            Buttons {
                if waller.wall.step == .ways {
                    Button("Show it") { waller.proceed() }.buttonStyle(.main)
                    Button("Not now") { waller.later() }.buttonStyle(.tall)
                } else { Button("Go on") { waller.leave() }.buttonStyle(.main) }
            }
        }
    }

    private var counted: String {
        let tempo = waller.free ?? waller.next.map { waller.own.named($0.tempo) }, number: String?
        switch waller.phase {
        case .trial: number = waller.trial.flatMap { trial in trial.next.map { "Group \($0.group + 1) of \(trial.groups.count)" } }
        case .ways: number = waller.both.map { "Round \(min($0.number + 1, $0.rounds.count)) of \($0.rounds.count)" }
        default: number = nil
        }
        return [number, tempo, waller.phase == .place || waller.isResting ? nil : waller.report].compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: The moving drawing

/// The hand at work, at half the tempo and as often as one likes: from above, or from the front where the forearm turns.
struct HandDrawing: View {
    let motion: HandMotion
    private static let skin = Color(hex: 0xEBD3BF), edge = Color(hex: 0xA98B72), black = Color(hex: 0x4A4640), white = Color(hex: 0xFFFDF9), line = Color(hex: 0xB8AFA2)

    var body: some View {
        TimelineView(.animation) { now in
            let time = now.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: motion.length)
            Canvas { drawing, size in if motion.isFromFront { front(&drawing, size, time) } else { above(&drawing, size, time) } }
        }
        .background(Color.card, in: .rect(cornerRadius: 12))
        .clipShape(.rect(cornerRadius: 12))
        .accessibilityElement().accessibilityLabel("Moving drawing of the hand: \(motion.kind.short)")
    }

    private func above(_ drawing: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        let range = motion.range, unit = size.width / (range.upperBound - range.lowerBound), high = 0.58 * size.height, down = Set(motion.down(time)), next = Set(motion.next(time))
        func x(_ place: Double) -> Double { (place - range.lowerBound) * unit }
        let all = 21...108
        for key in all where !Fingers.isBlack(key) {
            let left = x(Fingers.place(key).rounded(.down)), rect = CGRect(x: left, y: 0, width: unit, height: high)
            guard rect.maxX > 0, rect.minX < size.width else { continue }
            drawing.fill(Path(rect), with: .color(down.contains(key) ? Color.on : next.contains(key) ? Color.button : Self.white))
            drawing.stroke(Path(rect), with: .color(Self.line), lineWidth: 1)
        }
        for key in all where Fingers.isBlack(key) {
            let rect = CGRect(x: x(Fingers.place(key)) - 0.3 * unit, y: 0, width: 0.6 * unit, height: 0.62 * high)
            drawing.fill(Path(rect), with: .color(down.contains(key) ? Color.good : next.contains(key) ? Color.button : Self.black))
        }
        let middle = motion.middle(time), inward = motion.depth(time) * 0.11 * high, spread = min(1.15, motion.spread(time)), palm = CGPoint(x: x(middle - motion.side * 0.2), y: high * 1.42 - inward)
        // The arm behind the hand, then the fingers, then the back of the hand over them.
        var arm = Path()
        arm.move(to: CGPoint(x: palm.x, y: palm.y + 0.1 * high))
        arm.addLine(to: CGPoint(x: palm.x - motion.side * -0.3 * unit, y: size.height + unit))
        limb(&drawing, arm, 1.9 * unit)
        let rests = [0.98, 0.76, 0.7, 0.75, 0.86]
        for finger in [1, 5, 4, 2, 3] {
            let tip = motion.tip(finger, time), knuckle = finger == 1 ? CGPoint(x: palm.x - motion.side * 1.5 * spread * unit, y: palm.y + 0.02 * high) : CGPoint(x: palm.x + motion.side * (Double(finger) - 3.2) * 0.72 * spread * unit, y: palm.y - 0.2 * high)
            let end = CGPoint(x: x(tip.x), y: (rests[finger - 1] * (1 - tip.onBlack) + 0.5 * tip.onBlack) * high - (1 - tip.onBlack) * inward * 0.5)
            var path = Path()
            path.move(to: knuckle)
            path.addLine(to: end)
            limb(&drawing, path, 0.52 * unit)
            if tip.isDown { drawing.fill(Path(ellipseIn: CGRect(x: end.x - 0.2 * unit, y: end.y - 0.2 * unit, width: 0.4 * unit, height: 0.4 * unit)), with: .color(Color.good)) }
        }
        let back = Path(ellipseIn: CGRect(x: palm.x - 1.75 * spread * unit, y: palm.y - 0.26 * high, width: 3.5 * spread * unit, height: 0.56 * high))
        drawing.stroke(back, with: .color(Self.edge), lineWidth: 2)
        drawing.fill(back, with: .color(Self.skin))
    }

    private func limb(_ drawing: inout GraphicsContext, _ path: Path, _ width: Double) {
        drawing.stroke(path, with: .color(Self.edge), style: .init(lineWidth: width + 3, lineCap: .round))
        drawing.stroke(path, with: .color(Self.skin), style: .init(lineWidth: width, lineCap: .round))
    }

    private func front(_ drawing: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        let range = motion.range, unit = size.width / (range.upperBound - range.lowerBound), top = 0.74 * size.height, down = Set(motion.down(time))
        func x(_ place: Double) -> Double { (place - range.lowerBound) * unit }
        for key in 21...108 {
            let isBlack = Fingers.isBlack(key), low = down.contains(key) ? 0.22 * unit : 0, wide = isBlack ? 0.6 * unit : unit
            let rect = CGRect(x: isBlack ? x(Fingers.place(key)) - wide / 2 : x(Fingers.place(key).rounded(.down)), y: (isBlack ? top - 0.35 * unit : top) + low, width: wide, height: isBlack ? 0.35 * unit : size.height)
            guard rect.maxX > 0, rect.minX < size.width else { continue }
            drawing.fill(Path(rect), with: .color(down.contains(key) ? Color.on : isBlack ? Self.black : Self.white))
            drawing.stroke(Path(rect), with: .color(Self.line), lineWidth: 1)
        }
        let angle = motion.turn(time) * .pi / 180, middle = CGPoint(x: x(motion.middle(time)), y: top - (2.3 + motion.height(time)) * unit), spread = motion.spread(time)
        for finger in 1...5 {
            let out = motion.side * Double(finger - 3) * 0.78 * unit, knuckle = CGPoint(x: middle.x + out * cos(angle), y: middle.y + out * sin(angle)), tip = motion.tip(finger, time)
            let floor = top + (tip.isDown ? 0.22 : -0.25) * unit - (tip.isDown ? 0 : motion.height(time) * unit), lean = tip.isDown ? 0 : motion.side * Double(finger - 3) * spread * unit * sin(angle)
            var path = Path()
            path.move(to: knuckle)
            path.addLine(to: CGPoint(x: x(tip.x), y: min(top + 0.22 * unit, floor + lean) - 0.26 * unit))
            limb(&drawing, path, 0.5 * unit)
        }
        var back = Path()
        back.move(to: CGPoint(x: middle.x - 1.7 * unit * cos(angle), y: middle.y - 1.7 * unit * sin(angle)))
        back.addLine(to: CGPoint(x: middle.x + 1.7 * unit * cos(angle), y: middle.y + 1.7 * unit * sin(angle)))
        limb(&drawing, back, 1.1 * unit)
    }
}
