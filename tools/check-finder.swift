// Finding mistakes as it is asked, with the real clock and made-up answers by pedals and keys: each counts once, the answer stands nowhere before, a pause keeps the question,
// the playing after it does not count, and a block ends between two questions; what is chosen by hand, a question that is left, an answer before the end, and one's own
// playing of earlier days, of pieces and of takes.
//   tools/session/build.sh OUT tools/check-finder.swift; HOMEDIR=(an empty folder) OUT, beside it what check-session.swift needs
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
nonisolated(unsafe) var failed = 0
func expect(_ name: String, _ ok: Bool, _ more: String = "") { if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name + (ok || more.isEmpty ? "" : ": " + more)) }
@MainActor func wait(_ seconds: Double, until isDone: () -> Bool = { false }) {
    let end = Date.now + seconds
    while Date.now < end, !isDone() { RunLoop.main.run(mode: .default, before: min(end, .now + 0.005)) }
}
@MainActor func press(_ finder: MistakeFinder, _ key: Int) { finder.key(key, true); finder.key(key, false) }

/// Answers by pedals and keys; `true` as soon as it is counted.
@MainActor func answer(_ finder: MistakeFinder, right: Bool = true, by way: String = "pedals") -> Bool {
    guard let question = finder.question else { return false }
    let before = finder.score.answers, step = question.step
    if step.isPair { if (question.wrong == 0) != right { wait(12) { finder.isHeard } } } else { wait(30) { finder.isHeard } }
    let version = step.isPair ? right ? question.wrong : 1 - question.wrong : question.mistakes.isEmpty ? 1 : 0
    if step != .own { if way == "pedals" { _ = finder.act(version == 0 ? .left : .right) } else { finder.choose(version) } }
    if step == .which || version == 1 && !step.isPair { return finder.score.answers == before + 1 }
    let marks = !right && !step.isPair ? Array(question.mistakes.dropLast()) : question.mistakes
    if !right, !step.isPair, marks.isEmpty {
        // One mistake, and said to be another one.
        finder.take(finder.kinds.first { $0 != question.mistakes[0].kind && $0.hasPlace }!); finder.tap(question.mistakes[0].places.first ?? .init(note: 0, tick: 0, staff: 0))
    }
    for mistake in marks {
        if finder.phase != .asking { break }
        if mistake.kind.hasPlace {
            let key = question.right.first { $0.note == mistake.note }!.key, places = question.places(key), place = places.firstIndex { $0.note == mistake.note }!
            if way == "pedals" { for _ in 0...place where finder.phase == .asking { press(finder, key) } } else { finder.tap(places[place]) }
            if step == .place { if finder.phase == .asking { _ = finder.act(.confirm) }; continue }
        }
        if way == "pedals" {
            for _ in 0...finder.kinds.firstIndex(of: mistake.kind)! { _ = finder.act(.right) }
            _ = finder.act(.confirm)
        } else { finder.take(mistake.kind) }
    }
    if !step.isPair { if way == "pedals" { _ = finder.act(.confirm) } else { finder.confirm() } }
    return finder.score.answers == before + 1
}

@MainActor func make(_ change: (inout Settings) -> Void) -> (finder: MistakeFinder, player: Player, statistics: Statistics, settings: Settings) {
    var settings = Settings()
    (settings.firstWait, settings.finding.spacing, settings.finding.fix, settings.finding.tempo) = (0.02, 0.05, 0.3, 160)
    change(&settings)
    let (reader, player, statistics, _) = session(.mistakes, settings), finder = MistakeFinder(player, statistics, reader.course)
    finder.enter(); finder.start(settings)
    return (finder, player, statistics, settings)
}

@MainActor func answers() {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    for step in Finding.Step.allCases where step != .own { for way in ["pedals", "touch"] {
        let (finder, player, statistics, _) = make { ($0.autoFinding, $0.finding.chosen) = (false, [step.rawValue]) }
        var odd: [String] = [], number = 0
        for right in [true, false, true] {
            wait(10) { finder.phase == .asking && finder.question != nil }
            number += 1
            guard let question = finder.question, finder.phase == .asking else { odd.append("no question \(number)"); break }
            if finder.isOpen || finder.isCorrect != nil || finder.wanted != nil { odd.append("the answer stands there before") }
            // By hand the middle pedal pauses while nothing is marked.
            if finder.act(.confirm) { odd.append("the middle pedal does something") }
            if !answer(finder, right: right, by: way) { odd.append("\(question.item) \(right): not counted, \(finder.marks)") }
            if finder.isCorrect != right { odd.append("\(question.item): \(finder.isCorrect.map(String.init) ?? "-") in place of \(right), \(question.mistakes.map(\.words)), \(finder.marks)") }
            let score = finder.score
            // Keys, pedals and buttons after the answer count for nothing.
            press(finder, 60); finder.choose(0); finder.confirm(); finder.take(.missed)
            if finder.score.answers != score.answers { odd.append("counted twice") }
            let last = question.id
            wait(12) { finder.phase == .asking && finder.question?.id != last }
        }
        let counted = statistics.allTime(.mistakes).values.reduce(0) { $0 + $1.count }
        expect("\(step.rawValue) by \(way): right, wrong and right, each counted once", odd.isEmpty && finder.score.answers == 3 && finder.score.right == 2 && counted == 3, "\(odd) \(finder.score) \(counted)")
        expect("  each version was heard", player.performed.count >= 3)
        finder.stop()
    } }
}

@MainActor func pauses() {
    let (finder, _, _, settings) = make { ($0.autoFinding, $0.finding.chosen) = (false, ["hands"]) }
    var odd: [String] = []
    for way in ["while it sounds", "after it", "with a mark", "after the answer"] {
        wait(10) { finder.phase == .asking && finder.question != nil }
        guard let question = finder.question else { odd.append("\(way): no question"); break }
        if way != "while it sounds" { wait(20) { finder.isHeard && finder.sounding == nil } }
        if way == "with a mark" { finder.choose(0); finder.take(.missed) }
        if way == "after the answer" { _ = answer(finder) }
        let score = finder.score.answers
        finder.stop(); wait(0.2); finder.start(settings)
        wait(10) { finder.phase == .asking && finder.question != nil }
        if (finder.question?.id == question.id) != (way != "after the answer") { odd.append("\(way): \(way == "after the answer" ? "the same" : "another") question") }
        if finder.version != nil || !finder.marks.isEmpty { odd.append("\(way): marks are left") }
        if way == "after the answer" ? finder.score.answers != score : !answer(finder) || finder.isCorrect != true { odd.append("\(way): counted \(finder.score.answers), \(finder.isCorrect as Any)") }
        wait(12) { finder.phase == .asking && finder.question?.id != question.id }
    }
    expect("a pause keeps the question, and none after its answer", odd.isEmpty, "\(odd)")
    // Said, taken back and said otherwise.
    if let question = finder.question {
        finder.choose(question.wrong == 0 ? 0 : 1); if question.wrong == 1 { wait(20) { finder.isHeard }; finder.choose(1) }
        finder.back(); let isBack = finder.version == nil && finder.phase == .asking
        expect("back, and the right answer after it", isBack && answer(finder) && finder.isCorrect == true)
    }
    finder.replay(); wait(0.1)
    expect("both sound once more, and nothing is counted", finder.sounding == 0)
    finder.stop()
}

/// After the answer: the beat as it is written, in its own time.
@MainActor func played() {
    let (finder, _, _, _) = make { ($0.autoFinding, $0.finding.chosen, $0.finding.fix, $0.finding.spacing) = (false, ["what"], 2, 0.1) }
    var tried = 0, odd: [String] = []
    while tried < 3 {
        wait(10) { finder.phase == .asking && finder.question != nil }
        guard let question = finder.question, answer(finder) else { odd.append("no answer"); break }
        guard let wanted = finder.wanted else { wait(12) { finder.question?.id != question.id && finder.phase == .asking }; continue }
        tried += 1
        let score = finder.score
        press(finder, wanted.min()! - 1); let isEarly = finder.isFixed
        // Slowly: while keys come the page waits.
        for key in wanted.sorted() { wait(1.2); press(finder, key) }
        if isEarly || !finder.isFixed || finder.question?.id != question.id { odd.append("\(wanted): \(isEarly), \(finder.isFixed)") }
        if finder.score.answers != score.answers || finder.score.right != score.right { odd.append("counted") }
        wait(12) { finder.question?.id != question.id && finder.phase == .asking }
        if finder.question?.id == question.id { odd.append("it does not go on") }
    }
    expect("the beat is played as it is written, slowly, and then it goes on by itself", odd.isEmpty, "\(odd)")
    finder.stop()
}

@MainActor func checkUp() {
    UserDefaults.standard.register(defaults: ["checkUp": true])
    var settings = Settings(); (settings.firstWait, settings.finding.spacing, settings.finding.fix, settings.finding.tempo) = (0.02, 0.05, 0, 160)
    let (reader, player, statistics, _) = session(.mistakes, settings), practice = Practice([.mistakes: reader.course], statistics, settings), finder = MistakeFinder(player, statistics, reader.course)
    practice.start(); practice.begin(started: true)
    expect("Automatic practice begins with its check-up", practice.block?.subject == .mistakes && practice.block?.kind == .checkUp)
    var isEnded = false, asked: [String] = [], odd: [String] = []
    finder.enter(); finder.isOver = { if practice.isOver() { isEnded = true }; return isEnded }
    finder.start(practice.settings)
    while !isEnded, asked.count < 25 {
        wait(15) { isEnded || finder.phase == .asking && finder.question != nil }
        guard !isEnded, let question = finder.question else { break }
        if finder.isNew { odd.append("\(question.item) comes with its answer") }
        if !question.step.isPair, question.mistakes.isEmpty { odd.append("\(question.item) without a mistake") }
        asked.append(question.item)
        // One that is not known: it is passed.
        if asked.count == 3 { finder.pass() } else if !answer(finder) { odd.append("\(question.item) not counted") }
        wait(15) { isEnded || finder.phase == .asking && finder.question?.id != question.id }
    }
    expect("the check-up of \(asked.count) questions ends by itself, with one passed", isEnded && odd.isEmpty && asked.count <= 20 && finder.question == nil && finder.phase == .stopped, "\(odd) \(asked)")
    expect("  what was right is taken as learned", reader.course.path.filter(reader.course.isFirm).count > 10 && !reader.course.awaitsPlacement)
    finder.stop(); practice.finish(share: 1)
    // The next block is one area; it ends when its time is over, between two questions.
    expect("the next block is an area of it", practice.block?.kind == .area && practice.stage == .card, "\(practice.block?.title ?? "-")")
    practice.begin(started: true); isEnded = false
    finder.enter(); finder.start(practice.settings)
    wait(10) { finder.question != nil && finder.phase == .asking }
    let part = practice.block?.part, item = finder.question?.item ?? ""
    expect("  only its questions come", part.map { item.hasPrefix($0 + ":") } == true, "\(part ?? "-") \(item)")
    finder.isOver = { isEnded = true; return true }
    if finder.isNew { wait(20) { isEnded } } else { _ = answer(finder); wait(15) { isEnded } }
    expect("  it ends after the answer, and nothing more is asked", isEnded && finder.question == nil && finder.phase == .stopped)
    finder.stop()
}

/// The first time with a kind of mistake: its answer stands there and nothing counts.
@MainActor func firsts() {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    let (finder, _, statistics, _) = make { $0.autoFinding = true }
    wait(10) { finder.question != nil && finder.phase == .asking }
    let item = finder.question?.item ?? "-", isNew = finder.isNew
    press(finder, 60); finder.choose(0)
    let isQuiet = finder.version == nil && finder.score.answers == 0
    wait(25) { finder.phase == .asking && !finder.isNew && finder.question != nil }
    expect("\(item) is shown once with its answer, then asked", isNew && isQuiet && !finder.isNew && finder.question != nil && statistics.allTime(.mistakes).isEmpty)
    expect("  and only of the first steps", finder.question?.step == .which)
    _ = answer(finder)
    expect("  the answer counts for the course", finder.course.path.contains { finder.course[$0].steps == 1 })
    finder.stop()
}

/// By hand: the kinds of mistakes, the level, the length and the keys that are chosen, and no others. Each question is left, which counts as a miss.
@MainActor func chosen() {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    func left(_ name: String, _ count: Int, _ change: (inout Finding) -> Void, fits: (Slipped) -> Bool) -> Set<String> {
        let (finder, _, statistics, settings) = make { $0.autoFinding = false; change(&$0.finding) }
        var odd: [String] = [], items: Set<String> = []
        for _ in 0..<count {
            wait(10) { finder.canPass }
            guard let question = finder.question, finder.canPass else { odd.append("no question"); break }
            items.insert(question.item)
            if !fits(question) { odd.append("\(question.item) \(question.title), \(question.piece.key.name), \(question.piece.ticks) ticks, \(question.mistakes.map(\.words))") }
            finder.pass()
            if finder.phase != .shown || finder.isCorrect != false || finder.canPass { odd.append("it was not left") }
            finder.stop(); finder.start(settings)
        }
        finder.stop()
        let counted = statistics.allTime(.mistakes).values.reduce((0.0, 0)) { ($0.0 + $1.points, $0.1 + $1.count) }
        expect("\(name): \(count) questions, each left and counted as a miss", odd.isEmpty && finder.score.answers == count && finder.score.right == 0 && counted == (0, count), "\(odd) \(finder.score) \(counted)")
        return items
    }
    let kinds = left("stops and loud notes, in two hands and in one version", 8, { ($0.chosen, $0.kinds) = (["hands", "alone"], ["stop", "loud"]) }) { question in question.mistakes.allSatisfy { question.item.hasSuffix($0.kind.rawValue) } }
    expect("  both kinds in both steps", kinds == ["hands:stop", "hands:loud", "alone:stop", "alone:loud"], "\(kinds)")
    let library = Library.shared, keys: Set = [MusicKey(rawValue: 9), MusicKey(rawValue: 20)]
    var heard: Set<MusicKey> = []
    _ = left("levels 5 to 6 in D major and G minor, three bars at most", 12, { ($0.chosen, $0.levelLow, $0.levelHigh, $0.bars, $0.keys) = (["hard"], 50, 60, 3, keys) }) { question in
        heard.insert(question.piece.key)
        let index = library.extracts.indices.first { library.id($0) == question.id }!
        return keys.contains(question.piece.key) && 5...6 ~= library.level(index, sharps: question.piece.key.sharps) && question.piece.ticks <= question.piece.upbeat + 3 * question.piece.bar
    }
    expect("  in both keys", heard == keys, "\(heard.map(\.name))")
    var none = Finding()
    none.keys = []
    expect("with no key nothing is chosen, but one's own playing has its own", none.isEmpty && { none.chosen = ["own"]; return !none.isEmpty }())

    // In the automatic mode, too, where no check-up is.
    let (finder, _, _, _) = make { ($0.autoFinding, $0.finding.showNew) = (true, false) }
    wait(10) { finder.canPass }
    let item = finder.question?.item ?? "", isFresh = !finder.course[item].shown, first = finder.question?.id
    finder.pass()
    expect("in the automatic mode a question can be left, and the course has it as a miss", isFresh && finder.course[item].shown && finder.course[item].steps == 0 && finder.score.answers == 1 && finder.isCorrect == false)
    wait(20) { finder.canPass && finder.question?.id != first }
    expect("  then the next one comes", finder.canPass && finder.question?.id != first)
    finder.stop()
}

/// Of one version: the answer comes while it sounds, and the music stops.
@MainActor func early() {
    for (step, way) in [("alone", 0), ("alone", 1), ("heart", 0), ("heart", 1)] {
        let (finder, player, _, _) = make { ($0.autoFinding, $0.finding.chosen) = (false, [step]) }
        wait(10) { finder.sounding == 0 }
        wait(0.3)
        let isSounding = finder.sounding == 0, stops = player.stops, sounded = player.performed.count
        _ = finder.act(way == 0 ? .left : .right)
        let isTaken = finder.version == way && finder.sounding == nil && player.stops > stops
        wait(1)
        expect("\(step), “\(way == 0 ? "Incorrect" : "Correct")” before the end: taken, and the music stops", isSounding && isTaken && (way == 0 ? finder.isMarking && player.performed.count == sounded : finder.phase == .shown && finder.score.answers == 1),
               "\(isSounding) \(isTaken) \(finder.phase) \(finder.score) \(player.performed.count - sounded)")
        finder.stop()
    }
}

/// One's own playing: a piece as the reader writes it down, and a take, today and on the day after.
@MainActor func own() {
    settle()
    let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!).appending(path: UUID().uuidString)
    var state: UInt64 = 7
    func next(_ most: Int) -> Int { state = state &* 6364136223846793005 &+ 1442695040888963407; return Int(state >> 33) % most }
    let high = ["C5", "D5", "E5", "F5", "G5", "A5", "B5"], low = ["C3", "D3", "E3", "F3", "G3", "A3"]
    let music = sheet([(0, (0..<16).map { _ in (0..<4).map { _ in high[next(7)] + ":4" }.joined(separator: " ") }.joined(separator: " | ")), (1, (0..<16).map { _ in low[next(6)] + ":1" }.joined(separator: " | "))], title: "Own piece")
    Pieces.shared.save(Work(id: "p1", sheet: music, source: .own))
    // Eight bars, the first four of them twice.
    var twice = music
    (twice.title, twice.bars) = ("Repeats", Array(music.bars[..<8]))
    twice.bars[3].closes = 2
    Pieces.shared.save(Work(id: "p2", sheet: twice, source: .own))
    /// What comes, the last one first: its title and its mistakes, each with its quarter note.
    func found(_ playing: OwnPlaying, _ change: (inout Finding) -> Void) -> [String] {
        var own = Finding(), seen: Set<String> = [], out: [String] = []
        change(&own)
        while let take = playing.next(own, besides: seen) { seen.insert(take.name); out.append(Slipped.own(take).map { "\($0.title): " + $0.mistakes.map { "\($0.kind.rawValue) \($0.tick / 480)" }.joined(separator: ", ") } ?? "\(take.name) cannot be asked") }
        return out
    }
    func playing(_ folder: URL, later: Int = 0) -> OwnPlaying {
        let own = OwnPlaying(folder), day = Statistics.name(Calendar.current.date(byAdding: .day, value: later, to: .practice)!)
        own.today = { day }
        return own
    }
    /// Bars 5 to 12, a note left out in bar 6 and another key in bar 10; or all bars with the repeat, a note left out in bar 2 the second time. Each key is a little late.
    func play(_ sharps: Int?, isFree: Bool = false, repeats: Bool = false) -> URL {
        let folder = home.appending(path: UUID().uuidString), (reader, _, statistics, hand) = session(.passages, Settings(), in: folder)
        hand.change = { _, tick, key, hit in
            var hit = hit
            (hit.on, hit.off) = (hit.on + 0.01, hit.off + 0.01)
            if tick == (repeats ? 5 : 1) * 1920 + 480, key > 67 { return [] }
            if tick == 5 * 1920 + 960, key > 67, !repeats { hit.key -= 1 }
            return [hit]
        }
        reader.start(Settings(), waiting: false, part: repeats ? .init(id: "p2", bars: 0..<8, tempo: 100, asPrinted: true) : .init(id: "p1", bars: 4..<12, tempo: 100, sharps: sharps, isFree: isFree))
        // There no note is left out, and one key too many comes.
        if isFree { hand.go(Clock.now + 6); reader.key(100, true, Clock.now); reader.key(100, false, Clock.now) }
        hand.go(Clock.now + 90) { reader.phase == .stopped }
        reader.stop(); statistics.notes.flush()
        return folder.appending(path: "notes")
    }
    let folder = play(nil), both = ["Own piece, bars 9 to 12: wrong 6", "Own piece, bars 5 to 8: missed 5"]
    expect("a piece does not come of itself", found(playing(folder)) { _ in }.isEmpty)
    let pieces = found(playing(folder)) { $0.sources = ["pieces"] }
    expect("where it is chosen it comes four bars at a time, with what was wrong there", pieces == both, "\(pieces)")
    let moved = found(playing(play(2))) { $0.sources = ["pieces"] }
    expect("  in another key, too", moved == both, "\(moved)")
    let again = found(playing(play(nil, repeats: true))) { $0.sources = ["pieces"] }
    expect("  with its repeats, too: the last time counts", again == ["Repeats, bars 1 to 4: missed 5"], "\(again)")
    let free = play(nil, isFree: true), line = (try? String(contentsOf: free.appending(path: Statistics.name(.practice) + ".jsonl"), encoding: .utf8)) ?? ""
    expect("  not in free tempo", line.contains("\"wrong\":[[") && found(playing(free)) { $0.sources = ["pieces"] }.isEmpty, line)
    let days = (1...3).map { count in found(playing(folder, later: 1)) { ($0.sources, $0.days) = (["pieces"], count) }.count }
    expect("on the day after it comes only if two days are chosen", days == [0, 2, 2], "\(days)")

    // A take at about 100, with a ritardando, a note left out in bar 3 and one too many in bar 7; bars 9 to 12 with a stop; the last ones right.
    Takes.shared = Takes(home.appending(path: "performing"))
    OwnPlaying.performed = OwnTakes.of
    let notes = Ground(music).notes
    func time(_ at: Double) -> Double { 0.6 * at + (at > 12 ? 0.02 * (at - 12) : 0) + (at >= 40 ? 2.5 : 0) }
    var strokes = notes.filter { !($0.on == 9 && $0.key > 67) }.map { Stroke(key: $0.key, on: time($0.on), off: time($0.off) - 0.02, velocity: 60) }
    strokes.append(Stroke(key: 95, on: time(25) + 0.01, off: time(26), velocity: 60))
    Takes.shared.add(.init(day: Takes.shared.today(), work: "p1", title: "Own piece", verdict: Outcome(), line: "", more: "", isRight: true), strokes.sorted { $0.on < $1.on }, pedal: [])
    let takes = found(playing(home)) { $0.sources = ["takes"] }
    expect("a take comes four bars at a time, without the bars in which it stopped", takes == ["Own piece, bars 5 to 8: extra 9", "Own piece, bars 1 to 4: missed 9"], "\(takes)")
    expect("  and all three together, the last one first", found(playing(folder)) { $0.sources = Set(Finding.Source.allCases.map(\.rawValue)) } == takes + both)

    // As it is asked.
    OwnPlaying.shared = playing(folder)
    let (finder, _, _, _) = make { ($0.autoFinding, $0.finding.chosen, $0.finding.sources) = (false, ["own"], ["pieces"]) }
    var odd: [String] = []
    for title in ["Own piece, bars 9 to 12", "Own piece, bars 5 to 8"] {
        wait(10) { finder.canPass }
        if finder.question?.title != title || !finder.isMarking { odd.append(finder.question?.title ?? "-") }
        if !answer(finder) || finder.isCorrect != true { odd.append("\(title): \(finder.isCorrect as Any), \(finder.marks)") }
        let last = finder.question?.id
        wait(15) { finder.isWithout || finder.phase == .asking && finder.question?.id != last }
    }
    expect("both are asked and found, and then nothing is left", odd.isEmpty && finder.isWithout && finder.score.right == 2, "\(odd) \(finder.score)")
    finder.stop()
}

/// With nothing of today there is nothing to ask.
@MainActor func without() {
    OwnPlaying.shared = OwnPlaying(URL(fileURLWithPath: "/nowhere"))
    let (finder, _, _, _) = make { ($0.autoFinding, $0.finding.chosen) = (false, ["own"]) }
    wait(5) { finder.isWithout }
    expect("one's own playing, and nothing was played today: it says so", finder.isWithout && finder.question == nil && finder.phase == .stopped)
    finder.stop()
}

MainActor.assumeIsolated {
    RunLoop.main.add(Port(), forMode: .default)
    Notices.shared.settings = Settings()
    chosen(); early(); own(); firsts(); answers(); pauses(); played(); checkUp(); without()
}
print(failed == 0 ? "all ok" : "\(failed) BAD"); exit(failed == 0 ? 0 : 1)
