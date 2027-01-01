import Foundation
/// A player at the keyboard of a session: plays what is written, with changes, through SightReader's own entry points.
@MainActor final class Hand {
    let r: SightReader, st: Statistics
    var done: Set<String> = [], offs: [(t: Double, k: Int)] = []
    /// passage number, tick, key, staff, on, off -> hits (nil: exact)
    var change: (Int, Int, Int, Hit) -> [Hit] = { _, _, _, h in [h] }
    var log = ""
    /// Every key that went down.
    var struck: Set<Int> = []
    /// Any key counts for a rhythm alone: the one that is struck for the one on the page.
    var tap: (Int) -> Int = { $0 }
    /// Seconds from one look at the clock to the next.
    var step = 0.004
    var queue: [Hit] = []
    /// In free tempo: seconds from one moment to the next, and when the next one is due; how far it is in which round. It plays each one through once, and says that it is done
    /// if it `ends`.
    var ease = 0.3, due = 0.0, free = (number: -1, next: 0), ends = true
    /// The mistakes of `change` come in a round in free tempo, too; else it is played as it is written.
    var slips = false
    /// What was heard, or stands there as chord symbols, is looked for in the same steps: the keys that are tried before a moment, by the numbers of the round and of the moment. Nobody says that it is found.
    var tries: (Int, Int) -> [Int] = { _, _ in [] }
    private var tried = (number: -1, moment: -1, keys: [Int]())
    /// A key that is wrong anywhere in that round, in every octave.
    func stranger(_ number: Int) -> Int {
        let own = r.passages[number], all = Set(own.piece.notes.filter { $0.key > 0 }.map { $0.key % 12 }).union(own.tapping?.tensions.flatMap(\.keys) ?? [])
        return (60..<72).first { !all.contains($0 % 12) } ?? 60
    }
    /// A key that is struck again has not been told as up before, as some pianos do: it comes up twice, with the second stroke.
    var holds = false
    /// What is written, found once for each start.
    private var written: [Int: (start: Double, hits: [Hit])] = [:]
    /// How often the next row came to the top of the page in all sessions, by what followed, and where it did not as the one before was over.
    static var turns: [String: Int] = [:], odd: [String] = []
    private var shown = 0, isOverdue = false
    /// The readers that were played. One that nobody stops goes on with its own timer.
    private static var readers: [() -> SightReader?] = []
    static func stopAll() { readers.forEach { $0()?.stop() }; readers = [] }
    /// It may sit down when the first row is over already.
    init(_ r: SightReader, _ st: Statistics) { (self.r, self.st, shown) = (r, st, r.current); Self.readers.append { [weak r] in r } }
    /// The row at the top is the one that the clock is in; the count-off belongs to what it counts off.
    private func look() {
        defer { shown = r.current }
        guard r.rows.indices.contains(r.current) else { return }
        func over(_ row: SightReader.Row) -> Double { row.passage.isScheduled && !row.passage.isFree && !r.isFree ? min(row.passage.end, row.passage.start + row.passage.sounds(Int(row.line.end)) * row.passage.tick) : .infinity }
        let row = r.rows[r.current], subject = r.course.subject.rawValue
        // One that an answer decided comes to the page after the end of the one before, and to the top with the next look at the clock.
        // Where the player's own verdict is asked the last row stays until then.
        let isAsked = r.current + 1 < r.rows.count && r.stops(row.passage) && r.rows[r.current + 1].passage !== row.passage
        let wasOverdue = isOverdue; isOverdue = r.current + 1 < r.rows.count && !isAsked && Clock.now > over(row) + step
        if wasOverdue, isOverdue, r.current == shown { Self.odd.append("\(subject): row \(row.id) of \(row.passage.id) stays \(Int((Clock.now - over(row)) * 1000)) ms") }
        guard r.current == shown + 1 else { return }
        let last = r.rows[shown], isFree = r.isFree || last.passage.isFree
        if !isFree, Clock.now < over(last) - 0.001 { Self.odd.append("\(subject): row \(last.id) of \(last.passage.id) leaves \(Int((over(last) - Clock.now) * 1000)) ms before its end") }
        Self.turns["\(subject), " + (isFree ? "free tempo" : last.passage === row.passage ? "next row" : row.passage.isFree ? "a round in free tempo" : "\(r.counted) beats"), default: 0] += 1
    }
    /// One was skipped: the next row comes to the top at once.
    func skipped() { (shown, isOverdue) = (r.current, false) }
    func strike(_ h: Hit, at t: Double) {
        for own in offs.indices where holds && offs[own].k == h.key { offs[own].t = h.off }
        struck.insert(h.key)
        st.notes.strike(h.key, h.vel); r.key(h.key, true, t); offs.append((h.off, h.key))
    }
    /// Runs until the time or until `stop` holds.
    func go(_ until: Double, stop: () -> Bool = { false }) {
        // The end of a round in free tempo that nobody plays: exercises were added until the memory was full (31 December 2026).
        guard until < .infinity else { print("BAD  told to play to a time that never comes: \(r.course.subject.rawValue), \(r.passages.last?.id ?? "nothing")"); r.stop(); return }
        while Clock.now < until, !stop() {
            Clock.now += step
            if r.phase != .playing { for o in offs where o.t <= Clock.now { r.key(o.k, false, o.t) }; offs.removeAll { $0.t <= Clock.now }; continue }
            r.advance(to: Clock.now)
            guard r.phase == .playing else { continue }
            look()
            // At the end of a movement with a beat it is left to the check who begins the next one.
            let sought = r.passages[r.playing].isSought && !r.passages[r.playing].isDone && r.turn != .listen ? r.passages[r.playing].seeking?.next : nil
            if sought != nil || r.asksDone && (!r.asksNext || r.isFree), Clock.now >= due {
                let p = r.passages[r.playing], ticks = Set(p.piece.notes.indices.filter { p.isPlayed($0) && p.piece.notes[$0].key > 0 && p.piece.notes[$0].end > p.piece.notes[$0].start }.map { p.piece.notes[$0].start }).sorted()
                if free.number != r.playing { free = (r.playing, 0) }
                due = Clock.now + ease
                var keys: Set<Int>?
                if let sought {
                    free.next = sought
                    if tried.number != r.playing || tried.moment != sought { tried = (r.playing, sought, tries(r.playing, sought)) }
                    if !tried.keys.isEmpty { keys = [tried.keys.removeFirst()] }
                }
                guard free.next < ticks.count else { if ends, sought == nil { r.done() }; continue }
                let tick = ticks[free.next]
                if keys == nil { free.next += 1 }
                for k in keys ?? Set(p.piece.notes.indices.filter { p.isPlayed($0) && p.piece.notes[$0].start == tick && p.piece.notes[$0].key > 0 && p.piece.notes[$0].end > tick }.map { p.tapping?.split == nil ? p.piece.notes[$0].key + p.shift + p.lift : tap(p.piece.notes[$0].key) }) {
                    for o in offs where o.k == k { r.key(k, false, Clock.now) }
                    offs.removeAll { $0.k == k }
                    let own = Hit(key: k, on: Clock.now, off: Clock.now + ease * 0.9)
                    for h in slips ? change(r.playing, tick, k, own) : [own] { strike(h, at: Clock.now) }
                }
            }
            for n in r.playing...min(r.playing + 1, r.passages.count - 1) {
                let p = r.passages[n]
                guard p.tick > 0, !p.isFree, !r.isFree, p.tapping?.isHeard != true else { continue }
                if written[n]?.start != p.start { written[n] = (p.start, exact(p)) }
                for h in written[n]!.hits {
                    let tick = Int(((h.on - p.start) / p.tick).rounded()), id = "\(n) \(tick) \(h.key)"
                    guard !done.contains(id), h.on <= Clock.now + 0.5 else { continue }
                    // A grace note before the first beat belongs to an exercise that begins at its beginning.
                    if n == r.playing, r.from > 0, tick < r.from { continue }
                    done.insert(id)
                    queue += change(n, tick, h.key, p.tapping?.split == nil ? h : Hit(key: tap(h.key), on: h.on, off: h.off, vel: h.vel))
                }
            }
            for h in queue.sorted(by: { $0.on < $1.on }) where h.on <= Clock.now {
                for o in offs.sorted(by: { $0.t < $1.t }) where o.t <= h.on || !holds && o.k == h.key { r.key(o.k, false, min(o.t, h.on - 0.005)) }
                offs.removeAll { $0.t <= h.on || !holds && $0.k == h.key }
                strike(h, at: h.on)
            }
            queue.removeAll { $0.on <= Clock.now }
            for o in offs.sorted(by: { $0.t < $1.t }) where o.t <= Clock.now { r.key(o.k, false, o.t) }
            offs.removeAll { $0.t <= Clock.now }
        }
    }
    /// After a break, or when the exercise was left: what is due again from the beat on. The row at the top may be another one.
    func again() { queue = []; (shown, isOverdue) = (r.current, false); done = done.filter { let w = $0.split(separator: " "); return Int(w[0])! < r.playing || Int(w[0])! == r.playing && r.from > 0 && Int(w[1])! < r.from } }
}
/// What the app keeps beside the folder of a session, as on the first day. What one part of a check leaves there would choose the exercises of the next one: after questions on loudness
/// Technique asked one more, an exercise without a ladder, and check-session broke off (31 December 2026).
@MainActor func anew() { (Speeds.shared, Shades.shared, Turns.shared, Returning.shared) = (Speeds(isKept: false), Shades(isKept: false), Turns(isKept: false), Returning(isKept: false)) }

extension Settings {
    /// Technique by its groups alone, as whoever switches the key of the day off has it in Automatic practice.
    static var byGroups: Settings {
        var own = Settings()
        (own.leavesAreas, own.practiceWithoutAreas) = (true, ["technique." + Area.keys])
        return own
    }
}

/// `folder`: that of a session before, which it goes on from.
@MainActor func session(_ subject: Subject, _ settings: Settings, in folder: URL? = nil, for sequences: [Together.Sequence] = []) -> (r: SightReader, player: Player, st: Statistics, hand: Hand) {
    Clock.now = Clock.now   // it stands still from here on
    let tmp = folder ?? scratch.appending(path: UUID().uuidString)
    let st = Statistics(tmp.appending(path: "statistics")), player = Player(), course = Course(subject, settings, tmp.appending(path: "course"))
    // Leaving notes out goes by the level of Sight reading.
    if subject == .spare { course.reading = Course(.keys, settings, tmp.appending(path: "course")) }
    let r = SightReader(player, st, course, for: sequences)
    return (r, player, st, Hand(r, st))
}
