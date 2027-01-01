import Foundation
import Testing

/// Whole runs of a training, played with planned mistakes, in which everything that the player would get is written down: what comes, how it is judged, what is said, what sounds, what is kept.
/// It is compared line by line with what stands in RuleTests/Runs/. Whether the app is right is what the other tests say, each for one rule; this one says whether anything at all has become different.
/// Where that is wanted, `KEEP=1 tools/rules.sh OUT RunTests` writes it anew, and every line of `git diff RuleTests/Runs` is read before it is committed.
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct RunTests {
    init() {
        begin()
        // A Friday at noon.
        Today.held = Date(timeIntervalSince1970: 1_793_966_400)
        (Log.on, Log.lines) = (true, [])
    }

    /// How well it is played.
    enum Skill: Sendable { case clean, some, poor }
    /// What the player does beside playing, at so many seconds.
    enum Act: Sendable { case pause, goOn, skip, again, slower, faster, free, timed, pedal(Bool), leave }

    struct Plan: Sendable, CustomTestStringConvertible {
        let name: String, subject: Subject, saved: String
        var skill = Skill.some, seconds = 150.0, acts: [(at: Double, act: Act)] = [], part: (@Sendable (String) -> SightReader.Part)?
        var testDescription: String { name }
    }

    /// Two staves with most of what a page can have: ties, triplets, grace notes, rests, chords, a change of key and of metre, signs for loud, soft, short, long and the pedal.
    private static func piece() -> Sheet {
        var own = sheet([(0, "C5:4 D5:8 E5:8 F5:4. G5:8 | A5:2 G5:4 r:4 | C5+E5:4 D5+F5:4 E5+G5:2 | F5:8t G5:8t A5:8t G5:4 F5:8 E5:8 D5:4 | E5:2~ E5:4 r:4 | G5:16 F5:16 E5:16 D5:16 C5:4 B4:4 G4:4 | C5:2. r:4 | C5:1"),
                         (1, "C3:2 G3:2 | F3:4 A3:4 C4:2 | C3+G3:2 G2+G3:2 | F3:4 G3:4 A3:2 | C3:4 E3:4 G3:4 E3:4 | G3:2 F3:4 D3:4 | E3:4 G3:4 C4:2 | C3+G3:1")], title: "Made for the tests")
        own.bars[4].sharps = 1
        return own
    }

    nonisolated static let plans: [Plan] = [
        Plan(name: "technique", subject: .technique, saved: "{}"),
        Plan(name: "technique played poorly", subject: .technique, saved: #"{"gap":2,"gapSame":1}"#, skill: .poor, acts: [(20, .pause), (25, .goOn), (60, .skip), (80, .again), (110, .pause), (112, .leave)]),
        Plan(name: "technique by hand", subject: .technique, saved: #"{"autoTechnique":false,"gap":4,"gapSame":4,"technique":{"materials":["major"],"forms":["Scale or arpeggio"],"tempo":90,"times":2,"pushes":true},"options":{"dynamics":"Counts","shaded":100}}"#),
        Plan(name: "rhythm", subject: .rhythm, saved: "{}", acts: [(40, .slower), (70, .faster)]),
        Plan(name: "rhythm as an echo", subject: .rhythm, saved: #"{"autoRhythm":false,"rhythm":{"kind":"Echo"}}"#, skill: .poor, acts: [(50, .skip)]),
        Plan(name: "progressions", subject: .harmony, saved: #"{"harmony":{"isFree":false}}"#, acts: [(45, .pedal(true)), (47, .pedal(false))]),
        Plan(name: "progressions in free tempo", subject: .harmony, saved: #"{"harmony":{"isFree":true}}"#, skill: .poor, acts: [(30, .pause), (40, .goOn), (70, .skip)]),
        Plan(name: "passages", subject: .passages, saved: "{}", seconds: 240),
        Plan(name: "passages played poorly", subject: .passages, saved: #"{"gap":1,"gapSame":1}"#, skill: .poor, seconds: 240, acts: [(30, .free), (60, .timed), (90, .slower), (120, .pause), (121, .goOn), (150, .again)]),
        Plan(name: "a piece from its beginning", subject: .passages, saved: "{}", seconds: 120, part: { .init(id: $0, bars: 0..<8, tempo: 90) }),
        Plan(name: "a piece in free tempo", subject: .passages, saved: "{}", skill: .poor, seconds: 60, part: { .init(id: $0, bars: 0..<8, tempo: 90, isFree: true) }),
        Plan(name: "a few bars with the speed pushed", subject: .passages, saved: "{}", skill: .clean, seconds: 200, part: { .init(id: $0, bars: 2..<4, tempo: 60, pushes: true) }),
        Plan(name: "with the player's own verdict", subject: .technique, saved: #"{"verdictEverywhere":true}"#, seconds: 120)]

    @Test(arguments: plans) func nothingIsDifferent(_ plan: Plan) throws {
        let settings = try Settings(saved: Data(plan.saved.utf8)), folder = scratch.appending(path: UUID().uuidString)
        var work = Work(id: Pieces.newID(), sheet: Self.piece(), source: .hand)
        work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<4), Excerpt(id: work.id + "/2", bars: 4..<8)]
        if plan.subject == .passages { Pieces.shared.save(work) }
        let (reader, player, _, hand) = session(plan.subject, settings, in: folder)
        defer { reader.stop() }
        var run = WholeRun(hides: [work.id: "the piece"]), acts = plan.acts[...], last = ""
        hand.change = { number, tick, key, hit in Self.played(plan.skill, number, tick, key, hit) }
        reader.start(settings, waiting: false, part: plan.part?(work.id))
        hand.go(Clock.now + plan.seconds) {
            while let next = acts.first, Clock.now >= 1000 + next.at {
                run.say("the player: \(next.act)")
                Self.does(next.act, reader, hand)
                acts.removeFirst()
            }
            if reader.verdict.isOpen { reader.verdict.act(reader.answered % 2 == 0 ? .right : .left); if reader.verdict.isOpen { reader.verdict.act(.confirm) } }
            let now = Self.page(reader)
            if now != last { run.say(now); last = now }
            return reader.phase == .stopped
        }
        reader.stop()
        run.say(Self.page(reader))
        for (number, passage) in reader.passages.enumerated() where number <= reader.playing { run.say("exercise \(number): " + Self.told(passage)) }
        run.say("the app played \(player.performed.map { "\($0.notes.count)" }.joined(separator: " "))")
        run.say("beats " + player.clicks.map { String(format: "%.2f", $0.at - 1000) + ($0.strong ? "!" : "") }.joined(separator: " "))
        run.files(folder)
        try run.compare(plan.name)
    }

    /// A key as this player strikes it: which mistake comes where is the same in each run.
    private static func played(_ skill: Skill, _ number: Int, _ tick: Int, _ key: Int, _ hit: Hit) -> [Hit] {
        let place = (number * 31 + tick / 40 * 7 + key * 3) % (skill == .poor ? 23 : 60), long = hit.off - hit.on
        func own(_ key: Int? = nil, on: Double = 0, off: Double = 0, vel: Int? = nil) -> Hit { Hit(key: key ?? hit.key, on: hit.on + on, off: hit.off + off, vel: vel ?? 60 + place % 9) }
        // One exercise in three is played without a mistake, so that the training goes on.
        guard skill != .clean, skill == .poor || number % 3 == 1 else { return [own()] }
        return switch place {
        case 0: []
        case 2: [own(hit.key + 1)]
        case 4: [own(on: 0.09)]
        case 6: [own(on: -0.07)]
        case 8: [own(off: -0.8 * long)]
        case 10: [own(off: 0.9 * long)]
        case 12: [own(), own(hit.key + 2, on: 0.02)]
        case 14: [own(vel: 118)]
        case 16: [own(hit.key + 12)]
        case 18: [own(off: -0.6 * long), own(on: 0.5 * long)]
        case 20: [own(on: 0.3)]
        default: [own()]
        }
    }

    private static func does(_ act: Act, _ reader: SightReader, _ hand: Hand) {
        switch act {
        case .pause: reader.pause()
        case .goOn: reader.resume(); hand.again()
        case .skip: reader.skip(); hand.skipped()
        case .again: if let own = reader.passages.indices.last(where: { $0 < reader.playing && reader.canRepeat(reader.passages[$0]) }) { reader.onceMore(reader.passages[own]) }; hand.again()
        case .slower: reader.set(tempo: reader.passages[reader.playing].tempo - 12); hand.again()
        case .faster: reader.set(tempo: reader.passages[reader.playing].tempo + 20); hand.again()
        case .free: reader.set(free: true); hand.again()
        case .timed: reader.set(free: false); hand.again()
        case .pedal(let down): reader.pedal(down, Clock.now)
        case .leave: reader.stop()
        }
    }

    /// What the page shows now.
    private static func page(_ own: SightReader) -> String {
        func some(_ name: String, _ value: Any?) -> String { value.map { " · \(name) \($0)" } ?? "" }
        return "\(own.phase), exercise \(own.playing), row \(own.current)" + some("count", own.count) + some("turn", own.turn) + (own.hidden == 0 ? "" : some("hidden to", own.hidden)) + (own.asksDone ? " · asks whether it is done" : "")
            + some("share", own.accuracy.map { Int(($0 * 1000).rounded()) }) + " · \(own.score.right) of \(own.score.answers)" + some("says", own.report) + some("figures", own.figures)
    }

    /// An exercise and what became of it.
    private static func told(_ own: Passage) -> String {
        let marks = own.piece.notes.indices.map { switch own.shown($0) { case .right: "g"; case .off: "y"; case .wrong: "r"; case nil: "-" } }.joined(), score = own.score
        return "\(own.id), \(own.piece.key.name), \(own.tempo) a minute, \(own.piece.ticks) long, \(own.caption ?? "no caption"), \(own.plays ?? "all by the player"), hand \(own.hand.map { "\($0)" } ?? "both")\(own.isFree ? ", in free tempo" : "")\(own.isSkipped ? ", skipped" : "")\n"
            + "  notes " + own.piece.notes.map { "\($0.start)+\($0.end - $0.start):\($0.key)\($0.staff == 0 ? "" : "l")" }.joined(separator: " ") + "\n  marks \(marks), \(score.points) of \(score.count)\n"
            + "  signs " + own.piece.signs.map { "\($0.kind)@\($0.start)" }.joined(separator: " ") + "\n"
            + own.reasons.map { "  \($0.mark) at \(Int($0.tick.rounded())): \($0.words.joined(separator: ", ")) | \($0.info.joined(separator: " | "))" }.joined(separator: "\n")
            + "\n  wrong keys " + own.shownExtras.map { "\($0.key)@\(Int($0.tick.rounded()))" }.joined(separator: " ") + "\n  \(own.account)"
    }
}
