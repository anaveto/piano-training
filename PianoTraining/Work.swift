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
    /// The right pedal is a part of what is played.
    var usesRightPedal: Bool { get }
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
}

extension Engine {
    var isAtEnd: Bool { false }
    var usesRightPedal: Bool { false }
    var hasBeat: Bool { true }
    var asksDone: Bool { false }
    func done() {}
    var asksAgain: Bool { false }
    func replay() {}
    var isBetween: Bool { false }
    var turn: Turn? { nil }
    var takesTurns: Bool { turn != nil }
    var strays: Int { 0 }
    func hold() { stop() }
    func sustain(_ down: Bool, _ time: Double) {}
}

/// One that asks questions, with no beat.
@MainActor protocol Asking: Engine {
    var score: Score { get }
    var isOver: (() -> Bool)? { get set }
    /// Said where the page says what to do: of a question that went with a change of the settings.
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

#if !RULES
extension EnvironmentValues {
    /// While the work waits for the pedal: the sign for it. Each page has a place at its lower end where nothing else stands then.
    @Entry var sign: PedalSign?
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

    private var isAway: Bool { midi.connected == nil || scenePhase != .active }
    private var runs: Bool { isOn && !isAway && !isAbove && !isEmpty }
    private var isOver: Bool { isReady && engine.isAtEnd }
    private var name: String { engine.course.subject.rawValue }
    private var canStart: Bool { !isAway && !isEmpty && (!isOver || repeats) }
    /// Something stands above the page.
    private var isAbove: Bool { isCovered || isGuided || isSet }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) { if hasTurns || engine.takesTurns { TurnPlace(engine: engine) } }
            .onChange(of: engine.takesTurns, initial: true) { if engine.takesTurns { hasTurns = true } }
            .environment(\.sign, !isOn && canStart ? PedalSign(settings: settings, sparesRight: engine.usesRightPedal, hearsAgain: engine.course.subject == .byEar && settings.byEar.isFree) : nil)
            .overlay {
                if midi.connected == nil { Text("Keyboard disconnected").font(.title).padding(24).background(.regularMaterial, in: .capsule) }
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
            // In free tempo it says that the round is over, or that what is looked for is to be heard once more: a pause is the button's there.
            .onPedal { if !isOn || settings.pedal != 64 || !engine.usesRightPedal { if running, engine.asksDone { engine.done() } else if running, engine.asksAgain { engine.replay() } else { toggle() } } }
            .onAppear {
                before = before ?? statistics.today(home)
                midi.onKey = { note, down, time, velocity in
                    if down { statistics.notes.strike(note, velocity) }
                    engine.key(note, down, at: time, velocity: velocity)
                    if running { practised() }
                }
                midi.onSustain = { engine.sustain($0, $1) }
                log.notice("work on \(name, privacy: .public) opens\(isOn ? "" : ", waits for the pedal", privacy: .public)")
                UIApplication.shared.isIdleTimerDisabled = true
            }
            .onDisappear {
                (midi.onKey, midi.onSustain) = (nil, nil)
                if practice == nil { UIApplication.shared.isIdleTimerDisabled = false }
                engine.stop()
                rest()
                log.notice("work on \(name, privacy: .public) closes")
            }
            .onChange(of: [runs, isAway, isEmpty], initial: true) { update() }
            .onChange(of: isOver) { if isOver { isOn = false } }
            .onChange(of: engine.isBetween) { if engine.isBetween { isOn = false } }
            // While a page stands above, the settings may still be changing, and back again.
            .onChange(of: settings) { if !isAbove { engine.adopt(settings) } }
            .onChange(of: isAbove) { if !isAbove { engine.adopt(settings) } }
            .task(id: running) {
                while running, !Task.isCancelled {
                    if engine.isAttended { practised() }
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }

    private func toggle() {
        guard canStart, !isAbove else { return }
        isOn.toggle()
    }

    private func update() {
        // The hands are at the piano again when the pedal says so.
        if isAway, isReady, settings.waitForPedal { isOn = false }
        let ran = running
        running = runs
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
    func onPedal(_ action: @escaping () -> Void) -> some View { modifier(PedalAction(action: action)) }
}

private struct PedalAction: ViewModifier {
    /// The action of the page as it is now, and not as it was when it appeared.
    final class Latest { var action: () -> Void = {} }
    @Environment(Midi.self) private var midi
    @State private var latest = Latest()
    let action: () -> Void

    func body(content: Content) -> some View {
        latest.action = action
        return content
            .onAppear { midi.pedalActions = midi.pedalActions.filter { $0.id != ObjectIdentifier(latest) } + [(ObjectIdentifier(latest), { [latest] in latest.action() })] }
            .onDisappear { midi.pedalActions.removeAll { $0.id == ObjectIdentifier(latest) } }
    }
}

/// Says which pedal starts and pauses: before the start and in every pause, in every training.
struct PedalSign: View {
    let settings: Settings
    /// The right pedal is played with there, so that it cannot pause.
    var sparesRight = false
    /// It plays once more what is looked for, so that the button pauses.
    var hearsAgain = false

    var body: some View {
        Text("Press the \(pedalNames[settings.pedal] ?? "middle") pedal to start. " + (sparesRight && settings.pedal == 64 ? "The Pause button pauses." : hearsAgain ? "Press it again to hear the same once more." : "Press it again to pause."))
            .font(.title2).lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 24).padding(.vertical, 14)
            .background(Color.track, in: .capsule)
            .padding(.horizontal, 16)
    }
}

/// The settings of the pedal; they hold for every training.
struct PedalRows: Rowed {
    @Binding var settings: Settings

    var rows: some Part {
        Section {
            Toggle("Wait for the pedal to start", "Nothing begins before you press the pedal. Off: the music begins by itself.", isOn: $settings.waitForPedal)
            Choice("Pedal that starts and pauses", "One press starts, the next one pauses. In free tempo it says that you are done with the round; by ear it plays you the same once more. The right pedal only starts in trainings where it belongs to the music.", [67, 66, 64], $settings.pedal) { pedalNames[$0]!.capitalized }
        } header: { Text("Pedal") } footer: { Text("The same in every training and in Automatic practice.") }
    }
}

/// Below the settings of a training: begins it, by the pedal too.
struct StartButton: View {
    let settings: Settings
    var isDisabled = false
    /// Another page stands above this one.
    var isCovered = false
    var hearsAgain = false
    let start: (_ byPedal: Bool) -> Void

    var body: some View {
        VStack(spacing: 12) {
            Button { start(false) } label: { Text("Start").font(.title).frame(maxWidth: 400).padding(.vertical, 12) }
                .buttonStyle(.main)
                .disabled(isDisabled)
            PedalSign(settings: settings, hearsAgain: hearsAgain).opacity(isDisabled ? 0 : 1).accessibilityHidden(isDisabled)
        }
        .padding(.bottom, 24)
        .onPedal { if !isDisabled, !isCovered { start(true) } }
    }
}
#endif
