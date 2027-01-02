import SwiftUI
import Testing
@testable import PianoTraining

/// Finding mistakes: a passage sounds twice or once, and it is said which one is wrong, where, and what it is. The app's log has the answer; the page has it once it is given.
@MainActor @Suite(.serialized) struct FindingTests {
    nonisolated static let steps = Finding.Step.allCases.filter { $0 != .own }, across: [Finding.Step] = [.hands, .hard, .alone, .heart]

    init() { for step in ["leave", "silent"] { Drawn.step(step) } }

    private func json(_ step: Finding.Step, _ more: String = "") -> String { #"{"waitForPedal":false,"autoFinding":false,"finding":{"chosen":["\#(step.rawValue)"],"tempo":160,"spacing":4\#(more)}}"# }

    private func title(_ step: Finding.Step) -> String {
        switch step {
        case .which: "Which one is wrong?"
        case .place: "Which one is wrong, and where?"
        case .what, .hands, .played, .hard: "Which one is wrong, where, and what is it?"
        case .alone: "Is it right? If not: where, and what is it?"
        case .heart: "Is it as it is written?"
        case .own: "You played this yourself. What went wrong?"
        }
    }

    /// The last line of the log with these words, once it is there.
    private func line(_ log: Told, _ words: String, _ place: SourceLocation = #_sourceLocation) async throws -> String {
        for _ in 0..<200 {
            if let line = log.lines.last(where: { $0.contains(words) }) { return line }
            try await Task.sleep(for: .milliseconds(200))
        }
        return try #require(nil as String?, "the log has no \(words)", sourceLocation: place)
    }

    /// What is wrong in the question that stands open: the version, and each mistake with the key that marks it and which of its places on the page it is.
    private struct Answer { let version: Int; var marks: [(kind: Finding.Kind, key: Int, place: Int, places: Int)] }
    private func answer(_ log: Told) async throws -> Answer {
        let words = try await line(log, "mistakes version=").split(separator: " "), version = try #require(words.first { $0.hasPrefix("version=") }?.last?.wholeNumberValue)
        var own = Answer(version: version, marks: [])
        for word in words {
            let parts = word.split(separator: ":").map(String.init)
            guard parts.count == 4, let kind = Finding.Kind(rawValue: parts[0]) else { continue }
            let key = try #require(Int(parts[1])), place = try #require(Int(parts[2])), places = try #require(Int(parts[3]))
            own.marks.append((kind, key, place, places))
        }
        return own
    }

    /// The page says what is wrong.
    private func isTold(_ app: Visit) -> Bool { app.said("(The (first|second) one\\. |Bar [0-9]+: |Before bar 1: ).*|Nothing was wrong.*") != nil }

    /// Which one, by its button; then for each mistake its key, as often as its place needs, and its name.
    private func give(_ answer: Answer, _ step: Finding.Step, _ app: Visit) async throws {
        if step != .own { try await app.press((step.isPair ? ["First", "Second"] : ["Incorrect", "Correct"])[answer.version]) }
        guard step.asksPlace, step.isPair || answer.version == 0 else { return }
        app.isClear()
        for (number, mark) in answer.marks.enumerated() {
            if mark.key > 0 { try await app.strike(Array(repeating: [mark.key], count: mark.place), every: 0.3) }
            if step.asksKind {
                #expect(!isTold(app))
                try await app.press(mark.kind.name)
            }
            if !step.isPair { try await app.wait(5, "mistake \(number + 1) is not marked") { app.one("Confirm", .button)?.traits.contains(.notEnabled) == false } }
        }
        if !step.isPair || step == .place && answer.marks[0].places > 1 {
            #expect(!isTold(app))
            app.isClear()
            try await app.press("Confirm")
        }
    }

    /// Each step as it stands open, while it is answered, and with what was wrong: right at the first go.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces"), arguments: steps.map { ($0, Drawn.upright) } + across.map { ($0, Drawn.across) })
    func aQuestion(_ step: Finding.Step, _ size: CGSize) async throws {
        let log = Told(), app = try await Visit.at(.mistakes, json(step), size)
        try await app.see(title(step), within: 20)
        app.isClear()
        let answer = try await answer(log)
        #expect(!isTold(app) && (app.one("The page is hidden") != nil) == (step == .heart))
        try await give(answer, step, app)
        try await isRight(log, app)
        try await app.close()
    }

    /// The verdict, and each mistake in words.
    private func isRight(_ log: Told, _ app: Visit) async throws {
        let line = try await line(log, "; said "), words = try #require(line.firstMatch(of: #/correct: (.*); said /#), "\(line)").1.split(separator: "; ")
        #expect(line.contains(" correct: "), "\(line)")
        try await app.wait(5, "it is not said what was wrong") { words.isEmpty ? isTold(app) : words.allSatisfy { app.says(String($0)) } }
        #expect(app.one("Correct") != nil && app.says("Score 1 of 1"))
        try await app.drawn.settle()
        app.isClear()
    }

    /// With the pedals and the keys alone, as the test piano plays it.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces"), arguments: [Finding.Step.which, .hands, .alone]) func byPedals(_ step: Finding.Step) async throws {
        for step in ["perfect", "loud"] { Drawn.step(step) }
        let log = Told(), app = try await Visit.at(.mistakes, json(step), Drawn.across)
        try await isRight(log, app)
        try await app.close()
    }

    /// The same on 25 keys: each note of the page is marked by the key of its name that there is.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func onFewKeys() async throws {
        try await Drawn.onFewKeys {
            for step in ["perfect", "loud"] { Drawn.step(step) }
            let log = Told(), app = try await Visit.at(.mistakes, #"{"keyCount":25,"# + json(.hands).dropFirst(), Drawn.across)
            try await isRight(log, app)
            try await app.close()
        }
    }

    /// The answer without a try: it counts as a miss, and the page that was hidden is there.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func dontKnow() async throws {
        let app = try await Visit.at(.mistakes, json(.heart, #","kinds":["loud"]"#))
        try await app.see(title(.heart), within: 20)
        #expect(app.one("The page is hidden") != nil && app.one("Line 1, ", begins: true) == nil)
        try await app.tap("I don’t know")
        try await app.wait(5, "it is not said what was wrong") { isTold(app) }
        try await app.wait(5, "no music") { app.one("The page is hidden") == nil && app.one("Line 1, ", begins: true) != nil }
        #expect(app.says("Score 0 of 1"))
        app.isClear()
        try await app.close()
    }

    /// The page on which the steps, the kinds of mistakes and the music are chosen.
    @Test func whatToFind() async throws {
        let app = try await Visit(#"{"autoFinding":false,"finding":{"chosen":["which"]}}"#)
        try await app.tap(Subject.mistakes.title)
        try await app.scroll(to: "Choose", .button)
        try await app.see(Finding.Step.which.name)
        try await app.tap("Choose")
        try await app.wait(5, "What to find") { app.bar == "What to find" }
        for name in [Finding.Step.which.name, Finding.Step.heart.name, Finding.Kind.loud.name] { try await app.tap(name) }
        #expect(Store.shared.settings.finding.chosen == ["heart"] && Store.shared.settings.finding.kinds == ["loud"])
        try await app.drawn.through { screen in #expect(app.drawn.faults.isEmpty, "screen \(screen)") }
        try await app.tap("Done")
        try await app.see("Without the page, Loud note")
        #expect(Settings.load().finding == Store.shared.settings.finding)
        try await app.close()
    }

    /// A piece that was played yesterday with a note left out: it comes where pieces and two days are chosen.
    @Test(arguments: [Drawn.upright, Drawn.across]) func whatWasPlayedYesterday(_ size: CGSize) async throws {
        Made.begin()
        let piece = Made.piece(4), folder = emptyFolder(), day = Statistics.name(Calendar.current.date(byAdding: .day, value: -1, to: .practice)!), left = 1920 + 480
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Where, which key, which hand, 0 for red and 2 for green, how late, how long, how loud. In bar 2 the second note of the tune did not come.
        let notes = (0...1).flatMap { staff in piece.sheet.sounding(tempo: 60, staff: staff, .plain).map { own -> [Int] in
            let tick = Int((480 * own.on).rounded())
            return [tick, own.key, staff] + (tick == left && staff == 0 ? [0, -9999, -1, 0] : [2, 10, 400, 64])
        } }
        #expect(notes.count { $0[3] == 0 } == 1)
        let own = NoteLog.Exercise(at: Date.now.timeIntervalSince1970 - 86400, kind: "piece", exercise: piece.id, key: 7, tempo: 100, beat: 480, hand: nil, share: 0.9, notes: notes, wrong: [], automatic: false)
        try (JSONEncoder().encode(own) + Data("\n".utf8)).write(to: folder.appending(path: day + ".jsonl"))
        OwnPlaying.shared = OwnPlaying(folder); defer { OwnPlaying.shared = OwnPlaying() }
        let log = Told(), app = try await Visit.at(.mistakes, json(.own, #","sources":["pieces"],"days":2"#), size)
        try await app.see(title(.own), within: 20)
        app.isClear()
        try await give(answer(log), .own, app)
        try await isRight(log, app)
        #expect(app.says("Bar 2: F was missing"))
        try await app.close()
    }

    /// It begins with a check-up, which goes from question to question.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func aCheckUp() async throws {
        UserDefaults.standard.set(true, forKey: "checkUp"); defer { UserDefaults.standard.removeObject(forKey: "checkUp") }
        let app = try await Visit.at(.mistakes, #"{"waitForPedal":false,"finding":{"tempo":160,"spacing":1}}"#, Drawn.across)
        // Else the next case finds it going on.
        defer { Courses.shared[.mistakes].leaveCheckUp() }
        try await app.wait(20, "no check-up") { app.says("Check-up, question 1") }
        app.isClear()
        for step in ["perfect", "loud"] { Drawn.step(step) }
        try await app.wait(90, "it does not go on") { app.says("Score 2 of 2") }
        // Its number changes together with the score, each in a movement of its own.
        try await app.wait(5, "the check-up is over") { app.says("Check-up, question 3") }
        app.isClear()
        try await app.close()
    }
}
