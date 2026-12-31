// Check of the player's own verdict in the trainings that ask questions: Ear, Playing by ear, Chord notation and Theory. Without the app's pages.
//   tools/session/build.sh OUT tools/check-verdict-questions.swift; HOMEDIR=(an empty folder) OUT [PART...]
//   PART: "taking", "tunes", "ends", "there", "together", "fewKeys", "automatic", "new", "notes", "chords", or a kind of question by its name in the code, as "hands"; or a share of all
//   these, "2/6" every sixth of them from the second on; without any all of it.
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
    // In free tempo each key says at once whether it was right, and nobody is asked.
    for subject in [Subject.notes, .byEar, .theory] { (settings[quiz: subject].tempo, settings[quiz: subject].spacing, settings[quiz: subject].isFree) = (240, 0.1, false) }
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

/// The moments as hands play them, with times. `lifted`: bound to the chord before, the hand lets go of this note first, in whatever octave.
func played(_ moments: [[Int]], _ way: String, lifted: (place: Int, note: Int)? = nil) -> [Event] {
    var events: [Event] = [], time = 1.0, held: Set<Int> = []
    for (place, moment) in moments.enumerated() {
        var keys = moment
        if way == "legato" {
            if let lifted, lifted.place == place { for key in held where key % 12 == lifted.note % 12 { events.append((key, false, time - 0.1)); held.remove(key) } }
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
    let kind = Quiz.kind(item)!
    if kind.isShift { return .shifted(item, in: key, heard: Shift.other(than: key, among: Quiz().keys(for: item, all: true)), tempo: 90, given: true) }
    return kind.isTheory ? .theory(item, in: key, tempo: 90) : Question(item, in: key, tempo: 90, given: true)
}

/// Every item that is judged note by note, by ear, in another key and in Theory: what is taken as a whole is whole when as much was played as asked for, whatever of it is right.
/// What has a beat is judged by the sheet reader, what is played in one's own way by Recall.swift.
func taking() {
    var tried = 0, kinds: Set<String> = []
    for item in Quiz.items + Shift.items + Quiz.theory where Quiz.kind(item) != .tune && !Quiz.kind(item)!.hasBeat {
        for key in Quiz().keys(for: item, all: true).sorted(by: { $0.rawValue < $1.rawValue }).enumerated().filter({ $0.offset % 7 == 1 || $0.offset == 0 }).map(\.element) {
            guard let question = question(item, key), question.want == nil else { continue }
            let right = question.answer.map { $0.map(\.key) }, isSingle = right.allSatisfy { $0.count == 1 }
            kinds.insert(Quiz.kind(item)!.rawValue); tried += 1
            func take(_ moments: [[Int]], _ way: String, lifted: (place: Int, note: Int)? = nil) -> (taken: TakenAnswer, whole: Int?, events: Int) {
                var taken = TakenAnswer(question, exact: false), whole: Int?
                let events = played(moments, way, lifted: lifted)
                for (index, event) in events.enumerated() {
                    taken.key(event.note, event.isDown, event.time)
                    if whole == nil, taken.isWhole { whole = index }
                }
                return (taken, whole, events.count)
            }
            func judged(_ taken: TakenAnswer) -> PlayedAnswer {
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
                    // Where only one key moves nobody can tell two chords from one.
                    if way == "legato", place + 1 < right.count && Set(moments[place]).subtracting(right[place + 1]).count < 2 { continue }
                    // With a key that is still down from the chord before, in whatever octave, nothing is missing; it is once that key goes up first.
                    let isHeld = way == "legato" && place > 0 && right[place - 1].contains { $0 % 12 == missing % 12 }
                    if isHeld { expect(take(moments, way).taken.isRight, "\(name): a note at \(place) held from the chord before: \(take(moments, way).taken.moments)") }
                    let (taken, _, _) = take(moments, way, lifted: isHeld ? (place, missing) : nil), own = judged(taken)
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

/// A key that fits no chord of a place beside these ones, or three keys that do not.
func strange(_ tune: Harmonising, _ place: Int) -> [Int]? {
    let all = Array(48...62)
    for a in all { for b in all where b > a { for c in all where c > b {
        let classes = Set([a, b, c].map { $0 % 12 })
        if classes.count == 3, !tune.fits[place].contains(where: { classes.isSubset(of: $0.classes) }) { return [a, b, c] }
    } } }
    return nil
}

/// Tunes whose chords are looked for: any that fit are right, and the wrong one is found, however they are played.
func tunes() {
    let before = checks
    var tried = 0
    for level in 1...Harmonising.levels { for key in [MusicKey](Quiz().keys(for: "tune:\(level)", all: true).sorted { $0.rawValue < $1.rawValue }.enumerated().filter { $0.offset % 5 == 0 }.map(\.element)) {
        guard let question = question("tune:\(level)", key), let tune = question.tune else { continue }
        tried += 1
        func take(_ moments: [[Int]], _ way: String) -> (taken: TakenAnswer, whole: Int?, events: Int) {
            var taken = TakenAnswer(question, exact: false), whole: Int?
            let events = played(moments, way)
            for (index, event) in events.enumerated() {
                taken.key(event.note, event.isDown, event.time)
                if whole == nil, taken.isWhole { whole = index }
            }
            return (taken, whole, events.count)
        }
        /// The same without the player's own verdict: right all along, chord by chord.
        func passes(_ moments: [[Int]]) -> Bool {
            var attempt = Attempt(question, exact: false)
            for keys in moments {
                var last = Attempt.Verdict.open
                for key in keys { last = attempt.key(key, true); if last == .wrong { return false } }
                guard last == .complete else { return false }
                _ = attempt.advance()
                for key in keys { _ = attempt.key(key, false) }
            }
            return attempt.found.count == moments.count
        }
        /// Bound to the chord before, a wrong one can fit with the keys that are still down: then it is right, with the verdict and without.
        func isWrong(_ keys: [Int], after before: [Int]?, _ place: Int) -> Bool {
            var attempt = Attempt(question, exact: false)
            for _ in 0..<max(0, place - 1) { _ = attempt.advance() }
            if let before { for key in before { _ = attempt.key(key, true) }; _ = attempt.advance() }
            return keys.filter { before?.contains($0) != true }.contains { attempt.key($0, true) == .wrong }
        }
        func keys(_ classes: Set<Int>) -> [Int] { classes.map { 48 + $0 }.sorted() }
        let own = question.answer.map { $0.map(\.key) }, others = tune.fits.map { keys($0.last!.classes) }, longest = tune.fits.map { keys($0.max { $0.classes.count < $1.classes.count }!.classes) }
        for (kind, right) in [("its own chords", own), ("other chords", others), ("the longest ones", longest)] where passes(right) {
            for way in ["together", "legato", "rolled"] {
                // Slowly rolled the first notes of a long chord are one that fits, and the next key is the next chord: as without the verdict.
                if way == "rolled", kind == "the longest ones" { continue }
                let name = "tune \(level) in \(key.name), \(kind), \(way)", (taken, whole, count) = take(right, way)
                // Where the hands leave nothing to strike, or only one key, nobody can tell two chords from one.
                if way == "legato", zip(right, right.dropFirst()).contains(where: { Set($1).subtracting($0).count < 2 }) { continue }
                expect(taken.isRight && taken.moments.count == right.count && whole == count - 1, "\(name), \(right): right, but \(taken.moments.map { ($0.keys.sorted(), $0.isRight) }), whole at \(whole as Any) of \(count)")
                expect(taken.moments.map { $0.found?.name }.allSatisfy { $0 != nil }, "\(name): without a name")
                for place in Set([0, right.count / 2, right.count - 1]) {
                    guard let wrong = strange(tune, place) else { continue }
                    var moments = right
                    moments[place] = wrong
                    if way == "legato", zip(moments, moments.dropFirst()).contains(where: { Set($1).subtracting($0).count < 2 }) || !isWrong(wrong, after: place > 0 ? right[place - 1] : nil, place) { continue }
                    let (taken, whole, count) = take(moments, way)
                    var given = PlayedAnswer(taken.moments.map { tune.written($0.keys) }, byChord: true)
                    if taken.moments.count == right.count { given.judge(taken.pairs, question.answer, tells: false) }
                    expect(!taken.isRight && taken.moments.indices.filter { !taken.moments[$0].isRight } == [place] && whole == count - 1, "\(name), \(moments): wrong at \(place), but \(taken.moments.map { ($0.keys.sorted(), $0.isRight) }), whole at \(whole as Any) of \(count)")
                    expect(given.mistakes == [.init(note: place, tick: place)] && !given.isIncomplete, "\(name): wrong at \(place), marked \(given.mistakes)")
                    // An octave higher its notes stand lower on the page than its keys.
                    let high = take(moments.map { $0.map { $0 + 12 } }, way).taken
                    var above = PlayedAnswer(high.moments.map { tune.written($0.keys) }, byChord: true)
                    if high.moments.count == right.count { above.judge(high.pairs, question.answer, tells: false) }
                    expect(above.mistakes == given.mistakes && !above.isIncomplete, "\(name), an octave higher: wrong at \(place), marked \(above.mistakes)")
                }
            }
        }
    } }
    print("tunes: \(tried), \(checks - before) checks")
}

/// One training with its page, as far as that takes part: keys go to the verdict while it is open.
@MainActor final class Rig {
    let subject: Subject, player: Player, statistics: Statistics, course: Course, folder: URL, trainer: any Asking
    var settings: Settings
    private var isBare = false
    /// In Ear one of two asks: single notes, or what is short besides them.
    var ear: Trainer? { (trainer as? EarTrainer).flatMap { $0.isNotes ? $0.notes : nil } }
    var chords: ChordTrainer? { trainer as? ChordTrainer }
    var asker: Asker? { trainer as? Asker ?? (trainer as? EarTrainer).flatMap { $0.isNotes ? nil : $0.short } }
    /// What has a beat is played from the page, and its verdict is asked there (check-verdict.swift); of bars of a piece most is enough (`together`).
    var isRow: Bool { (trainer as? EarTrainer)?.part == .rows || ear.map { $0.row.isPiece && $0.phase == .answering } == true }
    var verdict: OwnVerdict { trainer.verdict }

    init(_ subject: Subject, _ settings: Settings) {
        (self.subject, self.settings) = (subject, settings)
        (player, statistics, course, folder) = session(subject, settings)
        trainer = switch subject { case .notes, .byEar: EarTrainer(player, statistics, course); case .chords: ChordTrainer(player, statistics, course); default: Asker(player, statistics, course) }
        trainer.enter(); trainer.start(settings)
    }

    var isOpen: Bool { !isRow && (ear.map { $0.phase == .answering } ?? asker.map { $0.phase == .answering } ?? (chords!.chord != nil && chords!.answer.isEmpty)) }
    /// It is new, or its notes stand there: the verdict is asked for, and nothing is counted.
    var isShown: Bool { ear?.isNew ?? asker.map { $0.isNew || $0.isMet || $0.helps } ?? !chords!.help.isEmpty }
    /// The notes of the answer stand there.
    var isOpenBook: Bool { ear?.isNamed ?? asker.map { $0.isMet || ($0.helps || $0.isNamed) && $0.question?.tune == nil } ?? !chords!.help.isEmpty }
    var tune: Harmonising? { asker?.question?.tune }
    /// After a wrong answer to what is new its notes stand there, whatever is set.
    var isNew: Bool { ear?.isNew ?? asker?.isNew ?? (chords!.isNew || chords!.newWriting != nil) }
    var id: String { ear.map { "\($0.question)" } ?? asker.map { "\($0.question?.item ?? "-") \($0.question?.key.name ?? "-") \($0.question?.notes ?? [])" } ?? "\(chords!.chord?.id ?? "-") \(chords!.symbol)" }
    var given: PlayedAnswer? { ear.map(\.given) ?? asker.map(\.given) ?? chords!.given }
    /// All that could tell whether it was right: what the page shows, what is counted, what sounds.
    var told: String {
        // In one's own way `done` is only how many keys there were: `play` counts them.
        let page = ear.map { "\($0.phase) \($0.incorrect) \($0.isShifted) \($0.isApart) \($0.isNamed) \($0.tried)" } ?? asker.map { "\($0.phase) \($0.incorrect) \($0.isTurned) \(want == nil ? $0.done : 0) \($0.helps) \($0.isFound) \($0.tried)" } ?? "\(chords!.correct as Any) \(chords!.isTurned) \(chords!.answer.count) \(chords!.help.count)"
        let names = asker.flatMap { own in own.question?.tune.map { $0.places.indices.compactMap(own.name) } } ?? []
        return "\(page) \(names) \(trainer.score) \(answers(statistics, folder).count) \(player.performed.count + player.played.count) \(given?.moments.joined().contains { $0.isRight != nil || $0.place == nil } ?? false)"
    }
    var log: Int { answers(statistics, folder).count }

    /// Played in one's own way and judged as a whole (Recall.swift): there is no wrong note to point at, and only a rest ends it.
    var want: Recall.Want? { asker?.question?.want }
    /// The tune with what goes under it, in its time but fast; `by`: the tune so many keys off.
    func freely(_ want: Recall.Want, by off: Int = 0, left: Bool = true) -> [(keys: [Int], at: Double)] {
        var struck: [Int: [Int]] = [:]
        let lowest = want.line.map(\.key).min()!
        if left {
            for note in want.low { struck[note.at, default: []].append(note.key) }
            for chord in want.chords {
                var bass = 36 + chord.bass
                if bass >= lowest { bass -= 12 }
                let over: [Int] = chord.core.map { tone in bass + 1 + ((tone - bass - 1) % 12 + 12) % 12 }
                struck[chord.from, default: []] += [bass] + over.map { $0 < lowest ? $0 : $0 - 12 }
            }
        }
        for note in want.line { struck[note.at, default: []].append(note.key + off) }
        var time = 0.0, last: Int?
        // Keys within 0.06 s are one stroke of the hand.
        return struck.sorted { $0.key < $1.key }.map { at, keys in
            if let last { time += max(0.08, 0.0002 * Double(at - last)) }
            last = at
            return (Array(Set(keys)).sorted(), time)
        }
    }
    func isRight(_ all: [(keys: [Int], at: Double)], _ want: Recall.Want) -> Bool { Recall.listen(all.flatMap { own in own.keys.map { Recall.Stroke(key: $0, on: own.at, off: own.at) } }, to: want).isRight }

    var right: [[Int]] {
        if let want { return freely(want).map(\.keys) }
        return ear.map { $0.row.moments.map { $0.map(\.key) } } ?? asker.map { $0.question!.answer.map { $0.map(\.key) } } ?? [chords!.chord!.notes.map(\.key)]
    }
    /// One key wrong, or one chord for a tune, and which.
    var wrong: (moments: [[Int]], key: Int, place: Int) {
        // Another tune, or this one without its left hand.
        if let want {
            isBare.toggle()
            let bare = freely(want, left: false)
            return ((isBare && !isRight(bare, want) ? bare : freely(want, by: 6)).map(\.keys), 0, 0)
        }
        var all = right
        if let tune { let place = all.indices.sorted { abs($0 - all.count / 2) < abs($1 - all.count / 2) }.first { strange(tune, $0) != nil }!; all[place] = strange(tune, place)!; return (all, all[place][0], place) }
        let place = all.count / 2, last = all[place].count - 1
        let key = asker.map { strange($0.question!, place, all[place][last], not: all[place])! } ?? chords.map { own in (all[0].max()!...).first { own.chord!.written([$0]).isEmpty }! } ?? (all[place][last]...).first { !ear!.question.contains($0) }!
        all[place][last] = key
        return (all, key, place)
    }

    func key(_ note: Int, _ down: Bool) {
        if down, verdict.isOpen, verdict.key(note) { return }
        if down { statistics.notes.strike(note, 64) }
        trainer.key(note, down)
    }

    /// Plays, and says what gave something away before the verdict was asked for. `rests`: that is the end of it.
    func play(_ moments: [[Int]], rests: Bool = true) -> String? {
        var before: String?, leak: String?
        if let want {
            let all = [freely(want), freely(want, by: 6), freely(want, left: false)].first { $0.map(\.keys).starts(with: moments) }!, begun = now
            var count = 0
            for (keys, at) in all.prefix(moments.count) {
                wait(begun + at - now)
                keys.forEach { key($0, true) }; keys.forEach { key($0, false) }
                count += keys.count
                if before == nil { before = told }
                if told != before || asker!.done != count { leak = leak ?? "\(before!), \(count) keys, became \(told), \(asker!.done) keys, at \(keys)" }
            }
            if rests { wait(20) { verdict.isOpen } }
            if told != before { leak = leak ?? "\(before!) became \(told) at the end" }
            return leak
        }
        for moment in moments {
            for (key, isDown) in moment.map({ ($0, true) }) + moment.map({ ($0, false) }) {
                self.key(key, isDown)
                // The first key takes the last "Incorrect" away.
                if before == nil { before = told }
                if told != before { leak = leak ?? "\(before!) became \(told) at \(key) \(isDown)" }
            }
            // By ear what comes within a quarter of a second belongs together.
            if ear?.row.isLine == false { wait(0.3) }
        }
        if asker?.question?.hidesCount == true { wait(20) { verdict.isOpen } }
        if told != before { leak = leak ?? "\(before!) became \(told) at the end" }
        return leak
    }

    /// They are left here.
    func leaveRows(_ seconds: Double = 30) {
        while isRow, let own = trainer as? EarTrainer {
            own.isNotes ? own.notes.skip() : own.rows.skip()
            wait(seconds) { !isRow }
            guard !isRow else { return }
            wait(seconds) { isOpen && given == nil || Notices.shared.holds || isRow }
        }
    }

    /// Waits for a question. A message that holds the work is taken away: the page stops the training for it, and starts it again.
    func next(_ seconds: Double = 30) {
        wait(seconds) { isOpen && given == nil || Notices.shared.holds || isRow }
        leaveRows()
        guard Notices.shared.holds else { return }
        trainer.stop(); Notices.shared.dismiss(); trainer.start(settings)
        wait(seconds) { isOpen }
    }

    /// The page closes, and opens again.
    func leave() { verdict.drop(); trainer.stop() }
    /// The settings are changed while it runs.
    func change(_ change: (inout Settings) -> Void) { change(&settings); trainer.adopt(settings) }
}

/// Seconds until it went on by itself, and how many of the questions were new or stood there.
@MainActor var glances: [Double] = [], shownOnes = 0, overruled = 0

/// One question after the other, each way of answering and of judging in turn.
@MainActor func asking(_ name: String, _ rig: Rig, _ ways: [String], shows: Bool) {
    var odd: [String] = []
    for way in ways {
        func wrong(_ what: String) { odd.append("\(way), \(rig.id): \(what)") }
        rig.next()
        guard rig.isOpen else { wrong("no question"); break }
        // What is new, or stands there, counts for nothing.
        let isShown = rig.isShown, isOpenBook = rig.isOpenBook, isNew = rig.isNew, tally = OwnVerdict.tally(rig.subject).asked, more = isShown ? 0 : 1
        if isShown { shownOnes += 1 }
        let id = rig.id, score = rig.trainer.score, log = rig.log, isRight = way.hasPrefix("right"), (moments, key, place) = isRight ? (rig.right, 0, 0) : rig.wrong, sounds = rig.player.performed.count + rig.player.played.count
        let isFree = rig.want != nil, isTune = rig.asker?.question?.part != nil, item = rig.asker?.question?.item
        if way == "wrong, too few keys", let want = rig.want {
            // Three keys are a search, and after a few more nobody knows yet whether that was all of it: left there it counts nothing.
            let tune = rig.freely(want, left: false).map(\.keys), search = min(4, tune.count) - 1
            if let leak = rig.play(Array(tune.prefix(search)), rests: false) { wrong(leak) }
            wait(2.4)
            if rig.verdict.isOpen || !rig.isOpen || rig.asker?.done != 0 { wrong("\(search) keys are no search: \(rig.told)") }
            if tune.count > 8 { if let leak = rig.play(Array(tune.prefix(4))) { wrong(leak) }; if !rig.verdict.isOpen { wrong("no verdict after a rest") } }
            rig.leave(); rig.trainer.start(rig.settings); wait(30) { rig.isOpen }
            if rig.id != id || rig.trainer.score.answers != score.answers || rig.log != log { wrong("not the same question again, uncounted: \(rig.id)") }
            continue
        }
        if isFree, !rig.isRight(rig.freely(rig.want!), rig.want!) { wrong("as it is written it is not right"); break }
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
        // Nothing is to be marked.
        let isOne = isFree || moments.joined().count == 1
        if isOne != (rig.given == nil) { wrong("the notes on the page: \(rig.given?.moments.count ?? 0)") }
        func counted(_ when: String) {
            if rig.trainer.score.answers != score.answers + more || rig.trainer.score.right != score.right + (isRight ? more : 0) || rig.log != log + more { wrong("\(when): \(rig.trainer.score) after \(score), \(rig.log - log) in the log") }
        }
        // Where the two verdicts differ nothing counts before the player goes on.
        func open(_ when: String) { if !rig.verdict.differs || rig.trainer.score.answers != score.answers || rig.log != log { wrong("\(when): counted before the player has chosen") } }
        if way.contains("left") || way.contains("changed") {
            if way.contains("told") { rig.verdict.act(.right); isRight ? counted("told") : open("told") }
            if way.contains("left") { rig.leave(); counted("left"); rig.trainer.start(rig.settings) } else {
                // The size of the notes says nothing of the question: the verdict stays open.
                let stage = rig.verdict.stage, given = rig.given?.moments.count
                rig.change { $0.staffSize += 1 }
                if rig.verdict.stage != stage || rig.given?.moments.count != given { wrong("the verdict does not stay") }
                if way.contains("told") {
                    rig.verdict.act(.confirm); rig.next()
                    counted("gone on")
                    continue
                }
                if rig.trainer.score.answers != score.answers || rig.log != log { wrong("counted before the verdict") }
                // Without the player's own verdict the app's counts.
                rig.change { $0.verdictEverywhere = false }
                counted("switched off")
                if rig.verdict.isOpen || rig.given != nil { wrong("the verdict stays, though it is switched off") }
                rig.change { $0.verdictEverywhere = true }
            }
            if rig.verdict.isOpen || rig.given != nil { wrong("the verdict stays") }
            wait(30) { rig.isOpen }
            counted("after it")
            // Of a tune that was not found the lost phrase comes.
            if isFree, isTune, !isRight, rig.asker?.question?.item != item { wrong("another tune before it was right") }
            // A wrong one whose answer was not told comes once more, after a changed setting too, and is counted already.
            if !isRight, !isFree, !shows || isNew {
                if rig.id != id { wrong("another question before it was right") }
                if let leak = rig.play(rig.right) { wrong("once more: \(leak)") }
                rig.verdict.act(.right)
                if rig.verdict.judged?.isCorrect != true { wrong("once more: not right") }
                rig.verdict.act(.confirm)
                wait(5) { !rig.isOpen || rig.id != id }
                if rig.trainer.score.answers != score.answers + more { wrong("once more: counted twice") }
            }
            continue
        }
        let before = rig.told
        /// The same question, which is counted already: right this time.
        func onceMore() {
            wait(5) { rig.given == nil }
            if rig.id != id { wrong("another question before it was right") }
            let stands = rig.isOpenBook, tally = OwnVerdict.tally(rig.subject).asked
            if let leak = rig.play(rig.right) { wrong("again: \(leak)") }
            rig.verdict.act(.right)
            if rig.verdict.judged?.isCorrect != true { wrong("again: not right") }
            if OwnVerdict.tally(rig.subject).asked != tally + (stands ? 0 : 1) { wrong("again: \(OwnVerdict.tally(rig.subject)) verdicts after \(tally)\(stands ? ", though the notes stood there" : "")") }
            rig.verdict.act(.confirm)
            if rig.trainer.score.answers != score.answers + more { wrong("again: counted twice") }
        }
        // The player's own verdict.
        let said = now
        if way.contains("says right") { rig.verdict.act(.right) } else {
            rig.verdict.act(.left)
            if isOne != (rig.verdict.stage == .told) { wrong("what is to be marked") }
            if !isOne {
                // The same key once more goes on to its next note on the page.
                for _ in 0..<20 where !rig.verdict.marks.contains(where: { isRight || $0.tick == place }) { rig.key(isRight ? moments[0][0] : key, true); rig.key(isRight ? moments[0][0] : key, false) }
                if rig.verdict.marks.count != 1 { wrong("\(rig.verdict.marks.count) marks by the key") }
                if rig.told != before { wrong("\(before) became \(rig.told) while it is marked") }
                rig.verdict.act(.right)
            }
        }
        guard rig.verdict.stage == .told, let judged = rig.verdict.judged else { wrong("not told"); break }
        let saysRight = way.contains("says right"), agrees = isRight == saysRight, agreed = OwnVerdict.tally(rig.subject).agreed
        agrees ? counted("told") : open("told")
        if OwnVerdict.tally(rig.subject).asked != tally + (isOpenBook ? 0 : 1) { wrong("\(OwnVerdict.tally(rig.subject)) verdicts after \(tally)\(isOpenBook ? ", though the notes stood there" : "")") }
        // By ear the page never shows what was asked beside a wrong answer.
        let isTold = rig.tune == nil && rig.ear == nil && rig.asker.map(\.isAnswerShown) ?? !(rig.chords!.answer.isEmpty && rig.chords!.help.isEmpty)
        if judged.isCorrect != isRight || (isRight || isFree) != judged.mistakes.isEmpty { wrong("judged \(judged.isCorrect), \(judged.mistakes)") }
        if isFree != (rig.given == nil) { wrong("the notes on the page after the verdict: \(rig.given?.moments.count ?? 0)") }
        let own = rig.given ?? PlayedAnswer([]), behind = own.moments.joined().contains { $0.place == nil }
        if isFree { if rig.asker?.phase != .shown { wrong("it does not go on") } } else if let tune = rig.tune {
            let names = tune.places.indices.map { rig.asker!.name(at: $0) }
            if names.indices.filter({ names[$0] == nil }) != (isRight ? [] : [place]) || Set(own.moments.joined().filter { $0.isRight == false }.compactMap { $0.place?.tick }) != (isRight ? [] : [place]) { wrong("the chords: \(names), \(own)") }
        } else if !isRight, own.moments.joined().filter({ $0.isRight == false }).map(\.written.key) != [key] { wrong("the wrong notes: \(own)") }
        if !isFree, behind != (!isRight && isTold) { wrong("the right answer behind it: \(behind)") }
        if !isRight, !isOne, way.contains("says wrong"), rig.verdict.said?.contains("Found 1 of 1.") != true { wrong(rig.verdict.said ?? "nothing said") }
        let isHeard = rig.player.performed.count + rig.player.played.count > sounds
        // What is new sounds once more with its name, where it was found by ear.
        let should = rig.ear.map { $0.phase == .shown && (!isRight || (isNew ? !isOpenBook : rig.settings.repeatCorrect)) } ?? rig.asker.map { $0.phase == .shown && (!isRight || (isNew ? !isOpenBook && rig.subject != .theory : rig.settings[quiz: rig.subject].repeats)) } ?? (!rig.chords!.answer.isEmpty && (!isRight || rig.settings.chordRepeat))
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
                wait(30) { rig.isOpen || rig.isRow }
                rig.leaveRows()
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
        } else { rig.verdict.act(way.contains("mine") ? .left : .confirm) }
        if rig.verdict.isOpen { wrong("does not go on") }
        if way.contains("mine") {
            // It counts as the player says, and another question comes.
            if rig.trainer.score.answers != score.answers + more || rig.trainer.score.right != score.right + (saysRight ? more : 0) || rig.log != log + more { wrong("mine: \(rig.trainer.score) after \(score), \(rig.log - log) in the log") }
            if more == 1, answers(rig.statistics, rig.folder).last?.contains("\"right\":\(saysRight)") != true { wrong("mine: in the log \(answers(rig.statistics, rig.folder).last ?? "nothing")") }
            if OwnVerdict.tally(rig.subject).agreed != agreed + (isOpenBook ? 0 : 1) { wrong("mine: the player's verdict was not right") }
            if rig.verdict.said?.hasSuffix(" Yours counts.") != true { wrong("mine: \(rig.verdict.said ?? "nothing said")") }
            let half = rig.asker?.question?.goal.isEmpty == false
            rig.next()
            if rig.isShown, rig.id == id, saysRight, isNew, !half { wrong("mine: new once more") }
            overruled += 1
            continue
        }
        counted("gone on")
        if isOver { rig.next() } else {
            // The same question, until it is right.
            onceMore()
        }
        rig.next()
    }
    rig.leave()
    expect(odd.isEmpty, "\(name): \(odd.prefix(4).joined(separator: "\n    "))\(odd.count > 4 ? " and \(odd.count - 4) more" : "")")
}

/// The parts that are run.
let parts = ["taking", "tunes", "ends", "there", "together", "fewKeys", "automatic", "new", "notes", "chords"] + Quiz.Kind.allCases.filter { !$0.hasBeat && !$0.isShift }.map(\.rawValue)
let only = Set(CommandLine.arguments.dropFirst().flatMap { name -> [String] in
    let share = name.split(separator: "/").compactMap { Int($0) }
    return share.count == 2 ? stride(from: share[0] - 1, to: parts.count, by: share[1]).map { parts[$0] } : [name]
})
guard only.isSubset(of: parts) else { print("no such part: \(only.subtracting(parts).sorted()); there are \(parts)"); exit(1) }
@MainActor func runs(_ part: String) -> Bool { only.isEmpty || only.contains(part) }

let ways = ["right, says right", "wrong, says wrong", "right, says wrong", "wrong, says right", "wrong, too few keys", "right, left before the verdict", "wrong, left before the verdict", "right, changed before the verdict",
            "wrong, changed before the verdict", "right, says wrong, mine", "wrong, says right, mine", "wrong, told and left", "right, told and changed", "right, says right, message", "wrong, says wrong, message", "right, says right, by itself"]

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
        if runs("notes") { run("Ear, one note", .notes, settings, ways) }
        for kind in ["m", "7", "maj9", "5"] where runs("chords") && ChordType(rawValue: kind) != nil { settings.chords = [ChordType(rawValue: kind)!]; settings.byFrequency = false; run("Chord notation, \(kind)", .chords, settings, ways) }
        // Ear besides its single notes, Playing by ear, and Theory.
        settings.asksNotes = false
        for subject in [Subject.notes, .byEar, .theory] {
            for (kind, own) in Dictionary(grouping: settings[quiz: subject].all, by: { Quiz.kind($0)!.rawValue }).sorted(by: { $0.key < $1.key }) where runs(kind) && !Quiz.kind(own[0])!.hasBeat {
                for item in Set([own[0], own[own.count / 2], own.last!]).sorted() {
                    (settings[quiz: subject].chosen, settings[quiz: subject].kinds) = ([item], [Quiz.kind(item)!])
                    run("\(subject.rawValue) \(item)", subject, settings, item == own[0] ? ways : Array(ways.prefix(4)))
                }
            }
        }
        (settings.autoNotes, settings.autoChords, settings.autoByEar, settings.autoTheory) = (true, true, true, true)
        for subject in [Subject.notes, .byEar] { (settings[quiz: subject].limited, settings[quiz: subject].kinds) = (true, Set(settings[quiz: subject].all.compactMap(Quiz.kind)).filter { !$0.hasBeat }) }
        for isCheckUp in [true, false] where runs("automatic") {
            UserDefaults.standard.register(defaults: ["checkUp": isCheckUp])
            for subject in [Subject.notes, .chords, .byEar, .theory] { run("\(subject.rawValue), automatic\(isCheckUp ? ", check-up" : "")", subject, settings, ways + ways) }
        }
        // What is new comes first when the training begins: each way on the first question of all. In Theory it is brought in with its notes, or only met in a passage. In Playing by ear
        // nothing is brought in: a tune is built up from its first phrase.
        for (subject, place, kinds, brings) in [(Subject.notes, "notes", [Quiz.Kind](), true), (.notes, "besides notes", [.interval, .chord], true), (.theory, "", [], true), (.theory, "in a passage", [.made], false)] where runs("new") {
            var own = settings
            own.asksNotes = place == "notes"
            (own[quiz: subject].showNew, own[quiz: subject].limited, own[quiz: subject].kinds) = (brings, !kinds.isEmpty, kinds.isEmpty ? own[quiz: subject].kinds : Set(kinds))
            let before = shownOnes
            for way in ways { run("\(subject.rawValue) \(place), the first one", subject, own, [way]) }
            print("    \(subject.rawValue) \(place): \(shownOnes - before) of \(ways.count) were new")
        }
    }
    print("goes on by itself after \(glances.map { String(format: "%.2f", $0) }.sorted().first ?? "-") s and more, \(glances.count) times")
    print("counted as the player says: \(overruled)")
    expect(!only.isEmpty || overruled > 100, "only \(overruled) counted as the player says")
    expect(!only.isEmpty || shownOnes > 20, "only \(shownOnes) questions were new")
    print("trainings: \(count) answers, \(shownOnes) to what was new or stood there, \(checks) checks, \(Int(Date.now.timeIntervalSince(started))) s")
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
    // Whatever the lowest note is: over C♭ the seventh of D♭7 comes first, and it may be one that is not in the chord.
    let root = own.first { root in Set(own.map { ($0 - root + 120) % 12 }).isSuperset(of: [0, 4, 7, 10]) }!, three = own.filter { ($0 - root + 120) % 12 != 10 }
    three.forEach { chord.key($0, true) }; three.forEach { chord.key($0, false) }
    chord.verdict.act(.right)
    expect(chord.verdict.judged?.isCorrect == false && chord.verdict.judged?.mistakes == [] && chord.given?.isIncomplete == true, "chord: without its seventh, \(own) for \(chord.chords?.symbol ?? ""): \(chord.verdict.judged as Any), \(chord.given as Any)")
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
    // Its notes are played as they stand there: the verdict is asked for, and neither the chord nor the verdict counts.
    let answers = new.trainer.score.answers, verdicts = OwnVerdict.tally(.chords).asked, standing = new.right[0]
    standing.forEach { new.key($0, true) }; standing.forEach { new.key($0, false) }
    expect(new.verdict.stage == .asked, "chord: no verdict on the notes that stand there"); new.verdict.act(.right)
    expect(new.verdict.judged?.isCorrect == true && new.trainer.score.answers == answers && OwnVerdict.tally(.chords).asked == verdicts, "chord: the notes that stand there counted, \(new.trainer.score)")
    new.leave()
    UserDefaults.standard.register(defaults: ["checkUp": false])
}

/// Several notes at once, in one hand or in both, and bars of a piece: struck one after the other what sounds together is wrong, though each note is right, and of a piece most is enough.
@MainActor func together() {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    var settings = quick()
    (settings.verdictIn, settings.autoNotes, settings.asksNotes, settings.count, settings.showAnswer) = (["notes"], false, true, 1, true)
    let rig = Rig(.notes, settings), trainer = (rig.trainer as! EarTrainer).notes
    let rows = [("p:third:2", [[60, 64], [62, 65]]), ("m:chord:3", [[72], [60, 64, 67], [71]]), ("b:12:2", [[48, 64, 67], [50, 65, 69]]), ("r:1", [[48, 64], [67], [50, 65], [69], [52, 67]])]
    for (item, moments) in rows {
        let row = EarRow(moments.map { $0.map { Written(key: $0) } }, item: item)
        /// `marked`: the keys that are red once it is told.
        func answer(_ way: String, _ played: [[Int]], isRight: Bool, marked: [Int] = [], isApart: Bool = false, leaves: Bool = false) {
            let name = "\(item), \(way)"
            wait(10) { trainer.phase == .answering && trainer.row.item != item }
            trainer.run { try await trainer.ask((row: row, isCounted: false)) }
            wait(10) { trainer.phase == .answering && trainer.row.item == item }
            let before = rig.trainer.score, told = rig.told
            for moment in played {
                if isApart { for key in moment { rig.key(key, true); rig.key(key, false) } } else { moment.forEach { rig.key($0, true) }; moment.forEach { rig.key($0, false) } }
                wait(0.3)
            }
            if row.isPiece { wait(4) { rig.verdict.isOpen } }
            guard rig.verdict.stage == .asked else { return expect(false, "\(name): no verdict is asked for, \(rig.told)") }
            expect(rig.told == told, "\(name): \(told) became \(rig.told)")
            if leaves {
                rig.leave()
                return expect(rig.trainer.score.answers == before.answers, "\(name): hardly begun, and counted, \(rig.trainer.score)")
            }
            rig.verdict.act(.right)
            let red = rig.given?.moments.joined().filter { $0.isRight == false }.map(\.written.key)
            expect(rig.verdict.judged?.isCorrect == isRight && red == marked && trainer.isApart == isApart, "\(name): \(rig.verdict.judged as Any), red \(red as Any), apart \(trainer.isApart)")
            // Right with a red key: there is something to be read.
            if isRight, !marked.isEmpty { wait(OwnVerdict.glance + 0.5); expect(rig.verdict.isOpen, "\(name): goes on by itself") }
            rig.verdict.act(.confirm)
            expect(rig.trainer.score.answers == before.answers + 1 && rig.trainer.score.right == before.right + (isRight ? 1 : 0), "\(name): \(rig.trainer.score) after \(before)")
        }
        var wrong = moments
        let key = wrong[1].removeLast() + 1
        wrong[1].append(key)
        answer("right", moments, isRight: true)
        answer("one wrong key", wrong, isRight: row.isPiece, marked: [key])
        if row.isPiece {
            answer("two thirds of it", Array(moments.prefix(3)), isRight: false)
            answer("the beginning", Array(moments.prefix(2)), isRight: false, leaves: true)
        } else { answer("one after the other", moments, isRight: false, isApart: true) }
    }
    rig.leave()
}

/// On 25 keys only the tones of a row count: two notes at once are struck in either order, in the octave in which the keys lie, and nothing else moves with them.
@MainActor func fewKeys() {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    var settings = quick()
    (settings.verdictIn, settings.autoNotes, settings.count, settings.showAnswer, settings.keyCount, settings.mostKeys) = ([], false, 1, true, 25, 25)
    let rig = Rig(.notes, settings), trainer = (rig.trainer as! EarTrainer).notes
    for (item, moments) in [("p:octave:2", [[48, 60], [50, 62]]), ("p:third:2", [[60, 64], [62, 65]]), ("b:12:2", [[48, 64, 67], [50, 65, 69]])] {
        let row = EarRow(moments.map { $0.map { Written(key: $0) } }, item: item)
        for (by, turned, slip) in [(0, false, 0), (12, false, 0), (12, true, 0), (-12, true, 0), (24, true, 0), (12, true, 1)] {
            wait(10) { trainer.phase == .answering && trainer.row.item != item }
            trainer.run { try await trainer.ask((row: row, isCounted: false)) }
            wait(10) { trainer.phase == .answering && trainer.row.item == item }
            for (place, moment) in moments.enumerated() {
                let keys = (turned ? moment.reversed() : moment).map { $0 + by + (place == 1 ? slip : 0) }
                keys.forEach { rig.key($0, true) }; keys.forEach { rig.key($0, false) }
                wait(0.1)
            }
            expect(trainer.incorrect == (slip != 0), "\(item), \(by) half steps away\(turned ? ", the upper note first" : "")\(slip == 0 ? "" : ", two wrong keys"): \(trainer.played) for \(row.notes)")
            if slip != 0 { trainer.run { try await trainer.ask() } }
        }
    }
    rig.leave()
}

/// Something is asked whatever is chosen: a level of real pieces in a key that has none of it, and passages when all of them were there already.
@MainActor func there() {
    var settings = quick()
    (settings.autoByEar, settings.autoTheory) = (false, false)
    settings.byEar.tempo = 3000; settings.theory.tempo = 3000
    func asked(_ item: String, _ subject: Subject, _ keys: Set<MusicKey>, _ count: Int) {
        (settings[quiz: subject].chosen, settings[quiz: subject].kinds, settings[quiz: subject].keys) = ([item], [Quiz.kind(item)!], keys)
        let (player, statistics, course, _) = session(subject, settings), trainer = Asker(player, statistics, course)
        trainer.enter(); trainer.start(settings)
        for number in 0..<count {
            wait(10) { trainer.phase == .answering }
            guard trainer.phase == .answering, trainer.question?.item == item else { expect(false, "\(item) in \(keys.map(\.name)): question \(number + 1) does not come, \(trainer.phase)"); break }
            expect(true, "")
            if number < count - 1 { trainer.skip() }
        }
        trainer.stop()
    }
    for item in Quiz.items where Quiz.kind(item) == .hands { for key in MusicKey.major.union(MusicKey.minor).sorted(by: { $0.rawValue < $1.rawValue }) { asked(item, .byEar, [key], 1) } }
    for (_, own) in Dictionary(grouping: Quiz.theory.filter { ExampleBook.shared.count($0) > 0 }, by: { Quiz.kind($0)!.rawValue }).sorted(by: { $0.key < $1.key }) {
        let least = own.min { ExampleBook.shared.count($0) < ExampleBook.shared.count($1) }!
        asked(least, .theory, settings.theory.keys, 9)
    }
}

MainActor.assumeIsolated {
    if runs("taking") { taking() }
    if runs("tunes") { tunes() }
    if runs("ends") { ends() }
    if runs("there") { there() }
    if runs("together") { together() }
    if runs("fewKeys") { fewKeys() }
    if only.isEmpty || !only.isSubset(of: parts.prefix(6)) { trainings() }
}
print(failures == 0 ? "ALL PASSED, \(checks) checks" : "\(failures) of \(checks) FAILED")
exit(failures == 0 ? 0 : 1)
