import Foundation
import Observation

/// How an exercise is worked. One passage, the same notes in one key, is worked until it is done for the day. Whenever it begins it is played once in free tempo. A new one then
/// comes at the first tempo, and after a failure at two thirds and at one third of it. Clean, it gets faster until the first mistake, which is the limit of the day. After every failure
/// come some rounds in free tempo, so that the hands learn the right movement and not the wrong one, and then the tempo that was clean before: clean there, it rests until the next day.
/// The more of its climbs ended at a mistake, the smaller are the steps of the next one.
struct Push: Codable, Equatable {
    /// The very first time: beats a minute.
    var firstTempo = 60
    /// A new one after others that were slower than that: per cent of what was clean in them.
    var known = 80
    /// Rounds in free tempo after a failure.
    var freeRounds = 4
    /// So long is one exercise worked on a day, in minutes; 0: as long as it takes.
    var minutes = 0
    /// So many keys of an exercise have their turn on a day; 0: as many as there is time for.
    var keys = 0
    /// Clean ones after the mistake of the day, at the tempo that was clean before it.
    var again = 1
    /// Where the next day begins: per cent of the limit of the day before.
    var begins = 60
    /// Beats a minute faster after a clean round: until a climb ended at a mistake, in the one of the day after it, and when two did.
    var steps = Steps()
    struct Steps: Codable, Equatable { var first = 20, second = 10, third = 5 }
    /// So many slips in a row, at tempos that were clean on days before, are no slips any more.
    var slips = 6
}

/// The way of one passage through a day.
struct Climb: Codable, Equatable {
    enum Turn { case clean, mistake, free }
    enum Round: Equatable { case free(Int, of: Int), graded(Int) }

    /// The slowest that the app plays.
    static let slowest = 20
    /// So many graded rounds in a row that were not clean end it for the day.
    static let tries = 3
    /// Beats a minute at which it ends, however well it goes: faster teaches nothing more. Only a real piece goes on to a faster tempo of its own, and what is set by hand to that.
    static let fastest = 120
    /// No end but the tempo that is wanted.
    static let unlimited = 10_000

    let day: Int, key: Int
    /// At which tempo it was clean on the days before, and where its last mistake was.
    let before: Int?, old: Int?
    /// Faster than that it need not be; and the beats a minute at which it ends in any case, where that is not the usual one.
    let most: Int
    private(set) var limit: Int?
    /// Beats a minute below which the app does not go by itself; none: down to the slowest that there is.
    private(set) var least: Int?
    /// The tempo that the player set last: down to that, and up to it, it may go all the same.
    private(set) var byHand: Int?
    /// The tempo of the very first time.
    let first: Int
    /// Notes to a beat where the tempo is that of the notes; quarter notes to a beat where that is a dotted one.
    var per = 1.0
    /// Of the next graded round: quarter notes a minute, in the automatic mode of Technique notes a minute.
    private(set) var tempo: Int
    /// The rounds in free tempo before it, and how many were played; `ends`: after them it rests.
    private(set) var frees = 0, played = 0, ends = false
    /// The round before the next graded one is that with which the exercise begins.
    private(set) var begins: Bool?
    /// The tempos that were clean today, the one with the slowest mistake above them, and the slowest one that failed.
    private(set) var clean: [Int] = [], missed: Int?, tried: Int?
    /// Graded rounds in a row that were not clean, and how many clean ones are to come after a mistake.
    private(set) var failures = 0, left: Int?
    /// How often it failed today, the tempo of the last failure while nothing was clean since, and the slowest one that failed: with it the climb of the day is over.
    private(set) var mistakes: Int?, fell: Int?, stop: Int?
    /// How many of its climbs on the days before ended at a mistake.
    private(set) var fails: Int?
    /// The tempos at which it slipped, today and on the days before: it was not clean there although it had been that fast, and not since either.
    private(set) var slips: [Int]
    private let slipsMost: Int
    /// Played today.
    var seconds = 0.0
    /// Put away until the next day.
    private(set) var isOver = false
    /// It had its turn today and is played all the same: nothing of this is kept.
    var isExtra: Bool?
    /// A wall of it is worked on (Wall.swift): `most` is less than what the training aims at, and clean there is no day at the goal.
    var isHeld: Bool?

    /// `start`: the tempo of the very first time; `reads`: a round that is not graded comes first. `tried`: where it failed on a day before, never clean.
    init(day: Int, key: Int = 0, start: Int, before: Int? = nil, old: Int? = nil, tried: Int? = nil, slips: [Int] = [], fails: Int = 0, most: Int = Climb.unlimited, limit: Int = Climb.fastest, least: Int = 0, per: Double = 1, reads: Bool = true, _ push: Push) {
        (self.day, self.key, self.before, self.old, self.most, self.per, self.slips, slipsMost) = (day, key, before, old, most, per, slips, push.slips)
        (self.limit, self.least, self.fails) = (limit == Self.fastest ? nil : limit, least > Self.slowest ? least : nil, fails > 0 ? fails : nil)
        let most = Self.end(most, limit, per), floor = min(most, Self.floor(least, per))
        (first, tempo) = (min(most, max(floor, start)), 0)
        if let before { tempo = min(most, max(floor, Int((Double(max(before, old ?? 0) * push.begins) / 100).rounded()))) } else {
            tempo = tried.map { last in steps.first { $0 < last } ?? max(floor, min(last, first)) } ?? first
        }
        if reads || before == nil && tried != nil { (frees, begins) = (1, true) }
    }

    /// A session takes it up, also again on the same day: it begins with a round that is not graded, where none is open.
    func begun(reads: Bool) -> Climb {
        guard reads, played >= frees else { return self }
        var own = self
        (own.frees, own.played, own.begins) = (1, 0, true)
        return own
    }

    private static func floor(_ least: Int, _ per: Double) -> Int { Int((Double(max(slowest, least)) * per).rounded(.up)) }
    /// The slowest tempo to which it goes back. One that is done at a slower one stays there.
    private var floor: Int { min(end, Self.floor(least ?? 0, per), byHand ?? .max) }
    /// The tempo at which it is done.
    var end: Int { max(Self.end(most, limit ?? Self.fastest, per), byHand ?? 0) }
    private static func end(_ most: Int, _ limit: Int, _ per: Double) -> Int { min(most, Int((Double(limit) * per).rounded())) }
    /// The tempos of one that was never clean.
    private var steps: [Int] { [3, 2, 1].map { max(min(first, floor), Int((Double(first * $0) / 3).rounded())) } }

    /// What is played next.
    var round: Round { played < frees ? .free(played + 1, of: frees) : .graded(tempo) }
    var isNew: Bool { before == nil && clean.isEmpty }
    var fastest: Int? { clean.max() }
    /// Put away as clean at the tempo that is wanted.
    var isLearned: Bool { isOver && fastest ?? 0 >= end }

    /// Of a round in free tempo, as the page says it.
    var free: String? { if case .free(let number, let all) = round { "Free tempo, round \(number) of \(all)" } else { nil } }

    /// For the log, as it begins.
    var account: String {
        "key \(key), \(round) of \(end); clean before: \(before.map(String.init) ?? "never"), mistake before: \(old.map(String.init) ?? "none"), clean today: \(clean), \(Int(seconds)) s today"
    }
    /// What the page says of the next graded round.
    var words: String {
        if left != nil || stop != nil { return left ?? 1 == 1 ? "one clean round, then it rests" : "\(left!) clean rounds, then it rests" }
        return isNew ? "try at \(say(tempo))" : "faster until the first mistake"
    }

    /// How far it goes from one tempo to the next: the less, the more often it failed.
    private func step(_ push: Push, after fails: Int) -> Int {
        let own = switch fails { case 0: push.steps.first; case 1: push.steps.second; default: push.steps.third }
        return max(1, Int((Double(own) * per).rounded()))
    }

    /// Counts one round, and says how it goes on. `isLate`: the exercise had its time for today.
    mutating func count(_ turn: Turn, _ push: Push, isLate: Bool = false) -> String {
        guard !isOver else { return "" }
        let now = tempo
        if turn == .free {
            played = min(frees, played + 1)
            guard played == frees else { return "round \(played) of \(frees) in free tempo" }
            isOver = ends || isLate && failures > 0 && begins != true
            return isOver ? "rests until tomorrow" : "now at \(say(now))"
        }
        played = frees
        if turn == .clean {
            slips.removeAll { $0 <= now }
            (failures, fell, clean) = (0, nil, clean + [now])
            if missed ?? .max <= now { missed = nil }
            if now >= end {
                isOver = true
                return "clean at \(say(now)), fast enough for today"
            }
            // It failed today: the climb of the day is over, and this was a clean round after it.
            if left != nil || stop != nil {
                let more = min(left ?? .max, max(1, push.again)) - 1
                guard more == 0 else {
                    left = more
                    return "clean at \(say(now)), \(more) more"
                }
                isOver = true
                return "clean at \(say(now)): rests until tomorrow"
            }
            tempo = min(end, now + step(push, after: (fails ?? 0) + (mistakes ?? 0)))
            return "clean at \(say(now)), now \(say(tempo))"
        }
        if now > fastest ?? 0, now <= before ?? 0 { slips.append(now) }
        if now >= fastest ?? 0 { missed = min(missed ?? now, now) }
        (failures, tried, mistakes, left) = (failures + 1, min(tried ?? now, now), (mistakes ?? 0) + 1, max(1, push.again))
        // Never clean: in large steps. Else what was clean today; where that was no slower, it goes back as far as it would get faster.
        let next = isNew ? steps.first { $0 < now } ?? min(now, floor) : max(floor, now > fastest ?? .max ? fastest! : now - step(push, after: mistakes!))
        stop = min(stop ?? now, now)
        // At a slowest tempo that is set it is tried once more; as slowly as the app plays at all it is over.
        (frees, played, ends, begins) = (max(1, push.freeRounds), 0, failures >= Self.tries || isLate || next >= now && (least == nil || fell == now), nil)
        fell = now
        if !ends { tempo = next }
        return "not clean at \(say(now)): \(frees) in free tempo, then " + (ends ? "it rests until tomorrow" : "\(say(next))")
    }

    /// The player sets the tempo of the next graded round, slower than the app would go or faster than it would end. It is no mistake and no try, and it goes on from there.
    mutating func set(_ tempo: Int) {
        guard !isOver else { return }
        (self.tempo, byHand, ends, fell, failures) = (tempo, tempo, false, nil, 0)
        // As fast as what failed, or faster: the player wants to go on.
        if let stop, tempo >= stop { (self.stop, left) = (nil, nil) }
    }
    /// The player wants the beat now: the rounds in free tempo before it are over, and those after the last mistake of the day do not end it.
    mutating func beginBeat() {
        guard !isOver else { return }
        (played, ends) = (frees, false)
        if failures >= Self.tries { failures = 0 }
    }
    /// One that is open, by the slowest tempo as it is set now.
    func with(least: Int) -> Climb {
        var own = self
        own.least = least > Self.slowest ? least : nil
        if !isOver, own.tempo < own.floor { own.tempo = own.floor }
        return own
    }

    /// The player left it: it rests, and nothing of it counts. Tomorrow it begins as it would have today.
    mutating func skip() { isOver = true }

    /// What the next day begins from. A slip ends the climb of the day, but the limit stays, and what was clean before.
    var kept: Speeds.Last? {
        let limit = missed ?? old, fails = mistakes == nil ? fails : (fails ?? 0) + 1
        guard let before else {
            if let last = clean.last { return .init(tempo: last, day: day, isOver: isOver, limit: limit, fails: fails) }
            return tried != nil || isOver ? .init(tempo: 0, day: day, isOver: isOver, tried: tried, fails: fails) : nil
        }
        if slips.count >= slipsMost { return .init(tempo: clean.last ?? (isOver ? Self.slowest : before), day: day, isOver: isOver, limit: limit, slips: [], fails: fails) }
        return .init(tempo: max(before, clean.last ?? 0), day: day, isOver: isOver, limit: missed.flatMap { $0 > before ? $0 : nil } ?? old, slips: slips, fails: fails)
    }

    /// The tempo of the beat.
    func say(_ tempo: Int) -> Int { Int((Double(tempo) / max(0.25, per)).rounded()) }

    /// Until version 35.5 one climb had all keys of an exercise, one tempo after the other. Each key that had its turn gets its own.
    private struct Older: Decodable {
        let day: Int, keys: [Int], tempo: Int, isOver: Bool, reached: [Int: Int], failed: [Int]
        let before: [Int: Int]?, limits: [Int: Int]?, slips: [Int: [Int]]?, fastest: [Int: Int]?, missed: [Int: Int]?, limit: Int?, most: Int?, per: Double?
    }
    static func each(_ data: Data) -> [Climb]? {
        guard let own = try? JSONDecoder().decode(Older.self, from: data) else { return nil }
        return own.keys.compactMap { key in
            let clean = own.fastest?[key] ?? own.reached[key], missed = own.missed?[key] ?? (own.failed.contains(key) ? own.limit : nil)
            guard clean != nil || missed != nil else { return nil }
            var climb = Climb(day: own.day, key: key, start: own.tempo, before: own.before?[key], old: own.limits?[key], slips: own.slips?[key] ?? [], most: own.most ?? 400, per: own.per ?? 1, reads: false, Push())
            (climb.clean, climb.missed, climb.tried, climb.isOver) = (clean.map { [$0] } ?? [], missed, missed, own.isOver)
            climb.tempo = clean ?? climb.tempo
            return climb
        }
    }
}

/// New music, which is read or heard for the first time. It comes once with the beat. Where that was below what the training aims at the same passage stays, in free tempo and
/// with the beat in turn, until enough of it is right with the beat, by the same measure, or it had its tries: then the next one comes, and nothing more is made of it.
struct AtSight: Equatable {
    /// So much of a hundred is enough the first time, and when it comes again; how often it is tried with the beat, the first time among them.
    struct Bars: Equatable { var first: Int, done: Int, most: Int }
    /// As the settings are now.
    var bars: Bars
    /// How often it was played with the beat, and the last result.
    private(set) var runs = 0, last = 0
    /// Those and the ones that were broken off.
    private(set) var tries = 0
    /// Broken off with too little played for a result: it was seen, so the next round is not the first time any more.
    private(set) var isBrokenOff = false
    var isNew: Bool { runs == 0 && !isBrokenOff }
    /// The next one comes.
    private(set) var isOver = false

    /// As the page says it: 100 is said of nothing that is not perfect.
    static func percent(_ share: Double) -> Int { share >= 1 ? 100 : min(99, Int((100 * share).rounded())) }

    mutating func breakOff() { (isBrokenOff, tries) = (true, tries + 1); isOver = tries >= bars.most }
    /// Counts a round with the beat.
    mutating func count(_ share: Double) {
        last = Self.percent(share)
        isOver = last >= (isNew ? bars.first : bars.done) || tries + 1 >= bars.most
        (runs, tries) = (runs + 1, tries + 1)
    }
    mutating func skip() { isOver = true }

    /// For the page, after a round with the beat.
    var words: String? {
        guard isOver else { return "in free tempo, then once more in time" }
        return tries < 2 ? nil : last == 100 ? "perfect, on to the next one" : last >= bars.done ? "on to the next one" : "\(tries) tries, on to the next one"
    }
    /// The same while it is played.
    var now: String { isNew ? "at sight" : "try \(tries + 1) of \(max(bars.most, tries + 1)), until it is \(bars.enough)" }
}

extension AtSight.Bars {
    /// How the page says what ends it.
    var enough: String { done == 100 ? "perfect" : "\(done)% right" }
}

extension Settings {
    /// The first time the lower end of the range that is aimed at is enough.
    var bars: AtSight.Bars { .init(first: practiceLow, done: replayDone, most: replayMost) }
}

/// How fast each exercise and each passage was clean, in quarter notes a minute, and which are put away today.
@MainActor @Observable
final class Speeds {
    struct Best: Codable, Equatable { let tempo: Int, at: Date }
    /// What was clean in a key at the end of its last day, whether it was put away then, the limit on the last day that had one, and the slips since.
    struct Last: Codable, Equatable { var tempo: Int, day: Int, isOver: Bool, limit: Int? = nil, slips: [Int]? = nil
        /// Never clean, tempo 0: where it failed. On how many days it was clean at the tempo that is wanted.
        var tried: Int? = nil, goals: Int? = nil
        /// How many of its climbs ended at a mistake, one a day; versions up to 39 kept only where the last one was.
        var fails: Int? = nil
        var failed: Int { fails ?? (limit != nil || tried != nil ? 1 : 0) }
    }

    /// An exercise of the automatic mode, over the days: at which tempo all its keys were clean after each of its last turns, whether it is
    /// done, and when it comes back. `atGoal`: on how many days it was clean in all keys at the tempo that is wanted.
    /// `opened`: the day from which it makes room for others. `count`: how many turns it had in all.
    struct Record: Codable, Equatable {
        var turns: [Int] = [], isDone = false, due = 0, gap = 0, atGoal: Int? = nil, opened: Int? = nil, count: Int? = nil
        /// Done in these keys alone: the keyboard had no room for the others. None: in all.
        var only: [Int]? = nil

        /// For the log.
        func account(_ today: Int) -> String { "\(isDone ? "done" : gap > 0 ? "stuck" : "on its way"), \(count ?? 0) turns, \(atGoal ?? 0) days at its goal, the last tempos \(turns), again in \(due - today) days" }
    }

    /// The checks set one that is not kept.
    static var shared = Speeds()
    /// By the exercise and the key, "major:run:2o4:7".
    private(set) var best: [String: Best]
    private(set) var last: [String: Last] { didSet { changes += 1 } }
    /// Counts on with everything that is kept here: what was worked out from it is worked out anew.
    private(set) var changes = 0
    /// By the exercise and the key: how far it is today.
    private(set) var climbs: [String: Climb] { didSet { changes += 1 } }
    /// By the exercise and the key: which of its passages is worked, where it has several.
    private(set) var numbers: [String: Int]
    /// By the rhythm: the bars that are worked until they are learned; then the hand that had them.
    private(set) var bars: [String: RhythmExercise]
    private(set) var hands: [String: Int]
    private(set) var records: [String: Record] { didSet { changes += 1 } }
    /// By the exercise and the key: the places at which it went wrong the last times, a note of an exercise or a bar of a passage, and in which hand.
    private(set) var spots: [String: [[Int]]]
    /// By the exercise and the key: its last turns, try by try; and by the exercise the wall at which it stands (Wall.swift).
    var turns: [String: [Wall.Turn]]
    var stops: [String: Wall]
    /// The checks set another day.
    @ObservationIgnored var today: () -> Int = { Date.days(since: 2026) }
    @ObservationIgnored private let isKept: Bool
    @ObservationIgnored private var unfit: Set<String> = []
    /// The same of what goes beyond the keys of the keyboard in use: with another one it comes again.
    @ObservationIgnored private var lacking: Set<String> = []
    @ObservationIgnored var room = Room.whole { didSet { if room != oldValue { lacking = [] } } }

    init(isKept: Bool = true) {
        var older: [String: Climb] = [:]
        func saved<Value: Codable>(_ key: String, _ name: String, older: (String, Data) -> Bool = { _, _ in false }) -> [String: Value] { !isKept ? [:] : Kept.list(key, name, older: older) }
        (self.isKept, best, last, records) = (isKept, saved("speeds", "best tempos"), saved("lastSpeeds", "last tempos"), saved("records", "exercises that come again on their day"))
        (spots, numbers) = (saved("spots", "exercises with the places that went wrong"), saved("numbers", "exercises with the passage whose turn it is"))
        (bars, hands) = (saved("bars", "rhythms that you work on"), saved("hands", "rhythms with the hand that plays them"))
        (turns, stops) = (saved("turns", "exercises with their last turns"), saved("stops", "exercises that get no faster"))
        climbs = saved("climbs", "exercises that you played today") { id, data in
            guard let all = Climb.each(data) else { return false }
            for climb in all { older["\(id):\(climb.key)"] = climb }
            return true
        }
        if isKept { join(older) }
    }

    /// What versions until 35.5 kept in another form: the climbs of all keys together, and by the exercise the keys that failed and at which tempo. What was played since goes before it.
    private func join(_ older: [String: Climb]) {
        let walls = UserDefaults.standard.data(forKey: "walls")
        guard !older.isEmpty || walls != nil else { return }
        var new = older.compactMapValues(\.kept)
        for (id, keys) in walls.flatMap({ try? JSONDecoder().decode([String: [Int: Int]].self, from: $0) }) ?? [:] {
            for (key, tempo) in keys where new["\(id):\(key)"] == nil { new["\(id):\(key)"] = Last(tempo: 0, day: 0, isOver: false, tried: tempo) }
        }
        new = new.filter { last[$0.key] == nil && best[$0.key] == nil }
        last.merge(new) { own, _ in own }
        climbs.merge(older.filter { $0.value.day == today() }) { own, _ in own }
        log.notice("from version 35.5 or before: \(older.count) climbs, of which today \(self.climbs.count); last tempos that were missing: \(new.map { "\($0.key) \($0.value.tempo), failed at \($0.value.tried ?? 0)" }.sorted(), privacy: .public)")
        Kept.set(last, "lastSpeeds")
        Kept.set(climbs, "climbs")
        UserDefaults.standard.removeObject(forKey: "walls")
    }

    func keepWalls() {
        guard isKept else { return }
        Kept.set(turns, "turns")
        Kept.set(stops, "stops")
    }

    /// It was put away today in this key: it comes again tomorrow.
    func rests(_ id: String, _ key: Int) -> Bool { last["\(id):\(key)"].map { $0.isOver && $0.day == today() } ?? false }

    private static func name(_ id: String) -> String { id.split(separator: ":").dropLast().joined(separator: ":") }

    /// The same exercise was worked today in another training: "major:run" of the automatic mode is "major:run:2o4" by itself.
    func restsElsewhere(_ id: String) -> Bool {
        climbs.contains { let own = Self.name($0.key); return (own.hasPrefix(id + ":") || id.hasPrefix(own + ":")) && $0.value.isOver && $0.value.day == today() }
    }

    /// Those of an exercise that were worked today, in each of its keys.
    func climbs(today id: String) -> [Climb] { climbs.filter { $0.value.day == today() && Self.name($0.key) == id }.map(\.value) }
    /// Those in which a key had its turn, up to this day, since they were put away the last time; none in which a key is in the middle of its own.
    func left(_ kind: String, until day: Int) -> [String] {
        let worked = Dictionary(last.filter { $0.key.hasPrefix(kind) && $0.value.day <= day }.map { (Self.name($0.key), $0.value) }) { $0.day > $1.day ? $0 : $1 }
        return worked.filter { id, own in own.day > records[id].map { $0.due - max(1, $0.gap) } ?? -1 && climbs(today: id).allSatisfy(\.isOver) }.keys.sorted()
    }
    /// It cannot be drawn in this key. Until the app starts again it is left out, so that another one has its turn.
    func leaveOut(_ id: String, _ key: Int) {
        unfit.insert("\(id):\(key)")
        climbs["\(id):\(key)"] = nil
    }
    /// It keeps what it has.
    func lacks(_ id: String, _ key: Int) { lacking.insert("\(id):\(key)") }
    private func isUnfit(_ name: String) -> Bool { unfit.contains(name) || lacking.contains(name) }
    /// It had its time for today, all its keys together.
    func isLate(_ id: String, _ push: Push) -> Bool { push.minutes > 0 && climbs(today: id).reduce(0) { $0 + $1.seconds } >= Double(60 * push.minutes) }

    private func tempo(_ id: String, _ key: Int) -> Int? { (last["\(id):\(key)"]?.tempo ?? best["\(id):\(key)"]?.tempo).flatMap { $0 > 0 ? $0 : nil } }

    /// The key that is worked now: the one that is not at its end, and else, while there is time, the next one. Before the first key goes at the first tempo
    /// there is no other. Then come those that are much slower than the fastest one, a new one, and the one that waited longest.
    func nextKey(_ id: String, _ keys: [Int], most: Int = Climb.unlimited, per: Double = 1, _ push: Push) -> Int? {
        let keys = keys.filter { !isUnfit("\(id):\($0)") }, open = keys.filter { !rests(id, $0) }, all = climbs(today: id)
        if let own = all.first(where: { !$0.isOver && open.contains($0.key) }) { return own.key }
        guard !isLate(id, push) else { return nil }
        // The next one has its turn on the next day, whatever this one reached: first those that were never played, then the one that waited longest.
        if push.keys > 0 { return all.filter(\.isOver).count < push.keys ? open.min { last["\(id):\($0)"]?.day ?? -1 < last["\(id):\($1)"]?.day ?? -1 } : nil }
        // Without a longest time a further key begins in the first ten minutes of the exercise, or it would never come to the next exercise.
        guard push.minutes > 0 || all.reduce(0, { $0 + $1.seconds }) < 600 else { return nil }
        let begun = keys.filter { last["\(id):\($0)"] != nil || tempo(id, $0) != nil }, fastest = begun.compactMap { tempo(id, $0) }.max() ?? 0
        guard fastest >= min(most, Int(Double(push.firstTempo) * per)) else { return begun.isEmpty ? open.first : open.first(where: begun.contains) }
        let slow = open.filter { begun.contains($0) && 10 * (tempo(id, $0) ?? 0) < 9 * fastest }.min { tempo(id, $0) ?? 0 < tempo(id, $1) ?? 0 }
        return slow ?? open.first { !begun.contains($0) } ?? open.min { last["\(id):\($0)"]?.day ?? -1 < last["\(id):\($1)"]?.day ?? -1 }
    }

    /// The passage that is worked now, from where it stands; nothing if the exercise is put away. `start`: the tempo of the very first time; `reads`: a round that is not graded comes first.
    /// `isHeld`: a wall of it is worked on.
    func climb(_ id: String, _ keys: [Int], start: Int, most: Int = Climb.unlimited, limit: Int = Climb.fastest, least: Int = 0, per: Double = 1, reads: Bool = true, isHeld: Bool = false, _ push: Push) -> Climb? {
        guard let key = nextKey(id, keys, most: most, per: per, push) else { return nil }
        if let own = climbs["\(id):\(key)"], own.day == today(), !own.isOver { return own.with(least: least) }
        let own = last["\(id):\(key)"], limits = keys.compactMap { key in tempo(id, key).map { max($0, last["\(id):\(key)"]?.limit ?? 0) } }.max()
        // A further key begins where the others are on a new day.
        var climb = Climb(day: today(), key: key, start: max(start, (limits ?? 0) * push.begins / 100), before: tempo(id, key), old: own?.limit, tried: own?.tried, slips: own?.slips ?? [], fails: own?.failed ?? 0, most: most, limit: limit, least: least, per: per, reads: reads, push)
        if isHeld { climb.isHeld = true }
        return climb
    }

    /// The same for what is chosen by hand, up to the tempo `most` that is set, however fast. What was begun today for another one, or was clean there, begins anew.
    func climb(_ id: String, _ keys: [Int], start: Int, upTo most: Int, least: Int = 0, reads: Bool = true, _ push: Push) -> Climb? {
        let other = keys.first { key in climbs["\(id):\(key)"].map { $0.day == today() && $0.most != most && (!$0.isOver || $0.isLearned) } ?? false }
        guard let key = other, case let own = last["\(id):\(key)"] else { return climb(id, keys, start: start, most: most, limit: most, least: least, reads: reads, push) }
        return Climb(day: today(), key: key, start: start, before: tempo(id, key), old: own?.limit, tried: own?.tried, slips: own?.slips ?? [], fails: own?.failed ?? 0, most: most, limit: most, least: least, reads: reads, push)
    }

    /// What had its turn today, or rests for longer, is played all the same: nothing of it is kept. Those of its keys that came today, or else the one that waited longest,
    /// each once; `had`: "major:run:7", these were played so already.
    func climb(anyway id: String, _ keys: [Int], start: Int, most: Int = Climb.unlimited, limit: Int = Climb.fastest, least: Int = 0, per: Double = 1, had: Set<String>, _ push: Push) -> Climb? {
        let open = keys.filter { !isUnfit("\(id):\($0)") }, came = open.filter { climbs["\(id):\($0)"]?.day == today() }
        let all = came.isEmpty ? open.min { last["\(id):\($0)"]?.day ?? -1 < last["\(id):\($1)"]?.day ?? -1 }.map { [$0] } ?? [] : came
        guard let key = all.first(where: { !had.contains("\(id):\($0)") }) else { return nil }
        let own = last["\(id):\(key)"]
        var climb = Climb(day: today(), key: key, start: start, before: tempo(id, key), old: own?.limit, tried: own?.tried, slips: own?.slips ?? [], fails: own?.failed ?? 0, most: most, limit: limit, least: least, per: per, reads: false, push)
        climb.isExtra = true
        return climb
    }

    /// One of these keys was not clean on its last day, or not where it had been clean before: it comes first on the next one.
    func failed(_ id: String, _ keys: [Int]) -> Bool {
        keys.contains { last["\(id):\($0)"].map { $0.tried != nil || $0.day > 0 && $0.slips?.isEmpty == false } ?? false }
    }

    /// It was played before, in any key.
    func knows(_ id: String) -> Bool { records[id] != nil || last.keys.contains { $0.hasPrefix(id + ":") } || best.keys.contains { $0.hasPrefix(id + ":") } }

    /// How much of an exercise is there, 0 to 1: how near each key is to the tempo that is wanted, one that was not played yet by the tempo that
    /// is expected. Once it is done it fades while it is overdue.
    func share(_ id: String, _ keys: [Int], goal: Int, expected: Double = 0) -> Double {
        if let record = records[id], record.isDone { return pow(2, -Double(max(0, today() - record.due)) / Double(2 * max(1, record.gap))) }
        return keys.reduce(0) { $0 + min(1, (last["\(id):\($1)"].map { Double($0.tempo) } ?? expected) / Double(goal)) } / Double(max(1, keys.count))
    }

    /// An exercise of the automatic mode was put away: is it done, stuck, or on its way? `gaps`: the days until it comes back once it is done, at first, and after so many
    /// days and so many more that it was late. `stuck`: after so many turns that brought nothing it rests for so many days; `rounds`: it takes so many until each key had one. `isEnough`: it
    /// makes room for others already, with which it takes turns. `days`: on so many days each key has to be clean at its tempo; none: it is not done yet, however fast. `onAll`: the keyboard has all 88 keys, and so the exercise all its keys.
    func settle(_ id: String, _ keys: [Int], goal: Int, days: Int?, isEnough: Bool = false, gaps: (first: Int, next: (_ days: Int, _ late: Int) -> Int), stuck: (turns: Int, days: Int), rounds: Int = 1, onAll: Bool = true) {
        var record = records[id] ?? Record()
        let day = today(), before = record.count ?? record.turns.count
        let longer = record.gap > 0 ? gaps.next(record.gap, day - record.due) : gaps.first
        let isFast = keys.allSatisfy { tempo(id, $0) ?? 0 >= goal }, isThere = isFast && (record.isDone || days.map { days in keys.allSatisfy { last["\(id):\($0)"]?.goals ?? 0 >= days } } ?? false)
        if isFast { record.atGoal = (record.atGoal ?? 0) + 1 }
        record.only = !isThere || onAll || record.isDone && record.only == nil ? nil : Set(keys).union(record.only ?? []).sorted()
        if isThere {
            record.gap = record.isDone ? longer : gaps.first
            (record.isDone, record.turns) = (true, [])
        } else if isFast || isEnough {
            // No rest before it is perfect.
            (record.isDone, record.gap, record.turns) = (false, 0, [])
        } else {
            (record.isDone, record.gap) = (false, 0)
            record.turns = (record.turns + [keys.reduce(0) { $0 + (last["\(id):\($1)"]?.tempo ?? 0) } / max(1, keys.count)]).suffix(stuck.turns * rounds + 1)
            if isStuck(record, stuck.turns, rounds) { (record.turns, record.gap) = ([record.turns.last!], stuck.days) }
        }
        if record.opened == nil, isEnough { record.opened = day }
        record.count = before + 1
        record.due = day + max(1, record.gap)
        records[id] = record
        keepRecords()
    }

    /// It was done in the keys that a smaller keyboard has: with more of them it is at work again.
    func reopen(_ id: String) {
        guard var own = records[id] else { return }
        (own.isDone, own.gap, own.due, own.only) = (false, 0, min(own.due, today()), nil)
        records[id] = own
        keepRecords()
        log.notice("open again in more keys: \(id, privacy: .public)")
    }

    /// Notes or chords a minute that were clean in the best key of each one, of those that were played.
    var cleanest: [String: Int] {
        last.reduce(into: [:]) { out, own in
            guard own.value.day > 0, own.value.tempo > 0, let end = own.key.lastIndex(of: ":") else { return }
            out[String(own.key[..<end]), default: 0] = max(out[String(own.key[..<end])] ?? 0, own.value.tempo)
        }
    }

    /// The last day on which each one was played in any key.
    var days: [String: Int] { Dictionary(last.map { (Self.name($0.key), $0.value.day) }, uniquingKeysWith: max) }

    // MARK: The same notes

    /// Of an exercise that has several passages the one that is worked in this key.
    func number(_ id: String, _ key: Int) -> Int { numbers["\(id):\(key)"] ?? 0 }
    /// It is learned: the next one has its turn when the exercise comes back.
    func turnPage(_ id: String, _ keys: [Int]) {
        for key in keys { numbers["\(id):\(key)"] = number(id, key) + 1 }
        if isKept { Kept.set(numbers, "numbers") }
    }

    func keep(_ exercise: RhythmExercise, of item: String) {
        (bars[item], hands[item]) = (exercise, exercise.hand)
        if isKept { Kept.set(bars, "bars"); Kept.set(hands, "hands") }
    }
    func learned(bars item: String) {
        bars[item] = nil
        if isKept { Kept.set(bars, "bars") }
    }

    /// How many steps of a rhythm are learned (`Rhythm.steps`); nothing before the first one.
    func steps(_ id: String) -> Int? { numbers["\(id):0"] }
    /// One more is learned. The step after it has its turn when the rhythm comes back, and has a tempo of its own from the start; `isLast`: there is none.
    func learned(step: Int, of id: String, isLast: Bool) {
        numbers["\(id):0"] = step + 1
        if !isLast, let own = last["\(id):0"] { last["\(id):0"] = Last(tempo: 0, day: own.day, isOver: own.isOver, goals: own.goals) }
        guard isKept else { return }
        Kept.set(numbers, "numbers"); Kept.set(last, "lastSpeeds")
    }

    /// Bars that are chosen by hand and learned make room for others, which begin as anything new.
    func renew(_ id: String, _ key: Int) {
        let name = "\(id):\(key)"
        (climbs[name], last[name], best[name]) = (nil, nil, nil)
        learned(bars: id)
        guard isKept else { return }
        Kept.set(climbs, "climbs"); Kept.set(last, "lastSpeeds"); Kept.set(best, "speeds")
    }

    /// The check-up passed it at this tempo. It was not played there: the first mistake up to it is no slip.
    func take(_ id: String, _ keys: [Int], tempo: Int, due: Int, _ push: Push) {
        for key in keys where last["\(id):\(key)"] == nil { last["\(id):\(key)"] = Last(tempo: tempo, day: 0, isOver: false, slips: Array(repeating: tempo, count: push.slips - 1)) }
        records[id] = Record(due: due, opened: today())
        keepRecords()
        if isKept { Kept.set(last, "lastSpeeds") }
    }

    // MARK: Too easy, too hard (Levels.swift)

    /// These keys count as clean at the tempo that is wanted, on as many days as that takes; with `all` of its keys there it is done. They were not played there: the first mistake up to it is no slip.
    func know(_ id: String, _ keys: [Int], of all: [Int], goal: Int, days: Int, gap: Int, onAll: Bool, _ push: Push) {
        for key in keys {
            let name = "\(id):\(key)", old = last[name]
            last[name] = Last(tempo: max(goal, old?.tempo ?? 0), day: today(), isOver: true, slips: Array(repeating: goal, count: max(0, push.slips - 1)), goals: max(days, old?.goals ?? 0))
            climbs[name] = nil
        }
        if !all.isEmpty, all.allSatisfy({ last["\(id):\($0)"]?.goals ?? 0 >= days }) {
            var own = records[id] ?? Record()
            (own.isDone, own.turns, own.gap, own.due, own.atGoal, own.only) = (true, [], gap, today() + gap, max(days, own.atGoal ?? 0), onAll ? nil : all.sorted())
            own.count = (own.count ?? 0) + 1
            records[id] = own
        }
        keepAll()
    }

    /// One that comes for one day has had it.
    func know(once id: String) {
        guard records[id] == nil else { return }
        records[id] = Record(due: today() + 1, count: 1)
        keepRecords()
    }

    /// It is at work again in these keys, today: from the tempo at which it was clean on.
    func rework(_ id: String, _ keys: [Int], isOnce: Bool = false) {
        for key in keys {
            let name = "\(id):\(key)"
            climbs[name] = nil
            if var own = last[name] {
                (own.isOver, own.goals) = (false, nil)
                last[name] = own
            }
        }
        if isOnce { records[id] = nil } else if var own = records[id] {
            (own.isDone, own.turns, own.gap, own.due, own.atGoal, own.only) = (false, [], 0, min(own.due, today()), nil, nil)
            records[id] = own
        }
        keepAll()
    }

    /// It comes again today, slower, as one that was never clean; `false`: it was at the slowest tempo, and rests until tomorrow. Without that tempo it never
    /// rests: what is chosen by hand may be all that there is.
    @discardableResult func slow(_ id: String, _ key: Int, from tempo: Int, slowest: Int? = nil) -> Bool {
        let name = "\(id):\(key)", isLast = slowest.map { tempo <= $0 } ?? false, fails = max(1, last[name]?.failed ?? 0)
        rework(id, [key])
        last[name] = Last(tempo: 0, day: today(), isOver: isLast, tried: tempo, fails: fails)
        keepAll()
        return !isLast
    }

    /// The way back to how all of it stood.
    func remember() -> () -> Void {
        let old = (best, last, climbs, numbers, bars, hands), more = (records, spots)
        return { [weak self] in
            guard let self else { return }
            ((best, last, climbs, numbers, bars, hands), (records, spots)) = (old, more)
            keepAll()
            guard isKept else { return }
            Kept.set(best, "speeds"); Kept.set(numbers, "numbers"); Kept.set(bars, "bars"); Kept.set(hands, "hands"); Kept.set(spots, "spots")
        }
    }

    private func keepAll() {
        keepRecords()
        guard isKept else { return }
        Kept.set(last, "lastSpeeds"); Kept.set(climbs, "climbs")
    }

    // MARK: A smaller part

    func note(_ places: [(place: Int, hand: Int)], of id: String, _ key: Int) {
        guard !places.isEmpty else { return }
        spots["\(id):\(key)"] = ((spots["\(id):\(key)"] ?? []) + places.map { [$0.place, $0.hand] }).suffix(30)
        if isKept { Kept.set(spots, "spots") }
    }

    /// Where it goes wrong most, in this key or in all of them, with the notes beside it; and in which hand, if nearly always in the same.
    func spot(_ id: String, _ key: Int? = nil) -> (place: Int, hand: Int)? {
        let own = key.flatMap { spots["\(id):\($0)"] } ?? spots.filter { $0.key.hasPrefix(id + ":") }.flatMap(\.value)
        guard !own.isEmpty else { return nil }
        func count(_ place: Int) -> Int { own.reduce(0) { $0 + (abs($1[0] - place) < 2 ? 1 : 0) + ($1[0] == place ? 1 : 0) } }
        let right = Double(own.filter { $0[1] == 0 }.count) / Double(own.count)
        return (Set(own.map { $0[0] }).sorted().max { count($0) < count($1) }!, right > 0.8 ? 0 : right < 0.2 ? 1 : 2)
    }

    /// Whether the last turns of it, so many, brought nothing.
    func isStuck(_ id: String, _ turns: Int, _ rounds: Int = 1) -> Bool { records[id].map { !$0.isDone && isStuck($0, turns, rounds) } ?? false }
    /// So many turns count as one in which each key had its own.
    private func isStuck(_ own: Record, _ some: Int, _ rounds: Int) -> Bool {
        let turns = some * rounds
        return turns > 0 && own.turns.count > turns && Double(own.turns.last!) < 1.05 * Double(own.turns[own.turns.count - 1 - turns])
    }

    /// A smaller part of it comes in its place from tomorrow on.
    func shorten(_ id: String) {
        records[id + "~part"] = Record(due: today() + 1)
        keepRecords()
    }

    /// The whole of it again: tomorrow, or after a rest.
    func lengthen(_ id: String, after days: Int = 1) {
        let part = id + "~part"
        records[part] = nil
        climbs = climbs.filter { !$0.key.hasPrefix(part + ":") }
        last = last.filter { !$0.key.hasPrefix(part + ":") }
        spots = spots.filter { !$0.key.hasPrefix(id + ":") }
        var own = records[id] ?? Record()
        (own.turns, own.due) = (own.turns.suffix(1), today() + days)
        records[id] = own
        keepRecords()
        guard isKept else { return }
        Kept.set(last, "lastSpeeds"); Kept.set(climbs, "climbs"); Kept.set(spots, "spots")
    }

    /// It comes again after so many days.
    func rest(_ id: String, days: Int) {
        records[id, default: Record()].due = today() + days
        keepRecords()
    }

    private func keepRecords() { if isKept { Kept.set(records, "records") } }

    /// What was deleted begins from the start if it comes again. `gone`: asked of the name of the exercise, without a key.
    func forget(_ gone: (String) -> Bool) {
        func name(_ id: String) -> String { String(id.prefix { $0 != "~" }) }
        (best, last) = (best.filter { !gone(name(Self.name($0.key))) }, last.filter { !gone(name(Self.name($0.key))) })
        (climbs, records) = (climbs.filter { !gone(name(Self.name($0.key))) }, records.filter { !gone(name($0.key)) })
        (turns, stops) = (turns.filter { !gone(name(Self.name($0.key))) }, stops.filter { !gone($0.key) })
        keepWalls()
        guard isKept else { return }
        Kept.set(best, "speeds"); Kept.set(last, "lastSpeeds"); Kept.set(climbs, "climbs"); Kept.set(records, "records")
    }

    /// Keeps where it stands, after every round. `clean`: the tempo that was clean just now; whether that was never so fast before.
    func keep(_ climb: Climb, of id: String, clean: Int?) -> Bool {
        let key = "\(id):\(climb.key)"
        climbs = climbs.filter { $0.value.day == climb.day }
        climbs[key] = climb
        if var own = climb.kept {
            let before = last[key]
            // Days at a slower goal are none at this one.
            own.goals = (100 * (before?.tempo ?? 0) >= 99 * climb.end ? before?.goals ?? 0 : 0) + (climb.isOver && climb.isHeld != true && 100 * (climb.fastest ?? 0) >= 99 * climb.end ? 1 : 0)
            last[key] = own
        }
        let isBest = clean ?? 0 > best[key]?.tempo ?? 0
        if isBest { best[key] = Best(tempo: clean!, at: .now) }
        if isKept {
            Kept.set(climbs, "climbs")
            Kept.set(last, "lastSpeeds")
            if isBest { Kept.set(best, "speeds") }
        }
        return isBest
    }
}
