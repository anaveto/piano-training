// Finding mistakes as it is asked, with the real clock and made-up answers by pedals and keys: each counts once, the answer stands nowhere before, a pause keeps the question,
// the playing after it does not count, and a block ends between two questions.
//   tools/session/build.sh OUT tools/check-finder.swift; HOMEDIR=(an empty folder) OUT, beside it what check-session.swift needs
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
nonisolated(unsafe) var failed = 0
func expect(_ name: String, _ ok: Bool, _ more: String = "") { if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name + (ok || more.isEmpty ? "" : ": " + more)) }
@MainActor func wait(_ seconds: Double, until isDone: () -> Bool = { false }) {
    let end = Date.now + seconds
    while Date.now < end, !isDone() { RunLoop.main.run(mode: .default, before: min(end, .now + 0.005)) }
}
@MainActor func press(_ finder: Finder, _ key: Int) { finder.key(key, true); finder.key(key, false) }

/// Answers by pedals and keys; `true` as soon as it is counted.
@MainActor func answer(_ finder: Finder, right: Bool = true, by way: String = "pedals") -> Bool {
    guard let question = finder.question else { return false }
    let before = finder.score.answers, step = question.step
    if step.isPair { if question.wrong == 0 != right { wait(12) { finder.isHeard } } } else { wait(30) { finder.isHeard } }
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

@MainActor func make(_ change: (inout Settings) -> Void) -> (finder: Finder, player: Player, statistics: Statistics, settings: Settings) {
    var settings = Settings()
    (settings.firstWait, settings.finding.spacing, settings.finding.fix, settings.finding.tempo) = (0.02, 0.05, 0.3, 160)
    change(&settings)
    let (reader, player, statistics, _) = session(.mistakes, settings), finder = Finder(player, statistics, reader.course)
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
    let (reader, player, statistics, _) = session(.mistakes, settings), practice = Practice([.mistakes: reader.course], statistics, settings), finder = Finder(player, statistics, reader.course)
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
    firsts(); answers(); pauses(); played(); checkUp(); without()
}
print(failed == 0 ? "all ok" : "\(failed) BAD"); exit(failed == 0 ? 0 : 1)
