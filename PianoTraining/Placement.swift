import Foundation

/// A check-up: it finds in a few minutes where someone stands. It begins with the easiest, goes up in growing steps until something is
/// not right, then looks between, and ends when that is clear. What lies below comes back once on another day, a few items a day, and is known when it is right then too; the
/// training goes on with what comes after it.
struct Placement: Codable, Equatable {
    struct Rung: Codable, Equatable { var asked = 0, right = 0.0 }

    /// All rungs below `low` are passed, `high` and those above it are not.
    var low = 0, high: Int
    var rungs: [Int: Rung] = [:]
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
    var awaitsPlacement: Bool { isPlacing || (isUntouched || isOutdated) && Self.checksUp && subject != .passages }
    /// Chord notation: major and minor chords can be read, from which playing by chord symbols begins.
    var readsChords: Bool {
        let first = path.filter { ["", "m"].contains(Chord(id: $0)?.type.rawValue) }
        return first.filter(isFirm).count >= min(8, first.count)
    }
    private var readsLevels: Bool { subject == .keys && !settings.reading.isBookAlone }

    /// The path in parts, the first ones small. Where a part begins; the last number is the end.
    private var ends: [Int] {
        var ends = [0]
        if subject == .notes {
            for (index, item) in path.enumerated().dropFirst() {
                let (old, new) = (Int(path[index - 1]), Int(item))
                if old == nil || new == nil || old! / 12 != new! / 12 || blackKeys.contains(old! % 12) != blackKeys.contains(new! % 12) && old! / 12 == 5 { ends.append(index) }
            }
        } else {
            // The first parts have few items, each part more than the one before: so the first steps up are small ones.
            var size = subject.isPlayed ? 4.0 : 6.0
            while ends.last! + Int(size) < path.count {
                ends.append(ends.last! + Int(size))
                size *= 1.25
            }
        }
        return ends + [path.count]
    }

    /// Technique: how fast each of these goes, a scale, an arpeggio, chords, octaves; all else begins from there.
    private var probes: [String] {
        let some = ["major:run", "M:run", "M:solid", "major:octaves"].filter { keysOf[$0] != nil }
        return some.isEmpty ? Array(parts.compactMap { patterns[$0]?.first }.prefix(4)) : some
    }

    /// Counts an exercise of the check-up of Technique: each comes faster until it is not clean any more. What was clean last is its speed.
    func placed(drill group: String, _ share: Double) {
        guard var own = placement else { return }
        let speed = speed(group), goal = Double(goal(group))
        own.questions += 1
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
        if own.low >= own.high { finishPlacing() }
    }

    func startCheckUp() {
        guard subject != .passages, !path.isEmpty else { return }
        placement = Placement(rungs: subject == .technique ? probes.count : ends.count - 1, size: path.count)
        log.notice("check-up of \(self.subject.rawValue, privacy: .public) begins, \(self.ends.count - 1) steps")
    }

    /// The next question of the check-up. `Course.next` asks for it.
    func nextPlaced(_ last: String?) -> String? {
        guard var own = placement else { return nil }
        guard own.size == path.count else {
            startCheckUp()
            return nextPlaced(last)
        }
        if subject == .technique {
            guard own.low < probes.count else { return nil }
            // In the keys with few signs, one after the other.
            let all = keysOf[probes[own.low]] ?? []
            return "\(probes[own.low]):\(all[own.questions % min(5, all.count)])"
        }
        let ends = ends, rung = min(2 * own.low, (own.low + own.high) / 2)
        let part = readsLevels ? easiest(own) : Array(path[ends[rung]..<ends[rung + 1]])
        // An exercise takes long: the very first one is the easiest of all, as the training would begin.
        let item = own.asked.isEmpty && subject.isPlayed && !readsLevels ? path[0] : part.filter { !own.asked.contains($0) && $0 != last }.randomElement() ?? part.filter { $0 != last }.randomElement() ?? part.randomElement()!
        own.asked.insert(item)
        placement = own
        return item
    }

    /// Of reading by levels: the keys with the fewest signs first, two signs more after each exercise that went well, in the grade
    /// of the book that is nearest to the level.
    private func easiest(_ own: Placement) -> [String] {
        let all = path.compactMap { item in Self.key(item).map { (item: item, grade: $0.grade, signs: abs($0.key.sharps)) } }, level = placedLevel ?? 1
        let most = (all.map(\.signs).min() ?? 0) + 2 * (own.good?.count ?? 0), open = all.filter { $0.signs <= most }
        let grade = open.map(\.grade).min { (abs(Self.bookLevels[$0]! - level), $0) < (abs(Self.bookLevels[$1]! - level), $1) }
        return open.filter { $0.grade == grade }.map(\.item)
    }

    /// The level at which extracts come in the check-up, an easy one first.
    var placedLevel: Double? {
        guard let own = placement, readsLevels else { return nil }
        let last = own.levels.suffix(2)
        return last.isEmpty ? 1 : last.reduce(0, +) / Double(last.count)
    }

    /// Counts an answer of the check-up: right or not, or the share of an exercise. `level`: of an extract.
    func placed(_ item: String, _ share: Double, level: Double? = nil) {
        guard var own = placement, let place = path.firstIndex(of: item) else { return }
        own.questions += 1
        if share < 0.8 { own.missed.insert(item) } else { own.good = (own.good ?? []).union([item]) }
        if let level, readsLevels {
            // Ten per cent less are about one level more.
            own.levels.append(min(10, max(1, level + (share >= 0.97 ? 2.5 : max(-3, min(1.5, (share - 0.85) / 0.1))))))
            let last = own.levels.suffix(2)
            placement = own
            if own.levels.count >= 10 || own.levels.count >= 4 && abs(last.first! - last.last!) <= 1 { finishPlacing() }
            return
        }
        let ends = ends, rung = ends.lastIndex { $0 <= place }!
        var state = own.rungs[rung] ?? Placement.Rung()
        (state.asked, state.right) = (state.asked + 1, state.right + (subject.isPlayed ? share : share >= 1 ? 1 : 0))
        own.rungs[rung] = state
        // Three right answers in a row, so that what is known takes little time; else of five four. One exercise that was clear, else the mean of two.
        let wrong = Double(state.asked) - state.right, size = min(5, ends[rung + 1] - ends[rung]), verdict: Bool? = if subject.isPlayed {
            state.right / Double(state.asked) >= 0.8 ? true : state.asked > 1 || share < 0.65 ? false : nil
        } else { wrong >= 2 ? false : state.right >= Double(wrong == 0 ? min(3, size) : max(2, size - 1)) ? true : nil }
        if verdict == true { own.low = max(own.low, rung + 1) } else if verdict == false { own.high = min(own.high, rung) }
        placement = own
        log.notice("check-up \(self.name(item), privacy: .public) \(share): steps \(own.low) to \(own.high)")
        if own.low >= own.high { finishPlacing() }
    }

    /// The check-up is over, or was broken off: then what was passed counts.
    func finishPlacing() {
        guard let own = placement else { return }
        placement = nil
        if subject == .technique {
            if let last = own.levels.last { reach(probes[min(own.low, probes.count - 1)], last) }
            log.notice("check-up of Technique over after \(own.questions): \(self.speed("major:run")) notes a minute")
            return settled([])
        }
        var passed = ends[min(own.low, ends.count - 1)]
        if readsLevels {
            guard !own.levels.isEmpty else { return settled([]) }
            let last = own.levels.suffix(3), level = last.reduce(0, +) / Double(last.count)
            reach(level: level)
            passed = path.firstIndex { Self.key($0).map { Self.bookLevels[$0.grade]! > level - 0.5 } ?? true } ?? path.count
        }
        // What went well above that level counts, too.
        settled(path.enumerated().filter { ($0.offset < passed || !readsLevels && own.good?.contains($0.element) == true) && !own.missed.contains($0.element) }.map(\.element))
        log.notice("check-up of \(self.subject.rawValue, privacy: .public) over after \(own.questions): \(passed) of \(self.path.count)")
    }

    func leaveCheckUp() { if isPlacing { finishPlacing() } else { settled([]) } }

    /// Where the training begins after a check-up.
    var begins: String {
        if readsLevels, let level = levels.values.max() { return "sight reading begins at level \(level.formatted(.number.precision(.fractionLength(1))))" }
        if subject == .technique { return "scales begin at \(Int(0.75 * speed("major:run"))) notes a minute" }
        let firm = path.filter(isFirm).count
        return "\(firm) of \(path.count) taken as learned, each comes back once" + (upcoming.map { "; next: \(name($0))" } ?? "")
    }

    /// How far it is: the steps of the path that are settled, passed or not; of reading how many levels are found.
    var placingLeft: Practice.Left? {
        guard let own = placement else { return nil }
        if readsLevels { return .init(share: Double(own.levels.count) / 10, text: "exercise \(own.questions + 1) of 4 to 10") }
        let all = subject == .technique ? probes.count : ends.count - 1, open = max(0, own.high - own.low)
        return .init(share: 1 - Double(open) / Double(max(1, all)), text: "\(open) of \(all) steps left")
    }

    var placingText: String {
        guard let own = placement else { return "" }
        return "Check-up, \(subject.isPlayed ? "exercise" : "question") \(own.questions + 1)"
    }
}
