import Foundation
import Testing

/// Whole runs of Improvisation, as RunTests has them of the other trainings: what the app plays, what is asked, how the keys are judged and what is said.
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct SoloRunTests {
    init() throws {
        try MadeMusic.takesPlace()
        begin()
        // A Friday at noon.
        Today.held = Date(timeIntervalSince1970: 1_793_966_400)
        (Log.on, Log.lines) = (true, [])
    }

    enum Act: Sendable { case toggle, skip, again, slower, free, timed, done }
    struct Plan: Sendable, CustomTestStringConvertible {
        let name: String, saved: String
        var seconds = 120.0, keys = 88, acts: [(at: Double, act: Act)] = [], isExact = false, isAstray = false, checkUp = false
        var testDescription: String { name }
    }

    private nonisolated static func chosen(_ solo: String) -> String { #"{"autoSolo":false,"gap":2,"gapSame":2,"solo":{\#(solo)}}"# }
    nonisolated static let plans: [Plan] = [
        Plan(name: "improvising", saved: "{}", seconds: 180),
        Plan(name: "a check-up of improvising", saved: "{}", seconds: 180, isExact: true, checkUp: true),
        Plan(name: "chord tones over four chords", saved: chosen(#""progressions":["I-V-vi-IV"],"ways":["tones"],"tempo":120,"keys":[7,8]"#), acts: [(30, .toggle), (33, .toggle), (60, .skip), (80, .again), (90, .slower)]),
        Plan(name: "a line for jazz chords", saved: chosen(#""progressions":["ii7-V7-Imaj7*2"],"ways":["guide","altered"],"tempo":160,"matches":2,"frees":2,"writes":true,"keys":[7]"#)),
        Plan(name: "trading fours", saved: chosen(#""progressions":["I-V-vi-IV"],"ways":["fours"],"tempo":150,"bars":16,"swing":55,"along":false,"keys":[9]"#), isExact: true),
        Plan(name: "a motif and two notes", saved: chosen(#""progressions":["I-V-vi-IV"],"ways":["motif","few"],"tempo":140,"listens":false,"rest":1,"chords":false,"keys":[7]"#)),
        Plan(name: "scales with every key wrong", saved: chosen(#""progressions":["ii7-V7-Imaj7*2"],"ways":["scale"],"tempo":120,"shows":false,"bass":false,"keys":[12]"#), isAstray: true),
        Plan(name: "improvising on few keys", saved: "{}", seconds: 90, keys: 37, acts: [(20, .free), (50, .done), (60, .timed)]),
        Plan(name: "improvising with the player's own verdict", saved: #"{"verdictEverywhere":true}"#)]

    @Test(arguments: plans) func nothingIsDifferent(_ plan: Plan) async throws {
        UserDefaults.standard.register(defaults: ["checkUp": plan.checkUp])
        let folder = scratch.appending(path: UUID().uuidString), own = try Soloing(saved: plan.saved, keys: plan.keys, in: folder), solo = own.solo
        (own.isExact, own.isAstray) = (plan.isExact, plan.isAstray)
        defer { solo.stop() }
        var run = WholeRun(hides: [:]), acts = plan.acts[...], last = "", shown: SoloExercise?
        solo.toggle()
        let end = Clock.now + plan.seconds
        await own.until(plan.seconds + 1) { _ in
            while let next = acts.first, Clock.now >= 1000 + next.at {
                run.say("the player: \(next.act)")
                switch next.act {
                case .toggle: solo.toggle()
                case .skip: solo.skip()
                case .again: solo.onceMore()
                case .slower: solo.set(tempo: solo.tempo - 20)
                case .free: solo.set(free: true)
                case .timed: solo.set(free: false)
                case .done: solo.done()
                }
                acts.removeFirst()
            }
            if solo.verdict.isOpen { solo.verdict.act(solo.count % 2 == 0 ? .right : .left); if solo.verdict.isOpen { solo.verdict.act(.confirm) } }
            if let new = solo.exercise, shown.map({ $0.progression.id != new.progression.id || $0.way != new.way || $0.key != new.key || $0.line != new.line || $0.backing != new.backing }) ?? true { shown = new; run.say(Self.told(new)) }
            run.say(solo.guide)
            let now = Self.page(solo)
            if now != last { run.say(now); last = now }
            return Clock.now >= end || solo.phase == .stopped
        }
        solo.stop()
        own.statistics.flush(); own.statistics.notes.flush(); solo.course.flush()
        run.say(Self.page(solo))
        run.say("the app played \(own.player.performed.map { "\($0.notes.count)" }.joined(separator: " "))")
        run.say("beats " + own.player.clicks.map { String(format: "%.2f", $0.at - 1000) + ($0.strong ? "!" : "") }.joined(separator: " "))
        run.files(folder)
        try run.compare(plan.name)
    }

    /// What the page shows now: once for each beat.
    private static func page(_ own: Soloist) -> String {
        "\(own.phase), beat \(Int(own.beat.rounded(.down)))\(own.exercise.map { ", \($0.stage(at: own.beat))" } ?? "") · tempo \(own.tempo)\(own.isFree ? " free" : "")\(own.asksDone ? " · asks whether it is done" : "")\(own.awaitsNotes ? " · waits for a key" : "")"
            + (own.left.map { " · \($0) left" } ?? "") + (own.turn.map { " · turn \($0)" } ?? "") + " · \(own.points) of \(own.count), \(own.strays) stray" + (own.report.map { " · says \($0)" } ?? "")
            + (own.pressed.isEmpty ? "" : " · down " + own.pressed.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: " "))
            + (own.faults.isEmpty ? "" : " · faults " + own.faults.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: " "))
    }

    /// The exercise as it was made: its chords with what fits them, what the app plays, and the line.
    private static func told(_ own: SoloExercise) -> String {
        func notes(_ all: [SoloExercise.Note]) -> String { all.map { String(format: "%d@%.2f-%.2f %.2f", $0.key, $0.on, $0.off, $0.force) }.joined(separator: " ") }
        func keys(_ all: Set<Int>) -> String { all.sorted().map(String.init).joined(separator: "+") }
        return "exercise \(own.progression.id) \(own.way.rawValue) in \(own.key.name), \(own.bars) bars, \(own.isSwung ? "swung" : "even"), \(own.copied) copied, \(own.round) a round, \(own.lead) before, \(own.count) counted\n"
            + own.moments.map { String(format: "  %.2f to %.2f ", $0.from, $0.to) + "\($0.symbol) \($0.numeral) tones \(keys($0.tones)) guide \(keys($0.guide)) scale \(keys($0.scale)) altered \(keys($0.altered))" }.joined(separator: "\n")
            + "\n  the app: " + notes(own.backing) + "\n  the line: " + notes(own.line)
    }
}
