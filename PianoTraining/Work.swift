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
    /// Not all of its notes were played in order yet: the pedal pauses, and the button for the end is grey.
    var awaitsNotes: Bool { get }
    func done()
    /// What was heard is looked for: when the player says so, it is heard once more.
    var asksAgain: Bool { get }
    /// The same of the question that waits in a pause; `nil`: none is there yet.
    var willAskAgain: Bool? { get }
    func replay()
    /// What is at hand is left, and the next one comes. `level`: it was too easy or too hard (Levels.swift).
    func skip(_ level: Level?)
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
    var awaitsNotes: Bool { false }
    func done() {}
    var asksAgain: Bool { false }
    var willAskAgain: Bool? { nil }
    func replay() {}
    var isBetween: Bool { false }
    var turn: Turn? { nil }
    var takesTurns: Bool { turn != nil }
    var strays: Int { 0 }
    func hold() { stop() }
    func sustain(_ down: Bool, _ time: Double) {}
    func act(_ act: Act) -> Bool { false }
}

let nothingToAsk = "Nothing of what is chosen can be asked here. Choose something else in the settings."

/// One that asks questions, with no beat.
@MainActor protocol Asking: Engine {
    var score: Score { get }
    var isOver: (() -> Bool)? { get set }
    /// Nothing that it trains can be asked.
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
extension RapidTrainer: Asking {}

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

extension Duettist: HasTiming {}
extension Fingerer: HasTiming {}
extension Waller: HasTiming {}

extension Soloist: Engine, HasTiming {
    var usesRightPedal: Bool { true }
    func guide(_ settings: Settings) -> Guide? { guide }
    func hold() { if phase == .playing || phase == .said { toggle() } }
}

extension SightReader: Engine, HasTiming {
    var isAtEnd: Bool { phase == .stopped && !isOpening }
    var usesRightPedal: Bool { true }
    func guide(_ settings: Settings) -> Guide? { guide }
    func hold() { pause() }
    func key(_ note: Int, _ down: Bool, at time: Double, velocity: Int) { key(note, down, time) }
    func sustain(_ down: Bool, _ time: Double) { pedal(down, time) }
}

extension Act {
    /// What stands before the start and in every pause, in the user's words.
    /// `own`: the pedals and keys that start; `pause`, `again`: those that pause and that play once more, where they are others. `opens`: the button only leads there, and it stands ready.
    static func sign(_ own: [Int], pause: [Int]? = nil, again: [Int]? = nil, button: String? = nil, opens: Bool = false, hasKeyboard: Bool, sparesRight: Bool = false, hearsAgain: Bool = false, pauses: Bool = true) -> String {
        if let button, opens, pauses {
            return "Press \(button)\(hasKeyboard && !own.isEmpty ? " (or \(Act.names(own)))" : ""). Then it stands ready: p" + sign(own, pause: pause, again: again, hasKeyboard: hasKeyboard, sparesRight: sparesRight, hearsAgain: hearsAgain).dropFirst()
        }
        let pausing = (pause ?? own).filter { !sparesRight || $0 != 64 }, again = again ?? own
        let start = "Press \(button ?? "the play button in the top right")\(hasKeyboard && !own.isEmpty ? " (or \(Act.names(own)))" : "") to start. "
        if !pauses { return start + "There is no pause." }
        // Where another button starts, the one that pauses is not there yet.
        let pause = button == nil ? "Press the button again" : "The pause button in the top right", end = button == nil ? " to pause" : " pauses"
        if !hasKeyboard { return start + (button == nil ? "Press it again to pause." : pause + " pauses.") }
        if hearsAgain {
            let only = pausing.filter { !again.contains($0) }, isOne = again.count == 1 || again.allSatisfy { $0 < 1000 }
            return start + pause + (only.isEmpty ? "" : " (or \(Act.names(only)))") + end + (again.isEmpty ? "." : ", \(Act.names(again)) \(isOne ? "plays" : "play") the same once more.")
        }
        if pausing.isEmpty { return start + pause + end + "." }
        return start + (button == nil && Set(pausing) == Set(own) ? "Press it again to pause." : pause + " (or \(Act.names(pausing)))" + end + ".")
    }
}

/// The beat of the exercise at hand, as the page shows it: beats a minute, and whether it is played in free tempo in place of it.
struct Timing: Equatable {
    /// What can be set by hand.
    static let range = 20...300
    let tempo: Int, isFree: Bool
}

/// An engine whose exercises have a beat, which the player may change or leave out at any moment.
@MainActor protocol HasTiming: AnyObject {
    /// Nothing where the exercise has no beat by the settings.
    var timing: Timing? { get }
    func set(tempo beats: Int)
    func set(free: Bool)
    /// What the player changes here is kept as the setting of the training, where nothing else keeps it.
    var onSetting: ((@escaping (inout Settings) -> Void) -> Void)? { get set }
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
/// says so, the keys, the clocks, and what to do. When it runs and when it is held, `WorkRun` decides.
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
    @State private var run: WorkRun
    /// The sign of the turn came up: from then on it keeps its place.
    @State private var hasTurns = false
    /// Seconds of this training today, before the page opened.
    @State private var before: Double?

    init(_ engine: any Engine, _ settings: Settings, home: Subject?, waiting: Bool, practice: Practice?, isCovered: Bool, isEmpty: Bool, repeats: Bool, isTitled: Bool, start: @escaping (Bool) -> Void) {
        (self.engine, self.settings, self.home, self.practice, self.isCovered, self.isEmpty, self.repeats, self.isTitled, self.start) = (engine, settings, home ?? engine.course.subject, practice, isCovered, isEmpty, repeats, isTitled, start)
        _run = State(initialValue: WorkRun(waiting: waiting))
    }

    private var now: WorkRun.Around {
        .init(engine: engine, settings: settings, home: home, statistics: statistics, practice: practice, hasKeyboard: midi.connected != nil, isActive: scenePhase == .active,
              isCovered: isCovered, isEmpty: isEmpty, repeats: repeats, start: start)
    }
    private var name: String { engine.course.subject.rawValue }
    private var sign: PedalSign? {
        switch run.sign(now) {
        case .verdict: PedalSign(settings: settings, verdict: (engine.verdict, engine.course.subject))
        case let .start(sparesRight, hearsAgain): PedalSign(settings: settings, sparesRight: sparesRight, hearsAgain: hearsAgain)
        case nil: nil
        }
    }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                // A question says by itself what to do.
                if settings.showsTask, !repeats, !(engine is any Asking) { TaskLine(guide: engine.guide(settings)).padding(.horizontal, 20).background(Color.paper) }
            }
            .safeAreaInset(edge: .top, spacing: 0) { if hasTurns || engine.takesTurns { TurnPlace(engine: engine) } }
            .onChange(of: engine.takesTurns, initial: true) { if engine.takesTurns { hasTurns = true } }
            .environment(\.sign, sign)
            .environment(\.gone, (engine as? any Asking)?.gone)
            .environment(\.goOn) { run.goOn(now) }
            .overlay {
                if run.lacksKeys(now) { Text("Keyboard disconnected").font(.title).padding(24).background(.regularMaterial, in: .capsule) }
            }
            .toolbar { if !isTitled { ToolbarItem(placement: .principal) { WorkTitle(subject: home, practice: practice, before: before ?? statistics.today(home)) } } }
            .toolbar {
                if engine.hasBeat { MetronomeButton() }
                GuideButton(guide: engine.guide(settings)) { run.isGuided = $0 }
                SettingsButton(shows: $run.isSet)
                let button = run.button(now)
                Button(button.rawValue, systemImage: button == .again ? "arrow.counterclockwise" : button == .pause ? "pause.fill" : "play.fill") { run.toggle(now) }.disabled(!run.canStart(now))
                if let practice { Button("End") { practice.end() } }
            }
            .sheet(isPresented: $run.isSet) { SettingsMenu(subject: engine.course.subject, practice: practice) }
            .onActs { run.act($0, pressed: midi.pressed, now) }
            .onAppear {
                before = before ?? statistics.today(home)
                run.tell(now)
                engine.verdict.note = { statistics.notes.add($0) }
                engine.verdict.leave = { run.leave($0, now) }
                midi.onKey = { run.key($0, $1, at: $2, velocity: $3, now) }
                midi.onSustain = { engine.sustain($0, $1) }
                practice?.settle = {
                    engine.verdict.drop()
                    engine.stop()
                }
                log.notice("work on \(name, privacy: .public) opens\(run.isOn ? "" : ", waits for the pedal", privacy: .public)")
                UIApplication.shared.isIdleTimerDisabled = true
            }
            .onDisappear {
                (midi.onKey, midi.onSustain) = (nil, nil)
                practice?.settle = nil
                if practice == nil { UIApplication.shared.isIdleTimerDisabled = false }
                run.close(now)
                log.notice("work on \(name, privacy: .public) closes")
            }
            .onChange(of: run.seen(now), initial: true) { run.look(now) }
            .task(id: run.running) {
                while run.running, !Task.isCancelled {
                    run.second(now)
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }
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

    /// What the pedals and keys of an act do on this page, until another page stands above it.
    func onPedal(_ own: Act, _ action: @escaping () -> Void) -> some View {
        onAct { act in
            if act == own { action() }
            return act == own
        }
    }

    /// The same for all acts; `false`: this one has no use here, and the next one of the same pedal has its turn.
    func onAct(_ action: @escaping (Act) -> Bool) -> some View { onActs { $0.contains(where: action) } }
    /// All acts of the pedal or key that was pressed, at once.
    func onActs(_ action: @escaping ([Act]) -> Bool) -> some View { modifier(PedalAction(action: action)) }
}

private struct PedalAction: ViewModifier {
    /// The action of the page as it is now, and not as it was when it appeared.
    final class Latest { var action: ([Act]) -> Bool = { _ in false } }
    @Environment(Midi.self) private var midi
    @State private var latest = Latest()
    let action: ([Act]) -> Bool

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
    var pauses = true
    var verdict: (own: OwnVerdict, subject: Subject)?

    var body: some View {
        if let verdict { VerdictPanel(verdict: verdict.own, subject: verdict.subject, settings: settings) } else { words }
    }

    private var words: some View {
        let text = Act.sign(settings[act: .start], pause: settings[act: .pause], again: settings[act: .again], button: button, opens: settings.waitForPedal, hasKeyboard: midi.connected != nil, sparesRight: sparesRight, hearsAgain: hearsAgain, pauses: pauses)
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

#endif

/// The pedals and keys of every act; they hold for every training.
struct PedalRows: Rowed {
    @Binding var settings: Settings

    var rows: some Part {
        Section {
            Toggle("Wait for the pedal to start", "Nothing begins before you press the play button or the pedal. Off: the music begins by itself.", isOn: $settings.waitForPedal)
        } footer: { Text("Below, each line can have one or more pedals, any keys of the piano, or none. The same pedal or key can stand in several lines: it does what the page has a use for at that moment. A key that does something is no note then. They hold in every training and in Automatic practice.") }
        part("While you practice", [.start, .pause, .done, .again], "While you hold keys, the right pedal stays a pedal, except where it starts or pauses.")
        part("Answers", [.no, .yes, .back, .confirm, .mine, .goOn], "The buttons for your own verdict, and those of “\(Subject.mistakes.title)”.")
        part(Subject.mistakes.title, [.earlier, .later, .take], "Which kind of mistake it was, without leaving the piano.")
        part("Messages of the app", [.away, .accept], nil)
        Each(Site.allCases, id: \.self) { part($0.name, $0.acts, "What they press on its page. Where the page does not show the button, nothing is pressed.") }
        Aside {
            SwiftUI.Section { ResetButton(title: "Default pedals", loss: "Every line gets the pedals back that it had at first, and the keys of the piano go.") { settings.bindings = [:] }.disabled(settings.bindings.isEmpty) }
        }
    }

    private func part(_ title: String, _ acts: [Act], _ more: String?) -> some Part {
        Titled(title) { Section { Each(acts, id: \.self) { ActRow($0, $settings) } } header: { Text(title) } footer: { if let more { Text(more) } } }
    }
}

extension Act {
    /// Its name in the settings, and what it does.
    var words: Words {
        switch self {
        case .start: Words("Start and go on", "Begins an exercise, and goes on after a pause. On the pages before it presses “Start”, “Begin now”, “Play” or “Practise in every key”.")
        case .pause: Words("Pause", "The right pedal does not pause where it belongs to the music.")
        case .done: Words("Done in free tempo", "Says that you are done with the round, once you have played all its notes in order. Until then the same pedal pauses.")
        case .again: Words("Hear it again", "By ear, in free tempo: plays once more what you look for.")
        case .no: Words("Incorrect, or the first one", "The left one of the two buttons.")
        case .yes: Words("Correct, or the second one", "The right one of the two buttons.")
        case .back: Words("Back", "From marking the mistakes to the question before it.")
        case .confirm: Words("Confirm", "All mistakes are marked.")
        case .mine: Words("Mine is right", "Your verdict counts, and not the app's.")
        case .goOn: Words("Continue", "After the app's verdict.")
        case .earlier: Words("The kind before", nil)
        case .later: Words("The next kind", nil)
        case .take: Words("Take this kind", nil)
        case .away: Words("Take a message away", "Also “Not now” and “Go on”.")
        case .accept: Words("The button of a message", "Such as “Practise now”. Where a message has none, it goes.")
        case .factoryStart, .factoryNext, .factoryRetry, .marvelPlay, .marvelNext, .marvelAgain: Words(Site.allCases.lazy.flatMap(\.buttons).first { $0.act == self }?.name ?? rawValue, nil)
        }
    }
}

/// The pedals and keys of one act.
private struct ActRow: Row {
    @Environment(Midi.self) private var midi
    let act: Act
    @Binding var settings: Settings
    var words: Words { act.words }

    init(_ act: Act, _ settings: Binding<Settings>) { (self.act, _settings) = (act, settings) }

    #if !RULES
    var body: some View {
        let own = settings[act: act]
        BoundRow(words: words, now: Act.title(own), waits: midi.learning == act ? "Press it on the piano now" : nil, another: "A key of the piano…", isAlone: midi.connected == nil,
                 choices: (Act.pedals + own.filter { !Act.pedals.contains($0) }).map { number in (Act.title([number]), Binding { settings[act: act].contains(number) } set: { _ in settings.turn(number, for: act) }) },
                 first: own == act.usual ? nil : Act.title(act.usual), rival: settings.rival(of: act).map { ($0.act.words.name, Act.names($0.shared)) }) { listen($0 ? act : nil) } reset: { settings[act: act] = act.usual }
    }

    private func listen(_ act: Act?) {
        midi.learning = act
        midi.learn = act.map { act in { number in
            if !settings[act: act].contains(number) { settings.turn(number, for: act) }
            midi.learning = nil
        } }
    }
    #endif
}

#if !RULES
/// A line with what an act is bound to: a menu takes one away, adds one that is pressed, or brings the first ones back.
struct BoundRow: View {
    let words: Words, now: String
    /// It waits for the one that is pressed now, in these words.
    let waits: String?
    let another: String
    /// Nothing is there that could be pressed.
    let isAlone: Bool
    let choices: [(name: String, isOn: Binding<Bool>)]
    /// What it had at first, where it has others now.
    let first: String?
    /// The act that goes before this one, and what they share.
    let rival: (name: String, shared: String)?
    let listen: (Bool) -> Void, reset: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Labeled(words) {
                if let waits { Button(waits) { listen(false) } } else {
                    Menu(now.isEmpty ? "None" : now) {
                        ForEach(choices, id: \.name) { Toggle($0.name, nil, isOn: $0.isOn) }
                        Button(another) { listen(true) }.disabled(isAlone)
                        if let first { Button("As at first: \(first)", action: reset) }
                    }
                    // The app's own switch would stand there as grey rows that cannot be chosen.
                    .toggleStyle(.automatic)
                }
            }
            if let rival { Label("“\(rival.name)” has \(rival.shared), too, and goes first.", systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.secondary) }
        }
        .padding(.vertical, 6)
        .onDisappear { if waits != nil { listen(false) } }
    }
}

/// Below the settings of a training: begins it, by the pedal too.
struct StartButton: View {
    @Environment(Midi.self) private var midi
    let settings: Settings
    var isDisabled = false
    /// Another page stands above this one.
    var isCovered = false
    /// The training that it begins.
    let subject: Subject
    let start: () -> Void
    private var isOff: Bool { isDisabled || midi.connected == nil }

    var body: some View {
        VStack(spacing: 12) {
            Button(action: start) { Text("Start").font(.title).frame(maxWidth: 400).padding(.vertical, 12) }
                .buttonStyle(.main)
                .disabled(isOff)
            ZStack {
                if case let .start(sparesRight, hearsAgain) = WorkRun.Sign.before(subject, settings) {
                    PedalSign(settings: settings, sparesRight: sparesRight, hearsAgain: hearsAgain, button: "“Start”", pauses: subject.pauses).opacity(isOff ? 0 : 1).accessibilityHidden(isOff)
                }
                // Why it cannot begin; what else keeps it stands on the page.
                if midi.connected == nil { Text("Keyboard disconnected").font(.title3).foregroundStyle(.secondary) }
            }
        }
        .padding(.bottom, 24)
        .onPedal(.start) { if !isOff, !isCovered { start() } }
    }
}
#endif
