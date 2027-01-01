import Foundation

/// One performance of an exercise: where the partner is, what it plays next, which note each key of the user's belongs to, and how far the two were apart.
///
/// How the partner follows is taken from ACCompanion (https://github.com/CPJKU/accompanion, Apache License 2.0; `LinearSyncModel`): it goes 0.7 of the way to
/// where the user is at once, and changes its tempo by 0.3 of the distance when the user is late and by 0.6 when early. New here: how much of that it does,
/// the way back to its own tempo, the places where it waits, and the search for a user who has left out bars or gone back.
struct OthersRun {
    /// `struck`: on few keys it may lie in another octave than the key of the page.
    struct Press { let struck: Int; var key: Int; let velocity: Int, time: Double; var moment: Int?; var end: Double? }
    /// What the user played of a moment, and when the partner was there.
    struct Played { var times: [Int: Double] = [:], partner = 0.0 }

    let exercise: OthersExercise
    private(set) var presses: [Press] = []
    private(set) var played: [Int: Played] = [:]
    /// The time at which the partner's notes of a tick sounded.
    private(set) var sent: [Double: Double] = [:]
    /// The partner is at this tick at this time, and takes so much longer than planned.
    private(set) var anchor: (tick: Double, time: Double) = (0, 0)
    private(set) var stretch = 1.0
    private(set) var isBegun = false
    /// The next of its notes.
    private var next = 0
    /// The last moment that the user played, or that the partner no longer waits for.
    private(set) var last = -1
    private var lastHeard: Double?
    /// How far the user is ahead of the partner, in ticks, and the keys that belonged to nothing since the last right one.
    private var ahead = 0.0, strays: [Int] = []
    private var beat: Double { exercise.beat }

    /// So many half steps above the page the user plays, on a keyboard on which not every key keeps its octave; the keys of the music.
    private(set) var lift: Int?
    private let tones: Set<Int>

    init(_ exercise: OthersExercise, lift: Int? = nil) { (self.exercise, self.lift, tones) = (exercise, lift, lift == nil ? [] : Set(exercise.moments.flatMap(\.keys))) }

    // MARK: The partner

    /// Tick 0 is at this time; or it is there as soon as the user begins.
    mutating func begin(at time: Double) { (anchor, isBegun) = ((0, time), true) }
    var waitsForStart: Bool { !isBegun }

    func time(_ tick: Double) -> Double { anchor.time + stretch * (exercise.plan.time(tick) - exercise.plan.time(anchor.tick)) }
    func tick(_ time: Double) -> Double { exercise.plan.tick(exercise.plan.time(anchor.tick) + (time - anchor.time) / stretch) }
    var end: Double { time(exercise.total) }
    /// Where the music stands: in free tempo no further than the note that the partner waits for.
    func place(_ now: Double) -> Double { exercise.isLoose ? min(tick(now), awaited(now)?.tick ?? .infinity) : tick(now) }
    func isOver(_ now: Double) -> Bool { now > end + 0.5 * exercise.pulse(exercise.from + 1) && !(exercise.isLoose && awaited(now) != nil) }
    /// It goes after the user somewhere: its notes cannot all go out at the beginning.
    var follows: Bool { exercise.follows > 0 }

    /// The moment that the partner waits for: the user leads and is late with it, or it is written that all wait.
    private func awaited(_ now: Double) -> (index: Int, tick: Double, isCue: Bool)? {
        guard follows, let index = exercise.moments.indices.first(where: { $0 > last }) else { return nil }
        let moment = exercise.moments[index], isCue = exercise.waits(at: moment.tick)
        guard exercise.leads(at: moment.tick), isCue || now > time(moment.tick) + 0.25 * beat * exercise.plan.pace(moment.tick) * stretch else { return nil }
        return (index, moment.tick, isCue)
    }

    /// The notes that sound until then, each with its beginning and end.
    mutating func due(_ now: Double, until: Double) -> [(note: OthersExercise.Note, on: Double, off: Double)] {
        guard isBegun else { return [] }
        var out: [(note: OthersExercise.Note, on: Double, off: Double)] = [], wait = awaited(now)
        // It does not wait for ever, but in free tempo: after two bars, or six seconds, it goes on by itself.
        if let own = wait, !exercise.isLoose, now - time(own.tick) > min(6, max(2.5, 8 * beat * exercise.plan.pace(own.tick))) {
            (anchor, last) = ((own.tick, now), own.index)
            wait = nil
        }
        while next < exercise.notes.count {
            let note = exercise.notes[next], at = time(note.on)
            if at > until { break }
            if let wait, note.on >= wait.tick - 1 { break }
            let on = max(at, now), off = max(on + 0.05, time(note.off))
            out.append((note, on, off))
            if sent[note.on] == nil { sent[note.on] = on }
            next += 1
        }
        return out
    }

    /// The user has played what belongs to this tick.
    private mutating func heard(_ tick: Double, _ time: Double) {
        guard follows, exercise.leads(at: tick) else { return }
        let should = self.time(tick), late = time - should, pace = exercise.plan.pace(tick) * stretch
        // After a wait nothing is learned about the tempo: it goes on from there.
        if exercise.waits(at: tick) || late > 0.8 * beat * pace {
            (anchor, lastHeard) = ((tick, time), tick)
            return
        }
        let give = exercise.follows, gone = max(beat, tick - (lastHeard ?? tick - beat))
        let change = give * (late > 0 ? 0.3 : 0.6) * late / (gone * exercise.plan.pace(tick))
        anchor = (tick, should + 0.7 * give * late)
        stretch = min(2.5, max(0.4, stretch + change))
        // It has a tempo of its own, to which it goes back a little.
        stretch += 0.05 * (1 - stretch) * (2 - give)
        lastHeard = tick
    }

    // MARK: The user

    /// Which moment a key belongs to; nil for one that belongs to none.
    @discardableResult mutating func press(_ struck: Int, _ velocity: Int, at time: Double) -> Bool {
        if let lift, !isBegun, let first = exercise.moments.first { self.lift = first.keys.map { struck - $0 }.filter { $0 % 12 == 0 }.min { abs($0 - lift) < abs($1 - lift) } ?? lift }
        moves(struck, time)
        let key = struck - (lift ?? 0)
        if !isBegun, let first = exercise.moments.first {
            // The user gives the beginning with the first right key.
            guard first.keys.contains(key) else {
                presses.append(Press(struck: struck, key: key, velocity: velocity, time: time, moment: nil))
                return false
            }
            (anchor, isBegun) = ((first.tick, time), true)
            while next < exercise.notes.count, exercise.notes[next].on < first.tick - 1 { next += 1 }
        }
        var here = tick(time) + ahead
        // While the partner waits its clock stands at that place.
        if let wait = awaited(time) { here = min(here, wait.tick) }
        let own = presses.count
        presses.append(Press(struck: struck, key: key, velocity: velocity, time: time, moment: nil))
        if exercise.solos.contains(where: { $0.contains(here) }) { return true }
        guard let index = nearest(key, here, within: 1.25 * beat) else {
            strays.append(own)
            return find()
        }
        take(index, own, here)
        strays = []
        return true
    }
    mutating func release(_ struck: Int, at time: Double) {
        if let index = presses.lastIndex(where: { $0.struck == struck && $0.end == nil }) { presses[index].end = time }
    }

    /// More of the keys belong to the music in another octave: the user plays there, and what belonged to nothing up to now is looked for once more.
    private mutating func moves(_ struck: Int, _ time: Double) {
        // Where the user plays what they like no key tells anything.
        func isFree(_ time: Double) -> Bool { exercise.solos.contains { $0.contains(tick(time)) } }
        guard let lift, !isFree(time) else { return }
        let all = presses.filter { !isFree($0.time) }.map(\.struck) + [struck]
        func count(_ lift: Int) -> Int { all.count { tones.contains($0 - lift) } }
        let now = count(lift), others = [0, -12, 12, -24, 24, -36, 36].map { (lift: $0, count: count($0)) }.filter { $0.count > now }
        guard let best = others.max(by: { ($0.count, -abs($0.lift - lift)) < ($1.count, -abs($1.lift - lift)) }) else { return }
        self.lift = best.lift
        for index in presses.indices where presses[index].moment == nil && !isFree(presses[index].time) {
            presses[index].key = presses[index].struck - best.lift
            let here = tick(presses[index].time) + ahead
            if let own = nearest(presses[index].key, here, within: 1.25 * beat) { take(own, index, here) }
        }
        strays = []
    }

    /// The nearest moment that still waits for this key; one before the last one that was played is meant less often.
    private func nearest(_ key: Int, _ here: Double, within reach: Double) -> Int? {
        func far(_ index: Int) -> Double { abs(exercise.moments[index].tick - here) + (index < last ? 0.5 * beat : 0) }
        return exercise.moments.indices.filter { abs(exercise.moments[$0].tick - here) <= reach && exercise.moments[$0].keys.contains(key) && played[$0]?.times[key] == nil }.min { far($0) < far($1) }
    }

    private mutating func take(_ index: Int, _ press: Int, _ here: Double) {
        let moment = exercise.moments[index], time = presses[press].time, isFirst = played[index] == nil
        presses[press].moment = index
        if isFirst {
            played[index] = Played(times: [:], partner: self.time(moment.tick))
            if index > last {
                last = index
                heard(moment.tick, time)
            }
            // How far off the user is where the partner does not give way.
            if !exercise.leads(at: moment.tick) { ahead += 0.4 * (moment.tick - here) } else { ahead = 0 }
        }
        played[index]!.times[presses[press].key] = time
    }

    /// Three keys in a row that belong to nothing near: the place, up to two bars away, at which they and those before follow each other so.
    private mutating func find() -> Bool {
        guard strays.count >= 3 else { return false }
        let own = strays.suffix(5), first = presses[own.first!], base = tick(first.time)
        let around = exercise.moments.indices.filter { exercise.moments[$0].keys.contains(first.key) && abs(exercise.moments[$0].tick - base) <= 9 * beat }
        func shifted(_ press: Int, _ shift: Double) -> Int? { nearest(presses[press].key, tick(presses[press].time) + shift, within: 0.4 * beat) }
        var best: (shift: Double, count: Int)?
        for index in around {
            let shift = exercise.moments[index].tick - base, count = own.count { shifted($0, shift) != nil }
            if count >= 3, count * 4 >= own.count * 3, count > best?.count ?? 0 || count == best?.count && abs(shift) < abs(best!.shift) { best = (shift, count) }
        }
        guard let best else { return false }
        log.notice("the user is found again \(Int(best.shift)) ticks from the partner")
        for press in own { if let index = shifted(press, best.shift) { take(index, press, tick(presses[press].time) + best.shift) } }
        (ahead, strays) = (best.shift, [])
        return presses.last?.moment != nil
    }

    // MARK: How it was

    struct Result {
        /// Thousandths of a second between two notes that belong together, on average, and to which side: over 0 the user is after the partner.
        var gap: Double?, lean = 0.0, pairs = 0, near = 0
        /// Moments of the user's part that came in time, and all of them.
        var hits = 0, count = 0
        var slips = 0, back = 0
        /// The bars, by their ticks on the page, in which less than half came, and those in which a note was missing or the two were too far apart.
        var lost: Set<Int> = [], off: Set<Int> = []
        /// What the step asks for besides, in words, and whether it was so.
        var more: [(text: String, isGood: Bool)] = []
        var isPlayed = false, isGood = false
        var share: Double { count == 0 ? 0 : Double(hits) / Double(count) }
        /// What the statistics count: how many of the notes that belong together were as near as the stage asks.
        var together: Double { pairs == 0 ? share : Double(near) / Double(pairs) }

        /// As the player says: all of it was good, or not, and then nothing counts in the bars that were marked, of so many.
        mutating func overrule(_ mine: OwnVerdict.Mine, bars: Int) {
            isGood = mine.isCorrect
            if isGood { (hits, near) = (count, pairs) } else { hits = min(hits, count - count * min(bars, mine.marks.count) / max(1, bars)) }
        }
    }

    /// So many of a hundred moments have to come in time in each of the three stages.
    static func share(_ stage: Int) -> Int { [70, 80, 85][stage - 1] }

    /// `volume`: how hard the partner's keys go down at its usual force.
    func result(volume: Int, latest: Double) -> Result {
        var out = Result()
        out.isPlayed = !played.isEmpty || !presses.isEmpty && !exercise.solos.isEmpty
        let total = min(exercise.total, tick(latest))
        /// The ticks at which the partner has a note, or its drums a stroke.
        let theirs = Set(exercise.notes.map(\.on) + exercise.strokes.map { Double($0.tick) })
        var bars = [(hits: Int, count: Int, gaps: [Double])](repeating: (0, 0, []), count: exercise.lines.count), gaps: [Double] = []
        for (index, moment) in exercise.moments.enumerated() where moment.tick < total {
            let own = played[index], bar = max(0, exercise.lines.lastIndex { $0.tick <= moment.tick } ?? 0)
            let pulse = exercise.pulse(moment.tick) * stretch, reach = min(0.4, max(0.2, 0.4 * pulse))
            var isHit = false, gap = 0.0
            if let own, 2 * own.times.count >= moment.keys.count {
                let times = own.times.values.sorted(), partner = sent[moment.tick] ?? own.partner
                gap = times[times.count / 2] - partner
                // Where the user leads the partner is the one who is late.
                isHit = abs(gap) <= reach || exercise.leads(at: moment.tick) && abs(times[0] - own.partner) <= 2.5 * pulse
            }
            if moment.isFree { continue }
            bars[bar].count += 1
            out.count += 1
            guard isHit else { continue }
            bars[bar].hits += 1
            out.hits += 1
            let isCue = exercise.cues.contains(moment.tick)
            if !isCue, abs(gap) <= reach, theirs.contains(moment.tick), exercise.windows.isEmpty || exercise.windows.contains(where: { $0.contains(moment.tick) }) {
                gaps.append(1000 * gap)
                bars[bar].gaps.append(1000 * abs(gap))
            }
        }
        if !gaps.isEmpty { (out.gap, out.lean) = (gaps.map(abs).reduce(0, +) / Double(gaps.count), gaps.reduce(0, +) / Double(gaps.count)) }
        (out.pairs, out.near) = (gaps.count, gaps.count { abs($0) <= Double(exercise.limit) })
        // A bar of which less than half came is a slip; in the next bar with notes the user is back.
        let full = bars.filter { $0.count > 0 }.map { 2 * $0.hits >= $0.count }
        for (at, isThere) in full.enumerated() where !isThere && (at == 0 || full[at - 1]) {
            out.slips += 1
            if at + 1 < full.count, full[at + 1] { out.back += 1 }
        }
        for (bar, line) in zip(bars, exercise.lines) where bar.count > 0 {
            if 2 * bar.hits < bar.count { out.lost.insert(line.page) } else if bar.hits < bar.count || bar.gaps.reduce(0, +) > Double(exercise.limit * bar.gaps.count) { out.off.insert(line.page) }
        }
        // A bar that came twice counts by its worse time.
        out.off.subtract(out.lost)
        out.more = extras(volume)
        let isClose = out.gap.map { $0 <= Double(exercise.limit) } ?? (exercise.step == .band)
        out.isGood = out.isPlayed && isClose && out.share >= Double(Self.share(exercise.stage)) / 100 && out.back == out.slips && out.more.allSatisfy(\.isGood)
        return out
    }

    /// When the user played a moment.
    private func onset(_ index: Int) -> Double? { played[index].flatMap { $0.times.values.min() } }

    private func extras(_ volume: Int) -> [(text: String, isGood: Bool)] {
        var out: [(text: String, isGood: Bool)] = []
        switch exercise.step {
        case .balance:
            // The mean of both over each two bars: the user under the partner, and softer where that is softer. In the last stage loud and soft come and go within four bars,
            // and two bars together are as loud as the next two: there each bar stands for itself.
            var rows: [(own: Double, other: Double)] = []
            let many = exercise.stage == 3 ? 1 : 2
            for (a, b) in zip(exercise.lines, exercise.lines.dropFirst()).enumerated().filter({ $0.offset % many == 0 }).map({ ($0.element.0.tick, $0.element.0.tick + Double(many) * ($0.element.1.tick - $0.element.0.tick)) }) {
                let own = presses.filter { press in press.moment.map { a <= exercise.moments[$0].tick && exercise.moments[$0].tick < b } ?? false }.map { Double($0.velocity) }, other = exercise.notes.filter { a <= $0.on && $0.on < b }.map { Double(volume) * $0.force }
                if own.count > 2, !other.isEmpty { rows.append((own.reduce(0, +) / Double(own.count), other.reduce(0, +) / Double(other.count))) }
            }
            guard rows.count > 1 else { return [] }
            let under = rows.count { $0.own <= $0.other + 3 }, middle = (rows.map(\.other).max()! + rows.map(\.other).min()!) / 2
            func mean(_ all: [Double]) -> Double { all.reduce(0, +) / Double(max(1, all.count)) }
            let loud = rows.filter { $0.other >= middle }, soft = rows.filter { $0.other < middle }, less = mean(loud.map(\.own)) - mean(soft.map(\.own))
            out.append(("softer than \(exercise.partner) in \(under) of \(rows.count) places", 4 * under >= 3 * rows.count))
            // Where the partner was hardly softer itself, as far as the user played, nothing is said of it.
            if !soft.isEmpty, mean(loud.map(\.other)) - mean(soft.map(\.other)) >= 12 { out.append((less >= 6 ? "you went along with loud and soft" : "you did not get softer where \(exercise.partner) did", less >= 6)) }
        case .leads:
            for ask in exercise.asks {
                let inside = exercise.moments.indices.filter { exercise.moments[$0].tick >= ask.from - 1 && exercise.moments[$0].tick <= ask.to + 1 }, before = exercise.moments.indices.filter { exercise.moments[$0].tick >= ask.from - 8 * beat && exercise.moments[$0].tick <= ask.from + 1 }
                func pace(_ all: [Int]) -> Double? {
                    guard let a = all.first(where: { onset($0) != nil }), let b = all.last(where: { onset($0) != nil }), exercise.moments[b].tick > exercise.moments[a].tick else { return nil }
                    return (onset(b)! - onset(a)!) / (exercise.moments[b].tick - exercise.moments[a].tick)
                }
                guard let own = pace(inside), let usual = pace(before) else { out.append((ask.kind == .hold ? "the held note is missing" : "no slowing down heard", false)); continue }
                let much = Int((100 * (own / usual - 1)).rounded())
                switch ask.kind {
                case .slower: out.append((much >= 8 ? "slowed down by \(much)%" : "you hardly slowed down where the page asks for it", much >= 8))
                case .hold: out.append((much >= 30 ? "the note was held" : "the note was not held", much >= 30))
                }
            }
        case .goesOn:
            // The first bar with notes after each covered one.
            let backs = exercise.covered.map { hole in exercise.moments.indices.filter { exercise.moments[$0].page >= hole.upperBound }.prefix(4) }.filter { !$0.isEmpty }
            let good = backs.count { all in all.contains { index in onset(index).map { abs($0 - (sent[exercise.moments[index].tick] ?? time(exercise.moments[index].tick))) < 0.3 } ?? false } }
            out.append(("back in after \(good) of \(backs.count) covered bar\(backs.count == 1 ? "" : "s")", good == backs.count))
        case .trouble:
            let found = exercise.jumps.count { jump in
                let from = (exercise.lines.first { $0.tick > jump.at + 1 }?.tick ?? jump.at), all = exercise.moments.indices.filter { exercise.moments[$0].tick >= from }.prefix(6)
                return 2 * all.count { index in onset(index).map { abs($0 - (sent[exercise.moments[index].tick] ?? played[index]!.partner)) < 0.4 } ?? false } >= max(1, all.count)
            }
            out.append(("found each other again \(found) of \(exercise.jumps.count) time\(exercise.jumps.count == 1 ? "" : "s"): \(exercise.partner) \(exercise.jumps.map(\.what).joined(separator: ", then "))", found == exercise.jumps.count))
        case .band where !exercise.solos.isEmpty:
            let own = exercise.solos.count { solo in presses.count { let at = tick($0.time); return solo.contains(at) } >= 4 }
            out.append(("something of your own in \(own) of \(exercise.solos.count) solo\(exercise.solos.count == 1 ? "" : "s")", own == exercise.solos.count))
        default: break
        }
        return out
    }
}

extension OthersRun.Result {
    /// In a sentence for the page.
    func text(_ exercise: OthersExercise) -> String {
        guard isPlayed else { return "Nothing was played" }
        var out: [String] = []
        if let gap {
            let side = abs(lean) < 0.4 * gap ? "" : lean > 0 ? exercise.leads.isEmpty ? ", you are after \(exercise.partner)" : ", \(exercise.partner) is ahead" : exercise.leads.isEmpty ? ", you are before \(exercise.partner)" : ", \(exercise.partner) comes after you"
            out.append("\(Int(gap.rounded())) thousandths of a second apart\(side)")
        } else { out.append("No notes together") }
        out.append("\(Int((100 * share).rounded()))% of your notes in time")
        if slips > 0 { out.append(slips == back ? "back after \(slips == 1 ? "a slip" : "\(slips) slips")" : "lost for more than a bar") }
        return (out + more.map(\.text)).joined(separator: " · ")
    }
}

fileprivate extension Sequence { func count(_ fits: (Element) -> Bool) -> Int { reduce(0) { $0 + (fits($1) ? 1 : 0) } } }
