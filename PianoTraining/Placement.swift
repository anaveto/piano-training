import Foundation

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
    /// Technique: how many of the groups were done at the start, and how many there are.
    var low = 0, high: Int
    /// Technique: the fastest of each group that was clean, and the slowest that was not, in notes a minute.
    struct Run: Codable, Equatable { var clean: Double?, failed: Double? }
    var runs: [String: Run]?
    /// Technique, after those: of the leaps in their order, up to which one all went well, and the first that did not.
    var passed: Int?, failed: Int?
    var questions = 0
    /// What was asked, so that nothing comes twice, and what was not right.
    var asked: Set<String> = [], missed: Set<String> = []
    /// What went well; nothing in a check-up of an older version.
    var good: Set<String>?
    /// One question as it stands on the page. Its answer counts for what it asked, whatever was asked after it. `level`: of reading, that it was looked for at.
    struct Question: Equatable { let item: String; var isHard = false, speed = 0.0, level: Double? }
    /// Sight reading of extracts: the level that each exercise showed.
    var levels: [Double] = []
    /// The last one was so easy that it only tells of a level at least.
    var isLeast: Bool?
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
    var awaitsPlacement: Bool { isPlacing || (isUntouched || isOutdated || lacksSpeeds || lacksLeaps) && Self.checksUp && ![.passages, .performing].contains(subject) }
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
        // A whole tune takes too long for a check-up: it comes when its phrases, or its parts, go well.
        for item in path where !(hasWholes && Quiz.isWhole(item)) && (subject != .leads || Leads.split(item)?.way.isWhole != true) {
            let own = kind(of: item)
            // A song is played, not taken as learned with another one.
            if subject == .solo, SoloWay(rawValue: own)?.isOnSongs == true { continue }
            // Which of two is wrong is asked with the place of it, and one's own playing is not there to order.
            if subject == .mistakes, ["which", "own"].contains(own) { continue }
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
    /// An exercise is no luck, nor are version, place and kind of a mistake, and notes are counted together.
    private func sure(_ item: String) -> Int { subject.isPlayed || isNote(item) || subject == .mistakes ? 1 : 2 }
    /// A single note, or some in a row.
    private func isNote(_ item: String) -> Bool { subject == .notes && Quiz.kind(item) == nil }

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
    /// Which of them is asked next, in growing steps while they go well, then between the last two; nothing when it is found, within `slack` of them.
    private func rung(_ own: Placement, slack: Int = 2) -> Int? {
        let passed = own.passed ?? -1
        guard let failed = own.failed else { return passed + 1 < leaps.count ? min(leaps.count - 1, 2 * passed + 2) : nil }
        return failed - passed > slack ? (failed + passed) / 2 : nil
    }
    /// How fast an exercise of the check-up comes: faster until it is not clean any more, then in between; leaps as fast as it takes for the next ones to come in.
    func placingSpeed(_ group: String) -> Double {
        expected.map { placingSpeed(group, $0) } ?? speed(group)
    }
    private func placingSpeed(_ group: String, _ own: Placement) -> Double {
        if Drill(group)?.form == .reach { return Double(goal(group) * settings.technique.opens) / 100 }
        let isFirst = probes.dropFirst(own.low).first == group
        // The others begin where the first one was clean, not below it.
        guard let run = runs(own)[group] else { return isFirst ? speed(group) : min(Double(goal(group)), speed(group) / 0.9) }
        guard let clean = run.clean else { return max(20, 0.7 * run.failed!) }
        // The first group from far below, the others from where it was clean.
        return run.failed.map { ($0 * clean).squareRoot() } ?? min(Double(goal(group)), (isFirst ? 2 : 1.5) * clean)
    }

    /// One that version 32 began has what was clean last of the group that was asked.
    private func runs(_ own: Placement) -> [String: Placement.Run] {
        own.runs ?? (own.low < probes.count ? own.levels.last.map { [probes[own.low]: .init(clean: $0)] } : nil) ?? [:]
    }
    /// The groups and the leap that still have something to ask; `isFine`: to be found more exactly than it takes.
    private func open(_ own: Placement, isFine: Bool = false) -> [String] {
        let runs = runs(own)
        return probes.dropFirst(own.low).filter { group in
            guard let run = runs[group] else { return true }
            // Not even slowly: that is all.
            guard let clean = run.clean else { return run.failed! >= 45 }
            return clean < 0.99 * Double(goal(group)) && run.failed ?? .infinity > (isFine ? 1.15 : 1.5) * clean
        } + (rung(own, slack: isFine ? 1 : 2).map { [leaps[$0]] } ?? [])
    }

    /// Counts an exercise of the check-up of Technique. What was clean last is its speed.
    func placed(drill group: String, _ share: Double) {
        guard var own = placement else { return log.notice("not counted: \(group, privacy: .public), the check-up is over") }
        count(.init(item: group, speed: answers?.speed ?? placingSpeed(group)), share, in: &own)
        placement = own
        if let run = own.runs?[group] { reach(group, run.clean ?? max(20, 0.7 * run.failed!)) }
        log.notice("check-up \(group, privacy: .public) \(share): leaps up to \(own.passed.map(String.init) ?? "none yet", privacy: .public), not \(own.failed.map(String.init) ?? "known", privacy: .public); at \(self.answers?.speed ?? self.placingSpeed(group)) notes a minute, \(self.settings.placeShare) % asked, clean \(own.runs?[group]?.clean ?? 0), failed \(own.runs?[group]?.failed ?? 0)")
        closeCheckUp()
    }

    /// Ends it when nothing is left to ask. What stands on the page is still played.
    func closeCheckUp() { if waiting.isEmpty, let placement, isDecided(placement) { finishPlacing() } }
    /// Nothing more is asked, whatever stands on the page.
    var isDecided: Bool { placement.map(isDecided) ?? true }

    /// One that cannot be played takes this one with it: of the same kind, or no easier.
    func takes(_ own: Placement.Question, _ other: Placement.Question) -> Bool {
        if let level = own.level { return other.level ?? 0 >= level }
        guard subject == .technique, let group = Drill.split(own.item)?.group, let next = Drill.split(other.item)?.group else { return kind(of: own.item) == kind(of: other.item) }
        guard let rung = leaps.firstIndex(of: group), let wider = leaps.firstIndex(of: next) else { return group == next }
        return wider >= rung
    }

    private func count(_ question: Placement.Question, _ share: Double, isUnknown: Bool = false, in own: inout Placement) {
        own.questions += 1
        guard subject == .technique else { return count(kind: question, share, isUnknown, in: &own) }
        let group = Drill.split(question.item)?.group ?? question.item
        if !probes.contains(group), let rung = leaps.firstIndex(of: group) {
            // Read at first sight: a slip or two are no failure. A wider one that goes well says more than a narrower one that did not.
            if share >= 0.85 {
                own.passed = max(own.passed ?? -1, rung)
                if own.failed ?? .max < own.passed! { own.failed = nil }
            } else if rung > own.passed ?? -1 { own.failed = min(own.failed ?? rung, rung) }
            return
        }
        var runs = runs(own), run = runs[group] ?? .init()
        if share >= clean { run.clean = max(run.clean ?? 0, question.speed) } else { run.failed = min(run.failed ?? .infinity, question.speed) }
        runs[group] = run
        own.runs = runs
    }

    /// Nothing is left to ask.
    private func isDecided(_ own: Placement) -> Bool {
        if subject == .technique { return open(own).isEmpty }
        if readsLevels { return own.levels.count >= 10 || own.levels.count >= 4 && own.isLeast != true && abs(own.levels.suffix(2).first! - own.levels.last!) <= 1 }
        return own.isOver || own.questions >= most
    }

    /// As it will stand when all that is on the page went well: what comes next is asked of that. In reading each is taken to show the level that was found, or
    /// a higher one while all was easy.
    private var expected: Placement? {
        guard var own = placement else { return nil }
        let rises = own.levels.isEmpty ? 1 : own.isLeast == true ? 1.5 : 0
        for question in waiting {
            guard readsLevels, let level = question.level else { count(question, 1, in: &own); continue }
            own.questions += 1
            own.good = (own.good ?? []).union([question.item])
            own.levels.append(min(10, level + rises))
        }
        return own
    }

    /// Technique: a group, with the leaps as one; which of them comes, or how fast, hangs on the one before it.
    private func way(_ group: String) -> Int { probes.firstIndex(of: group) ?? probes.count }

    /// How likely it goes well: hardly beyond what did not, as likely as not between the two; at first more likely, but for a group that began near its limit.
    private func chance(_ question: Placement.Question, _ own: Placement) -> Double {
        let group = Drill.split(question.item)!.group
        guard let index = probes.firstIndex(of: group) else { return own.failed.map { leaps.firstIndex(of: group) ?? 0 > $0 ? 0.05 : 0.5 } ?? 0.7 }
        let run = runs(own)[group]
        if let failed = run?.failed { return question.speed >= failed ? 0.05 : 0.5 }
        return index == own.low ? 0.7 : run?.clean == nil ? 0.6 : 0.3
    }

    /// The first group is not found yet: the others begin at its speed.
    private func isFirst(_ own: Placement) -> Bool { own.low < probes.count && open(own).contains(probes[own.low]) }

    /// Technique: what is asked next, that which will most likely be needed, whatever the answers to what stands there: at first the first group and the leaps in
    /// turns, then the other groups, too. When hardly any will be, one that makes the result finer.
    private func probed(after last: Int) -> (group: String, speed: Double)? {
        guard let own = placement, let all = expected else { return nil }
        let ways = probes.count + 1, isFirst = isFirst(own)
        var best: (group: String, speed: Double)?, most = (0.0, 0)
        for number in 1...ways {
            let way = (last + number) % ways, standing = waiting.filter { self.way(Drill.split($0.item)!.group) == way }
            // All that may come of them.
            var outcomes = [(own: own, share: 1.0)], needed: [String: (group: String, speed: Double, share: Double)] = [:]
            for question in standing.prefix(6) {
                outcomes = outcomes.flatMap { outcome in
                    let right = chance(question, outcome.own)
                    return [(1.0, right), (0, 1 - right)].map { score, share in var own = outcome.own; count(question, score, in: &own); return (own, outcome.share * share) }
                }
            }
            for outcome in outcomes {
                guard let group = open(outcome.own).first(where: { self.way($0) == way }) else { continue }
                let speed = placingSpeed(group, outcome.own), name = "\(group) \(Int(speed))"
                needed[name] = (group, speed, outcome.share * (isFirst && way < probes.count && way != own.low ? 0.1 : 1) + (needed[name]?.share ?? 0))
            }
            if let next = needed.values.max(by: { ($0.share, $0.speed) < ($1.share, $1.speed) }), (next.share, -standing.count) > most { (best, most) = ((next.group, next.speed), (next.share, -standing.count)) }
        }
        if best != nil, isFirst || most.0 >= 0.25 { return best }
        return open(all, isFine: true).first.map { ($0, placingSpeed($0, all)) } ?? best
    }

    /// There is another question. Until the answers tell that it is over two more stand there. What may be too hard stands there in small numbers, the one that is
    /// played and the one just over among them: four while nothing was right yet, or the first group of Technique not found; five in reading.
    var asksMore: Bool {
        guard let own = placement, !isDecided(own), let next = expected else { return false }
        if subject == .technique { return waiting.count < (isFirst(own) ? 4 : max(4, open(own).count + 1)) && probed(after: 0) != nil }
        if readsLevels { return waiting.count < (isDecided(next) ? 4 : 5) }
        guard next.questions < most, next.plan?.contains(where: { next.kinds?[$0]?.verdict == nil }) == true else { return false }
        return waiting.count < 4 || own.good?.isEmpty == false && !isDecided(next)
    }

    func startCheckUp() {
        guard ![.passages, .performing].contains(subject), !path.isEmpty else { return }
        placement = Placement(rungs: subject == .technique ? probes.count : 0, size: path.count)
        if hasKinds { (placement!.plan, placement!.kinds) = (plan, [:]) }
        // One half of it was there before: the speeds, or the leaps.
        if lacksSpeeds { if askedLeaps { placement!.failed = -1 } } else if lacksLeaps { placement!.low = placement!.high }
        log.notice("check-up of \(self.subject.rawValue, privacy: .public) begins, kinds \((self.placement?.plan ?? []).joined(separator: " "), privacy: .public)")
    }

    /// The next question of the check-up. `Course.next` asks for it.
    func nextPlaced(_ last: String?) -> String? {
        closeCheckUp()
        guard let own = expected else { return nil }
        guard own.size == path.count, !hasKinds || own.plan != nil else {
            log.notice("check-up of \(self.subject.rawValue, privacy: .public) from the start: it was made for \(own.size) items, now there are \(self.path.count)")
            startCheckUp()
            return nextPlaced(last)
        }
        if subject == .technique {
            guard let (group, speed) = probed(after: (waiting.last?.item ?? last).flatMap(Drill.split).map { way($0.group) } ?? probes.count) else { return nil }
            // In the keys with few signs, one after the other.
            let all = keysOf[group] ?? [], item = "\(group):\(all[own.questions % min(5, all.count)])"
            asks = .init(item: item, speed: speed)
            log.notice("check-up asks \(item, privacy: .public) at \(speed) notes a minute")
            return item
        }
        var isHarder = false
        let part: [String]
        if readsLevels { part = easiest(own) } else {
            let (name, isHard) = own.target
            guard let items = kinds.first(where: { $0.name == name })?.items else { return nil }
            let easy = Self.easy(items)
            isHarder = isHard
            // The first question of a kind is its easiest one, as the training would begin.
            part = isHard && easy < items.count ? Array(items[max(easy, items.count / 2)...]) : own.kinds?[name]?.easy ?? 0 == 0 ? [items[0]] : Array(items[..<easy])
        }
        let item = part.filter { !own.asked.contains($0) && $0 != last }.randomElement() ?? part.filter { $0 != last }.randomElement() ?? part.randomElement()!
        (placement!.isHard, asks) = (isHarder, .init(item: item, isHard: isHarder, level: placedLevel))
        placement!.asked.insert(item)
        log.notice("check-up asks \(self.name(item), privacy: .public)\(isHarder ? ", harder" : "", privacy: .public)\(self.placedLevel.map { ", level \($0)" } ?? "", privacy: .public); \(own.questions) answered")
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
        guard let own = expected, readsLevels else { return nil }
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
        guard var own = placement, path.contains(item) else { return log.notice("not counted: \(item, privacy: .public), \(self.placement == nil ? "the check-up is over" : "it is not in the path", privacy: .public)") }
        let isHard = answers?.isHard ?? own.isHard ?? false, name = kind(of: item)
        count(.init(item: item, isHard: isHard, level: level), share, isUnknown: isUnknown, in: &own)
        placement = own
        if !readsLevels { log.notice("check-up \(self.name(item), privacy: .public) \(share): \(name, privacy: .public) \(isHard ? "harder" : "easy", privacy: .public), verdict \(own.kinds?[name]?.verdict.map(String.init) ?? "open", privacy: .public)") } else {
            log.notice("check-up \(self.name(item), privacy: .public) \(share) at level \(level ?? 0): levels \(own.levels, privacy: .public), \(self.settings.placeShare) % asked")
        }
        closeCheckUp()
    }

    private func count(kind question: Placement.Question, _ share: Double, _ isUnknown: Bool, in own: inout Placement) {
        let item = question.item, isHard = question.isHard
        if 100 * share < Double(settings.placeShare) { own.missed.insert(item) } else { own.good = (own.good ?? []).union([item]) }
        if let level = question.level, readsLevels {
            // Ten per cent less are about one level more.
            own.levels.append(min(10, max(lowest, level + (share >= 0.97 ? 2.5 : max(-3, min(1.5, (share - 0.85) / 0.1))))))
            own.isLeast = share >= 0.97 && level < 7.5
            return
        }
        let name = kind(of: item), isOnly = !path.contains { $0 != item && kind(of: $0) == name }
        var state = own.kinds?[name] ?? Placement.Kind()
        let isRight = share >= (subject.isPlayed ? Double(settings.placeShare) / 100 : 1)
        if isHard { (state.hard, state.hardRight) = (state.hard + 1, state.hardRight + (isRight ? 1 : 0)) } else { (state.easy, state.easyRight) = (state.easy + 1, state.easyRight + (isRight ? 1 : 0)) }
        // A note can be found by chance: there it takes two. An exercise takes long: two of a kind are enough.
        let right = state.easyRight + state.hardRight
        // Where two harder ones have to be right, two have to be wrong as well: one may be a slip.
        let sure = sure(item), isTooHard = sure > 1 ? state.hard - state.hardRight > 1 : state.hard > (subject.isPlayed && state.easy > 0 ? 0 : 1)
        state.verdict = right > (isNote(item) ? 1 : 0) && (state.hardRight >= sure || isOnly) ? 2 : isTooHard ? state.easyRight > 0 ? 1 : 0
            : state.easy > state.easyRight && (state.easy + state.hard - right > 1 || subject.isPlayed && share < 0.65 && !isHard) ? 0 : nil
        if isUnknown { state.verdict = state.easyRight > 0 ? 1 : isHard && state.easy == 0 ? nil : 0 }
        own.kinds?[name] = state
    }

    /// The check-up is over, or was broken off: then what was passed counts.
    func finishPlacing() {
        guard let own = placement else { return }
        placement = nil
        if subject == .technique {
            if own.runs == nil, let last = own.levels.last { reach(probes[min(own.low, probes.count - 1)], last) }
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
        let all = kinds, isWhole = own.plan?.allSatisfy { own.kinds?[$0]?.verdict != nil } == true, verdicts = all.map { own.kinds?[$0.name].flatMap { $0.verdict ?? ($0.easyRight > 0 ? 1 : $0.hard > $0.hardRight ? 0 : nil) } }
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
        if subject == .mistakes { passed.formUnion(path.filter { $0.hasPrefix("which:") && passed.contains($0.replacing("which:", with: "place:")) }) }
        passed.subtract(own.missed)
        settled(path.filter(passed.contains), first: unasked, isWhole: isWhole || own.isOver || own.questions >= most)
        log.notice("check-up of \(self.subject.rawValue, privacy: .public) over after \(own.questions): \(passed.count) of \(self.path.count), not known \(own.unknown.joined(separator: " "), privacy: .public)")
    }

    func leaveCheckUp() { if isPlacing { finishPlacing() } else { settled([]) } }

    /// Where the training begins after a check-up.
    var begins: String {
        if readsLevels, let level = levels.values.max() { return "sight reading begins at \(Scale.reading.words(level))" }
        if subject == .technique { return "scales go at \(Int(speed("major:run"))) notes a minute; what is new begins at \(settings.push.firstTempo) beats a minute" }
        let firm = path.filter(isFirm).count
        return "\(firm) of \(path.count) taken as learned, each comes back on two days" + (upcoming.map { "; next: \(name($0))" } ?? "")
    }

    /// How far it is: the steps of the path that are settled, passed or not; of reading how many levels are found.
    var placingLeft: Practice.Left? {
        guard let own = placement else { return nil }
        if readsLevels { return .init(share: Double(own.levels.count) / 10, text: "exercise \(own.questions + 1) of 4 to 10") }
        let all = own.plan?.count ?? probes.count + min(1, leaps.count), open = own.plan.map { $0.filter { own.kinds?[$0]?.verdict == nil }.count } ?? open(own).count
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
