import SwiftUI

/// A check-up: it finds in a few minutes what someone knows, kind by kind: kinds of chords, of questions, of rhythms, ways of playing. It
/// begins with the easiest. While that is right, one harder question tells of a whole kind; after a wrong one comes an easier one of the
/// same kind. So one kind that is missing is found among all that are known, and after a few unknown ones in a row it ends. What was
/// passed comes back on two other days, a few items a day, first of the kinds that were not asked, and is known when it is right on both.
struct Placement: Codable, Equatable {
    /// What was asked of a kind: easy and harder questions, and those that were right. `verdict`: 0 unknown, 1 its beginning, 2 all of it.
    struct Kind: Codable, Equatable { var easy = 0, easyRight = 0, hard = 0, hardRight = 0, verdict: Int? }

    /// The kinds that are asked, in their order, and what came of them.
    var plan: [String]?
    var kinds: [String: Kind]?
    /// Of the kind that is asked now, whether the question is a harder one.
    var isHard: Bool?
    /// Technique: the group that is asked now, and how many there are.
    var low = 0, high: Int
    /// Technique, after those: of the leaps in their order, up to which one all went well, and the first that did not.
    var passed: Int?, failed: Int?
    var questions = 0
    /// What was asked, so that nothing comes twice, and what was not right.
    var asked: Set<String> = [], missed: Set<String> = []
    /// What went well; nothing in a check-up of an older version.
    var good: Set<String>?
    /// Sight reading of extracts: the level that each exercise showed.
    var levels: [Double] = []
    /// The items in the path when it began.
    let size: Int

    init(rungs: Int, size: Int) { (high, self.size) = (rungs, size) }
}

extension Course {
    /// One at the very start of each training.
    static var checksUp: Bool { UserDefaults.standard.object(forKey: "checkUp") == nil || UserDefaults.standard.bool(forKey: "checkUp") }

    var isPlacing: Bool { placement != nil }
    /// What the line above an exercise says of it.
    func remark(_ item: String) -> String? { isPlacing ? "check-up" : isNew(item) ? "new" : nil }
    /// One comes the next time that the training begins.
    var awaitsPlacement: Bool { isPlacing || (isUntouched || isOutdated || lacksSpeeds || lacksLeaps) && Self.checksUp && subject != .passages }
    /// Chord notation: major and minor chords can be read, from which playing by chord symbols begins.
    var readsChords: Bool {
        let first = path.filter { ["", "m"].contains(Chord(id: $0)?.type.rawValue) }
        return first.filter(isFirm).count >= min(8, first.count)
    }
    private var readsLevels: Bool { subject == .keys && !settings.reading.isBookAlone }
    /// The check-up goes by kinds; Technique by speeds, and extracts by levels.
    var hasKinds: Bool { !climbs && !readsLevels }

    /// The kinds of the path in the order in which they come in, with their items, the easy ones first.
    private var kinds: [(name: String, items: [String])] {
        var order: [String] = [], all: [String: [String]] = [:]
        for item in path {
            let own = kind(of: item)
            if all[own] == nil { order.append(own) }
            all[own, default: []].append(item)
        }
        return order.map { ($0, all[$0]!) }
    }

    /// So many kinds are asked: the first ones all, and of the others one in each stretch, that with the most in it.
    private var plan: [String] {
        let all = kinds, most = subject.isPlayed ? 12 : 30, first = most / 2
        guard all.count > most else { return all.map(\.name) }
        let size = Double(all.count - first) / Double(most - first)
        return all[..<first].map(\.name) + (0..<most - first).map { number in
            let part = all[first + Int(Double(number) * size)..<first + Int(Double(number + 1) * size)]
            return part.first { $0.items.count == part.map(\.items.count).max() }!.name
        }
    }

    private var most: Int { subject.isPlayed ? settings.placeExercises : settings.placeQuestions }
    /// So many harder questions have to be right before a whole kind is taken as learned: one alone may be luck, or the one that is known.
    /// An exercise is no luck, and notes are counted together.
    private var sure: Int { subject.isPlayed || subject == .notes ? 1 : 2 }

    /// The items of a kind that count as easy; the rest are the harder ones.
    private static func easy(_ items: [String]) -> Int { items.count < 4 ? 1 : max(3, items.count / 4) }

    /// Technique: how fast each of these goes, a scale, an arpeggio, chords, octaves; all else begins from there.
    var probes: [String] {
        // The easiest first.
        let some = ["major:five", "major:run", "M:run", "M:solid", "major:octaves"].filter { keysOf[$0] != nil }
        return some.isEmpty ? Array(parts.compactMap { patterns[$0]?.first }.prefix(4)) : some
    }

    /// The leaps, the easy ones first.
    var leaps: [String] { patterns[Drill.Family.leaps.rawValue] ?? [] }
    /// Which of them is asked next, in growing steps while they go well, then between the last two; nothing when it is found.
    private func rung(_ own: Placement) -> Int? {
        let passed = own.passed ?? -1
        guard let failed = own.failed else { return passed + 1 < leaps.count ? min(leaps.count - 1, 2 * passed + 2) : nil }
        return failed - passed > 2 ? (failed + passed) / 2 : nil
    }
    /// How fast an exercise of the check-up comes; leaps as fast as it takes for the next ones to come in.
    func placingSpeed(_ group: String) -> Double { Drill(group)?.form == .reach ? Double(goal(group) * settings.technique.opens) / 100 : speed(group) }

    /// Counts an exercise of the check-up of Technique: each comes faster until it is not clean any more. What was clean last is its speed.
    func placed(drill group: String, _ share: Double) {
        guard var own = placement else { return }
        let speed = speed(group), goal = Double(goal(group))
        own.questions += 1
        if own.low >= own.high, let rung = rung(own) {
            // Read at first sight: a slip or two are no failure.
            if share >= 0.85 { own.passed = rung } else { own.failed = rung }
            log.notice("check-up \(group, privacy: .public) \(share): leaps up to \(own.passed ?? -1), not \(own.failed ?? -1)")
            placement = own
            if self.rung(own) == nil { finishPlacing() }
            return
        }
        if share >= clean {
            if speed < 0.99 * goal {
                own.levels = [speed]
                reach(group, min(goal, 1.4 * speed))
            } else { (own.low, own.levels) = (own.low + 1, []) }
        } else if let last = own.levels.last {
            reach(group, last)
            (own.low, own.levels) = (own.low + 1, [])
        } else {
            reach(group, max(20, 0.7 * speed))
            // Not even slowly: the next one.
            if speed < 45 { own.low += 1 }
        }
        placement = own
        if own.low >= own.high, rung(own) == nil { finishPlacing() }
    }

    func startCheckUp() {
        guard subject != .passages, !path.isEmpty else { return }
        placement = Placement(rungs: subject == .technique ? probes.count : 0, size: path.count)
        if hasKinds { (placement!.plan, placement!.kinds) = (plan, [:]) }
        // One half of it was there before: the speeds, or the leaps.
        if lacksSpeeds { if askedLeaps { placement!.failed = -1 } } else if lacksLeaps { placement!.low = placement!.high }
        log.notice("check-up of \(self.subject.rawValue, privacy: .public) begins, kinds \((self.placement?.plan ?? []).joined(separator: " "), privacy: .public)")
    }

    /// The next question of the check-up. `Course.next` asks for it.
    func nextPlaced(_ last: String?) -> String? {
        guard var own = placement else { return nil }
        guard own.size == path.count, !hasKinds || own.plan != nil else {
            startCheckUp()
            return nextPlaced(last)
        }
        if subject == .technique {
            guard let group = own.low < probes.count ? probes[own.low] : rung(own).map({ leaps[$0] }) else { return nil }
            // In the keys with few signs, one after the other.
            let all = keysOf[group] ?? []
            return "\(group):\(all[own.questions % min(5, all.count)])"
        }
        let part: [String]
        if readsLevels { part = easiest(own) } else {
            let (name, isHard) = own.target
            guard let items = kinds.first(where: { $0.name == name })?.items else { return nil }
            let easy = Self.easy(items)
            own.isHard = isHard
            // The first question of a kind is its easiest one, as the training would begin.
            part = isHard && easy < items.count ? Array(items[max(easy, items.count / 2)...]) : own.kinds?[name]?.easy ?? 0 == 0 ? [items[0]] : Array(items[..<easy])
        }
        let item = part.filter { !own.asked.contains($0) && $0 != last }.randomElement() ?? part.filter { $0 != last }.randomElement() ?? part.randomElement()!
        own.asked.insert(item)
        placement = own
        return item
    }

    /// Of reading by levels: the keys with the fewest signs first, two signs more after each exercise that went well, in the grade
    /// of the book that is nearest to the level.
    private func easiest(_ own: Placement) -> [String] {
        let all = path.compactMap { item in Self.key(item).map { (item: item, grade: $0.grade, signs: abs($0.key.sharps)) } }, level = placedLevel ?? lowest
        let most = (all.map(\.signs).min() ?? 0) + 2 * (own.good?.count ?? 0), open = all.filter { $0.signs <= most }
        let grade = open.map(\.grade).min { (abs(Self.bookLevels[$0]! - level), $0) < (abs(Self.bookLevels[$1]! - level), $1) }
        return open.filter { $0.grade == grade }.map(\.item)
    }

    /// The level at which extracts come in the check-up, an easy one first.
    var placedLevel: Double? {
        guard let own = placement, readsLevels else { return nil }
        let last = own.levels.suffix(2)
        return last.isEmpty ? lowest : last.reduce(0, +) / Double(last.count)
    }

    /// "I don't know": that is no slip, and nothing is guessed. The kind is not known, or only its beginning; of a harder question an easy one tells.
    func pass(_ item: String, level: Double? = nil) {
        guard isPlacing else { return }
        log.notice("not known: \(item, privacy: .public)")
        if subject == .technique { placed(drill: Drill.split(item)?.group ?? item, 0) } else { placed(item, 0, level: level, isUnknown: true) }
    }

    /// Counts an answer of the check-up: right or not, or the share of an exercise. `level`: of an extract.
    func placed(_ item: String, _ share: Double, level: Double? = nil, isUnknown: Bool = false) {
        guard var own = placement, path.contains(item) else { return }
        own.questions += 1
        if 100 * share < Double(settings.placeShare) { own.missed.insert(item) } else { own.good = (own.good ?? []).union([item]) }
        if let level, readsLevels {
            // Ten per cent less are about one level more.
            own.levels.append(min(10, max(lowest, level + (share >= 0.97 ? 2.5 : max(-3, min(1.5, (share - 0.85) / 0.1))))))
            let last = own.levels.suffix(2)
            placement = own
            if own.levels.count >= 10 || own.levels.count >= 4 && abs(last.first! - last.last!) <= 1 { finishPlacing() }
            return
        }
        let name = kind(of: item), isOnly = !path.contains { $0 != item && kind(of: $0) == name }
        var state = own.kinds?[name] ?? Placement.Kind()
        let isRight = share >= (subject.isPlayed ? Double(settings.placeShare) / 100 : 1), isHard = own.isHard ?? false
        if isHard { (state.hard, state.hardRight) = (state.hard + 1, state.hardRight + (isRight ? 1 : 0)) } else { (state.easy, state.easyRight) = (state.easy + 1, state.easyRight + (isRight ? 1 : 0)) }
        // A note can be found by chance: there it takes two. An exercise takes long: two of a kind are enough.
        let right = state.easyRight + state.hardRight
        // Where two harder ones have to be right, two have to be wrong as well: one may be a slip.
        let isTooHard = sure > 1 ? state.hard - state.hardRight > 1 : state.hard > (subject.isPlayed && state.easy > 0 ? 0 : 1)
        state.verdict = right > (subject == .notes ? 1 : 0) && (state.hardRight >= sure || isOnly) ? 2 : isTooHard ? state.easyRight > 0 ? 1 : 0
            : state.easy > state.easyRight && (state.easy + state.hard - right > 1 || subject.isPlayed && share < 0.65 && !isHard) ? 0 : nil
        if isUnknown { state.verdict = state.easyRight > 0 ? 1 : isHard && state.easy == 0 ? nil : 0 }
        own.kinds?[name] = state
        placement = own
        log.notice("check-up \(self.name(item), privacy: .public) \(share): \(name, privacy: .public) \(isHard ? "harder" : "easy", privacy: .public), verdict \(state.verdict.map(String.init) ?? "open", privacy: .public)")
        if own.isOver || own.questions >= most { finishPlacing() }
    }

    /// The check-up is over, or was broken off: then what was passed counts.
    func finishPlacing() {
        guard let own = placement else { return }
        placement = nil
        if subject == .technique {
            if let last = own.levels.last { reach(probes[min(own.low, probes.count - 1)], last) }
            if let passed = own.passed {
                // The hardest of them come back first.
                for (index, group) in leaps[...min(passed, leaps.count - 1)].reversed().enumerated() where Speeds.shared.records[group] == nil { take(group, due: today() + 2 + index) }
                reach(leaps[min(passed, leaps.count - 1)], placingSpeed(leaps[min(passed, leaps.count - 1)]))
            } else if own.failed == 0, let first = leaps.first { reach(first, 0.6 * placingSpeed(first)) }
            log.notice("check-up of Technique over after \(own.questions): \(self.speed("major:run")) notes a minute, leaps up to \(own.passed ?? -1) of \(self.leaps.count)")
            return settled([])
        }
        if readsLevels {
            guard !own.levels.isEmpty else { return settled([]) }
            let last = own.levels.suffix(3), level = last.reduce(0, +) / Double(last.count)
            reach(level: level)
            let passed = path.firstIndex { Self.key($0).map { Self.bookLevels[$0.grade]! > level - 0.5 } ?? true } ?? path.count
            settled(path[..<passed].filter { !own.missed.contains($0) })
            log.notice("check-up of \(self.subject.rawValue, privacy: .public) over after \(own.questions): \(passed) of \(self.path.count)")
            return
        }
        let all = kinds, isWhole = own.plan?.allSatisfy { own.kinds?[$0]?.verdict != nil } == true, verdicts = all.map { own.kinds?[$0.name].flatMap { $0.verdict ?? ($0.easyRight > 0 ? 1 : nil) } }
        // The time was over while all was still right: so may be what comes after it.
        let isLate = own.questions >= most && verdicts.compactMap { $0 }.suffix(2).allSatisfy { $0 == 2 }
        var passed: Set<String> = own.good ?? [], unasked: [String] = []
        for (index, kind) in all.enumerated() {
            if let verdict = verdicts[index] { passed.formUnion(verdict == 2 ? kind.items[...] : verdict == 1 ? kind.items[..<Self.easy(kind.items)] : []) } else {
                // One that was not asked is taken as most of the two before it and the two after it are, and asked first of all on the next day.
                let after = Array(verdicts[index...].compactMap { $0 }.prefix(2)), near = (verdicts[..<index].compactMap { $0 }.suffix(2) + after + Array(repeating: isLate ? 2 : 0, count: isWhole ? 0 : 2 - after.count)).sorted()
                guard !near.isEmpty, near[(near.count - 1) / 2] > 0 else { continue }
                passed.formUnion(near[(near.count - 1) / 2] == 2 ? kind.items[...] : kind.items[..<Self.easy(kind.items)])
                unasked.append(kind.items[Self.easy(kind.items) - 1])
            }
        }
        passed.subtract(own.missed)
        settled(path.filter(passed.contains), first: unasked, isWhole: isWhole || own.isOver || own.questions >= most)
        log.notice("check-up of \(self.subject.rawValue, privacy: .public) over after \(own.questions): \(passed.count) of \(self.path.count), not known \(own.unknown.joined(separator: " "), privacy: .public)")
    }

    func leaveCheckUp() { if isPlacing { finishPlacing() } else { settled([]) } }

    /// Where the training begins after a check-up.
    var begins: String {
        if readsLevels, let level = levels.values.max() { return "sight reading begins at level \(level.formatted(.number.precision(.fractionLength(1))))" }
        if subject == .technique { return "scales begin at \(Int(0.75 * speed("major:run"))) notes a minute" }
        let firm = path.filter(isFirm).count
        return "\(firm) of \(path.count) taken as learned, each comes back on two days" + (upcoming.map { "; next: \(name($0))" } ?? "")
    }

    /// How far it is: the steps of the path that are settled, passed or not; of reading how many levels are found.
    var placingLeft: Practice.Left? {
        guard let own = placement else { return nil }
        if readsLevels { return .init(share: Double(own.levels.count) / 10, text: "exercise \(own.questions + 1) of 4 to 10") }
        let all = own.plan?.count ?? probes.count + min(1, leaps.count), open = own.plan.map { $0.filter { own.kinds?[$0]?.verdict == nil }.count } ?? max(0, own.high - own.low) + (rung(own) == nil ? 0 : 1)
        return .init(share: 1 - Double(open) / Double(max(1, all)), text: own.plan == nil ? "\(open) of \(all) steps left" : "at most \(open) of \(all) kinds left")
    }

    var placingText: String {
        guard let own = placement else { return "" }
        return "Check-up, \(subject.isPlayed ? "exercise" : "question") \(own.questions + 1)"
    }
}

extension Placement {
    private func verdict(_ kind: String) -> Int? { kinds?[kind]?.verdict }

    /// The kind that is asked next, and whether with a harder question.
    fileprivate var target: (kind: String, isHard: Bool) {
        let plan = plan ?? []
        // After a wrong answer another one of the same kind: an easy one, and once that was right a harder one again.
        if let own = plan.first(where: { verdict($0) == nil && kinds?[$0].map { $0.easy + $0.hard > $0.easyRight + $0.hardRight } == true }) { return (own, kinds![own]!.easyRight > 0) }
        // Easy ones until two were right, and again after two kinds that are not known.
        let told = plan.compactMap(verdict), right = kinds?.values.map { $0.easyRight + $0.hardRight }.reduce(0, +) ?? 0
        if right < 2 || told.count > 1 && told.suffix(2).allSatisfy({ $0 == 0 }), let next = plan.first(where: { kinds?[$0] == nil }) { return (next, false) }
        return (plan.first { verdict($0) == nil } ?? plan.last ?? "", true)
    }

    /// Every kind is told, or so many in a row are not known that the harder ones are not either.
    fileprivate var isOver: Bool {
        let told = (plan ?? []).compactMap(verdict), unknown = told.reversed().prefix { $0 == 0 }.count
        return told.count == plan?.count || unknown >= (told.contains { $0 > 0 } ? 3 : 2)
    }

    /// The kinds that are not known, or only their beginning.
    var unknown: [String] { (plan ?? []).filter { (verdict($0) ?? 2) < 2 } }
}

/// In a check-up nobody has to guess.
struct PassButton: View {
    let course: Course
    let action: () -> Void

    var body: some View {
        if course.isPlacing { Button(course.subject.isPlayed ? "I can’t play this" : "I don’t know", action: action).buttonStyle(.bordered).font(.title3) }
    }
}
