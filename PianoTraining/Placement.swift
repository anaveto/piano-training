import Foundation

/// A check-up: it finds in a few minutes where practice begins, among the kinds of chords, of questions, of rhythms, the ways of playing. It
/// begins with the easiest and goes on in growing steps while that is right, then between the last one that was right and the first one that was not.
/// What was not asked is taken as those beside it are. What was passed comes back on two other days, a few items a day, first of the kinds that
/// were not asked, and is known when it is right on both: one that is missing among those that are known is found then.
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
    /// `isDeep`: it asks only how far into the path what goes well reaches.
    struct Question: Equatable { let item: String; var isHard = false, speed = 0.0, level: Double?, isDeep = false }
    /// Sight reading of extracts: the level that each exercise showed.
    var levels: [Double] = []
    /// The last one was so easy that it only tells of a level at least.
    var isLeast: Bool?
    /// So many in a row were tried, and hardly anything of them was played.
    var tries: Int?
    /// The items in the path when it began.
    let size: Int
    /// The share of it that the page told as done: that does not go back.
    var told: Double?
    /// How long its exercises have taken, with what is heard and read before each, and how long they are as they are written.
    var seconds: Double?, written: Double?
    /// By which rules it asks; nothing in one that a version before 35.13 began.
    var rules: Int?

    init(rungs: Int, size: Int) { (high, self.size, rules) = (rungs, size, 2) }
}

extension Course {
    /// One at the very start of each training.
    static var checksUp: Bool { UserDefaults.standard.object(forKey: "checkUp") == nil || UserDefaults.standard.bool(forKey: "checkUp") }

    /// One runs. It asks for all of the training: while one part is worked by itself it waits.
    var isPlacing: Bool { placement != nil && focus == nil && !waitsForKeys }
    /// What the line above an exercise says of it.
    func remark(_ item: String) -> String? { isPlacing ? "check-up" : isNew(item) ? "new" : nil }
    /// One comes the next time that the training begins.
    var awaitsPlacement: Bool { !waitsForKeys && (placement != nil || (isUntouched || isOutdated || lacksSpeeds || lacksLeaps || isPostponed) && Self.checksUp && subject.hasCheckUp) }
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

    /// An exercise is no luck, nor are version, place and kind of a mistake together: one tells.
    private var isSure: Bool { subject.isPlayed || subject == .mistakes }

    /// So many kinds are asked: the first ones all, and of the others one in each stretch, that with the most in it. The last rhythm of the path tells of all.
    private var plan: [String] {
        let all = kinds, most = subject.isPlayed ? 12 : 30, first = most / 2
        guard all.count > most else { return all.map(\.name) }
        let size = Double(all.count - first) / Double(most - first)
        return all[..<first].map(\.name) + (0..<most - first).map { number in
            let part = all[first + Int(Double(number) * size)..<first + Int(Double(number + 1) * size)]
            if subject == .rhythm, number == most - first - 1 { return part.last!.name }
            return part.first { $0.items.count == part.map(\.items.count).max() }!.name
        }
    }

    /// The items of a kind that count as easy; the rest are the harder ones.
    private static func easy(_ items: [String]) -> Int { items.count < 4 ? 1 : max(3, items.count / 4) }

    /// Technique: how fast each of these goes, a scale, an arpeggio, chords, octaves; all else begins from there. The easiest first.
    var probes: [String] {
        let some = ["major:five", "major:run", "M:run", "M:solid", "major:octaves"].filter { keysOf[$0] != nil }
        return some.isEmpty ? Array(parts.compactMap { patterns[$0]?.first }.prefix(4)) : some
    }

    /// The leaps, the easy ones first.
    var leaps: [String] { patterns[Drill.Family.leaps.rawValue] ?? [] }
    /// Which of them is asked next. There are over a hundred: the steps grow faster, and it is found to the half, as practice goes on from there one by one. Whoever
    /// plays the scale fast does not begin with the very first.
    private func rung(_ passed: Int, _ failed: Int?, _ own: Placement) -> Int? {
        let last = leaps.count - 1
        guard (failed ?? last + 1) - passed > passed + 2 else { return nil }
        guard let failed else { return min(last, passed >= 0 ? 4 * passed + 4 : fingers(runs(own)) >= 240 ? 4 : 0) }
        return passed < 4 ? (passed + failed) / 2 : Int(Double((passed + 1) * (failed + 1)).squareRoot()) - 1
    }
    /// How fast an exercise of the check-up comes; leaps as fast as it takes for the next ones to come in.
    func placingSpeed(_ group: String) -> Double {
        guard let own = placement else { return speed(group) }
        if Drill(group)?.form == .reach { return Double(min(limit, goal(group)) * settings.technique.opens) / 100 }
        let runs = runs(own), most = Double(goal(group))
        guard let run = runs[group] else {
            // The first one as the training begins, the second twice as fast; the others as fast as these went.
            return runs.isEmpty ? speed(group) : min(most, runs.count == 1 ? 2 * Self.ease(group) * fingers(runs) : speed(group) / 0.9)
        }
        return run.clean.map { min(most, 2 * $0) } ?? max(slowest(group), 0.7 * run.failed!)
    }
    /// How fast the fingers went in what was clean, a scale's notes a minute.
    private func fingers(_ runs: [String: Placement.Run]) -> Double { runs.compactMap { group, run in run.clean.map { $0 / Self.ease(group) } }.max() ?? Double(settings.technique.first) }

    /// One that version 32 began has what was clean last of the group that was asked.
    private func runs(_ own: Placement) -> [String: Placement.Run] {
        own.runs ?? (own.low < probes.count ? own.levels.last.map { [probes[own.low]: .init(clean: $0)] } : nil) ?? [:]
    }
    /// The groups and the leap that still have something to ask. A speed is known but for a doubling: the exercises themselves find it. One group tells whether anything goes
    /// at all, the next one how fast; the others only whether they go as fast.
    private func open(_ own: Placement) -> [String] {
        let runs = runs(own), all = probes
        if own.low == 0, let first = all.first, runs[first]?.clean == nil, let failed = runs[first]?.failed, failed < 0.99 * Double(settings.technique.first) * Self.ease(first) { return [] }
        return all.dropFirst(own.low).filter { group in
            guard let run = runs[group] else { return true }
            return group == all[0] ? run.clean == nil : group == all.dropFirst().first && run.failed == nil && run.clean! < 0.99 * Double(goal(group))
        } + (rung(own.passed ?? -1, own.failed, own).map { [leaps[$0]] } ?? [])
    }

    /// Counts an exercise of the check-up of Technique. What was clean last is its speed.
    func placed(drill group: String, _ share: Double) {
        guard var own = placement else { return log.notice("not counted: \(group, privacy: .public), the check-up is over") }
        count(.init(item: group, speed: answers?.speed ?? placingSpeed(group)), share, in: &own)
        placement = own
        if let run = own.runs?[group] { reach(group, run.clean ?? max(slowest(group), min(0.7 * run.failed!, group == probes.dropFirst().first ? Self.ease(group) * fingers(own.runs!) : .infinity))) }
        log.notice("check-up \(group, privacy: .public) \(share): leaps up to \(own.passed.map(String.init) ?? "none yet", privacy: .public), not \(own.failed.map(String.init) ?? "known", privacy: .public); at \(self.answers?.speed ?? self.placingSpeed(group)) notes a minute, \(self.settings.placeShare) % asked, clean \(own.runs?[group]?.clean ?? 0), failed \(own.runs?[group]?.failed ?? 0)")
        closeCheckUp()
    }

    /// Ends it when nothing is left to ask. What stands on the page is still played.
    func closeCheckUp() {
        placement?.told = placingLeft?.share
        if waiting.isEmpty, let placement, isDecided(placement) { finishPlacing() }
    }
    /// One that was left open, before it is named or begun: it goes on by the rules of now, and is over where nothing is left to ask. While it waits for a larger keyboard it stays as it is.
    func settleCheckUp() {
        guard placement != nil, !waitsForKeys, !path.isEmpty, waiting.isEmpty else { return }
        renewCheckUp()
        closeCheckUp()
    }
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
        (own.questions, own.tries) = (own.questions + 1, nil)
        if let seconds = expects { (own.written, expects) = ((own.written ?? 0) + seconds, nil) }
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
        if isLate(own) { return true }
        if subject == .technique { return open(own).isEmpty }
        if hasKinds, own.plan == nil { return false }
        // Two in a row that tell the same. From the easiest on it is four steps to the hardest: whoever goes wrong only there needs two more.
        if readsLevels { return own.levels.count >= 6 || own.levels.count >= 2 && own.isLeast != true && abs(own.levels.suffix(2).first! - own.levels.last!) <= 1 }
        return own.target(isPlayed: isSure, looks: gapQuestions, within: near) == nil && deeper(own) == nil
    }

    /// So much of its exercises was played, with what was heard and read before each.
    func spend(_ seconds: Double) { if isPlacing { placement!.seconds = (placement!.seconds ?? 0) + seconds } }
    /// It has the minutes that are set, at most. What was found until then counts.
    private func isLate(_ own: Placement) -> Bool { own.questions > 0 && own.seconds ?? 0 >= Double(60 * settings.practiceCheckUp) }
    /// Whether there is time for one more that takes so long as it is written, with what is heard and read before it: as the player took those before it.
    func hasTime(_ seconds: Double) -> Bool {
        guard let own = placement, own.questions > 0, let spent = own.seconds, let written = own.written, written > 0 else { return true }
        // A quarter more: one with many chords takes longer to read than those before it.
        return spent + 1.25 * seconds * max(1, spent / written) <= Double(60 * settings.practiceCheckUp)
    }

    /// In the path, as in the kinds that are in it from its beginning to its end, what goes well ends somewhere: there the fewest were wrong before it, and right after it.
    /// `to`: the first one after it that was wrong. All of it where nothing was.
    private func reach(_ own: Placement) -> (from: Int, to: Int)? {
        guard hasDepth, let good = own.good, !good.isEmpty else { return nil }
        var right: [Int] = [], wrong: [Int] = []
        for (index, item) in path.enumerated() { if good.contains(item) { right.append(index) }; if own.missed.contains(item) { wrong.append(index) } }
        func odd(_ last: Int) -> Int { wrong.filter { $0 < last }.count + right.filter { $0 > last }.count }
        guard let last = right.reversed().min(by: { odd($0) < odd($1) }) else { return nil }
        return (last, wrong.first { $0 > last } ?? path.count)
    }
    private var hasDepth: Bool { [.notes, .chords, .theory, .rhythm].contains(subject) }
    /// Once the kinds are found: one of those that go well, from the middle between what goes well and what does not, until that is found to an eighth of the path.
    /// Of the rhythms most are not among the kinds that are asked, and any of them tells.
    private func deeper(_ own: Placement) -> String? {
        guard !subject.isPlayed || subject == .rhythm, own.target(isPlayed: subject.isPlayed, looks: 0, within: near) == nil, let (from, to) = reach(own), to - from > max(8, path.count / 8) else { return nil }
        let good = Set((own.plan ?? []).filter(own.isRight)), middle = (from + to) / 2
        return path.indices.filter { $0 > from && $0 < to && !own.asked.contains(path[$0]) && (subject == .rhythm || good.contains(kind(of: path[$0]))) }.min { abs($0 - middle) < abs($1 - middle) }.map { path[$0] }
    }
    /// How near to each other the last kind that goes well and the first one that does not have to be. A kind of Transposing holds several steps, which would all be played one by one.
    private var near: Int { subject == .transposing ? 1 : 2 }
    /// So many questions are asked at least, where they take 7 to 14 seconds each: the rest look for what is missing among that which is known.
    private var gapQuestions: Int { subject == .notes ? 16 : [.chords, .byEar].contains(subject) ? 12 : 0 }

    /// There is another question. Which one, only the answer to the one that stands there tells.
    var asksMore: Bool { placement.map { waiting.isEmpty && !isDecided($0) } ?? false }

    func startCheckUp() {
        guard subject.hasCheckUp, !path.isEmpty else { return }
        isPostponed = false
        placement = Placement(rungs: subject == .technique ? probes.count : 0, size: path.count)
        if hasKinds { (placement!.plan, placement!.kinds) = (plan, [:]) }
        // One half of it was there before: the speeds, or the leaps.
        if lacksSpeeds { if askedLeaps { placement!.failed = -1 } } else if lacksLeaps { placement!.low = placement!.high }
        log.notice("check-up of \(self.subject.rawValue, privacy: .public) begins, kinds \((self.placement?.plan ?? []).joined(separator: " "), privacy: .public)")
    }

    /// One that a version before 35.13 began goes on by the rules of now. Its answers stay, but for these: chords that lay in any octave were taken as close to one another,
    /// which is asked again; and Lead sheets asked in keys of up to seven signs from the third exercise on, where a mistake says nothing of the way to play.
    func renewCheckUp() {
        guard var own = placement, own.rules == nil else { return }
        own.rules = 2
        for (name, state) in hasKinds ? own.kinds ?? [:] : [:] {
            var state = state
            let good = (own.good ?? []).filter { kind(of: $0) == name && isClose($0) }
            if !good.isEmpty, state.easyRight + state.hardRight > 0 {
                own.good!.subtract(good)
                own.asked = own.asked.filter { kind(of: $0) != name }
                log.notice("check-up of \(self.subject.rawValue, privacy: .public): \(name, privacy: .public) is asked again")
                state = .init()
            } else {
                if subject == .leads { state.hard = state.hardRight }
                state.verdict = state.easy + state.hard == 0 ? nil : verdict(state, of: name)
            }
            own.kinds![name] = state.easy + state.hard == 0 && good.isEmpty ? nil : state
        }
        placement = own
    }
    /// The chords of it come in the position nearest to the one before.
    private func isClose(_ item: String) -> Bool {
        switch subject {
        case .harmony: Harmony.split(item).map { !$0.voicing.near.isEmpty && Set($0.progression.chords.map { "\($0.semitones) \($0.type.rawValue)" }).count > 1 } ?? false
        case .leads: Leads.split(item).map { $0.way == .fills || $0.way.voicing?.near.isEmpty == false } ?? false
        default: false
        }
    }

    /// The next question of the check-up. `Course.next` asks for it.
    func nextPlaced(_ last: String?) -> String? {
        guard isPlacing else { return nil }
        renewCheckUp()
        closeCheckUp()
        guard let own = placement else { return nil }
        guard own.size == path.count, !hasKinds || own.plan != nil else {
            log.notice("check-up of \(self.subject.rawValue, privacy: .public) from the start: it was made for \(own.size) items, now there are \(self.path.count)")
            startCheckUp()
            return nextPlaced(last)
        }
        if subject == .technique {
            guard let group = open(own).first else { return nil }
            // All in one key.
            let all = keysOf[group] ?? [], item = "\(group):\(all.contains(7) ? 7 : all[0])", speed = placingSpeed(group)
            asks = .init(item: item, speed: speed)
            log.notice("check-up asks \(item, privacy: .public) at \(speed) notes a minute")
            return item
        }
        if hasDepth, let item = deeper(own) {
            (placement!.isHard, asks) = (true, .init(item: item, isHard: true, isDeep: true))
            placement!.asked.insert(item)
            log.notice("check-up asks \(self.name(item), privacy: .public), \(100 * self.path.firstIndex(of: item)! / self.path.count) % into the path; \(own.questions) answered")
            return item
        }
        var isHarder = false
        var part: [String]
        if readsLevels { part = easiest(own) } else {
            guard let (name, isHard) = own.target(isPlayed: isSure, looks: gapQuestions, within: near), var items = kinds.first(where: { $0.name == name })?.items else { return nil }
            // All in one key.
            if subject == .harmony, let home = path.first.flatMap(Harmony.key) {
                let same = items.filter { Harmony.key($0) == home }
                if !same.isEmpty { items = same }
                // One of four bars tells as much as a blues of twelve, in a third of the time.
                let short = items.filter { Harmony.split($0).map { $0.progression.bars <= 4 } ?? true }
                if !short.isEmpty { items = short }
            }
            // One kind of rhythm goes on through all of the path: what is asked of it comes in with the kinds beside it; of the last kind it is the hardest one, which tells of all.
            if subject == .rhythm, let first = path.firstIndex(of: items[0]) {
                items = name == own.plan?.last ? [items.last!] : items.filter(Set(path[first...min(path.count - 1, first + path.count / 6)]).contains)
            }
            isHarder = isHard
            // The first question of a kind is its easiest one, as the training would begin; a harder one from further on with each that went well, up to its middle.
            let easy = Self.easy(items), from = min(items.count - 1, Int(Double(items.count) * min(0.5, 0.15 * Double(own.good?.count ?? 0))))
            part = isHard ? Array(items[from..<min(items.count, from + max(2, items.count / 6))]) : own.kinds?[name]?.easy ?? 0 == 0 ? [items[0]] : Array(items[..<easy])
            // Few signs at first, also where a kind has several styles with all keys each.
            if subject == .leads, isHard {
                let most = 1 + (own.good?.count ?? 0), open = items.filter { abs(Leads.split($0)?.sharps ?? 0) <= most }, few = part.filter(open.contains)
                if !open.isEmpty { part = few.isEmpty ? Array(open.suffix(2)) : few }
            }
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
        guard let own = placement, readsLevels else { return nil }
        // While all is easy the next one is as hard as the last one showed.
        let last = own.levels.suffix(own.isLeast == true ? 1 : 2)
        return last.isEmpty ? lowest : last.reduce(0, +) / Double(last.count)
    }

    /// "I don't know": that is no slip, and nothing is guessed. The kind is not known, or only its beginning. "Too easy" is as good as right.
    func pass(_ item: String, level: Double? = nil, isEasy: Bool = false) {
        guard isPlacing else { return }
        if isEasy {
            log.notice("too easy: \(item, privacy: .public)")
            return subject == .technique ? placed(drill: Drill.split(item)?.group ?? item, 1) : placed(item, 1, level: level)
        }
        log.notice("not known: \(item, privacy: .public)")
        if subject == .technique { placed(drill: Drill.split(item)?.group ?? item, 0) } else { placed(item, 0, level: level, isUnknown: true) }
    }

    /// An exercise of which too little was played to count. Whether it was the second one in a row: that one is not known, or the same would come again without end.
    func tried() -> Bool {
        guard isPlacing else { return false }
        placement!.tries = (placement!.tries ?? 0) + 1
        return placement!.tries! > 1
    }

    /// Counts an answer of the check-up: right or not, or the share of an exercise. `level`: of an extract.
    func placed(_ item: String, _ share: Double, level: Double? = nil, isUnknown: Bool = false) {
        guard var own = placement, path.contains(item) else { return log.notice("not counted: \(item, privacy: .public), \(self.placement == nil ? "the check-up is over" : "it is not in the path", privacy: .public)") }
        let isHard = answers?.isHard ?? own.isHard ?? false, name = kind(of: item)
        count(.init(item: item, isHard: isHard, level: level, isDeep: (answers ?? asks)?.isDeep == true), share, isUnknown: isUnknown, in: &own)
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
            // Twenty per cent less are about one level more.
            own.levels.append(min(10, max(lowest, level + (share >= 0.97 ? 2.5 : max(-3, min(1.5, (share - 0.85) / 0.2))))))
            own.isLeast = share >= 0.97 && level < 7.5
            return
        }
        if question.isDeep { return }
        let name = kind(of: item)
        var state = own.kinds?[name] ?? Placement.Kind()
        let isRight = share >= (subject.isPlayed ? Double(settings.placeShare) / 100 : 1)
        if isHard { (state.hard, state.hardRight) = (state.hard + 1, state.hardRight + (isRight ? 1 : 0)) } else { (state.easy, state.easyRight) = (state.easy + 1, state.easyRight + (isRight ? 1 : 0)) }
        state.verdict = verdict(state, of: name, isUnknown: isUnknown, isNear: isHard && share >= 0.65)
        own.kinds?[name] = state
    }

    /// What the answers say of a kind; nothing while it takes another one. An exercise is no luck, and one tells; the easiest one only that the kind was begun. A question can be
    /// guessed, or be a slip: two have to be right, and two wrong. `isNear`: an exercise of the harder ones that was nearly right.
    private func verdict(_ own: Placement.Kind, of name: String, isUnknown: Bool = false, isNear: Bool = false) -> Int? {
        let right = own.easyRight + own.hardRight, wrong = own.easy + own.hard - right, isOnly = path.lazy.filter { self.kind(of: $0) == name }.prefix(2).count < 2
        // A chord symbol names its bass note by its letter, the same in every key: found in one key they are found in all.
        let isNamed = subject == .leads && name == LeadWay.bass.rawValue && own.easyRight > 0
        if isSure { return wrong > 0 ? own.easyRight > 0 || isNear ? 1 : 0 : own.hardRight > 0 || isOnly || isNamed ? 2 : nil }
        // One of three answers, and one of the two keys of a signature, is guessed too easily: there it takes three right ones. Where one of five is tapped, the only question of a kind comes twice.
        let quiz = Quiz.Kind(rawValue: name), isGuessed = quiz == .side || quiz == .home, isTapped = [.made, .ending, .foreign].contains(quiz)
        if isGuessed ? right > wrong + 2 : right > wrong && (right > 1 || isOnly && subject != .notes && !isTapped) { return 2 }
        return isUnknown || wrong > 1 ? own.easyRight > 0 ? 1 : 0 : nil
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
            let last = own.levels.suffix(2), level = last.reduce(0, +) / Double(last.count)
            reach(level: level)
            let passed = path.firstIndex { Self.key($0).map { Self.bookLevels[$0.grade]! > level - 0.5 } ?? true } ?? path.count
            settled(path[..<passed].filter { !own.missed.contains($0) })
            log.notice("check-up of \(self.subject.rawValue, privacy: .public) over after \(own.questions): \(passed) of \(self.path.count)")
            return
        }
        // Made for other items than there are now it tells only of the kinds that it asks.
        let all = kinds, isSame = own.size == path.count, isWhole = isSame && isDecided(own), last = own.border.passed
        // Of one that was only begun, its beginning; all of it when a later one went well.
        let verdicts = all.map { kind in own.kinds?[kind.name].flatMap { $0.verdict ?? ($0.easy + $0.hard == 0 ? nil : own.isRight(kind.name) && last > own.plan?.firstIndex(of: kind.name) ?? .max ? 2 : min(1, $0.easyRight + $0.hardRight)) } }
        // The hardest one that is asked went well: so may what comes after it.
        let isAll = own.plan?.last.map(own.isRight) == true
        var passed: Set<String> = own.good ?? [], unasked: [String] = []
        // The rhythms before the last one that went well.
        let before = subject == .rhythm ? reach(own).map { Set(path[...$0.from]) } ?? [] : []
        for (index, kind) in all.enumerated() {
            guard isSame || own.plan?.contains(kind.name) == true else { continue }
            if let verdict = verdicts[index] { passed.formUnion(verdict == 2 ? kind.items[...] : verdict == 1 ? kind.items[..<Self.easy(kind.items)] : []) } else {
                if before.contains(kind.items.last!) {
                    passed.formUnion(kind.items)
                    unasked.append(kind.items[Self.easy(kind.items) - 1])
                    continue
                }
                // One that was not asked is taken as most of the two before it and the two after it are, and asked first of all on the next day.
                let after = Array(verdicts[index...].compactMap { $0 }.prefix(2)), near = (verdicts[..<index].compactMap { $0 }.suffix(2) + after + Array(repeating: isAll ? 2 : 0, count: 2 - after.count)).sorted()
                guard !near.isEmpty, near[(near.count - 1) / 2] > 0 else { continue }
                passed.formUnion(near[(near.count - 1) / 2] == 2 ? kind.items[...] : kind.items[..<Self.easy(kind.items)])
                unasked.append(kind.items[Self.easy(kind.items) - 1])
            }
        }
        if let end = reach(own)?.to { passed.formIntersection(path[..<end]) }
        passed.formUnion(own.good ?? [])
        if subject == .mistakes { passed.formUnion(path.filter { $0.hasPrefix("which:") && passed.contains($0.replacing("which:", with: "place:")) }) }
        passed.subtract(own.missed)
        settled(path.filter(passed.contains), first: unasked, isWhole: isWhole)
        log.notice("check-up of \(self.subject.rawValue, privacy: .public) over after \(own.questions): \(passed.count) of \(self.path.count), not known \(own.unknown.joined(separator: " "), privacy: .public)")
    }

    func leaveCheckUp() { isPostponed = false; if placement != nil { finishPlacing() } else { settled([]) } }

    /// Where the training begins after a check-up.
    var begins: String {
        if readsLevels, let level = levels.values.max() { return "sight reading begins at \(Scale.reading.words(level))" }
        if subject == .technique { return "scales go at \(Int(speed("major:run") / 4)) beats a minute in sixteenths; what is new begins at \(settings.push.firstTempo)" }
        let firm = path.filter(isFirm).count
        return "\(firm) of \(path.count) taken as learned, each comes back on two days" + (upcoming.map { "; next: \(name($0))" } ?? "")
    }

    /// How far it is: what was asked, against that and what will most likely be asked still.
    private func share(_ own: Placement, _ rest: Double) -> Double { max(own.told ?? 0, Double(own.questions) / (Double(own.questions) + max(1, rest))) }
    var placingLeft: Practice.Left? {
        guard let own = placement else { return nil }
        var rest: Double
        if readsLevels { rest = own.levels.isEmpty ? 2.5 : 1.5 } else if subject == .technique {
            let all = probes.dropFirst(own.low), runs = runs(own), open = open(own)
            // Of the second one so many doublings as are left, each as likely as not.
            let doublings = all.count > 1 && open.contains(probes[1]) ? max(0, log2(Double(goal(probes[1])) / (Self.ease(probes[1]) * fingers(runs)))).rounded(.up) : 0
            rest = Double(open.filter { probes.contains($0) && $0 != probes[1] }.count) + 2 * (1 - pow(0.5, doublings)) + (open.isEmpty ? 0 : Placement.rest(own.passed ?? -1, own.failed) { self.rung($0, $1, own) })
        } else {
            // Once the kinds are found, so many halvings are left of what lies between what goes well and what does not.
            let halves = deeper(own) == nil ? 0 : reach(own).map { log2(8 * Double($0.to - $0.from) / Double(path.count)).rounded(.up) } ?? 0
            rest = max(halves, own.rest(isPlayed: isSure, looks: gapQuestions, within: near))
        }
        // No more than there is time for.
        if let seconds = own.seconds, seconds > 0, own.questions > 0 { rest = min(rest, (Double(60 * settings.practiceCheckUp) - seconds) / seconds * Double(own.questions)) }
        let left = isDecided(own) ? 0 : max(1, Int(rest.rounded()))
        return .init(share: left == 0 ? 1 : share(own, rest), text: "about \(counted(left, subject.isPlayed ? "exercise" : "question")) left")
    }

    var placingText: String {
        guard let own = placement else { return "" }
        return "Check-up, \(subject.isPlayed ? "exercise" : "question") \(own.questions + 1)"
    }
}

extension Placement {
    private func verdict(_ kind: String) -> Int? { kinds?[kind]?.verdict }

    fileprivate func isRight(_ kind: String) -> Bool { verdict(kind).map { $0 == 2 } ?? kinds?[kind].map { 2 * ($0.easyRight + $0.hardRight) > $0.easy + $0.hard } ?? false }

    /// The last kind of all that went well, and the first one after it that did not.
    fileprivate var border: (passed: Int, failed: Int?) {
        let plan = plan ?? [], passed = plan.lastIndex(where: isRight) ?? -1
        return (passed, plan.indices.dropFirst(passed + 1).first { verdict(plan[$0]) != nil })
    }

    /// Of those after it no other one went wrong.
    private var isAlone: Bool { (plan ?? []).dropFirst(border.passed + 1).filter { verdict($0) != nil }.count < 2 }

    /// Of some in their order the one that is asked next: in growing steps while they go well, then between the last two; nothing when it is found, within so many of them.
    static func rung(_ passed: Int, _ failed: Int?, of count: Int, within near: Int = 2) -> Int? {
        guard let failed else { return passed + 1 < count ? min(count - 1, 2 * passed + 2) : nil }
        return failed - passed > near ? (failed + passed) / 2 : nil
    }
    /// So many are asked from there on, each as likely right as not. `again`: what a wrong one takes besides.
    static func rest(_ passed: Int, _ failed: Int?, again: Double = 0, _ rung: (Int, Int?) -> Int?) -> Double {
        rung(passed, failed).map { 1 + (rest($0, failed, again: again, rung) + again + rest(passed, $0, again: again, rung)) / 2 } ?? 0
    }

    /// The kind that is asked next, and whether with a harder question; nothing when it is found where practice begins. `looks`: so many questions are asked at least.
    fileprivate func target(isPlayed: Bool, looks: Int, within near: Int) -> (kind: String, isHard: Bool)? {
        let plan = plan ?? [], (passed, failed) = border
        // After a wrong answer another one of the same kind: an easy one, and once that was right a harder one again.
        if let own = plan.prefix(failed ?? plan.count).first(where: { verdict($0) == nil && kinds?[$0] != nil && !isRight($0) }) { return (own, kinds![own]!.easy + kinds![own]!.hard == 0 || kinds![own]!.easyRight > 0) }
        if let next = Self.rung(passed, failed, of: plan.count, within: near) { return (plan[next], next > 0) }
        // One alone that did not go well may be a slip, or the only one that is missing: the one after it tells.
        if let failed, isAlone, failed + 1 < plan.count { return (plan[failed + 1], passed >= 0) }
        guard !isPlayed, passed >= 0 else { return nil }
        // Where it ends it is asked once more: the one right answer may have been a guess.
        if verdict(plan[passed]) == nil { return (plan[passed], true) }
        // Then in the middle of the widest stretch of kinds that were not asked.
        guard questions < looks else { return nil }
        var widest = 0..<0, from = 0
        for index in 0...passed where index == passed || kinds?[plan[index]] != nil {
            if index - from > widest.count { widest = from..<index }
            from = index + 1
        }
        return widest.isEmpty ? nil : (plan[(widest.lowerBound + widest.upperBound) / 2], true)
    }

    fileprivate func rest(isPlayed: Bool, looks: Int, within near: Int) -> Double {
        let (passed, failed) = border, count = plan?.count ?? 0
        if passed < 0, failed == 0 { return 1 }
        let next = failed != nil && isAlone ? isPlayed ? 1.0 : 1.5 : 0
        // The last one of a question's kinds is asked twice.
        let isSure = isPlayed || Self.rung(passed, failed, of: count, within: near) == nil && passed >= 0 && verdict(plan![passed]) == 2
        return max(Self.rest(passed, failed, again: isPlayed ? 0 : 1) { Self.rung($0, $1, of: count, within: near) } + next + (isSure ? 0 : 1), Double(looks - questions) * (passed < 0 ? 0.5 : 1))
    }

    /// The kinds that are not known, or only their beginning.
    var unknown: [String] { (plan ?? []).filter { (verdict($0) ?? 2) < 2 } }
}
