import Foundation
import Testing

/// Whole runs of the trainings that ask: answers right, wrong, half, given too early, questions heard again, left out and given up, with everything that the page gets of it written down (RunTests.swift says what for).
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct AskedRunTests {
    init() {
        begin()
        Today.held = Date(timeIntervalSince1970: 1_793_966_400)
        (Log.on, Log.lines) = (true, [])
    }

    struct Plan: Sendable, CustomTestStringConvertible {
        let name: String, subject: Subject, saved: String
        var steps = 45, checkUp = false
        var testDescription: String { name }
    }

    private nonisolated static func theory(_ kinds: String, _ more: String = "") -> String { #"{"autoTheory":false,"theory":{"kinds":["\#(kinds.replacingOccurrences(of: " ", with: "\",\""))"],"keys":[0,3,7,8,11,14]\#(more)}}"# }
    private nonisolated static func heard(_ kinds: String, _ more: String = "") -> String { #"{"autoNotes":false,"asksNotes":false,"heard":{"kinds":["\#(kinds.replacingOccurrences(of: " ", with: "\",\""))"],"keys":[2,7,10]\#(more)}}"# }

    nonisolated static let plans: [Plan] = [
        Plan(name: "single notes", subject: .notes, saved: #"{"autoNotes":false,"asksNotes":true,"count":3}"#),
        Plan(name: "notes and chords by ear, automatic", subject: .notes, saved: "{}", steps: 60),
        Plan(name: "a check-up of notes and chords by ear", subject: .notes, saved: "{}", steps: 60, checkUp: true),
        Plan(name: "intervals and degrees by ear", subject: .notes, saved: heard("side interval degree chord", #","spacing":2"#), steps: 60),
        Plan(name: "rows by ear", subject: .notes, saved: heard("mode bass voices progression"), steps: 24),
        Plan(name: "intervals with the player's own verdict", subject: .notes, saved: #"{"verdictEverywhere":true,"autoNotes":false,"asksNotes":false,"heard":{"kinds":["interval","chord"],"keys":[7]}}"#),
        Plan(name: "chord symbols, automatic", subject: .chords, saved: "{}", steps: 60),
        Plan(name: "a check-up of chord symbols", subject: .chords, saved: "{}", steps: 60, checkUp: true),
        Plan(name: "chosen chord symbols", subject: .chords, saved: #"{"autoChords":false,"byFrequency":true}"#),
        Plan(name: "theory: keys and staves", subject: .theory, saved: theory("name staff signature above place far clef"), steps: 70),
        Plan(name: "theory: chords and scales", subject: .theory, saved: theory("numeral scale cadence tones figures"), steps: 70),
        Plan(name: "theory with the player's own verdict", subject: .theory, saved: #"{"verdictEverywhere":true,"autoTheory":false,"theory":{"kinds":["numeral","place","cadence"],"keys":[6,7]}}"#)]

    @Test(arguments: plans) func nothingIsDifferent(_ plan: Plan) async throws {
        UserDefaults.standard.register(defaults: ["checkUp": plan.checkUp])
        let settings = try Settings(saved: Data(plan.saved.utf8)), folder = scratch.appending(path: UUID().uuidString), (reader, player, statistics, _) = session(plan.subject, settings, in: folder), course = reader.course
        let own: any Asking = switch plan.subject { case .chords: ChordTrainer(player, statistics, course); case .theory: Asker(player, statistics, course); default: EarTrainer(player, statistics, course) }
        var run = WholeRun(), last = ""
        func look() { let now = Self.page(own, settings); if now != last { run.say(now); last = now } }
        own.enter()
        own.start(settings)
        look()
        for step in 0..<plan.steps {
            await go(40) { look(); return own.takesAnswer || own.stands == nil }
            guard own.stands != nil else { run.say("it has ended by itself"); break }
            run.say("the player, \(step): " + (await Self.does(step, own, settings, statistics, look)))
            look()
            await own.decides(look)
        }
        own.stop()
        look()
        run.say("the app played \(player.performed.map { "\($0.notes.count)" }.joined(separator: " "))")
        run.files(folder)
        try run.compare(plan.name)
    }

    /// What this player does with one question: which comes when is the same in each run.
    private static func does(_ step: Int, _ own: any Asking, _ settings: Settings, _ statistics: Statistics, _ look: () -> Void) async -> String {
        switch step % 11 {
        case 3: _ = await own.answer(statistics, right: false); look(); _ = await own.answer(statistics); return "wrong, then right"
        case 5: own.again(); await go(0.5); look(); _ = await own.answer(statistics); return "once more, then right"
        case 6: own.leaves(); return "skip"
        case 7: own.givesUp(); return "I don't know"
        case 8:
            own.key(60, true); await go(0.2); look(); own.key(60, false); await go(6); look()
            _ = await own.answer(statistics); return "one key and a rest, then right"
        case 9: for _ in 0..<3 { _ = await own.answer(statistics, right: false); look(); await go(3); look() }; return "wrong three times"
        case 10: own.stop(); look(); own.key(64, true); own.key(64, false); own.start(settings); return "stopped and begun again"
        default: _ = await own.answer(statistics); return "right"
        }
    }

    /// What the page shows now.
    private static func page(_ own: any Asking, _ settings: Settings) -> String {
        func written(_ all: [[Written]]) -> String { all.map { $0.map { "\($0)" }.joined(separator: "+") }.joined(separator: " ") }
        func marks(_ own: PlayedAnswer?) -> String { own.map { " · given \($0.moments.map { $0.map { "\($0.written.key)\($0.isRight.map { $0 ? "g" : "r" } ?? "?")" }.joined(separator: "+") }.joined(separator: " "))\($0.isIncomplete ? ", some missing" : "")" } ?? "" }
        func one(_ it: Trainer) -> String {
            "notes \(it.phase) \(it.question) played \(it.played) tried \(it.tried.map { "\($0.key)\($0.isRight ? "g" : "r")" })\(it.incorrect ? " wrong" : "")\(it.isShifted ? " shifted" : "")\(it.isNew ? " new" : "")\(it.isNamed ? " named" : "")\(it.isMissed ? " missed" : "") \(it.strays) strays\(it.isOpen ? " open" : "")" + marks(it.given)
        }
        func one(_ it: Asker) -> String {
            guard let question = it.question else { return "nothing asked, \(it.phase)" }
            // Of real pieces only that one was asked: which ones there are differs from one Mac to another.
            let asked = question.example != nil || question.source != nil ? "of a real piece" : "\(question.key.name) \(question.asks ?? "-") signs \(question.signature) figures \(question.figures ?? "-") given \(written(question.given)) answer \(written(question.answer)) names \(question.names) says \(question.says) choices \(question.choices)"
            return "\(it.phase) \(question.item) \(asked) done \(it.done) reached \(it.reached) tried \(it.tried.map { $0.map { "\($0.key)\($0.isRight ? "g" : "r")" } })"
                + [(it.helps, "helps"), (it.incorrect, "wrong"), (it.isTurned, "turned"), (it.isPassed, "passed"), (it.isNew, "new"), (it.isMet, "met"), (it.isFound, "found"), (it.isNamed, "named"), (it.isAnswerShown, "answer shown"), (it.isMissed, "missed"), (it.isOpen, "open"), (it.isCheckUp, "check-up")].filter(\.0).map { " " + $0.1 }.joined() + " \(it.strays) strays" + marks(it.given)
        }
        let what: String = switch own {
        case let it as EarTrainer: it.part == .notes ? one(it.notes) : it.part == .short ? one(it.short) : "a row, \(it.rows.phase), round \(it.rows.playing), says \(it.rows.report ?? "-"), share \(it.rows.accuracy.map { Int(($0 * 1000).rounded()) } ?? -1), hidden \(it.rows.hidden)\(it.asksDone ? ", asks whether it is done" : "")\(it.asksAgain ? ", asks again" : "")"
        case let it as Asker: one(it)
        case let it as ChordTrainer: "\(it.symbol.isEmpty ? "no symbol" : it.symbol) \(it.correct.map { $0 ? "right" : "wrong" } ?? "-")\(it.isTurned ? " turned" : "")\(it.isNew ? " new" : "") writing \(it.newWriting ?? "-") answer \(written([it.answer])) help \(written([it.help]))\(it.isOpen ? " open" : "")\(it.isCheckUp ? " check-up" : "")" + marks(it.given)
        default: "?"
        }
        let turn = own.turn.map { "\($0)" } ?? "-", guide = own.guide(settings).map { "\($0.title) | \($0.task) | \($0.rows.map { "\($0.head): \($0.text)" }.joined(separator: " / "))" } ?? "-"
        return "\(what) · \(own.score.right) of \(own.score.answers) · turn \(turn) · gone \(own.gone ?? "-")\(own.isTold ? " · told" : "") · guide \(guide.count > 60 ? String(guide.prefix(60)) + "… \(guide.utf8.reduce(5381) { ($0 &* 33) ^ Int($1) })" : guide)"
    }
}

private extension Asking {
    func again() {
        switch self {
        case let own as Asker: own.replay()
        case let own as EarTrainer: own.part == .notes ? own.notes.replay() : own.part == .short ? own.short.replay() : own.replay()
        default: break
        }
    }
    func leaves() {
        switch self {
        case let own as Asker: own.skip()
        case let own as ChordTrainer: own.skip()
        case let own as EarTrainer: own.part == .notes ? own.notes.skip() : own.part == .short ? own.short.skip() : own.rows.skip()
        default: break
        }
    }
    func givesUp() {
        switch self {
        case let own as Asker: own.pass()
        case let own as ChordTrainer: own.pass()
        case let own as EarTrainer: own.part == .notes ? own.notes.pass() : own.part == .short ? own.short.pass() : own.rows.pass()
        default: break
        }
    }
    /// The player says how it went, once right and once wrong with the first place marked, and goes on.
    func decides(_ look: () -> Void) async {
        for number in 0..<4 where verdict.isOpen {
            verdict.act(number == 0 && score.answers % 2 == 0 ? .left : .right)
            look()
            await go(2.5)
        }
    }
}
