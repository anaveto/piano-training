// Check of the player's own verdict in the trainings that ask questions: Ear, Playing by ear, Chord notation and Theory. Without the app's pages.
//   tools/session/build.sh OUT tools/check-verdict-questions.swift; HOMEDIR=(an empty folder) OUT
//   OUT transcript: what the four do without that verdict, line by line, to be compared with an earlier version (build that one from this file up to
//   "With the verdict"); the questions are the same in both where arc4random_buf gives the same numbers.
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
nonisolated(unsafe) var failures = 0, checks = 0
func expect(_ ok: Bool, _ what: @autoclosure () -> String) { checks += 1; if !ok { failures += 1; if failures < 60 { print("FAILED:", what().prefix(700)) } } }

@MainActor func session(_ subject: Subject, _ settings: Settings) -> (player: Player, statistics: Statistics, course: Course, folder: URL) {
    let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!).appending(path: UUID().uuidString)
    return (Player(), Statistics(folder.appending(path: "statistics")), Course(subject, settings, folder.appending(path: "course")), folder)
}

/// In real time: the engines wait by the clock of the Mac.
@MainActor func wait(_ seconds: Double, until isDone: () -> Bool = { false }) {
    let end = Date.now + seconds
    while Date.now < end, !isDone() { RunLoop.main.run(mode: .default, before: min(end, .now + 0.003)) }
}

/// The lines of the log of answers.
@MainActor func answers(_ statistics: Statistics, _ folder: URL) -> [String] {
    statistics.notes.flush()
    let files = (FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []).filter { $0.pathExtension == "jsonl" }
    return files.sorted { $0.path < $1.path }.flatMap { (try? String(contentsOf: $0, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? [] }.filter { !$0.contains("own verdict") }
}

/// Without what goes by the clock.
func masked(_ text: String) -> String { text.replacingOccurrences(of: "-?[0-9]+\\.[0-9]+(e-?[0-9]+)?", with: "#", options: .regularExpression) }

/// Quick, and with no other training's settings in the way.
@MainActor func quick() -> Settings {
    var settings = Settings()
    (settings.firstWait, settings.spacing, settings.duration, settings.chordSpacing, settings.chordDuration, settings.chordHelpAfter) = (0.01, 0.03, 0.02, 0.05, 0.02, 60)
    for subject in [Subject.notes, .byEar, .theory] { (settings[quiz: subject].tempo, settings[quiz: subject].spacing) = (240, 0.1) }
    return settings
}

@MainActor func transcript() {
    RunLoop.main.add(Port(), forMode: .default)
    for isAutomatic in [false, true] { for isCheckUp in [false, true] where isAutomatic || !isCheckUp {
        UserDefaults.standard.register(defaults: ["checkUp": isCheckUp])
        for shows in [false, true] {
            var settings = quick()
            (settings.autoNotes, settings.autoChords, settings.autoByEar, settings.autoTheory) = (isAutomatic, isAutomatic, isAutomatic, isAutomatic)
            (settings.showAnswer, settings.repeatCorrect, settings.chordShowAnswer, settings.chordRepeat) = (shows, shows, shows, shows)
            for subject in [Subject.byEar, .theory] { (settings[quiz: subject].shows, settings[quiz: subject].repeats) = (shows, shows) }
            settings.count = 3
            for subject in [Subject.notes, .chords, .byEar, .theory] {
                let (player, statistics, course, folder) = session(subject, settings), name = "\(subject.rawValue) \(isAutomatic ? "automatic" : "chosen")\(isCheckUp ? " check-up" : "")\(shows ? " shows" : "")"
                var lines: [String] = []
                func say(_ line: String) { lines.append(line) }
                switch subject {
                case .notes:
                    let trainer = Trainer(player, statistics, course)
                    trainer.enter(); trainer.start(settings)
                    for step in 0..<8 {
                        wait(20) { trainer.phase == .answering }
                        let asked = trainer.question
                        say("\(asked)\(trainer.isNew ? " new" : "")")
                        if step % 4 == 1 { asked.dropLast().forEach { trainer.key($0, true) }; trainer.key(asked.last! + 1, true); say("wrong: \(trainer.phase) \(trainer.incorrect)"); wait(20) { trainer.phase == .answering } }
                        if step % 4 == 2 { trainer.stop(); trainer.start(settings); wait(20) { trainer.phase == .answering }; say("again \(trainer.question == asked)") }
                        if step % 4 == 3, course.isPlacing { trainer.pass() } else { trainer.question.forEach { trainer.key($0, true) } }
                        say("\(trainer.phase) \(trainer.incorrect) \(trainer.score)")
                        wait(20) { trainer.phase != .shown }
                    }
                    trainer.stop()
                case .chords:
                    let trainer = ChordTrainer(player, statistics, course)
                    trainer.enter(); trainer.start(settings)
                    for step in 0..<8 {
                        wait(20) { trainer.answer.isEmpty && trainer.chord != nil }
                        guard let chord = trainer.chord else { break }
                        say("\(chord.id) \(trainer.symbol)\(trainer.isNew ? " new" : "")")
                        func play(_ keys: [Int]) { keys.forEach { trainer.key($0, true) }; keys.forEach { trainer.key($0, false) } }
                        var keys = chord.notes.map(\.key)
                        if step % 4 == 1 {
                            play(keys + [(keys.min()!...).first { chord.written([$0]).isEmpty }!])
                            say("wrong: \(trainer.correct as Any) \(trainer.help.count) \(trainer.answer.count)")
                            wait(20) { trainer.answer.isEmpty && trainer.chord != nil }
                            keys = trainer.chord!.notes.map(\.key)
                        }
                        if step % 4 == 2 { trainer.stop(); trainer.start(settings); say("again \(trainer.chord?.id == chord.id)") }
                        if step % 4 == 3, course.isPlacing { trainer.pass() } else { play(keys) }
                        say("\(trainer.correct as Any) \(trainer.score)")
                    }
                    trainer.stop()
                default:
                    let trainer = Asker(player, statistics, course)
                    trainer.enter(); trainer.start(settings)
                    for step in 0..<12 {
                        wait(60) { trainer.phase == .answering }
                        guard let question = trainer.question else { break }
                        say("\(question.item) \(question.key.name) \(question.notes)\(trainer.isNew ? " new" : "")")
                        func play(_ moments: [[Written]]) { for moment in moments { moment.forEach { trainer.key($0.key, true) }; moment.forEach { trainer.key($0.key, false) } } }
                        if step % 4 == 1 {
                            let first = question.answer[0], key = (first.last!.key...).first { !Set(first.map { $0.key % 12 }).contains($0 % 12) }!
                            trainer.key(question.side == nil ? key : question.given[0][0].key + (question.side == 0 ? 1 : 0), true); trainer.key(question.side == nil ? key : question.given[0][0].key + (question.side == 0 ? 1 : 0), false)
                            say("wrong: \(trainer.phase) \(trainer.incorrect) \(trainer.helps)")
                            wait(60) { trainer.phase == .answering }
                        }
                        if step % 4 == 2 { trainer.stop(); trainer.start(settings); wait(60) { trainer.phase == .answering }; say("again \(trainer.question?.notes == question.notes)") }
                        if step % 4 == 3, course.isPlacing { trainer.pass() } else { trainer.question.map { play($0.tune == nil ? $0.answer : []) }; if question.tune != nil { trainer.stop(); trainer.start(settings) } }
                        say("\(trainer.phase) \(trainer.incorrect) \(trainer.done) \(trainer.score)")
                        wait(60) { trainer.phase != .shown }
                    }
                    trainer.stop()
                }
                lines += answers(statistics, folder).map { "log " + masked($0) }
                course.flush()
                let saved = try? JSONSerialization.jsonObject(with: Data(contentsOf: folder.appending(path: "course/\(subject.rawValue).json")))
                lines.append("course " + masked(saved.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: .sortedKeys) }.map { String(decoding: $0, as: UTF8.self) } ?? "none"))
                lines.append("sounds \(player.performed.count)")
                lines.forEach { print("\(name): \($0)") }
            }
        }
    } }
}

if CommandLine.arguments.contains("transcript") { MainActor.assumeIsolated { transcript() }; exit(0) }

// With the verdict

RunLoop.main.add(Port(), forMode: .default)
typealias Event = (note: Int, isDown: Bool, time: Double)

/// The moments as hands play them, with times.
func played(_ moments: [[Int]], _ way: String) -> [Event] {
    var events: [Event] = [], time = 1.0, held: Set<Int> = []
    for moment in moments {
        var keys = moment
        if way == "legato" {
            // Notes that both have stay down, unless there would be nothing to strike.
            let new = keys.filter { !held.contains($0) }
            if new.isEmpty { held.forEach { events.append(($0, false, time - 0.1)) }; held = [] } else { keys = new }
        }
        for key in keys {
            if held.contains(key) { events.append((key, false, time - 0.01)) }
            events.append((key, true, time))
            time += way == "rolled" ? 0.1 : way == "slow" ? 0.6 : 0.005
        }
        if way == "legato" {
            for key in held.subtracting(moment).sorted() { events.append((key, false, time + 0.05)) }
            (held, time) = (Set(moment), time + 0.5)
        } else {
            for (number, key) in moment.enumerated() { events.append((key, false, time + 0.3 + 0.02 * Double(number))) }
            time += 0.5
        }
    }
    for key in held.sorted() { events.append((key, false, time)) }
    return events
}

/// A key that is wrong at a moment, by the judging of a single key, near the one that belongs there.
func strange(_ question: Question, _ moment: Int, _ near: Int, not others: [Int] = []) -> Int? {
    if let side = question.side { return question.given[0][0].key + (side == 0 ? 1 : 0) }
    return [1, -1, 2, -2, 3, -3].map { near + $0 }.first { key in
        var attempt = Attempt(question, exact: false)
        for index in 0..<moment { question.answer[index].count == 1 && question.isLine ? _ = attempt.key(question.answer[index][0].key, true) : (_ = attempt.advance()) }
        return !others.contains(key) && attempt.key(key, true) == .wrong
    }
}

func question(_ item: String, _ key: MusicKey) -> Question? {
    Quiz.kind(item)!.isTheory ? .theory(item, in: key, tempo: 90) : Question(item, in: key, tempo: 90, given: true)
}

/// Every item of both trainings: what is taken as a whole is whole when as much was played as asked for, whatever of it is right.
func taking() {
    var tried = 0, kinds: Set<String> = []
    for item in Quiz.items + Quiz.theory where Quiz.kind(item) != .tune {
        for key in Quiz().keys(for: item, all: true).sorted(by: { $0.rawValue < $1.rawValue }).enumerated().filter({ $0.offset % 7 == 1 || $0.offset == 0 }).map(\.element) {
            guard let question = question(item, key) else { continue }
            let right = question.answer.map { $0.map(\.key) }, isSingle = right.allSatisfy { $0.count == 1 }
            kinds.insert(Quiz.kind(item)!.rawValue); tried += 1
            func take(_ moments: [[Int]], _ way: String) -> (taken: Taken, whole: Int?, events: Int) {
                var taken = Taken(question, exact: false), whole: Int?
                let events = played(moments, way)
                for (index, event) in events.enumerated() {
                    taken.key(event.note, event.isDown, event.time)
                    if whole == nil, taken.isWhole { whole = index }
                }
                return (taken, whole, events.count)
            }
            func judged(_ taken: Taken) -> PlayedAnswer {
                var own = PlayedAnswer(taken.moments.map { $0.keys.sorted().map { Written(key: $0) } })
                if question.hidesCount || taken.moments.count == right.count { own.judge(taken.pairs, question.answer, tells: true) }
                return own
            }
            for way in isSingle ? ["together", "legato"] : ["together", "legato", "rolled", "slow"] {
                let name = "\(item) in \(key.name), \(way)"
                let (taken, whole, count) = take(right, way), own = judged(taken)
                expect(taken.isRight && taken.moments.count == right.count && own.mistakes.isEmpty && !own.isIncomplete, "\(name): right, but \(taken.moments)")
                expect(question.hidesCount ? whole == nil && taken.isAtRest : whole != nil && (isSingle || whole == count - 1), "\(name): whole at \(whole as Any) of \(count)")
                // One wrong key, at the beginning, in the middle, at the end.
                for place in Set([0, right.count / 2, right.count - 1]) {
                    guard let near = right[place].last, let wrong = strange(question, place, near, not: right[place]) else { continue }
                    var moments = right
                    moments[place][moments[place].count - 1] = wrong
                    let (taken, whole, count) = take(moments, way), own = judged(taken), marked = own.mistakes.map(\.tick)
                    let keys = own.moments.joined().filter { $0.isRight == false }.map(\.written.key)
                    expect(!taken.isRight && taken.moments.count == right.count, "\(name): wrong at \(place), \(moments): \(taken.moments.map { $0.keys.sorted() })")
                    expect(question.hidesCount ? whole == nil : isSingle ? whole != nil : whole == count - 1, "\(name): wrong at \(place), whole at \(whole as Any) of \(count)")
                    expect(marked == [place] && keys == [wrong], "\(name): wrong at \(place), \(moments), marked \(marked) \(keys) in \(taken.moments.map { $0.keys.sorted() })")
                }
                // A chord without a note that it needs, and not the lowest one.
                if let place = right.firstIndex(where: { $0.count > 3 }), let index = right[place].indices.dropFirst().first(where: { question.lacks.isEmpty || !question.lacks[place].contains(right[place][$0] % 12) }) {
                    var moments = right
                    let missing = moments[place].remove(at: index)
                    // With a key that is still down from the chord before nothing is missing, and where only one key moves nobody can tell two chords from one.
                    if way == "legato", place > 0 && right[place - 1].contains(missing) || place + 1 < right.count && Set(moments[place]).subtracting(right[place + 1]).count < 2 { continue }
                    let (taken, _, _) = take(moments, way), own = judged(taken)
                    expect(!taken.isRight && taken.moments.count == right.count && own.mistakes.isEmpty && own.isIncomplete, "\(name): a note missing at \(place): \(taken.moments)")
                }
            }
            if question.hidesCount, right.count > 2 {
                let few = take(Array(right.dropLast()), "together").taken, many = take(right + [[right.last![0] + 2]], "together").taken, without = take(Array(right[..<1] + right[2...]), "together").taken
                expect(few.isAtRest && !few.isRight && judged(few).mistakes.isEmpty && judged(few).isIncomplete, "\(item) in \(key.name): too few")
                expect(many.isAtRest && !many.isRight && judged(many).mistakes.map(\.tick) == [right.count], "\(item) in \(key.name): too many, \(judged(many).mistakes)")
                expect(!without.isRight && judged(without).mistakes.isEmpty, "\(item) in \(key.name): one left out, \(judged(without).mistakes)")
            }
        }
    }
    print("taken as a whole: \(tried) questions of \(kinds.count) kinds, \(checks) checks")
}

/// One training with its page, as far as that takes part: keys go to the verdict while it is open.
@MainActor final class Rig {
    let subject: Subject, player: Player, statistics: Statistics, course: Course, folder: URL, trainer: any Asking
    var settings: Settings
    /// In Ear one of two asks: single notes, or what is short besides them.
    var ear: Trainer? { (trainer as? EarTrainer).flatMap { $0.isNotes ? $0.notes : nil } }
    var chords: ChordTrainer? { trainer as? ChordTrainer }
    var asker: Asker? { trainer as? Asker ?? (trainer as? EarTrainer).flatMap { $0.isNotes ? nil : $0.short } }
    var verdict: OwnVerdict { trainer.verdict }

    init(_ subject: Subject, _ settings: Settings) {
        (self.subject, self.settings) = (subject, settings)
        (player, statistics, course, folder) = session(subject, settings)
        trainer = switch subject { case .notes: EarTrainer(player, statistics, course); case .chords: ChordTrainer(player, statistics, course); default: Asker(player, statistics, course) }
        trainer.enter(); trainer.start(settings)
    }

    var isOpen: Bool { ear.map { $0.phase == .answering } ?? asker.map { $0.phase == .answering } ?? (chords!.chord != nil && chords!.answer.isEmpty) }
    /// Its notes stand there, or nothing is right or wrong.
    var isShown: Bool { ear?.isNew ?? asker.map { $0.isNew || $0.isMet || $0.helps || $0.question?.tune != nil } ?? !chords!.help.isEmpty }
    var id: String { ear.map { "\($0.question)" } ?? asker.map { "\($0.question?.item ?? "-") \($0.question?.key.name ?? "-") \($0.question?.notes ?? [])" } ?? "\(chords!.chord?.id ?? "-") \(chords!.symbol)" }
    var given: PlayedAnswer? { ear.map(\.given) ?? asker.map(\.given) ?? chords!.given }
    /// All that could tell whether it was right: what the page shows, what is counted, what sounds.
    var told: String {
        let page = ear.map { "\($0.phase) \($0.incorrect) \($0.isShifted)" } ?? asker.map { "\($0.phase) \($0.incorrect) \($0.isTurned) \($0.done) \($0.helps)" } ?? "\(chords!.correct as Any) \(chords!.isTurned) \(chords!.answer.count) \(chords!.help.count)"
        return "\(page) \(trainer.score) \(answers(statistics, folder).count) \(player.performed.count + player.played.count) \(given?.moments.joined().contains { $0.isRight != nil || $0.place == nil } ?? false)"
    }
    var log: Int { answers(statistics, folder).count }

    var right: [[Int]] { ear.map { $0.question.map { [$0] } } ?? asker.map { $0.question!.answer.map { $0.map(\.key) } } ?? [chords!.chord!.notes.map(\.key)] }
    /// One key wrong, and which.
    var wrong: (moments: [[Int]], key: Int) {
        var all = right
        let place = all.count / 2, last = all[place].count - 1
        let key = asker.map { strange($0.question!, place, all[place][last], not: all[place])! } ?? chords.map { own in (all[0].max()!...).first { own.chord!.written([$0]).isEmpty }! } ?? all[place][last] + 1
        all[place][last] = key
        return (all, key)
    }

    func key(_ note: Int, _ down: Bool) {
        if down, verdict.isOpen, verdict.key(note) { return }
        if down { statistics.notes.strike(note, 64) }
        trainer.key(note, down)
    }

    /// Plays, and says what gave something away before the verdict was asked for.
    func play(_ moments: [[Int]]) -> String? {
        var before: String?, leak: String?
        for moment in moments {
            for (key, isDown) in moment.map({ ($0, true) }) + moment.map({ ($0, false) }) {
                self.key(key, isDown)
                // The first key takes the last "Incorrect" away.
                if before == nil { before = told }
                if told != before { leak = leak ?? "\(before!) became \(told) at \(key) \(isDown)" }
            }
        }
        if asker?.question?.hidesCount == true { wait(20) { verdict.isOpen } }
        if told != before { leak = leak ?? "\(before!) became \(told) at the end" }
        return leak
    }

    /// Waits for a question. A message that holds the work is taken away: the page stops the training for it, and starts it again.
    func next(_ seconds: Double = 30) {
        wait(seconds) { isOpen && given == nil || Notices.shared.holds }
        guard Notices.shared.holds else { return }
        trainer.stop(); Notices.shared.dismiss(); trainer.start(settings)
        wait(seconds) { isOpen }
    }

    /// The page closes, and opens again.
    func leave() { verdict.drop(); trainer.stop() }
    func change() { verdict.drop(); settings.staffSize += 1; trainer.start(settings) }
}

/// Seconds until it went on by itself.
@MainActor var glances: [Double] = []

/// One question after the other, each way of answering and of judging in turn.
@MainActor func asking(_ name: String, _ rig: Rig, _ ways: [String], shows: Bool) {
    var odd: [String] = []
    for way in ways {
        func wrong(_ what: String) { odd.append("\(way), \(rig.id): \(what)") }
        rig.next()
        guard rig.isOpen else { wrong("no question"); break }
        if rig.isShown {
            // Without a verdict, as ever.
            if rig.asker?.question?.tune != nil { break }
            let moments = rig.right
            for moment in moments { moment.forEach { rig.key($0, true) }; moment.forEach { rig.key($0, false) } }
            if rig.verdict.isOpen { wrong("a verdict on what only stands there") }
            wait(1) { !rig.isOpen }
            if rig.isOpen { wrong("what stands there and is played does not go on") }
            rig.next()
            guard rig.isOpen, !rig.isShown else { continue }
        }
        let id = rig.id, score = rig.trainer.score, log = rig.log, isRight = way.hasPrefix("right"), (moments, key) = isRight ? (rig.right, 0) : rig.wrong, sounds = rig.player.performed.count + rig.player.played.count
        if way == "wrong, too few keys" {
            let all = moments.count > 1 ? Array(moments.dropLast()) : [Array(moments[0].prefix(1))]
            guard moments.joined().count > 1, rig.asker?.question?.hidesCount != true else { continue }
            if let leak = rig.play(all) { wrong(leak) }
            if rig.verdict.isOpen { wrong("a verdict too early") }
            rig.leave(); rig.trainer.start(rig.settings); wait(30) { rig.isOpen }
            if rig.id != id || rig.trainer.score.answers != score.answers { wrong("not the same question again, uncounted: \(rig.id)") }
            continue
        }
        if let leak = rig.play(moments) { wrong(leak) }
        guard rig.verdict.stage == .asked else { wrong("no verdict is asked for after \(moments)"); break }
        let isOne = moments.joined().count == 1
        if isOne != (rig.given == nil) { wrong("the notes on the page: \(rig.given?.moments.count ?? 0)") }
        func counted(_ when: String) {
            if rig.trainer.score.answers != score.answers + 1 || rig.trainer.score.right != score.right + (isRight ? 1 : 0) || rig.log != log + 1 { wrong("\(when): \(rig.trainer.score) after \(score), \(rig.log - log) in the log") }
        }
        if way.contains("left") || way.contains("changed") {
            if way.contains("told") { rig.verdict.act(.right); counted("told") }
            if way.contains("left") { rig.leave(); counted("left"); rig.trainer.start(rig.settings) } else { rig.change(); counted("changed") }
            if rig.verdict.isOpen || rig.given != nil { wrong("the verdict stays") }
            wait(30) { rig.isOpen }
            counted("after it")
            // A wrong one whose answer was not told comes once more, and is counted already.
            if !isRight, !shows, way.contains("left") {
                if rig.id != id { wrong("another question before it was right") }
                if rig.isShown { for moment in rig.right { moment.forEach { rig.key($0, true) }; moment.forEach { rig.key($0, false) } } } else {
                    if let leak = rig.play(rig.right) { wrong("once more: \(leak)") }
                    rig.verdict.act(.right)
                    if rig.verdict.judged?.isCorrect != true { wrong("once more: not right") }
                    rig.verdict.act(.confirm)
                }
                wait(5) { !rig.isOpen || rig.id != id }
                if rig.trainer.score.answers != score.answers + 1 { wrong("once more: counted twice") }
            }
            continue
        }
        let before = rig.told
        /// The same question, which is counted already: right this time.
        func onceMore() {
            wait(5) { rig.given == nil }
            if rig.id != id { wrong("another question before it was right") }
            let stands = rig.isShown
            if let leak = stands ? nil : rig.play(rig.right) { wrong("again: \(leak)") }
            if stands { for moment in rig.right { moment.forEach { rig.key($0, true) }; moment.forEach { rig.key($0, false) } }; wait(1) { !rig.isOpen } }
            if stands == rig.verdict.isOpen { wrong("again: the verdict \(rig.verdict.isOpen)") }
            if !stands { rig.verdict.act(.right); if rig.verdict.judged?.isCorrect != true { wrong("again: not right") }; rig.verdict.act(.confirm) }
            if rig.trainer.score.answers != score.answers + 1 { wrong("again: counted twice") }
        }
        // The player's own verdict.
        let said = now
        if way.contains("says right") { rig.verdict.act(.right) } else {
            rig.verdict.act(.left)
            if isOne != (rig.verdict.stage == .told) { wrong("what is to be marked") }
            if !isOne {
                // The same key once more goes on to its next note on the page.
                for _ in 0..<20 where !rig.verdict.marks.contains(where: { isRight || $0.tick == moments.count / 2 }) { rig.key(isRight ? moments[0][0] : key, true); rig.key(isRight ? moments[0][0] : key, false) }
                if rig.verdict.marks.count != 1 { wrong("\(rig.verdict.marks.count) marks by the key") }
                if rig.told != before { wrong("\(before) became \(rig.told) while it is marked") }
                rig.verdict.act(.right)
            }
        }
        guard rig.verdict.stage == .told, let judged = rig.verdict.judged else { wrong("not told"); break }
        counted("told")
        let isTold = rig.ear.map { $0.phase == .shown } ?? rig.asker.map { $0.phase == .shown || $0.helps } ?? !(rig.chords!.answer.isEmpty && rig.chords!.help.isEmpty)
        let own = rig.given!, behind = own.moments.joined().contains { $0.place == nil }
        if judged.isCorrect != isRight || isRight != judged.mistakes.isEmpty { wrong("judged \(judged.isCorrect), \(judged.mistakes)") }
        if !isRight, own.moments.joined().filter({ $0.isRight == false }).map(\.written.key) != [key] { wrong("the wrong notes: \(own)") }
        if behind != (!isRight && isTold) { wrong("the right answer behind it: \(behind)") }
        if !isRight, !isOne, way.contains("says wrong"), rig.verdict.said?.contains("Found 1 of 1.") != true { wrong(rig.verdict.said ?? "nothing said") }
        let isHeard = rig.player.performed.count + rig.player.played.count > sounds
        let should = rig.ear.map { $0.phase == .shown && (!isRight || rig.settings.repeatCorrect) } ?? rig.asker.map { $0.phase == .shown && (!isRight || rig.settings[quiz: rig.subject].repeats) } ?? (!rig.chords!.answer.isEmpty && (!isRight || rig.settings.chordRepeat))
        if isHeard != should { wrong("the answer sounds: \(isHeard)") }
        let isOver = rig.ear.map { $0.phase == .shown } ?? rig.asker.map { $0.phase == .shown } ?? !rig.chords!.answer.isEmpty
        if way.contains("message") {
            Notices.shared.settings = rig.settings
            Notices.shared.settings.noticeHolds = true
            Notices.shared.add(Notices.Notice(id: "check", text: "A message"))
            if Notices.shared.open != nil { wrong("a message while the verdict stands") }
            rig.verdict.act(.confirm)
            wait(isOver ? 20 : 0.3) { Notices.shared.holds }
            if Notices.shared.holds != isOver || Notices.shared.holds && rig.isOpen && rig.chords == nil { wrong("the message: \(Notices.shared.holds), a question \(rig.isOpen)") }
            if isOver {
                rig.trainer.stop(); Notices.shared.dismiss(); rig.trainer.start(rig.settings)
                wait(30) { rig.isOpen }
                if !rig.isOpen || Notices.shared.holds { wrong("no question after the message") }
            }
            counted("after the message")
            if !isOver {
                // The message comes when the question is done.
                onceMore()
                wait(20) { Notices.shared.holds }
                if !Notices.shared.holds { wrong("no message after the question") }
                rig.next()
            }
            continue
        }
        if way.contains("by itself") {
            wait(20) { !rig.verdict.isOpen }
            glances.append(now - said)
            if now - said < OwnVerdict.glance { wrong("goes on by itself after \(now - said) s") }
        } else { rig.verdict.act(.confirm) }
        if rig.verdict.isOpen { wrong("does not go on") }
        if isOver { rig.next() } else {
            // The same question, until it is right.
            onceMore()
        }
        rig.next()
    }
    rig.leave()
    expect(odd.isEmpty, "\(name): \(odd.prefix(4).joined(separator: "\n    "))\(odd.count > 4 ? " and \(odd.count - 4) more" : "")")
}

let ways = ["right, says right", "wrong, says wrong", "right, says wrong", "wrong, says right", "wrong, too few keys", "right, left before the verdict", "wrong, left before the verdict", "right, changed before the verdict",
            "wrong, changed before the verdict", "wrong, told and left", "right, told and changed", "right, says right, message", "wrong, says wrong, message", "right, says right, by itself"]

@MainActor func trainings() {
    let started = Date.now
    var count = 0
    for shows in [true, false] {
        var settings = quick()
        settings.verdictEverywhere = true
        (settings.showAnswer, settings.repeatCorrect, settings.chordShowAnswer, settings.chordRepeat, settings.chordHelp) = (shows, shows, shows, shows, shows)
        for subject in [Subject.notes, .byEar, .theory] { (settings[quiz: subject].shows, settings[quiz: subject].repeats, settings[quiz: subject].help, settings[quiz: subject].tempo) = (shows, shows, 1, 3000) }
        func run(_ name: String, _ subject: Subject, _ settings: Settings, _ ways: [String]) { asking("\(name)\(shows ? ", shows the answer" : "")", Rig(subject, settings), ways, shows: shows); count += ways.count }
        UserDefaults.standard.register(defaults: ["checkUp": false])
        (settings.autoNotes, settings.autoChords, settings.autoByEar, settings.autoTheory) = (false, false, false, false)
        for number in [1, 3] { settings.count = number; run("Ear, \(number) notes", .notes, settings, ways) }
        for kind in ["m", "7", "maj9", "5"] where ChordType(rawValue: kind) != nil { settings.chords = [ChordType(rawValue: kind)!]; settings.byFrequency = false; run("Chord notation, \(kind)", .chords, settings, ways) }
        // Ear besides its single notes, Playing by ear, and Theory.
        settings.asksNotes = false
        for subject in [Subject.notes, .byEar, .theory] {
            for (_, own) in Dictionary(grouping: settings[quiz: subject].all, by: { Quiz.kind($0)!.rawValue }).sorted(by: { $0.key < $1.key }) {
                for item in Set([own[0], own[own.count / 2], own.last!]).sorted() {
                    (settings[quiz: subject].chosen, settings[quiz: subject].kinds) = ([item], [Quiz.kind(item)!])
                    run("\(subject.rawValue) \(item)", subject, settings, item == own[0] ? ways : Array(ways.prefix(4)))
                }
            }
        }
        (settings.autoNotes, settings.autoChords, settings.autoByEar, settings.autoTheory) = (true, true, true, true)
        for isCheckUp in [true, false] {
            UserDefaults.standard.register(defaults: ["checkUp": isCheckUp])
            for subject in [Subject.notes, .chords, .byEar, .theory] { run("\(subject.rawValue), automatic\(isCheckUp ? ", check-up" : "")", subject, settings, ways + ways) }
        }
    }
    print("goes on by itself after \(glances.map { String(format: "%.2f", $0) }.sorted().first ?? "-") s and more, \(glances.count) times")
    print("trainings: \(count) answers, \(checks) checks, \(Int(Date.now.timeIntervalSince(started))) s")
}

/// What two keys more or less do to an answer whose end nobody knows, and to a chord.
@MainActor func ends() {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    var settings = quick()
    (settings.verdictIn, settings.autoTheory, settings.autoChords, settings.byFrequency) = (["theory", "chords"], false, false, false)
    let scale = Quiz.theory.first { $0.hasPrefix("scale") }!
    (settings.theory.chosen, settings.theory.kinds, settings.theory.shows) = ([scale], [.scale], true)
    let rig = Rig(.theory, settings)
    wait(20) { rig.isOpen }
    let keys = rig.right.map { $0[0] }
    for key in keys.prefix(4) { rig.key(key, true); rig.key(key, false) }
    wait(0.5); expect(!rig.verdict.isOpen, "scale: asked too early")
    wait(5) { rig.verdict.isOpen }; expect(rig.verdict.stage == .asked && rig.given?.moments.count == 4, "scale: asked after a rest")
    rig.key(keys[4], true); expect(!rig.verdict.isOpen && rig.given == nil, "scale: the answer goes on"); rig.key(keys[4], false)
    for key in keys.dropFirst(5) { rig.key(key, true); rig.key(key, false) }
    wait(5) { rig.verdict.isOpen }; rig.verdict.act(.right)
    expect(rig.verdict.judged?.isCorrect == true && rig.trainer.score.answers == 1, "scale: right after a rest in the middle")
    rig.verdict.act(.confirm); rig.next()
    // Left in a rest: the scale was not over, and nothing is counted. After a wrong key it is an answer.
    let half = rig.id, first = rig.right.prefix(3).map { $0[0] }
    for key in first { rig.key(key, true); rig.key(key, false) }
    wait(5) { rig.verdict.isOpen }; rig.leave(); rig.trainer.start(rig.settings); rig.next()
    expect(rig.trainer.score.answers == 1 && rig.log == 1 && rig.id == half, "scale: left in the middle, \(rig.trainer.score), \(rig.id) after \(half)")
    for key in first.dropLast() + [first[2] + 1] { rig.key(key, true); rig.key(key, false) }
    wait(5) { rig.verdict.isOpen }; rig.leave()
    expect(rig.trainer.score.answers == 2 && rig.trainer.score.right == 1, "scale: left after a wrong key, \(rig.trainer.score)")
    rig.leave()
    // Off for this training: nothing is asked.
    let off = Rig(.byEar, settings)
    wait(20) { off.isOpen }; expect(!settings.asksVerdict(.byEar) && off.isOpen, "off for one training")
    off.right.first?.forEach { off.key($0, true) }; expect(!off.verdict.isOpen, "off: no verdict"); off.leave()

    (settings.chords, settings.otherWritings, settings.chordShowAnswer, settings.rootLowest) = ([ChordType(rawValue: "7")!], 0, true, true)
    let chord = Rig(.chords, settings)
    func next() -> [Int] { wait(20) { chord.isOpen }; return chord.right[0] }
    func judged() -> OwnVerdict.Judged? { chord.verdict.act(.right); defer { chord.verdict.act(.confirm) }; return chord.verdict.judged }
    var own = next()
    own.prefix(2).forEach { chord.key($0, true) }; own.prefix(2).forEach { chord.key($0, false) }
    expect(!chord.verdict.isOpen, "chord: two keys that are let go are a search")
    own.forEach { chord.key($0, true) }; expect(!chord.verdict.isOpen, "chord: nothing before the keys are up"); own.forEach { chord.key($0, false) }
    expect(judged()?.isCorrect == true, "chord: right after a search")
    own = next()
    let turned = Array(own.dropFirst()) + [own[0] + 12]
    turned.forEach { chord.key($0, true) }; turned.forEach { chord.key($0, false) }
    expect(chord.chords?.isTurned == false, "chord: the lowest note is not told before the verdict")
    let other = judged()
    expect(other?.isCorrect == false && other?.mistakes == [.init(note: 0)] , "chord: the lowest note is the mistake, \(other as Any)")
    own = next()
    own.prefix(3).forEach { chord.key($0, true) }; own.prefix(3).forEach { chord.key($0, false) }
    chord.verdict.act(.right)
    expect(chord.verdict.judged?.isCorrect == false && chord.verdict.judged?.mistakes == [] && chord.given?.isIncomplete == true, "chord: without its seventh")
    chord.leave()

    // The notes of a new chord come up after a while, but not into an answer that has begun.
    UserDefaults.standard.register(defaults: ["checkUp": true])
    (settings.autoChords, settings.chordHelp, settings.chordHelpAfter) = (true, true, 0.4)
    let new = Rig(.chords, settings)
    wait(20) { new.isOpen }
    let whole = new.right[0]
    whole.forEach { new.key($0, true) }; wait(1)
    expect(new.chords?.help.isEmpty == true && !new.verdict.isOpen && new.trainer.score.answers == 0, "chord: help while its keys are down, \(new.trainer.score)")
    whole.forEach { new.key($0, false) }; new.verdict.act(.right)
    expect(new.verdict.judged?.isCorrect == true && new.trainer.score.right == 1 && new.trainer.score.answers == 1, "chord: held longer than the help waits, \(new.trainer.score)")
    new.verdict.act(.confirm); new.next()
    let two = new.right[0].prefix(2)
    two.forEach { new.key($0, true) }; wait(1); expect(new.chords?.help.isEmpty == true, "chord: help during a search")
    two.forEach { new.key($0, false) }; wait(1); expect(new.chords?.help.isEmpty == false && !new.verdict.isOpen, "chord: no help after a search")
    new.leave()
    UserDefaults.standard.register(defaults: ["checkUp": false])

    // A row by ear: one note too many moves the others on, and is the only mistake.
    (settings.verdictIn, settings.autoNotes, settings.asksNotes, settings.count) = (["notes"], false, true, 4)
    let row = Rig(.notes, settings)
    for _ in 0..<20 {
        wait(20) { row.isOpen }
        if Set(row.right.map { $0[0] }).count == 4 { break }
        row.right.forEach { row.key($0[0], true); row.key($0[0], false) }
        row.verdict.act(.right); row.verdict.act(.confirm); row.next()
    }
    let asked = row.right.map { $0[0] }
    for key in [asked[0], 22, asked[1], asked[2]] { row.key(key, true); row.key(key, false) }
    row.verdict.act(.right)
    expect(Set(asked).count == 4 && row.verdict.judged?.isCorrect == false && row.verdict.judged?.mistakes == [.init(note: 1, tick: 1)], "row: \(row.verdict.judged?.mistakes as Any) for one note too many in \(asked)")
    row.leave()
}

MainActor.assumeIsolated {
    taking()
    ends()
    trainings()
}
print(failures == 0 ? "ALL PASSED, \(checks) checks" : "\(failures) of \(checks) FAILED")
exit(failures == 0 ? 0 : 1)
