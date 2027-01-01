import SwiftUI

/// Whose turn it is where the app plays what is to be answered: it plays, or counts itself in; so many beats are left before the user's part; the user plays.
enum Turn: Equatable { case listen, soon(Int), play }

/// What does the work of a training: it asks or lays out, hears and judges. The page around it, `WorkPage`, is the same for all.
@MainActor protocol Engine: AnyObject {
    var course: Course { get }
    /// The app counts off, plays or waits for the next note, and no key that was wanted is missing: the time counts without one.
    var isAttended: Bool { get }
    /// It came to its end by itself.
    var isAtEnd: Bool { get }
    /// Nothing of what is chosen can be asked or played, and the page says so: other settings, or another keyboard, begin it anew.
    var isOut: Bool { get }
    /// The right pedal is a part of what is played.
    var usesRightPedal: Bool { get }
    /// What the player says before the app does, where the settings ask for it. After an exercise or an answer the engine gives nothing away, asks with
    /// `verdict.ask`, and shows its own verdict only when `judge` is called; it says how it goes on.
    var verdict: OwnVerdict { get }
    /// Some of what it asks is answered by a tap, and needs no keyboard. `isTapped`: only that comes.
    func hasTapped(_ settings: Settings) -> Bool
    var isTapped: Bool { get set }
    /// The metronome ticks there.
    var hasBeat: Bool { get }
    /// Nothing in a pause, and where the app plays nothing to be answered.
    var turn: Turn? { get }
    /// The sign for it has its place on the page.
    var takesTurns: Bool { get }
    /// The keys that came down before the user's turn and had no effect.
    var strays: Int { get }
    func guide(_ settings: Settings) -> Guide?
    /// What is played now ends only when the player says so.
    var asksDone: Bool { get }
    /// Nothing was played in it yet: the pedal pauses.
    var awaitsKey: Bool { get }
    func done()
    /// What was heard is looked for: when the player says so, it is heard once more.
    var asksAgain: Bool { get }
    func replay()
    /// A part of it is over, and it waits until it is told to go on, as before the beginning.
    var isBetween: Bool { get }
    /// A pause: what stands open comes again when it goes on.
    func hold()
    /// The settings were changed since it began: what stands open goes on, comes again or gives its place to another one.
    func adopt(_ settings: Settings)
    func stop()
    func key(_ note: Int, _ down: Bool, at time: Double, velocity: Int)
    func sustain(_ down: Bool, _ time: Double)
    /// A pedal, or the key that stands for one, while it runs. `false`: it has no use for it now, and the middle one pauses.
    func act(_ act: Act) -> Bool
}

extension Engine {
    var isAtEnd: Bool { false }
    var isOut: Bool { false }
    var usesRightPedal: Bool { false }
    func hasTapped(_ settings: Settings) -> Bool { false }
    var isTapped: Bool { get { false } set {} }
    var hasBeat: Bool { true }
    var asksDone: Bool { false }
    var awaitsKey: Bool { false }
    func done() {}
    var asksAgain: Bool { false }
    func replay() {}
    var isBetween: Bool { false }
    var turn: Turn? { nil }
    var takesTurns: Bool { turn != nil }
    var strays: Int { 0 }
    func hold() { stop() }
    func sustain(_ down: Bool, _ time: Double) {}
    func act(_ act: Act) -> Bool { false }
}

/// One that asks questions, with no beat.
@MainActor protocol Asking: Engine {
    var score: Score { get }
    var isOver: (() -> Bool)? { get set }
    /// Nothing that it trains can be asked. Only music can be missing: notes and chords are always there.
    var onEmpty: (() -> Void)? { get set }
    /// Said where the page says what to do: of a question that went with a change of the settings, or that nothing can be asked.
    var gone: String? { get }
    /// The lists beside the question may say what went wrong and what is being learned: not while a question by ear is open, as they would tell the answer.
    var isTold: Bool { get }
    func enter()
    /// Begins, or asks again what stood open.
    func start(_ settings: Settings)
    func key(_ note: Int, _ down: Bool)
}

extension Asking {
    var hasBeat: Bool { false }
    var isTold: Bool { true }
    func key(_ note: Int, _ down: Bool, at time: Double, velocity: Int) { key(note, down) }
}

extension Asking {
    var onEmpty: (() -> Void)? { get { nil } set {} }
}

extension Trainer: Asking {
    var takesTurns: Bool { true }
    func guide(_ settings: Settings) -> Guide? { .of(.notes, "", settings, .init(isCheckUp: settings.autoNotes && course.isPlacing)) }
}

extension ChordTrainer: Asking {
    func guide(_ settings: Settings) -> Guide? { .of(.chords, "", settings, .init(isCheckUp: settings.autoChords && course.isPlacing)) }
}

extension Asker: Asking {
    var takesTurns: Bool { course.subject != .theory || turn != nil }
}

extension MistakeFinder: Asking {}

/// Plays round after round, each with a share of its own.
@MainActor protocol Graded: AnyObject {
    var accuracy: Double? { get }
    var isOver: (() -> Bool)? { get set }
    /// Nothing that it trains can be played.
    var onEmpty: (() -> Void)? { get set }
}

extension Soloist: Graded {}
extension Duettist: Graded {}
extension Fingerer: Graded {}

extension Soloist: Engine {
    var usesRightPedal: Bool { true }
    func guide(_ settings: Settings) -> Guide? { guide }
    func hold() { if phase == .playing || phase == .said { toggle() } }
}

extension SightReader: Engine {
    var isAtEnd: Bool { phase == .stopped }
    var usesRightPedal: Bool { true }
    func guide(_ settings: Settings) -> Guide? { guide }
    func hold() { pause() }
    func key(_ note: Int, _ down: Bool, at time: Double, velocity: Int) { key(note, down, time) }
    func sustain(_ down: Bool, _ time: Double) { pedal(down, time) }
}

extension Act {
    /// What stands before the start and in every pause, in the user's words.
    /// `own`: the pedals and keys that start.
    static func sign(_ own: [Int], button: String? = nil, hasKeyboard: Bool, sparesRight: Bool = false, hearsAgain: Bool = false) -> String {
        let pausing = own.filter { !sparesRight || $0 != 64 }
        let start = "Press \(button ?? "the play button in the top right")\(hasKeyboard ? " (or \(Act.names(own)))" : "") to start. "
        // Where another button starts, the one that pauses is not there yet.
        let pause = button == nil ? "Press the button again" : "The pause button in the top right"
        if !hasKeyboard { return start + (button == nil ? "Press it again to pause." : pause + " pauses.") }
        if hearsAgain { return start + pause + (button == nil ? " to pause, " : " pauses, ") + "\(Act.names(own)) \(own.count == 1 ? "plays" : "play") the same once more." }
        if pausing.isEmpty { return start + pause + (button == nil ? " to pause." : " pauses.") }
        if button != nil { return start + pause + " (or \(Act.names(pausing))) pauses." }
        return start + (pausing == own ? "Press it again to pause." : pause + " (or \(Act.names(pausing))) to pause.")
    }
}

#if !RULES
extension EnvironmentValues {
    /// While the work waits for the pedal: the sign for it; while it waits for the player's own verdict: the panel for that. Each page has a place at its
    /// lower end where nothing else stands then.
    @Entry var sign: PedalSign?
    /// Said above what to do: until a key is struck, which question went, as the new settings no longer ask for it; or that nothing can be asked.
    @Entry var gone: String?
    /// What was chosen in a break begins, unless the pedal is waited for.
    @Entry var goOn: () -> Void = {}
}

/// The page around the work of a training, alone and in Automatic practice: the pedal and the button that start and pause it, the sign that
/// says so, the keys, the clocks, and what to do.
struct WorkPage: ViewModifier {
    @Environment(Midi.self) private var midi
    @Environment(Statistics.self) private var statistics
    @Environment(\.scenePhase) private var scenePhase
    let engine: any Engine
    let settings: Settings
    /// Whose minutes it counts for.
    let home: Subject
    /// The session that this is a part of.
    let practice: Practice?
    /// Another page stands above this one.
    let isCovered: Bool
    /// Nothing is chosen for it.
    let isEmpty: Bool
    /// What is over can begin again: a piece by itself.
    let repeats: Bool
    /// The page around it, `CategoryPage`, shows the title and the time.
    let isTitled: Bool
    /// Begins, or goes on where it was paused; with `true` it only stands ready.
    let start: (Bool) -> Void
    /// Switched by the pedal and the button. What stands above the page only holds the work.
    @State private var isOn: Bool
    @State private var isGuided = false
    @State private var isSet = false
    /// It stands ready, it was played, and it runs now.
    @State private var isReady = false
    @State private var began = false
    @State private var running = false
    /// The sign of the turn came up: from then on it keeps its place.
    @State private var hasTurns = false
    /// Seconds of this training today, before the page opened.
    @State private var before: Double?

    init(_ engine: any Engine, _ settings: Settings, home: Subject?, waiting: Bool, practice: Practice?, isCovered: Bool, isEmpty: Bool, repeats: Bool, isTitled: Bool, start: @escaping (Bool) -> Void) {
        (self.engine, self.settings, self.home, self.practice, self.isCovered, self.isEmpty, self.repeats, self.isTitled, self.start) = (engine, settings, home ?? engine.course.subject, practice, isCovered, isEmpty, repeats, isTitled, start)
        _isOn = State(initialValue: !waiting)
    }

    private let notices = Notices.shared
    /// Without the keyboard only what is answered by a tap goes on, and in Automatic practice nothing.
    private var lacksKeys: Bool { midi.connected == nil && (practice != nil || !engine.hasTapped(settings)) }
    private var isAway: Bool { lacksKeys || scenePhase != .active }
    private var runs: Bool { isOn && !isAway && !isAbove && !isEmpty && !notices.holds }
    private var isOver: Bool { isReady && engine.isAtEnd }
    private var name: String { engine.course.subject.rawValue }
    private var sign: PedalSign? {
        if isOn { return engine.verdict.isOpen && !lacksKeys ? PedalSign(settings: settings, verdict: (engine.verdict, engine.course.subject)) : nil }
        return canStart ? PedalSign(settings: settings, sparesRight: engine.usesRightPedal, hearsAgain: engine.course.subject == .byEar && settings.byEar.isFree) : nil
    }
    private var canStart: Bool { !isAway && !isEmpty && (!isOver || repeats) }
    /// Something stands above the page.
    private var isAbove: Bool { isCovered || isGuided || isSet }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                // Its place stays at the end, when there is nothing to do any more: the music does not move. A question says by itself what to do.
                if settings.showsTask, !repeats, !(engine is any Asking) { ZStack { TaskLine(guide: engine.guide(settings)) }.padding(.horizontal, 20).frame(maxWidth: .infinity, minHeight: 40, maxHeight: 40).background(Color.paper) }
            }
            .safeAreaInset(edge: .top, spacing: 0) { if hasTurns || engine.takesTurns { TurnPlace(engine: engine) } }
            .onChange(of: engine.takesTurns, initial: true) { if engine.takesTurns { hasTurns = true } }
            .environment(\.sign, sign)
            .environment(\.gone, (engine as? any Asking)?.gone)
            .environment(\.goOn) { if running { start(false) } else if !isOn, !settings.waitForPedal { toggle() } }
            .overlay {
                if lacksKeys { Text("Keyboard disconnected").font(.title).padding(24).background(.regularMaterial, in: .capsule) }
            }
            .toolbar { if !isTitled { ToolbarItem(placement: .principal) { WorkTitle(subject: home, practice: practice, before: before ?? statistics.today(home)) } } }
            .toolbar {
                if engine.hasBeat { MetronomeButton() }
                GuideButton(guide: engine.guide(settings)) { isGuided = $0 }
                SettingsButton(shows: $isSet)
                if isOver, repeats {
                    Button("Again", systemImage: "arrow.counterclockwise") { toggle() }.disabled(!canStart)
                } else {
                    Button(isOn ? "Pause" : began ? "Continue" : "Begin", systemImage: isOn ? "pause.fill" : "play.fill") { toggle() }.disabled(!canStart)
                }
                if let practice { Button("End") { practice.end() } }
            }
            .sheet(isPresented: $isSet) { SettingsMenu(subject: engine.course.subject, practice: practice) }
            .onAct { act in
                if running, engine.verdict.isOpen {
                    engine.verdict.act(act)
                    return true
                }
                if running, engine.act(act) { return true }
                guard act == .confirm else { return false }
                // In free tempo it says, once a key was struck, that the round is over, or that what is looked for is to be heard once more: a pause is the button's there.
                if !isOn || midi.pressed != 64 || !engine.usesRightPedal { if running, engine.asksDone, !engine.awaitsKey { engine.done() } else if running, engine.asksAgain { engine.replay() } else { toggle() } }
                return true
            }
            .onAppear {
                before = before ?? statistics.today(home)
                tell()
                engine.verdict.note = { statistics.notes.add($0) }
                midi.onKey = { note, down, time, velocity in
                    if down, running, engine.verdict.isOpen, engine.verdict.key(note) { return }
                    if down { statistics.notes.strike(note, velocity) }
                    engine.key(note, down, at: time, velocity: velocity)
                    if running, !engine.verdict.isOpen { practised() }
                }
                midi.onSustain = { engine.sustain($0, $1) }
                practice?.settle = {
                    engine.verdict.drop()
                    engine.stop()
                }
                log.notice("work on \(name, privacy: .public) opens\(isOn ? "" : ", waits for the pedal", privacy: .public)")
                UIApplication.shared.isIdleTimerDisabled = true
            }
            .onDisappear {
                (midi.onKey, midi.onSustain) = (nil, nil)
                practice?.settle = nil
                if practice == nil { UIApplication.shared.isIdleTimerDisabled = false }
                engine.verdict.drop()
                engine.stop()
                rest()
                notices.isAtWork = false
                log.notice("work on \(name, privacy: .public) closes")
            }
            .onChange(of: [runs, isAway, isEmpty, midi.connected == nil], initial: true) { update() }
            .onChange(of: isOver) { if isOver { isOn = false } }
            .onChange(of: engine.isBetween) { if engine.isBetween { isOn = false } }
            // While a page stands above, the settings may still be changing, and back again.
            .onChange(of: settings) {
                tell()
                if !isAbove { adopt() }
            }
            .onChange(of: isAbove) { if !isAbove { adopt() } }
            // The time of the exercise ends where the player's verdict begins.
            .onChange(of: engine.verdict.isOpen) {
                if engine.verdict.isOpen {
                    rest()
                    // An answer in words is given without a key: a message does not take the pedals from the panel.
                    notices.played()
                } else if running { practised() }
            }
            .task(id: running) {
                while running, !Task.isCancelled {
                    if engine.isAttended, !engine.verdict.isOpen { practised() }
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }

    private func toggle() {
        guard canStart, !isAbove else { return }
        isOn.toggle()
    }

    /// The player's verdict stays open as long as its question does; where another one comes in a pause, that waits.
    private func adopt() {
        let wasOpen = engine.verdict.isOpen, wasOut = engine.isOut
        engine.adopt(settings)
        if wasOpen, !engine.verdict.isOpen, !running { engine.hold() }
        if wasOut, running { start(false) }
    }

    private func update() {
        // The hands are at the piano again when the pedal says so.
        if isAway, isReady, settings.waitForPedal { isOn = false }
        let ran = running
        running = runs
        engine.isTapped = midi.connected == nil && practice == nil
        notices.isAtWork = running
        if engine.verdict.isOpen {
            running ? engine.verdict.resume() : engine.verdict.hold()
            if !running { rest() }
            return
        }
        if running || !isReady && !isAway && !isEmpty {
            (isReady, began) = (true, began || running)
            engine.adopt(settings)
            start(!running)
            // There is nothing to play.
            if engine.isAtEnd { practice?.finish(share: nil, isEmpty: true) }
        } else if isEmpty, isReady, !isAway {
            // Nothing is chosen any more: the question that stood open goes.
            start(false)
            engine.hold()
        } else if ran {
            log.notice("work on \(name, privacy: .public) is held\(isAway ? ": keyboard or app away" : isOn ? ": another page" : "", privacy: .public)")
            engine.hold()
        }
        if running {
            log.notice("work on \(name, privacy: .public) runs")
            return practised()
        }
        rest()
    }

    /// What a notice goes by while this page is open. In Automatic practice a break comes only between two areas.
    private func tell() { (notices.settings, notices.breakAfter) = (settings, practice == nil ? settings.otherBreak : 0) }

    private func practised() { if let practice { practice.practise() } else { statistics.practise(home) } }
    private func rest() { if let practice { practice.rest() } else { statistics.rest() } }
}

/// Apart from the page, which need not be made anew with each beat.
private struct TurnPlace: View {
    let engine: any Engine

    var body: some View { TurnSign(turn: engine.turn, strays: engine.strays).background(Color.paper) }
}

extension View {
    func work(_ engine: any Engine, _ settings: Settings, home: Subject? = nil, waiting: Bool, practice: Practice? = nil, isCovered: Bool = false, isEmpty: Bool = false, repeats: Bool = false, isTitled: Bool = false,
              start: @escaping (Bool) -> Void) -> some View {
        modifier(WorkPage(engine, settings, home: home, waiting: waiting, practice: practice, isCovered: isCovered, isEmpty: isEmpty, repeats: repeats, isTitled: isTitled, start: start))
    }

    /// What the pedal does on this page, until another page stands above it.
    func onPedal(_ action: @escaping () -> Void) -> some View {
        onAct { act in
            if act == .confirm { action() }
            return act == .confirm
        }
    }

    /// The same for all acts; `false`: this one has no use here.
    func onAct(_ action: @escaping (Act) -> Bool) -> some View { modifier(PedalAction(action: action)) }
}

private struct PedalAction: ViewModifier {
    /// The action of the page as it is now, and not as it was when it appeared.
    final class Latest { var action: (Act) -> Bool = { _ in false } }
    @Environment(Midi.self) private var midi
    @State private var latest = Latest()
    let action: (Act) -> Bool

    func body(content: Content) -> some View {
        latest.action = action
        return content
            .onAppear { midi.pedalActions = midi.pedalActions.filter { $0.id != ObjectIdentifier(latest) } + [(ObjectIdentifier(latest), { [latest] in latest.action($0) })] }
            .onDisappear { midi.pedalActions.removeAll { $0.id == ObjectIdentifier(latest) } }
    }
}

/// Says which button and which pedal start and pause: before the start and in every pause, in every training. While the player's own verdict is asked for, the panel
/// for it stands in the same place.
struct PedalSign: View {
    @Environment(Midi.self) private var midi
    let settings: Settings
    /// The right pedal is played with there, so that it cannot pause.
    var sparesRight = false
    /// It plays once more what is looked for, so that the button pauses.
    var hearsAgain = false
    /// Where another button starts than the one in the bar: its name.
    var button: String?
    var verdict: (own: OwnVerdict, subject: Subject)?

    var body: some View {
        if let verdict { VerdictPanel(verdict: verdict.own, subject: verdict.subject, settings: settings) } else { words }
    }

    private var words: some View {
        let text = Act.sign(settings[act: .confirm], button: button, hasKeyboard: midi.connected != nil, sparesRight: sparesRight, hearsAgain: hearsAgain)
        return ViewThatFits(in: .horizontal) {
            Text(text).font(.title2).lineLimit(1)
            // As many lines as it takes: cut off it would not say how to pause.
            Text(text).font(.title3).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        // Larger it would fill a small window by itself.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, 24).padding(.vertical, 14)
        .background(Color.track, in: .rect(cornerRadius: 28))
        .padding(.horizontal, 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isStaticText)
    }
}

/// The settings of the pedal; they hold for every training.
struct PedalRows: Rowed {
    @Binding var settings: Settings

    var rows: some Part {
        Section {
            Toggle("Wait for the pedal to start", "Nothing begins before you press the play button or the pedal. Off: the music begins by itself.", isOn: $settings.waitForPedal)
            ActRow("Starts, pauses and confirms", "One press starts, the next one pauses. In free tempo it says that you are done with the round; by ear it plays you the same once more. It also takes a message away and goes on after a question. The right pedal only starts in trainings where it belongs to the music.", .confirm, $settings)
            ActRow("Left button", "Where two buttons stand on the page, as for your own verdict, it presses the left one.", .left, $settings)
            ActRow("Right button", "It presses the right one. While you play, the right pedal stays a pedal.", .right, $settings)
        } header: { Text("Pedals") } footer: { Text("The same in every training and in Automatic practice. Each can have more than one pedal, and any keys of the piano. A key that starts and pauses is no note any more; one for a button is no note only while the buttons stand there. If you choose the only one of another line, the two change places.") }
    }
}

/// The pedals and keys of one act.
private struct ActRow: Row {
    @Environment(Midi.self) private var midi
    let words: Words, act: Act
    @Binding var settings: Settings

    init(_ name: String, _ about: String, _ act: Act, _ settings: Binding<Settings>) { (words, self.act, _settings) = (Words(name, about), act, settings) }

    var body: some View {
        let own = settings[act: act]
        Labeled(words) {
            if midi.learning == act { Button("Press it on the piano now") { listen(nil) } } else {
                Menu(Act.title(own)) {
                    ForEach(Act.pedals + own.filter { !Act.pedals.contains($0) }, id: \.self) { number in
                        Toggle(Act.title([number]), nil, isOn: Binding { own.contains(number) } set: { _ in settings.turn(number, for: act) }).disabled(own == [number])
                    }
                    Button("A key of the piano…") { listen(act) }.disabled(midi.connected == nil)
                }
                // The app's own switch would stand there as grey rows that cannot be chosen.
                .toggleStyle(.automatic)
            }
        }
        .padding(.vertical, 6)
        .onDisappear { if midi.learning == act { listen(nil) } }
    }

    private func listen(_ act: Act?) {
        midi.learning = act
        midi.learn = act.map { act in { number in
            if !settings[act: act].contains(number) { settings.turn(number, for: act) }
            midi.learning = nil
        } }
    }
}

/// Below the settings of a training: begins it, by the pedal too.
struct StartButton: View {
    @Environment(Midi.self) private var midi
    let settings: Settings
    var isDisabled = false
    /// Another page stands above this one.
    var isCovered = false
    var hearsAgain = false
    let start: (_ byPedal: Bool) -> Void
    private var isOff: Bool { isDisabled || midi.connected == nil }

    var body: some View {
        VStack(spacing: 12) {
            Button { start(false) } label: { Text("Start").font(.title).frame(maxWidth: 400).padding(.vertical, 12) }
                .buttonStyle(.main)
                .disabled(isOff)
            ZStack {
                PedalSign(settings: settings, hearsAgain: hearsAgain, button: "“Start”").opacity(isOff ? 0 : 1).accessibilityHidden(isOff)
                // Why it cannot begin; what else keeps it stands on the page.
                if midi.connected == nil { Text("Keyboard disconnected").font(.title3).foregroundStyle(.secondary) }
            }
        }
        .padding(.bottom, 24)
        .onPedal { if !isOff, !isCovered { start(true) } }
    }
}
#endif
