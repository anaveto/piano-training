// Fingering: its passages, invented players who tell their fingers, hands of three sizes, the comparison of two ways, the course from the first stage on, its check-up, and what an older version saved.
//   tools/session/build.sh OUT tools/check-fingering.swift -O     with the keys of tools/player.swift; HOMEDIR=(an empty folder) OUT FOLDER [look], an empty one, beside it the .scores files, Real.fingers, Fingers-v1.bin
import Foundation

UserDefaults.standard.register(defaults: ["checkUp": false])
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func expect(_ name: String, _ isRight: Bool, _ more: String = "") { print(isRight ? "ok  " : "BAD ", name, more); if !isRight { bad += 1 } }
func share(_ part: Int, _ all: Int) -> String { "\(part) of \(all)" }

/// Presses the keys that say these fingers, C D E F G in this octave.
func type(_ fingers: [[Int]], _ hand: Int, into telling: inout Fingering.Telling) {
    for own in fingers { for finger in own { telling.press(48 + [0, 2, 4, 5, 7][hand == 0 ? finger - 1 : 5 - finger]) } }
}
/// Told as the player would, all hands of a passage.
func told(_ line: Fingering.Line, _ fingers: Fingering.Numbers) -> Fingering.Numbers {
    var out: Fingering.Numbers = [[], []]
    for hand in line.hands {
        var telling = Fingering.Telling(line.moments[hand], hand)
        type(fingers[hand], hand, into: &telling)
        out[hand] = telling.fingers
    }
    return out
}
/// Printed ones, and where none is printed those of the app; nothing where one finger would have to take two keys.
func full(_ line: Fingering.Line, _ own: Fingering.Numbers) -> Fingering.Numbers? {
    let out = zip(line.printed, own).map { zip($0, $1).map { zip($0, $1).map { $0 > 0 ? $0 : $1 } } }
    return out.joined().allSatisfy { Set($0).count == $0.count } ? out : nil
}

@MainActor func go() async {
    let root = URL(fileURLWithPath: CommandLine.arguments[1]), isLook = CommandLine.arguments.count > 2
    var random = SystemRandomNumberGenerator()
    Later.begin()
    Settings().save()
    let own = Fingering()

    // MARK: The passages
    expect("\(Fingering.stagesThere.count) stages have passages", Fingering.stagesThere == Fingering.Stage.allCases)
    var lines: [Fingering.Stage: [Fingering.Line]] = [:], rows = 0, unread = 0, unfit = 0, badly = 0, printed = 0
    for stage in Fingering.stagesThere {
        let all = Fingering.book.all(stage.rawValue)
        for row in all {
            rows += 1
            guard let line = Fingering.line(row, stage, nil) else { unread += 1; continue }
            if !line.isFit { unfit += 1 }
            if !row.printed.isEmpty { printed += 1; if !line.printed.joined().joined().contains(where: { $0 > 0 }) { badly += 1 } }
            lines[stage, default: []].append(line)
        }
        print("     \(stage.rawValue): \(all.count) passages, level \(all.first?.level ?? 0) to \(all.last?.level ?? 0), \(all.filter { !$0.printed.isEmpty }.count) with printed fingers, tempo \(lines[stage]!.map(own.tempo).sorted()[lines[stage]!.count / 2])")
    }
    expect("each of \(rows) passages is read, and fingers can be told for it", unread == 0 && unfit == 0, "\(unread) not read, \(unfit) unfit")
    expect("the printed fingers of \(printed) lie on their notes", badly == 0, "\(badly) do not")
    let singers = Fingering.stagesThere.flatMap { Fingering.book.all($0.rawValue) }.filter { ["Hymns", "Four parts"].contains(Library.shared.work($0.extract).style) }
    expect("none is written for singers", singers.isEmpty)
    let all = lines.values.joined().shuffled(using: &random), some = Array(all.prefix(600))
    var times: [Double] = []
    let ways = some.map { line -> Fingering.Numbers in let start = ProcessInfo.processInfo.systemUptime; defer { times.append(ProcessInfo.processInfo.systemUptime - start) }; return own.solve(line) }
    times.sort()
    print("     solved in \(Int(times[times.count / 2] * 1_000_000)) µs, the slowest of \(times.count) in \(Int(times.last! * 1000)) ms")
    expect("a finger for each key, no finger twice at once", zip(some, ways).allSatisfy { line, way in line.hands.allSatisfy { hand in zip(line.moments[hand], way[hand]).allSatisfy { $0.keys.count == $1.count && Set($1).count == $1.count && $1.allSatisfy { (1...5).contains($0) } } } })

    // MARK: Who tells them
    let prints = all.compactMap { line in line.printed.joined().joined().filter { $0 > 0 }.count > 2 ? full(line, own.solve(line)).map { (line, $0) } : nil }
    var right = 0
    for (line, fingers) in prints { let mine = told(line, fingers), answer = own.answer(line, mine); if mine == fingers.enumerated().map({ line.hands.contains($0.offset) ? $0.element : [] }) || mine == fingers, answer.kind == .pianists, answer.other == nil { right += 1 } }
    expect("who types the printed fingers does it as pianists do: \(share(right, prints.count))", right == prints.count)
    let bare = zip(some, ways).filter { $0.0.printed.joined().joined().filter { $0 > 0 }.count <= 2 }
    right = bare.filter { line, way in own.answer(line, told(line, way)).kind == .same }.count
    expect("who types what the app would take is told so: \(share(right, bare.count))", right == bare.count)
    let others = bare.compactMap { line, way -> (Fingering.Line, Fingering.Numbers)? in let loose = own.solve(line, isLoose: true); return loose == way ? nil : (line, loose) }
    right = others.filter { line, way in let answer = own.answer(line, told(line, way)); return answer.kind == .other && answer.other != nil && answer.text.count > 40 }.count
    expect("another sensible way: both stand there, with a reason: \(share(right, others.count))", right == others.count)
    // One wrong finger, tapped and told again.
    right = 0
    for (line, way) in bare {
        let hand = line.hands[0], place = Int.random(in: 0..<way[hand].count), mine = way[hand]
        var slip = mine, telling = Fingering.Telling(line.moments[hand], hand)
        slip[place] = Array(Set(1...5).subtracting(mine[place])).sorted().prefix(mine[place].count).map { $0 }
        if slip[place].count < mine[place].count { slip[place] = Array(Set(1...5).shuffled().prefix(mine[place].count)).sorted { hand == 0 ? $0 < $1 : $0 > $1 } }
        type(slip, hand, into: &telling)
        let wasWrong = telling.fingers != mine
        telling.mend(place)
        type([mine[place]], hand, into: &telling)
        if wasWrong || slip == mine, telling.isDone, telling.fingers == mine { right += 1 }
    }
    expect("a slip is corrected by a tap on the note: \(share(right, bare.count))", right == bare.count)

    // MARK: How fast it has to go
    // Three players by their scales, chords and pieces, one of whom nothing is known, and the player of whom only Fingering knows something.
    let players: [(name: String, speed: Fingering.Speed)] = [("who begins", .init(first: 120)), ("slow", .init(patterns: ["major:run": 74, "minor:run": 70, "major:solid": 20, "major:octaves": 27])), ("middle", .init(patterns: ["major:run": 200, "major:solid": 70], passages: [170, 190, 180])),
                                                               ("fast", .init(patterns: ["major:run": 480, "major:solid": 190], passages: [420])), ("known by five passages only", .init(found: [90, 100, 110, 80, 100]))]
    var before = 0.0, unlike = 0
    for (name, speed) in players {
        var hand = own
        hand.speed = speed
        let goals = all.map { (Double(hand.tempo($0)), $0) }, notes = goals.map { $0 * $1.density }.sorted()
        // Rounded, at least one more than the slowest tempo there is, and never faster than the settings say.
        unlike += goals.filter { goal, line in goal != max(Double(Climb.slowest + 1), min(Double(own.most), (speed.notes(line.stage) * Double(own.share) / 100 / max(0.5, line.density)).rounded())) }.count
        print("     \(name): scales go at \(Int(speed.notes(.five))) notes a minute, chords at \(Int(speed.notes(.chords))), octaves at \(Int(speed.notes(.octaves))); a passage is done at \(Int(notes[notes.count / 10])), \(Int(notes[notes.count / 2])), \(Int(notes[notes.count * 9 / 10])) notes a minute (10, 50, 90 of 100), \(Int(goals.map(\.0).sorted()[goals.count / 2])) quarter notes")
        if ["slow", "middle", "fast"].contains(name) { if speed.notes(.five) <= before { unlike += 1 }; before = speed.notes(.five) }
    }
    expect("the goal of \(all.count) passages is \(own.share) % of what \(players.count) players play by now", unlike == 0, "\(unlike) are not")
    var fingersOf = own; fingersOf.speed = players[3].speed
    expect("the app's own fingers do not change with the player's speed", some.prefix(150).allSatisfy { fingersOf.solve($0) == own.solve($0) })
    // As the course finds it: the levels of Scales and exercises in its file, a passage of a piece with some turns, and what was found here.
    let place = root.appending(path: "speed"), scales = Course(.technique, Settings(), place)
    scales.today = { 100 }
    _ = scales.next(); scales.flush()
    var file = (try? JSONSerialization.jsonObject(with: Data(contentsOf: place.appending(path: "technique.json")))) as? [String: Any] ?? [:]
    file["levels"] = ["major:run": 150.0, "major:solid": 40.0]
    try? JSONSerialization.data(withJSONObject: file).write(to: place.appending(path: "technique.json"))
    let read = Course(.fingers, Settings(), place).fastness()
    expect("the course reads how fast the scales go", read.patterns == ["major:run": 150, "major:solid": 40] && read.passages.isEmpty, "\(read)")

    // A record of the app, where one is given: only looked at.
    if let record = ProcessInfo.processInfo.environment["RECORD"] {
        var hand = own
        hand.speed = Course(.fingers, Settings(), URL(fileURLWithPath: record)).fastness()
        print("     the record that was given: \(Fingering.stagesThere.map { "\($0.rawValue) \(Int(hand.speed.notes($0) * Double(hand.share) / 100))" }.joined(separator: ", ")) notes a minute; quarter notes in the middle", Int(all.map { Double(hand.tempo($0)) }.sorted()[all.count / 2]))
    }

    // MARK: Which hand takes it
    let pairs = all.filter { $0.hands.count == 2 && $0.hand == nil }
    var moves = 0, refused = 0, faults: [String: Int] = [:], tens = 0
    func fault(_ name: String) { faults[name, default: 0] += 1 }
    func notes(_ line: Fingering.Line) -> [[Int]] { line.moments.joined().flatMap { moment in moment.keys.map { [moment.tick, $0] } }.sorted { ($0[0], $0[1]) < ($1[0], $1[1]) } }
    for line in pairs.prefix(400) {
        let hand = Int.random(in: 0...1), moment = Int.random(in: 0..<line.moments[hand].count), key = line.moments[hand][moment].keys.randomElement()!, tick = line.moments[hand][moment].tick
        let there = line.moments[1 - hand].first { $0.tick == tick }?.keys ?? []
        guard let next = line.moving(hand, moment, key) else { refused += 1; if there.count < 5, !there.contains(key) { fault("refused without a reason") }; continue }
        moves += 1
        if there.count > 4 { tens += 1 }
        if notes(next) != notes(line) { fault("other notes") }
        guard let new = next.moments[1 - hand].firstIndex(where: { $0.tick == tick }), next.moments[1 - hand][new].keys.contains(key), next.moments[hand].first(where: { $0.tick == tick })?.keys.contains(key) != true else { fault("in the wrong hand"); continue }
        if next.moving(1 - hand, new, key)?.moments != line.moments { fault("not taken back") }
        let way = own.solve(next)
        if !next.hands.allSatisfy({ hand in zip(next.moments[hand], way[hand]).allSatisfy { $0.keys.count == $1.count && Set($1).count == $1.count } }) || told(next, way) != way.enumerated().map({ next.hands.contains($0.offset) ? $0.element : [] }) { fault("no finger for each key") }
        // It is kept, read again, and judged by the hand that takes it.
        guard let piece = try? Plate(line.sheet).engraving.piece else { fault("not engraved"); continue }
        let settings = Settings(), shared = piece.divided(next.moved)
        func play(_ wrong: Bool) -> Passage {
            let passage = Passage(shared, settings, tempo: 60, extract: ("x", "Fingering", 1), strict: settings.strict)
            passage.schedule(start: 10, tick: passage.pace)
            var isDone = false
            let presses = score(passage).map { press -> Press in
                guard wrong, !isDone, press.key == key, abs(press.on - (10 + Double(tick) / 480)) < 0.001 else { return press }
                isDone = true
                return Press(key: shared.notes.contains { $0.key == key + 1 && $0.start == tick } ? key - 1 : key + 1, on: press.on, off: press.off)
            }
            perform(passage, presses); passage.score(at: passage.end + 1); passage.judge()
            return passage
        }
        if !play(false).isClean { fault("not clean when all is right") }
        let slip = play(true)
        if slip.isClean || !slip.faulty.contains(where: { $0.tick == tick && $0.staff == 1 - hand }) { fault("a wrong key counts for the other hand") }
    }
    expect("a tap gives a note to the other hand: \(moves) of \(moves + refused), \(refused) stay because it would have more than five keys or one twice; told, judged and taken back by the new division", faults.isEmpty && tens == 0 && moves > 50, "\(faults)")
    // A found one keeps it.
    Fingering.Shelf.shared = .init(isKept: false)
    var keeps = 0, asked = 0
    for line in pairs.shuffled().prefix(60) where !line.source.hasPrefix("own/") {
        guard let next = line.hands.lazy.compactMap({ line.moving($0, 0, line.moments[$0][0].keys[0]) }).first else { continue }
        asked += 1
        Fingering.Shelf.shared["\(line.stage.rawValue):1"] = .init(source: line.source, from: line.from, bars: line.sheet.bars.count, hand: nil, fingers: own.solve(next), tempo: 60, day: 1, moved: next.moved)
        if let again = own.line(line.stage, 1, item: "\(line.stage.rawValue):1"), again.moved == next.moved, again.moments == next.moments { keeps += 1 }
    }
    Fingering.Shelf.shared = .init(isKept: false)
    expect("a passage that was found comes again with its notes in the same hands: \(share(keeps, asked))", keeps == asked && asked > 10)

    // MARK: Fingers that nobody chose
    // Sensible ones: printed, the app's, those without stretching. Careless ones: any finger, always the same one, up and down the hand whatever the notes do.
    var sensible: [Double] = prints.prefix(400).map { own.doubt($0.0, $0.1) }, careless: [Double] = []
    sensible += others.prefix(200).map { own.doubt($0.0, $0.1) }
    for line in some.prefix(400) {
        let kind = Int.random(in: 0..<3)
        var step = 0
        let way = line.moments.enumerated().map { hand, moments in moments.map { moment -> [Int] in
            step += 1
            if moment.keys.count > 1 { return Array((1...5).shuffled().prefix(moment.keys.count)).sorted { hand == 0 ? $0 < $1 : $0 > $1 } }
            return [kind == 0 ? Int.random(in: 1...5) : kind == 1 ? 2 : [1, 2, 3, 4, 5, 4, 3, 2][step % 8]]
        } }
        careless.append(own.doubt(line, way))
    }
    for border in [0.5, 0.75, 1.0, 1.25, 1.5, 2, 2.5, 3] { print("     border \(border): \(share(sensible.filter { $0 > border }.count, sensible.count)) sensible ones called careless, \(share(careless.filter { $0 > border }.count, careless.count)) careless ones found") }
    let wrongly = sensible.filter { $0 > Fingering.careless }.count, found = careless.filter { $0 > Fingering.careless }.count
    expect("in a check-up at most 5 of 100 sensible ones count half, and most careless ones do", 100 * wrongly <= 5 * sensible.count && 2 * found > careless.count, "\(share(wrongly, sensible.count)), \(share(found, careless.count))")

    // MARK: Three hands
    for (name, held) in [("small, an octave is too wide", 6.0), ("middle, an octave", 7.0), ("large, a tenth", 9.0)] {
        var hand = own, asked = 0, wide = 0, again = 0, wrong = 0, needless = 0
        for line in all {
            let needs = line.hands.contains { hand in line.moments[hand].contains { Fingering.span($0.keys) > 6.9 } }
            var count = 0
            while let next = hand.asks(line), count < 9 {
                count += 1
                hand.measured(next.hand, [next.low, next.high], isHeld: Fingering.span([next.low, next.high]) <= held + 0.01)
            }
            if count > 0 { asked += 1; if !needs { needless += 1 } }
            if hand.asks(line) != nil { again += 1 }
            let isWide = line.hands.contains { hand in line.moments[hand].contains { Fingering.span($0.keys) > held + 0.01 } }
            if isWide { wide += 1 }
            if (hand.answer(line, told(line, hand.solve(line))).kind == .wide) != isWide { wrong += 1 }
        }
        expect("a hand \(name): asked at \(asked) of \(all.count) passages, never where no passage needs it, never twice; \(wide) too wide, all said so", needless == 0 && again == 0 && wrong == 0, "\(needless) \(again) \(wrong); reach \(hand.reached(0))")
    }

    // MARK: Both ways at speed
    for (name, mine, other) in [("no difference", 0.7, 0.7), ("no difference, both hard", 0.4, 0.4), ("the other one is much better", 0.25, 0.9), ("the other one is better", 0.5, 0.9), ("the own one is much better", 0.9, 0.25)] {
        var wins = [0, 0, 0], count = 0
        for _ in 0..<4000 {
            var trial = Fingering.Trial([60, 80, 120], ahead: own.ahead)
            while let next = trial.next { let isClean = Double.random(in: 0..<1) < (next.way == 0 ? mine : other); trial.count(isClean, isClean ? 1 : 0.8); count += 1 }
            wins[trial.winner.map { $0 } ?? 2] += 1
        }
        let said = "own \(wins[0] / 40) %, other \(wins[1] / 40) %, no difference \(wins[2] / 40) %, \(count / 4000) rounds"
        if mine == other { expect("\(name): the own way stays", wins[1] < 4000 / 4, said) } else if mine < other { print("     \(name): \(said)") } else { expect("\(name): it stays", wins[1] < 40, said) }
    }

    // MARK: The engine itself, at a clock that runs by itself
    var day = 100
    (Speeds.shared, Fingering.Shelf.shared) = (Speeds(isKept: false), Fingering.Shelf(isKept: false))
    Speeds.shared.today = { day }
    var number = 0
    func course(_ settings: Settings = Settings()) -> Course {
        number += 1
        let course = Course(.fingers, settings, root.appending(path: "course-\(number)"))
        course.today = { day }
        return course
    }
    let statistics = Statistics(root.appending(path: "statistics"))
    /// Goes through passages as a player would, until it is over: `way` says with which fingers, `slips` where a round goes wrong, `judges` what the player says of a round.
    func play(_ trainer: Fingerer, _ settings: Settings, minutes: Double, reach: Double = 7, judges: @escaping (Fingerer) -> Void = { _ in }, way: @escaping (Fingering.Line) -> Fingering.Numbers, slips: @escaping (Fingerer, Passage) -> Set<[Int]>) async -> Bool {
        let hands = Hands(key: { trainer.key($0, $1, at: $2) }, done: { trainer.done() }), end = now + 60 * minutes
        trainer.isOver = { now > end }
        trainer.enter()
        trainer.start(settings, waiting: false)
        var asked: Fingerer.Phase?, at = 0.0
        return await Later.run(60 * minutes + 600, each: {
            hands.see(trainer.passage) { slips(trainer, $0) }
            if trainer.verdict.isOpen { return judges(trainer) }
            // The answer is worked out beside the clock.
            guard trainer.phase != asked || now > at + 5, trainer.phase != .answer || trainer.answer != nil else { return }
            (asked, at) = (trainer.phase, now)
            // Time to think.
            @MainActor func later(_ go: @escaping () -> Void) { Later.at(now + 4, go) }
            switch trainer.phase {
            case .find: later { if trainer.phase == .find { trainer.tell() } }
            case .tell(let hand): later { if trainer.phase == .tell(hand), let line = trainer.line { strike(way(line)[hand], hand, into: trainer); trainer.confirm() } }
            case .reach(_, let low, let high): later { if case .reach = trainer.phase { trainer.measured(isHeld: Fingering.span([low, high]) <= reach + 0.01) } }
            case .answer: later { if trainer.phase == .answer, trainer.answer != nil { trainer.compare() } }
            case .said: later { if trainer.phase == .said { trainer.next() } }
            default: break
            }
        }) { trainer.isEmpty || trainer.phase == .stopped || !trainer.isOn }
    }
    func strike(_ fingers: [[Int]], _ hand: Int, into trainer: Fingerer) {
        for own in fingers { for finger in own { let key = 48 + [0, 2, 4, 5, 7][hand == 0 ? finger - 1 : 5 - finger]; trainer.key(key, true, at: now); trainer.key(key, false, at: now) } }
    }
    func anywhere(_ passage: Passage) -> Set<[Int]> { let all = passage.piece.notes.filter { $0.key > 0 && $0.end > $0.start }; return all.randomElement().map { [[$0.staff, $0.start]] } ?? [] }

    // Two ways, of which one goes better.
    var kept = ["own": 0, "other": 0], rounds = 0
    for (better, expected) in [(1, "other"), (0, "own"), (-1, "own")] {
        kept = ["own": 0, "other": 0]
        let runs = 25
        for _ in 0..<runs {
            Fingering.Shelf.shared = .init(isKept: false); Speeds.shared = Speeds(isKept: false); Speeds.shared.today = { day }
            let own = course(), trainer = Fingerer(Player(), statistics, own)
            // Always another way than the app's.
            _ = await play(trainer, Settings(), minutes: 3, way: { line in Settings().fingering.solve(line, isLoose: true) }) { trainer, passage in
                rounds += 1
                let way = trainer.trial?.next?.way ?? 0
                return Double.random(in: 0..<1) < (better < 0 ? 0.3 : way == better ? 0.05 : 0.8) ? anywhere(passage) : []
            }
            for found in Fingering.Shelf.shared.all.values { kept[found.isOwn ? "own" : "other", default: 0] += 1 }
        }
        print("     the engine, \(better == 1 ? "the other way goes better" : better == 0 ? "the own way goes better" : "no difference"): kept the own way \(kept["own"]!), the other one \(kept["other"]!) times; passages whose ways are the same count as own")
        expect("the engine keeps the \(expected) way more often", kept[expected]! > (expected == "own" ? 3 : 1) * kept[expected == "own" ? "other" : "own"]!)
    }
    expect("rounds are played and judged: \(rounds)", rounds > 200)

    // The player's own verdict first: nothing is shown before it, the round counts after it, and also when the page is left meanwhile.
    (Speeds.shared, Fingering.Shelf.shared) = (Speeds(isKept: false), Fingering.Shelf(isKept: false)); Speeds.shared.today = { day }
    var asking = Settings(), said = 0, hidden = 0, shown = 0, counts = 0, isLeft = false
    asking.askVerdict(true, in: .fingers)
    let judge = Fingerer(Player(), statistics, course(asking))
    _ = await play(judge, asking, minutes: 5, judges: { trainer in
        guard let passage = trainer.passage else { return }
        let before = trainer.count, all = passage.piece.notes.indices
        said += 1
        if all.allSatisfy({ passage.shown($0) == nil }) { hidden += 1 }
        trainer.verdict.act(.right)
        if trainer.verdict.stage == .told, all.contains(where: { passage.shown($0) != nil }) { shown += 1 }
        if said == 12 { trainer.verdict.drop(); trainer.stop(); isLeft = trainer.count > before } else { trainer.verdict.act(.right) }
        if trainer.count > before { counts += 1 }
    }, way: { line in Settings().fingering.solve(line) }) { _, passage in Bool.random() ? anywhere(passage) : [] }
    expect("the own verdict first: \(said) rounds, nothing shown before it \(share(hidden, said)), the app's after it \(share(shown, said)), counted \(share(counts, said)), also the one that was left", said == 12 && hidden == said && shown == said && counts == said && isLeft)

    // MARK: A beginner
    (Speeds.shared, Fingering.Shelf.shared) = (Speeds(isKept: false), Fingering.Shelf(isKept: false)); Speeds.shared.today = { day }
    let first = course(), begun = day
    var opened: [String: Int] = [:], doneAt: [Int] = [], stuck = 0
    for _ in 0..<(isLook ? 30 : 120) {
        let trainer = Fingerer(Player(), statistics, first)
        if !(await play(trainer, Settings(), minutes: 10, way: { line in Bool.random() ? Settings().fingering.solve(line) : full(line, Settings().fingering.solve(line)) ?? Settings().fingering.solve(line) }) { trainer, passage in
            // Harder ones and faster ones go wrong more often.
            let speed = Double(passage.tempo) / Double(max(1, Settings().fingering.tempo(trainer.line!)))
            return Double.random(in: 0..<1) < 0.05 + 0.25 * speed ? anywhere(passage) : []
        }) { stuck += 1 }
        for item in first.path where first[item].stage != .waiting { let stage = String(item.prefix { $0 != ":" }); if opened[stage] == nil { opened[stage] = day - begun } }
        doneAt.append(first.items(.known).count)
        day += 1
    }
    let order = Fingering.stagesThere.compactMap { opened[$0.rawValue] }
    print("     the stages open on day", Fingering.stagesThere.map { "\($0.rawValue) \(opened[$0.rawValue].map(String.init) ?? "-")" }.joined(separator: ", "))
    print("     done after each tenth day:", stride(from: 9, to: doneAt.count, by: 10).map { "\(doneAt[$0])" }.joined(separator: " "), "of \(first.path.count)")
    expect("a beginner: every day comes to its end, the stages open one after the other", stuck == 0 && order == order.sorted() && opened[Fingering.stagesThere[0].rawValue] == 0)
    if !isLook { expect("all stages are open after \(order.max() ?? 0) days", order.count == Fingering.stagesThere.count) }
    let known = first.items(.known).count + first.items(.learning).count
    first.flush()
    let restarted = Course(.fingers, Settings(), root.appending(path: "course-\(number)")); restarted.today = { day }
    expect("the same after a restart", restarted.items(.known).count + restarted.items(.learning).count == known && known > 10)

    // MARK: The check-up
    UserDefaults.standard.set(true, forKey: "checkUp")
    var exact = 0, near = 0, runs = 0, questions: [Int] = []
    for level in 0...Fingering.stagesThere.count { for _ in 0..<3 {
        (Speeds.shared, Fingering.Shelf.shared) = (Speeds(isKept: false), Fingering.Shelf(isKept: false)); Speeds.shared.today = { day }
        let own = course(), trainer = Fingerer(Player(), statistics, own)
        own.startCheckUp()
        var asked = 0
        // It knows the first stages, and nothing of the others.
        let hands = Hands(key: { trainer.key($0, $1, at: $2) }, done: { trainer.done() })
        trainer.enter(); trainer.start(Settings(), waiting: false)
        var seen: String?, phase: Fingerer.Phase?
        _ = await Later.run(3600, each: {
            hands.see(trainer.passage) { passage in trainer.line!.stage.place < level ? [] : anywhere(passage).union(anywhere(passage)).union(anywhere(passage)) }
            guard own.isPlacing, let line = trainer.line, line.source != seen || trainer.phase != phase else { return }
            if line.source != seen { asked += 1 }
            (seen, phase) = (line.source, trainer.phase)
            switch trainer.phase {
            case .find: Later.at(now + 4) { if line.stage.place < level { trainer.tell() } else { trainer.pass() } }
            case .tell(let hand): Later.at(now + 4) { strike(Settings().fingering.solve(line)[hand], hand, into: trainer); trainer.confirm() }
            case .said: Later.at(now + 1) { trainer.next() }
            default: break
            }
        }) { !own.isPlacing }
        trainer.stop()
        runs += 1; questions.append(asked)
        let begins = Fingering.stagesThere.first { stage in own.path.contains { $0.hasPrefix(stage.rawValue + ":") && !own.isFirm($0) } }?.place ?? Fingering.stagesThere.count
        if begins == level { exact += 1 }
        if abs(begins - level) <= 1 { near += 1 } else { print("     knows \(level) stages, begins at \(begins) after \(asked)") }
    } }
    expect("the check-up begins where it stops being easy: \(share(exact, runs)), one stage beside it \(share(near, runs)); \(questions.min() ?? 0) to \(questions.max() ?? 0) passages", 10 * near >= 9 * runs)
    UserDefaults.standard.set(false, forKey: "checkUp")

    // MARK: By hand
    // The list: every passage behind a stage gives its music; for one hand and in other keys it is the same music, moved as a whole.
    let every = Fingering.stagesThere.flatMap { own.listed($0) }, behind = Fingering.stagesThere.reduce(0) { $0 + Fingering.book.all($1.rawValue).count }
    var there = 0, asIs: [String: Fingering.Line] = [:]
    for one in every { if case .row(let row, let stage) = one, let line = own.line(one), line.source == row.id, line.from == row.from, line.stage == stage, !line.isMoved { there += 1; asIs[one.id] = line } }
    expect("the list gives each passage behind the stages: \(share(there, behind))", there == behind && every.count == behind && behind > 0)
    var single = own, wanted = 0, fits = 0, absent = 0, wrong: [String: Int] = [:]
    (single.keys, single.beats) = ([.init(rawValue: 7), .init(rawValue: 22)], 88)
    for hand in 0...1 {
        single.hands = hand
        for one in Fingering.stagesThere.flatMap({ single.listed($0) }) {
            guard let old = asIs[one.id] else { continue }
            wanted += 1
            guard let line = single.line(one) else { absent += 1; continue }
            let steps = Set(zip(line.moments[hand], old.moments[hand]).flatMap { zip($0.keys, $1.keys).map { $0 - $1 } }), isSame = line.moments[hand].map(\.tick) == old.moments[hand].map(\.tick) && line.moments[hand].map(\.keys.count) == old.moments[hand].map(\.keys.count)
            var faults: [String] = []
            if line.hands != [hand] || line.hand != hand { faults.append("hand") }
            if !single.keys.contains(line.key) { faults.append("key") }
            if !isSame || steps.count != 1 { faults.append("notes") }
            if single.tempo(line) != 88 || single.tempos(line).last != 88 { faults.append("tempo") }
            if line.isMoved ? line.printed.joined().joined().contains(where: { $0 > 0 }) : line.printed[hand] != old.printed[hand] { faults.append("printed") }
            for fault in faults { wrong[fault, default: 0] += 1 }
            if faults.isEmpty { fits += 1 }
        }
    }
    expect("one hand, C major or A minor, 88 a minute, by hand: \(share(fits, wanted))", fits == wanted && wanted > behind / 2, "\(wrong), \(absent) not there")

    /// Leads a trainer to a phase, with the app's fingers and clean.
    func name(_ phase: Fingerer.Phase) -> String { String("\(phase)".prefix { $0.isLetter }) }
    func lead(_ trainer: Fingerer, _ settings: Settings, to goal: String) async -> Bool {
        let hands = Hands(key: { trainer.key($0, $1, at: $2) }, done: { trainer.done() })
        var asked: Fingerer.Phase?
        trainer.enter(); trainer.start(settings, waiting: false)
        return await Later.run(3600, each: {
            hands.see(trainer.passage) { _ in [] }
            guard name(trainer.phase) != goal, trainer.phase != asked, trainer.phase != .answer || trainer.answer != nil else { return }
            asked = trainer.phase
            Later.at(now + 4) {
                guard trainer.phase == asked, let line = trainer.line else { return }
                switch trainer.phase {
                case .find: trainer.tell()
                case .tell(let hand): strike(Settings().fingering.solve(line)[hand], hand, into: trainer); trainer.confirm()
                case .reach: trainer.measured(isHeld: true)
                case .answer: if goal == "groups" { trainer.inGroups() } else { trainer.compare() }
                default: break
                }
            }
        }) { name(trainer.phase) == goal }
    }
    /// Nobody was asked for the reach of a hand yet.
    func forgetReach() { (Store.shared.settings.fingering.reach, Store.shared.settings.fingering.tooWide) = ([0, 0], [0, 0]) }
    var byHand = Settings()
    (byHand.autoFingers, byHand.fingering.stages) = (false, Set(Fingering.stagesThere))
    let wide = asIs.values.filter { own.asks($0) != nil }.sorted { $0.id < $1.id }, long = asIs.values.filter { !own.groups($0, own.solve($0)).isEmpty }.sorted { $0.id < $1.id }, whole = asIs.values.sorted { $0.id < $1.id }
    var left: [String: [Int]] = [:], faulty: Set<String> = [], comes = 0, again = 0, tries = 0
    for isAutomatic in [true, false] {
        for goal in ["find", "tell", "reach", "answer", "groups", "compare", "play"] where !isAutomatic || !["reach", "groups"].contains(goal) {
            for run in 0..<(isLook ? 2 : 6) {
                (Speeds.shared, Fingering.Shelf.shared) = (Speeds(isKept: false), Fingering.Shelf(isKept: false)); Speeds.shared.today = { day }
                forgetReach()
                let settings = isAutomatic ? Settings() : byHand, path = course(settings), from = goal == "reach" ? wide : goal == "groups" ? long : whole
                guard !from.isEmpty else { faulty.insert("no passage for \(goal)"); continue }
                let pick = from[run * 7919 % from.count], title = "\(goal), \(isAutomatic ? "automatic" : "by hand")"
                var trainer = Fingerer(Player(), statistics, path, isAutomatic ? nil : pick)
                if goal == "play" {
                    // Found on one day; it comes back on the next one, or by a tap in the list.
                    guard await lead(trainer, settings, to: "said"), let found = trainer.line else { faulty.insert("not found: \(title)"); continue }
                    trainer.stop()
                    day += 1
                    let listed = Fingering.found()
                    if !isAutomatic {
                        tries += 1
                        guard listed.count == 1, let line = own.line(listed[0]) else { faulty.insert("not in the list"); continue }
                        if line.id == found.id, line.sheet == found.sheet, line.id == pick.id { comes += 1 }
                        trainer = Fingerer(Player(), statistics, path, line)
                        trainer.start(settings, waiting: false)
                        if trainer.phase == .play, trainer.told == Fingering.Shelf.shared.all.values.first?.fingers, trainer.numbers == nil, path.next().hasPrefix(Fingering.stagesThere[0].rawValue + ":") { again += 1 }
                        trainer.stop()
                    }
                    trainer = Fingerer(Player(), statistics, path, isAutomatic ? nil : found)
                }
                guard await lead(trainer, settings, to: goal), let line = trainer.line else { faulty.insert("never there: \(title)"); trainer.stop(); continue }
                if !isAutomatic, line.id != pick.id { faulty.insert("another one than the chosen one: \(title)") }
                let shelf = Fingering.Shelf.shared.all
                trainer.leaveOut()
                let isOther = trainer.line != nil && trainer.line?.id != line.id && [.find, .play].contains(trainer.phase) && trainer.trial == nil && trainer.telling == nil
                // A round that was counted off does not come to its end, and nothing is kept of it.
                let end = now + 30
                Later.at(end) {}
                _ = await Later.run(60) { now >= end }
                left[title, default: [0, 0]][1] += 1
                if isOther, Fingering.Shelf.shared.all == shelf { left[title]![0] += 1 }
                trainer.stop()
            }
        }
    }
    Settings().save()
    expect("“Another passage” in every phase: \(left.sorted { $0.key < $1.key }.map { "\($0.key) \(share($0.value[0], $0.value[1]))" }.joined(separator: "; "))", faulty.isEmpty && left.count == 12 && left.values.allSatisfy { $0[0] == $0[1] }, faulty.sorted().joined(separator: "; "))
    expect("one found by hand stands in the list \(share(comes, tries)), comes back without numbers by a tap \(share(again, tries)), and the automatic mode goes its way", tries > 0 && comes == tries && again == tries)

    // MARK: Numbers from a file
    let numbers = root.appending(path: "some.fingering")
    try! Data(#"{"vertical":{"chordStretch":1.6},"horizontal":{"shiftCost":2.4}}"#.utf8).write(to: numbers)
    let fromFile = try! Fingers.Weights(numbers), plain = Fingers.Weights()
    expect("a file with two numbers changes these two", fromFile.vertical.chordStretch == 1.6 && fromFile.horizontal.shiftCost == 2.4 && fromFile.vertical.chordStretchAdj == plain.vertical.chordStretchAdj && fromFile.horizontal.crossBase == plain.horizontal.crossBase && fromFile.likely == plain.likely)

    // MARK: An older version
    let older = try! JSONSerialization.data(withJSONObject: ["tempo": 72, "practiceBlock": 7, "chordRule": ["known": 5]]), merged = try! Settings(saved: older)
    expect("settings without Fingering are read: \(merged.fingering.items.count) items, all else kept", merged.tempo == 72 && merged.practiceBlock == 7 && merged.fingering == Fingering() && merged.wall == Wall.Rule() && merged.autoFingers)
    var changed = Settings(); changed.fingering.share = 70; changed.fingering.reach = [7, 8]; changed.wall.turns = 9
    expect("its settings are read again", try! Settings(saved: JSONEncoder().encode(changed)) == changed)
    let earlier = try! JSONSerialization.data(withJSONObject: ["fingering": ["goal": 300, "count": 8], "wall": ["within": 21, "turns": 9]]), later = try! Settings(saved: earlier)
    expect("numbers that are gone do not disturb the others", later.fingering.count == 8 && later.fingering.share == own.share && later.wall.turns == 9 && later.wall.rest == Wall.Rule().rest)
    let new = course(), items = new.path.count
    expect("a course without a file begins at the first stage: \(items) items", items == Fingering.stagesThere.count * Fingering().count && new.items(.known).isEmpty && new.next().hasPrefix(Fingering.stagesThere[0].rawValue))
    Settings().save()
    print(bad == 0 ? "All well." : "\(bad) BAD"); exit(bad == 0 ? 0 : 1)
}
Task { @MainActor in await go() }
RunLoop.main.run()
