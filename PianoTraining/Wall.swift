import Foundation

/// A tempo that an exercise does not get past, though all is clean below it: how it is told from too little practice, where it stops, what to change there, and the days after that.
/// What the app hears is a place; it never says why it stops there.
struct Wall: Codable, Equatable {
    /// When there is one, and what comes then. Per cent, but for turns and days.
    struct Rule: Codable, Equatable {
        var isOn = true
        /// In so many turns of an exercise, within so many days, the fastest clean tempo has risen by less than this.
        var turns = 7, within = 14, gain = 3
        /// On so many of them it broke at the same place, at this share of the wall or faster.
        var days = 5, near = 90
        /// Below this share of the wall so many of 100 tries were clean: it is learned.
        var below = 85, clean = 85
        /// The wall is below this share of the goal: it is not nearly done.
        var share = 97
        /// Of the wall: how fast the groups of the trial are, where both ways begin, and how fast the whole comes meanwhile.
        var trial = 115, slow = 60, cap = 85
        /// Clean ones with each way at each tempo; the days on which the place has to be clean at the tempo of the trial; the days of rest after two changes.
        var again = 3, sure = 2, rest = 14
    }

    /// What was played of an exercise in one key on a day: the tempos that were clean, and for each time that was not [tempo, place, hand, place, hand…].
    struct Turn: Codable, Equatable {
        let day: Int
        var clean: [Int] = [], missed: [[Int]] = []
    }

    /// `open`: no place was slower than the rest, and it goes on as before. `past`: it was got over, and what helped is kept.
    enum Step: String, Codable { case trial, ways, groups, whole, rest, teacher, open, past }
    enum Answer: String, Codable { case place, joining, all }

    let key: Int
    /// The tempo of it, and the note, chord or time at which it broke most often, with the hand; 2 for both.
    let tempo: Int, place: Int, hand: Int
    var step = Step.trial
    /// The next step comes on this day; only turns after `since` tell of a new wall.
    var due: Int, since: Int
    var answer: Answer?
    /// The group in which it stops, in ticks, and the step from note to note: which moment of the hand it goes to.
    var ticks: [Int]?, at: Int?, side: Int?
    var kinds: [Kind] = []
    /// The change that is compared now or was last, of so many; the one that was better, and its words.
    var change = 0, changes = 2, kept: Int?, words: String?
    /// The fingers of this group, where the exercise has none of its own.
    var fingers: Fingering.Numbers?
    /// The days on which the place was clean at the tempo of the trial.
    var sure: [Int] = []
    var hasRested = false
    /// The player was told of the rest, or of the last word.
    var isSaid = true

    init(key: Int, tempo: Int, place: Int, hand: Int, day: Int) { (self.key, self.tempo, self.place, self.hand, due, since) = (key, tempo, place, hand, day, day) }

    /// Ticks from one place to the next in a passage; in an exercise each of its notes or chords is one.
    static let grid = 120

    // MARK: Is it one?

    /// By the turns up to now; `best`: the fastest clean tempo ever before them. Nothing as long as one of the four conditions does not hold.
    static func found(_ turns: [Turn], since: Int = .min, best: Int = 0, goal: Int, _ rule: Rule) -> (tempo: Int, place: Int, hand: Int)? {
        let own = turns.filter { $0.day > since }.suffix(max(2, rule.turns)), old = turns.filter { $0.day < own.first?.day ?? 0 }
        guard rule.isOn, own.count == max(2, rule.turns), own.last!.day - own.first!.day <= rule.within else { return nil }
        let before = max(best, old.flatMap(\.clean).max() ?? 0), now = own.flatMap(\.clean).max() ?? 0, wall = max(before, now)
        // It still grows, or it is nearly done.
        guard before > 0, 100 * now < (100 + rule.gain) * before, 100 * wall < rule.share * goal else { return nil }
        // Not learned yet.
        let slow = Double(rule.below * wall) / 100, clean = own.flatMap(\.clean).filter { Double($0) <= slow }.count, all = clean + own.flatMap(\.missed).filter { Double($0[0]) <= slow }.count
        guard all == 0 || 100 * clean >= rule.clean * all else { return nil }
        // Slips fall anywhere.
        let broken = own.map { turn in turn.missed.filter { 100 * $0[0] > rule.near * wall }.map(places) }
        func days(_ place: Int) -> Int { broken.filter { $0.contains { $0.contains { abs($0.place - place) < 2 } } }.count }
        func times(_ place: Int) -> Int { broken.joined().filter { $0.contains { $0.place == place } }.count }
        guard let top = Set(broken.joined().joined().map(\.place)).max(by: { (days($0), times($0), -$0) < (days($1), times($1), -$1) }), days(top) >= rule.days else { return nil }
        let hands = broken.joined().joined().filter { abs($0.place - top) < 2 }.map(\.hand), left = Double(hands.reduce(0, +)) / Double(hands.count)
        return (wall, top, left < 0.2 ? 0 : left > 0.8 ? 1 : 2)
    }
    private static func places(_ missed: [Int]) -> [(place: Int, hand: Int)] { stride(from: 1, to: missed.count - 1, by: 2).map { (missed[$0], missed[$0 + 1]) } }

    // MARK: What comes next

    /// Something is to be done for it, beside the exercise itself.
    var isAtWork: Bool { [.trial, .ways, .groups].contains(step) }
    func isDue(_ day: Int) -> Bool { !isSaid || isAtWork && due <= day }
    /// The whole exercise goes no faster meanwhile: it stays clean, and is not learned wrongly.
    func most(_ goal: Int, _ rule: Rule) -> Int { isAtWork ? max(Climb.slowest, min(goal, tempo * rule.cap / 100)) : goal }
    /// The tempo that the place has to reach.
    func top(_ rule: Rule) -> Int { tempo * rule.trial / 100 }

    mutating func answered(_ result: Trial, _ day: Int) {
        answer = result.answer
        switch result.answer {
        case .all: (step, since) = (.open, day)
        case .joining, .place: (step, due) = (.ways, day)
        }
    }

    /// Both ways were played. The new one is kept, or the next one is compared; without another one the place is practised as it was.
    mutating func compared(isBetter: Bool, words: String, _ day: Int) {
        if isBetter { (kept, self.words, step, due) = (change, words, .groups, day + 1) } else if change + 1 < min(2, changes) { change += 1 } else { (step, due) = (.groups, day + 1) }
    }

    /// The place was played by itself, and was clean up to this tempo.
    mutating func played(_ reached: Int, _ rule: Rule, _ day: Int) {
        if 100 * reached >= 99 * top(rule), !sure.contains(day) { sure.append(day) }
        if sure.count >= rule.sure { (step, since) = (.whole, day) } else { due = day + 1 }
    }

    /// The whole of it is clean at this tempo.
    mutating func passed(_ reached: Int, _ rule: Rule) {
        if 100 * reached >= (100 + rule.gain) * tempo { step = .past }
    }

    /// It stands at the same tempo again: the second change, then a rest, then it is one for a teacher.
    mutating func again(_ rule: Rule, _ day: Int) {
        (since, sure) = (day, [])
        if change + 1 < min(2, changes) { (change, step, due) = (change + 1, .ways, day) } else if !hasRested { (hasRested, step, due, isSaid) = (true, .rest, day + rule.rest, false) } else { (step, due, isSaid) = (.teacher, day, false) }
    }
}

// MARK: The trial

extension Wall {
    /// Each group of the exercise by itself, a beat and the first note after it, twice at the most. One place, or two, fail: it stops there, and each hand plays that group alone. None fails:
    /// it is the joining. More: no place is slower than the rest.
    struct Trial: Equatable {
        /// From the first to the last tick at which something is struck.
        let groups: [ClosedRange<Int>]
        /// Those in which both hands play.
        let both: Set<Int>
        private(set) var tries: [[Bool]]
        /// The moment of a group at which it went wrong first, with the hand.
        private(set) var faults: [Int: [Fault]] = [:]
        struct Fault: Equatable { let tick: Int, hand: Int }
        /// Each hand by itself, in the group that failed.
        private(set) var alone: [[Bool]] = [[], []]

        init(_ groups: [ClosedRange<Int>], both: Set<Int>) { (self.groups, self.both, tries) = (groups, both, groups.map { _ in [] }) }

        private static func isOpen(_ tries: [Bool]) -> Bool { !tries.contains(true) && tries.count < 2 }
        /// The next group, and the hand that plays it alone.
        var next: (group: Int, hand: Int?)? {
            if let group = tries.firstIndex(where: Self.isOpen) { return (group, nil) }
            guard answer == .place, let group = failed.first?.first, both.contains(group), let hand = alone.firstIndex(where: Self.isOpen) else { return nil }
            return (group, hand)
        }
        mutating func count(_ isClean: Bool, _ fault: Fault?) {
            guard let (group, hand) = next else { return }
            if let hand { return alone[hand].append(isClean) }
            tries[group].append(isClean)
            if !isClean, let fault { faults[group, default: []].append(fault) }
        }

        var played: Int { tries.filter { !Self.isOpen($0) }.count }
        /// The groups that failed, those beside each other as one.
        var failed: [[Int]] {
            tries.indices.filter { tries[$0] == [false, false] }.reduce(into: []) { out, group in if out.last?.last == group - 1 { out[out.count - 1].append(group) } else { out.append([group]) } }
        }
        var answer: Answer { failed.isEmpty ? groups.count > 1 ? .joining : .all : failed.count < 3 && failed.allSatisfy { $0.count < 3 } ? .place : .all }
        /// The hand that fails alone; 2 where each of them can do it, and it is the two together.
        func hand(_ usual: Int) -> Int {
            guard let group = failed.first?.first, both.contains(group) else { return usual }
            let bad = [0, 1].filter { alone[$0] == [false, false] }
            return bad.count == 1 ? bad[0] : bad.isEmpty ? 2 : usual < 2 ? usual : 0
        }
    }

    /// The groups of an exercise: from a beat to the first note after the next one. Two beats or more where a beat has few notes, or where there would be too many.
    static func groups(_ moments: [[Fingering.Moment]], beat: Int) -> [ClosedRange<Int>] {
        let ticks = Set(moments.joined().map(\.tick)).sorted()
        guard let first = ticks.first, let last = ticks.last, first < last else { return [] }
        var size = max(60, beat)
        while size < last, ticks.count * size < 3 * (last - first) || (last - first) / size >= 12 { size *= 2 }
        return stride(from: first / size * size, to: last, by: size).compactMap { from in
            let own = ticks.filter { $0 >= from && $0 < from + size }
            guard let start = own.first, let end = ticks.first(where: { $0 >= from + size }) ?? (own.count > 1 ? own.last : nil) else { return nil }
            return start...end
        }
    }
}

// MARK: What stands there

extension Wall {
    /// What the hand has to do from one note to the next, the rarest first: it says most. The last two say how the parts fit together.
    enum Kind: String, Codable, CaseIterable {
        case octaves, chords, shake, leap, turn, same, wide, direction, black, fingers, joining, together

        /// "The hand turns there."
        var text: String {
            switch self {
            case .octaves: "Octaves follow each other there."
            case .chords: "Several notes at once follow each other there."
            case .shake: "Two notes go to and fro there."
            case .leap: "The hand leaps there."
            case .turn: "The hand turns there: the thumb goes under, or a finger over it."
            case .same: "The same key comes again there."
            case .wide: "It is a wide step."
            case .direction: "The line turns round there."
            case .black: "It goes from a white key to a black one, or back."
            case .fingers: "Neighbouring fingers play neighbouring keys there."
            case .joining: "Each group goes by itself. It stops where one group goes over into the next."
            case .together: "Each hand can do it alone. It stops where both play together."
            }
        }
        /// What to do in another way.
        var change: String {
            switch self {
            case .octaves: "Take 1 and 5 for every octave, on black keys, too. The hand goes in one curve over the whole group, instead of up and down for each octave."
            case .chords: "Begin a group with the chord that has the most notes. Between two chords the hand closes."
            case .shake: "Forearm and finger turn to the same side, a little. The turn plays the note, not the finger alone."
            case .leap: "The note before the leap sends the hand off: play it to its end, and look at the key where you will land before you go. The leap belongs to the group that begins with that note."
            case .turn: "The thumb does not reach under the hand. It stays behind the finger that plays, and the arm carries the hand on, until the thumb is over its key."
            case .same: "Another finger each time the key comes again: begin the group with the thumb, 1 3 2 or 1 4 3 2."
            case .wide: "The hand does not stay open. It closes after each note and moves to the next one. The wide step lies between two groups, not inside one."
            case .direction: "The group ends on the note where the line turns, and the next one begins there."
            case .black: "The hand goes in towards the black keys before a short finger needs one, and out again after it."
            case .fingers: "The arm stands behind the finger that plays, the hand slightly turned towards it. The group ends on the next beat."
            case .joining: "Play each group with the first note of the next one. Touch that last key without a sound first; then play it and go on from there."
            case .together: "In this group two or three notes have to fall together. Play only those with both hands; then all the others with them."
            }
        }
        /// The same in a few words, for the line above the exercise.
        var short: String {
            switch self {
            case .octaves: "one curve over the octaves"
            case .chords: "the hand closes between the chords"
            case .shake: "forearm and finger turn together"
            case .leap: "the note before the leap sends the hand off"
            case .turn: "the thumb stays behind the finger that plays"
            case .same: "another finger each time the key comes again"
            case .wide: "the hand closes after each note"
            case .direction: "a new group where the line turns"
            case .black: "in before the black key, out after it"
            case .fingers: "the arm stands behind the finger that plays"
            case .joining: "each group goes on to the first note of the next"
            case .together: "first the notes that fall together"
            }
        }
        /// How it is noticed without the app.
        var sign: String {
            switch self {
            case .octaves: "The wrist is loose after the group."
            case .chords: "All notes of a chord sound at once."
            case .shake: "Both notes are equally loud."
            case .leap: "The note where you land is no louder than the one before."
            case .turn: "The thumb’s note is no louder than the others."
            case .same: "Each time the key is up before it goes down again."
            case .wide: "Between the two notes the hand feels small."
            case .direction: "The note where it turns has no accent of its own."
            case .black: "No finger has to bend to find its key."
            case .fingers: "The fourth finger’s note is as loud as the others."
            case .joining: "No gap is heard at the beat."
            case .together: "Both hands sound like one key."
            }
        }
        /// The page of the teacher from whom it comes, Neil Stannard, who studied with Dorothy Taubman.
        var page: URL {
            URL(string: "https://www.pianotechniques.org/" + {
                switch self {
                case .turn: "2015/07/speed-at-piano.html"
                case .same, .black: "2013/07/fingering-repost.html"
                case .direction, .joining: "2011/07/on-grouping-notes.html"
                case .octaves, .fingers, .shake: "2026/12/weak-fourth-finger-and-what-about.html"
                case .chords: "2022/04/birds-of-feather-technical-grouping-of.html"
                case .wide, .leap: "search?q=leaps&max-results=20"
                case .together: "2024/07/teaching-piano-at-early-grades-all.html"
                }
            }())!
        }
        /// Two groups share the note at which they meet, or the second one begins with it.
        var shares: Bool { self == .direction || self == .joining }
    }

    /// The kinds of the step to a moment of a hand, the rarest first. Without fingers a turn is certain only after five notes in one direction.
    static func kinds(_ moments: [Fingering.Moment], at: Int, _ hand: Int, fingers: [[Int]]?) -> [Kind] {
        guard moments.indices.contains(at), at > 0 else { return [.fingers] }
        let now = moments[at].keys, last = moments[at - 1].keys
        var out: Set<Kind> = []
        func isBlack(_ keys: [Int]) -> Bool { keys.contains(where: Fingers.isBlack) }
        func isOctave(_ keys: [Int]) -> Bool { keys.count > 1 && keys.max()! - keys.min()! == 12 }
        if !Set(now).isDisjoint(with: last) { out.insert(.same) }
        if max(now.max()!, last.max()!) - min(now.min()!, last.min()!) > (now.count + last.count > 2 ? 14 : 12) { out.insert(.leap) }
        if now.count > 1, last.count > 1 { out.insert(isOctave(now) && isOctave(last) ? .octaves : .chords) }
        if now.count == 1, last.count == 1 {
            // The single notes that lead there.
            var row = [now[0], last[0]]
            for moment in moments[..<(at - 1)].reversed() { if moment.keys.count == 1 { row.append(moment.keys[0]) } else { break } }
            let step = row[0] - row[1]
            if (8...12).contains(abs(step)) { out.insert(.wide) }
            if row.count > 3, step != 0, row[2] == row[0], row[3] == row[1] { out.insert(.shake) } else if row.count > 2, step != 0, (row[1] - row[2]) * step < 0 { out.insert(.direction) }
            if fingers == nil, row.count > 5, step != 0, (0..<5).allSatisfy({ (row[$0] - row[$0 + 1]) * step > 0 }) { out.insert(.turn) }
        }
        if let fingers, Fingering.needs(moments, fingers, hand)[at].contains(.turn) { out.insert(.turn) }
        if isBlack(now) != isBlack(last) { out.insert(.black) }
        return out.isEmpty ? [.fingers] : Kind.allCases.filter(out.contains)
    }
}

// MARK: The record

extension Speeds {
    /// A turn of an exercise in a key: clean, or where it broke.
    func tried(_ id: String, _ key: Int, at tempo: Int, _ isClean: Bool, _ places: [(place: Int, hand: Int)]) {
        let name = "\(id):\(key)", today = today()
        var own = (turns[name] ?? []).filter { $0.day > today - 28 }
        if own.last?.day != today { own.append(.init(day: today)) }
        if isClean { own[own.count - 1].clean.append(tempo) } else {
            var met: Set<[Int]> = []
            own[own.count - 1].missed.append([tempo] + places.map { [$0.place, $0.hand] }.filter { met.insert($0).inserted }.prefix(8).joined())
        }
        turns[name] = own
        keepWalls()
    }

    /// The key of an exercise that is at a wall now.
    func wall(_ id: String, _ keys: [Int], goal: Int, _ rule: Wall.Rule) -> Wall? {
        let since = stops[id]?.since ?? .min
        return keys.lazy.compactMap { key -> Wall? in
            let all = self.turns["\(id):\(key)"] ?? [], best = self.best["\(id):\(key)"].flatMap { best in all.contains { $0.clean.contains(best.tempo) } ? nil : best.tempo } ?? 0
            guard all.last?.day == self.today() else { return nil }
            return Wall.found(all, since: since, best: best, goal: goal, rule).map { Wall(key: key, tempo: $0.tempo, place: $0.place, hand: $0.hand, day: self.today()) }
        }.first
    }

    func stop(_ wall: Wall?, _ id: String) {
        stops[id] = wall
        keepWalls()
    }

    /// The days before the app kept the turns stand in the log of the notes: read once, beside what else goes on.
    func readTurns(_ folder: URL = .applicationSupportDirectory.appending(path: "notes")) {
        guard UserDefaults.standard.object(forKey: "turns") == nil else { return }
        keepWalls()
        let today = today()
        Task {
            let old = await Task.detached(priority: .utility) { Wall.turns(folder, today: today) }.value
            guard !old.isEmpty else { return }
            turns.merge(old) { own, old in old.filter { $0.day < own.first?.day ?? .max } + own }
            keepWalls()
            log.notice("turns read from the log: \(old.count) exercises")
        }
    }
}

extension Wall {
    /// The turns of the last four weeks as the log of the notes tells them (NoteLog.swift): of an exercise in its usual shape, and of a passage.
    nonisolated static func turns(_ folder: URL, today: Int) -> [String: [Turn]] {
        struct Line: Decodable { let at: Double, kind: String?, exercise: String?, key: Int?, tempo: Int?, hand: Int?, share: Double?, notes: [[Int]]?, wrong: [[Int]]?, uneven: [String]?, automatic: Bool? }
        let calendar = Calendar.current, first = DateComponents(calendar: calendar, year: 2026, month: 1, day: 1).date!
        var out: [String: [Turn]] = [:]
        for file in ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter({ $0.pathExtension == "jsonl" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }).suffix(28) {
            for text in (try? Data(contentsOf: file))?.split(separator: UInt8(ascii: "\n")) ?? [] {
                guard let own = try? JSONDecoder().decode(Line.self, from: text), own.automatic == true, own.hand == nil, own.share != nil, let id = own.exercise, let key = own.key, let tempo = own.tempo, let notes = own.notes else { continue }
                let parts = id.split(separator: ":").map(String.init), name: String, tick: Int, speed: Int
                switch own.kind {
                case "technique":
                    // "major:run:2o4" and no more: two octaves, four notes to a beat. Anything after it is another way of playing it.
                    guard parts.count == 3, let figure = parts[2].split(separator: "o").last.flatMap({ Int($0) }), figure > 0 else { continue }
                    (name, tick, speed) = ("\(parts[0]):\(parts[1])", 480 / figure, tempo * figure)
                case "passage": (name, tick, speed) = (id, grid, tempo)
                default: continue
                }
                let day = calendar.dateComponents([.day], from: first, to: Date(timeIntervalSince1970: own.at).ofPractice).day ?? 0
                guard day > today - 28, day <= today else { continue }
                // [tick, key, staff, 2 for right…], and [tick, key, staff] of a key that was not asked for.
                let places = notes.filter { $0.count > 3 && (0...1).contains($0[3]) }.map { [$0[0] / tick, $0[2]] } + (own.wrong ?? []).filter { $0.count > 2 }.map { [$0[0] / tick, $0[2]] }
                var turns = out["\(name):\(key)"] ?? [], met: Set<[Int]> = []
                if turns.last?.day != day { turns.append(Turn(day: day)) }
                if places.isEmpty, own.uneven?.isEmpty != false { turns[turns.count - 1].clean.append(speed) } else { turns[turns.count - 1].missed.append([speed] + places.filter { met.insert($0).inserted }.prefix(8).joined()) }
                out["\(name):\(key)"] = turns
            }
        }
        return out
    }
}

// MARK: The hand in the moving drawing

/// A hand that plays a few notes, over and over: where it stands at a moment, in white keys. Drawn for the notes and the fingers that stand on the page.
struct HandMotion: Equatable {
    let keys: [[Int]], fingers: [[Int]], isLeft: Bool
    /// The seconds at which they are struck.
    let times: [Double]
    let at: Int
    let kind: Wall.Kind
    /// Where the third finger lies at each of them, how far apart two fingers are, and how far in the hand is, towards the black keys.
    private var middles: [Double] = [], spreads: [Double] = [], depths: [Double] = []

    init(_ moments: [Fingering.Moment], _ fingers: [[Int]], _ hand: Int, at: Int, _ kind: Wall.Kind, tempo: Double) {
        (keys, self.fingers, isLeft, self.at, self.kind) = (moments.map(\.keys), zip(moments, fingers).map { moment, own in moment.keys.indices.map { own.indices.contains($0) ? min(5, max(1, own[$0])) : 3 } }, hand == 1, min(max(0, at), moments.count - 1), kind)
        times = moments.map { Double($0.tick - moments[0].tick) / 480 * 60 / max(10, tempo) }
        for (keys, fingers) in zip(self.keys, self.fingers) {
            let places = keys.map(Fingers.place), wide = zip(places, fingers).sorted { $0.1 < $1.1 }
            let spread = wide.count > 1 && wide.last!.1 > wide[0].1 ? min(1.9, max(0.7, abs(wide.last!.0 - wide[0].0) / Double(wide.last!.1 - wide[0].1))) : 0.95
            spreads.append(spread)
            middles.append(zip(places, fingers).reduce(0) { $0 + $1.0 - side * Double($1.1 - 3) * spread } / Double(max(1, places.count)))
            depths.append(zip(keys, fingers).map { Fingers.isBlack($0) ? $1 == 1 || $1 == 5 ? 1.5 : 0.7 : 0 }.max() ?? 0)
        }
    }

    /// Upwards from the thumb for the right hand.
    var side: Double { isLeft ? -1 : 1 }
    /// It begins anew after a breath.
    var length: Double { (times.last ?? 0) + 1.4 }
    /// Seen from the front where the forearm turns, or the hand goes in a curve.
    var isFromFront: Bool { [.shake, .octaves].contains(kind) }
    var range: ClosedRange<Double> {
        let all = keys.joined().map(Fingers.place), low = (all.min() ?? 0).rounded(.down) - 2, high = (all.max() ?? 7).rounded(.up) + 2, more = max(0, 10 - (high - low)) / 2
        return low - more.rounded(.down)...high + more.rounded(.up)
    }

    /// The last strike up to a moment, and how much of the way to the next one is over.
    private func place(_ time: Double) -> (from: Int, to: Int, share: Double) {
        guard let from = times.lastIndex(where: { $0 <= time }), from + 1 < times.count else { return (times.count - 1, times.count - 1, 0) }
        return (from, from + 1, (time - times[from]) / max(0.001, times[from + 1] - times[from]))
    }
    private static func smooth(_ share: Double) -> Double { let own = min(1, max(0, share)); return own * own * (3 - 2 * own) }
    private func between(_ values: [Double], _ time: Double, _ way: (Double) -> Double) -> Double {
        let (from, to, share) = place(time)
        return values[from] + (values[to] - values[from]) * way(share)
    }

    /// Where the thumb goes under the arm goes on all the time; else the hand waits on its note and then moves; out of a leap it is sent at once.
    func middle(_ time: Double) -> Double { between(middles, time) { kind == .turn ? $0 : kind == .leap ? 1 - pow(1 - $0, 2) : Self.smooth(($0 - 0.35) / 0.65) } }
    /// In before the black key is struck.
    func depth(_ time: Double) -> Double { between(depths, time) { Self.smooth($0 / 0.7) } }
    /// Between two notes the hand closes.
    func spread(_ time: Double) -> Double {
        let own = between(spreads, time, Self.smooth), share = place(time).share
        return [.wide, .chords, .leap].contains(kind) ? own - (own - 0.72) * sin(.pi * share) : own
    }
    /// Of the forearm, towards the side of the note that is struck, in degrees.
    func turn(_ time: Double) -> Double {
        guard kind == .shake else { return 0 }
        let whole = keys.joined().map(Fingers.place), center = ((whole.min() ?? 0) + (whole.max() ?? 0)) / 2
        return between(keys.map { ($0.map(Fingers.place).reduce(0, +) / Double(max(1, $0.count)) < center ? -11 : 11) }, time, Self.smooth)
    }
    /// The one curve over a group.
    func height(_ time: Double) -> Double { kind == .octaves ? 1.1 * sin(.pi * min(1, time / max(0.1, times.last ?? 1))) : 0 }

    /// The keys that are down.
    func down(_ time: Double) -> [Int] { let own = place(time); return keys[own.from] }
    /// The key at which to look, or that is touched before it sounds.
    func next(_ time: Double) -> [Int] { [.leap, .joining].contains(kind) && at > 0 && time >= times[at - 1] && time < times[at] ? keys[at] : [] }

    /// Where a finger is: on its key from a little before it is struck until the next note, else beside the others. `isDown`: it plays.
    func tip(_ finger: Int, _ time: Double) -> (x: Double, onBlack: Double, isDown: Bool) {
        let rest = middle(time) + side * Double(finger - 3) * spread(time), (from, _, share) = place(time)
        func own(_ moment: Int) -> Int? { fingers[moment].firstIndex(of: finger).map { keys[moment][$0] } }
        if let key = own(from) {
            // It stays until the next one is struck, but for the last moments.
            let gone = from + 1 < times.count ? Self.smooth((share - 0.6) / 0.4) : 0
            let to = from + 1 < times.count ? own(from + 1).map(Fingers.place) ?? rest : Fingers.place(key)
            return (Fingers.place(key) + (to - Fingers.place(key)) * gone, Fingers.isBlack(key) ? 1 - gone : 0, true)
        }
        guard from + 1 < times.count, let key = own(from + 1) else { return (rest, 0, false) }
        let near = Self.smooth(kind == .turn ? share : (share - 0.4) / 0.6)
        return (rest + (Fingers.place(key) - rest) * near, Fingers.isBlack(key) ? near : 0, false)
    }
}
