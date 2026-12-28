import Foundation

/// The automatic mode of Technique and Pieces: one exercise at a time goes through its keys (Push.swift), once a day, until it is clean in all of them at the
/// tempo that is wanted.
extension Course {
    struct Exercise {
        /// In the record of the speeds: "major:run", "major:run~staccato", "3f2a91bc/1", "3f2a91bc/1~heart".
        let id: String
        /// The pattern or the passage.
        let group: String
        /// Something else about it: "staccato"; of a passage "right", "left", "own", "in" or "heart".
        var variation: String?
        let keys: [Int]
        /// Those that come today.
        var now: [Int] { met ?? keys }
        var met: [Int]?
        /// Notes or chords a minute, for a passage quarter notes, at which it is done.
        let goal: Int
        var hand: Int? { variation == "right" ? 0 : variation == "left" ? 1 : nil }
        /// It comes for one day, before the passage goes through all keys: a hand by itself, and both in its own key.
        var isOnce: Bool { hand != nil || variation == "own" }
        /// The item of the course that a key of it stands for.
        func item(_ key: Int) -> String { ["in", "heart"].contains(variation) ? "\(group):\(variation!)" : "\(group):\(key)" }
    }

    enum Turn { case climb(Exercise, Climb), loudness, piece(String) }

    /// The speed of it is pushed. Not while a check-up looks for the speed.
    var climbs: Bool { subject == .technique || subject == .passages }

    /// Nothing of it can be played: a selection without keys, or without kinds.
    var isEmpty: Bool { path.isEmpty || subject == .technique && !parts.contains { exercises(in: $0).contains { !$0.keys.isEmpty } } }

    /// All exercises of a group of Technique in their order, or those of a passage.
    func exercises(in part: String) -> [Exercise] {
        subject == .technique ? (patterns[part] ?? []).map { group in Exercise(id: group, group: group, keys: keysOf[group] ?? [], goal: goal(group)) } : passage(part)
    }

    /// Notes a minute at which an exercise of Technique is done: what is set for a scale, less for chords, octaves and the like.
    func goal(_ group: String, _ variation: String? = nil) -> Int {
        // Five fingers in one place are done at half the speed of the scale: the scale itself is what comes next.
        let half = Drill(group)?.form == .five ? 0.5 : 1
        return Int((Double(settings.technique.most) * Self.ease(group) * half * (variation == nil ? 1 : 0.85)).rounded())
    }
    nonisolated static func ease(_ group: String) -> Double { Drill(group).map { $0.pace * pow(0.97, $0.source.level - 1) } ?? 1 }

    /// Each hand by itself once and both in its own key, which finds the tempo; then in every key. When that is done, with the bars around it, and by heart.
    private func passage(_ excerpt: String) -> [Exercise] {
        guard let (piece, own, _) = Pieces.shared.find(excerpt + ":heart") else { return [] }
        let items = members[excerpt] ?? [], keys = items.compactMap { Int($0.split(separator: ":").last!) }, goal = piece.sheet.tempo
        func one(_ variation: String?, _ keys: [Int]) -> Exercise {
            Exercise(id: excerpt + (variation.map { "~" + $0 } ?? ""), group: excerpt, variation: variation, keys: keys, goal: goal)
        }
        let apart = settings.playing.apart && (own.apart != nil || piece.staves(own.bars).count > 1)
        return (apart ? ["right", "left"] : []).map { one($0, Array(keys.prefix(1))) } + [one("own", Array(keys.prefix(1))), one(nil, keys)] + (items.contains(excerpt + ":in") ? [one("in", [99])] : []) + (items.contains(excerpt + ":heart") ? [one("heart", keys)] : [])
    }

    /// What is set for an exercise of Technique, or for a passage.
    private var keysADay: Int { subject == .technique ? settings.technique.keysADay : settings.playing.newKeys }
    /// The keys that were never played.
    private func unplayed(_ exercise: Exercise) -> [Int] { exercise.keys.filter { Speeds.shared.last["\(exercise.id):\($0)"] == nil } }
    /// They open one after the other: whoever does a pattern in another way knows it in its keys. None opens while a wall is worked on.
    private func opens(_ exercise: Exercise) -> Bool {
        keysADay == KeysADay.asItGoes && !isHeld(exercise) && exercise.keys.count > 1 && (exercise.variation == nil || exercise.variation == "heart") && Speeds.shared.walls[exercise.id] == nil && !unplayed(exercise).isEmpty
    }

    private func isHeld(_ exercise: Exercise) -> Bool { Speeds.shared.stops[exercise.id]?.isAtWork == true && exercise.keys.contains { Speeds.shared.last["\(exercise.id):\($0)"] != nil } }

    /// The keys of an exercise that come on a day, today or `next` time. Those at their wall go first, by themselves; then as it goes the new ones, while there are some; then
    /// those that waited longest, of either as many as a day holds. Of a number that is set: so many, of a passage so many new ones beside the others.
    private func keys(_ exercise: Exercise, next: Bool = false) -> [Int] {
        let speeds = Speeds.shared, walls = speeds.walls[exercise.id] ?? [:], new = unplayed(exercise)
        guard exercise.variation != "part" else { return exercise.keys }
        if !next, let climb = speeds.climbs[exercise.id], climb.day == today() { return climb.keys }
        if walls.isEmpty, opens(exercise) { return Array(new.prefix(fitting(exercise, new, once: true))) }
        if walls.isEmpty, subject == .passages, keysADay != KeysADay.asItGoes { return exercise.keys.filter { !new.contains($0) || new.prefix(isHeld(exercise) ? 0 : keysADay).contains($0) } }
        func day(_ key: Int) -> Int { speeds.last["\(exercise.id):\(key)"]?.day ?? -1 }
        let all = exercise.keys.filter { walls.isEmpty ? !isHeld(exercise) || !new.contains($0) : walls[$0] != nil }, first = all.enumerated().sorted { (day($0.element), $0.offset) < (day($1.element), $1.offset) }.map(\.element)
        let some = Set(first.prefix(keysADay == KeysADay.asItGoes ? fitting(exercise, first) : walls.isEmpty ? keysADay : all.count))
        return all.filter(some.contains)
    }
    private func some(_ exercise: Exercise) -> Exercise {
        var own = exercise
        own.met = keys(exercise)
        return own
    }

    /// As many of these keys as fit into the turn of an area, one at least. `once`: new ones, each played once.
    private func fitting(_ exercise: Exercise, _ keys: [Int], once: Bool = false) -> Int {
        var left = Double(settings.practiceBlock) * 60
        return max(1, keys.prefix { key in
            left -= seconds(exercise, key, once: once)
            return left >= 0
        }.count)
    }
    /// How long a key of it takes on a day, up to its limit and back, for one who plays it as on the last days; before a limit was found, up to the speed that is expected.
    private func seconds(_ exercise: Exercise, _ key: Int, once: Bool) -> Double {
        let last = Speeds.shared.last["\(exercise.id):\(key)"], start = Int(start(exercise).rounded())
        let able = max(last?.tempo ?? start, last?.limit != nil ? 0 : subject == .technique ? Speeds.shared.records[exercise.id]?.shape ?? Int(speed(exercise.group)) : exercise.goal)
        var climb = Climb(day: 0, keys: [key], start: start, before: last.map { [key: $0.tempo] } ?? [:], limits: last?.limit.map { [key: $0] } ?? [:], walls: (Speeds.shared.walls[exercise.id]?[key]).map { [key: $0] } ?? [:], most: exercise.goal, settings.push)
        // Beats of the notes and of what is counted off before them, and how many of them its tempo has to a beat.
        var (length, figure) = (0.0, 1.0), sum = 0.0
        if subject == .technique {
            let drill = drill(exercise, climb)
            (length, figure) = (Double(drill.lengths(in: MusicKey(rawValue: key)).map { $0.reduce(0) { $0 + $1.ticks } }.max() ?? 0) / 480, Double(drill.figure))
        } else if let (piece, own, _) = Pieces.shared.find(exercise.group + ":heart") {
            length = own.bars.reduce(0) { let time = piece.sheet.time(at: $1); return $0 + 4 * Double(time.beats) / Double(time.unit) }
        }
        if once { return (length + Double(settings.gap)) * figure * 60 / Double(start) }
        // As far as it goes: once up to the wall, or to the first tempo beyond what was clean.
        for _ in 0..<60 where !climb.isOver {
            sum += (length + Double(climb.isAlone ? settings.gapSame : settings.gap)) * figure * 60 / Double(climb.tempo)
            _ = climb.count(climb.tempo <= max(able, climb.walls[key] ?? 0) ? .clean : .mistake, settings.push)
        }
        return sum
    }
    /// So many keys of it come on a day once all of them go.
    private func many(_ exercise: Exercise) -> Int {
        keysADay == KeysADay.asItGoes && exercise.variation != "part" ? fitting(exercise, exercise.keys) : subject == .technique ? min(keysADay, exercise.keys.count) : exercise.keys.count
    }
    /// So many turns it takes until each key had one.
    private func rounds(_ exercise: Exercise) -> Int { exercise.variation == "part" ? 1 : max(1, (exercise.keys.count - 1) / max(1, many(exercise)) + 1) }
    /// How many keys of an exercise come next time.
    func ahead(of group: String) -> Int { exercises(in: Drill(group)?.family.rawValue ?? "").first { $0.id == group }.map { keys($0, next: true).count } ?? 1 }

    func isDone(_ exercise: Exercise) -> Bool {
        guard let record = Speeds.shared.records[exercise.id] else { return false }
        return record.isDone || exercise.isOnce
    }

    /// It was begun.
    private func isBegun(_ exercise: Exercise) -> Bool { Speeds.shared.records[exercise.id] != nil || exercise.keys.contains { Speeds.shared.last["\(exercise.id):\($0)"] != nil } }

    /// A smaller part of it that comes in its place, because it brought nothing for some turns: where it goes wrong, up to somewhat faster than the whole was clean.
    func smaller(_ exercise: Exercise) -> Exercise? {
        guard exercise.variation == nil, Speeds.shared.records[exercise.id + "~part"] != nil else { return nil }
        let own = Speeds.shared.walls[exercise.id].map { walls in exercise.keys.filter { walls[$0] != nil } } ?? [], met = exercise.now.filter { Speeds.shared.last["\(exercise.id):\($0)"] != nil }, keys = !own.isEmpty ? own : met.isEmpty ? exercise.now : met
        let clean = keys.compactMap { Speeds.shared.last["\(exercise.id):\($0)"]?.tempo }.max() ?? exercise.goal
        return Exercise(id: exercise.id + "~part", group: exercise.group, variation: "part", keys: keys, goal: min(exercise.goal, Int(1.17 * Double(clean))))
    }

    /// It can come today.
    func isOpen(_ exercise: Exercise) -> Bool {
        let speeds = Speeds.shared
        if leaving[exercise.id] != nil || speeds.restsAnywhere(exercise.id) || exercise.keys.isEmpty || exercise.variation == nil && speeds.records[exercise.id + "~part"] != nil { return false }
        if exercise.isOnce { return speeds.records[exercise.id] == nil }
        if let due = speeds.records[exercise.id]?.due, due > today() { return false }
        guard subject == .passages, exercise.variation != "part", let own = passage(exercise.group).first(where: { $0.variation == nil }) else { return true }
        // In every key once these have had their turn; the rest when it is done there.
        return exercise.variation == nil ? passage(exercise.group).allSatisfy { !$0.isOnce || isDone($0) } : isDone(own)
    }

    /// What was not played yet counts by the speed that the check-up found; leaps only once they were passed: no speed of the fingers says that they are met.
    func strength(_ exercise: Exercise) -> Double {
        Speeds.shared.share(exercise.id, exercise.keys, goal: exercise.goal, expected: subject == .technique && knowsSpeed && Drill(exercise.group)?.form != .reach ? speed(exercise.group) : 0)
    }

    /// How often a leap comes in music, a third of the time in minor; nothing for all else, which was not counted.
    func often(_ exercise: Exercise) -> Double? {
        guard subject == .technique, let drill = Drill(exercise.group), drill.form == .reach else { return nil }
        return drill.leap.often * (drill.source.isMinor ? 0.33 : 0.67)
    }

    /// The exercises that were begun and are not done yet, with how far each is on the way to its tempo in all keys.
    var atWork: [(name: String, share: Double)] {
        own.flatMap(exercises).filter { isBegun($0) && !isDone($0) }.map { (title($0), Speeds.shared.share($0.id, $0.keys, goal: $0.goal, expected: 0)) }
    }

    /// The next one that was not begun: of Technique in the weakest group.
    var newest: String? {
        let all = subject == .technique ? parts.map { (part: $0, strength: strength($0)) }.sorted { $0.strength < $1.strength }.map(\.part) : own
        return all.lazy.flatMap(self.exercises).first { !self.isBegun($0) && self.isOpen($0) }.map(title)
    }

    private func title(_ exercise: Exercise) -> String {
        guard subject == .technique else { return Area(subject: subject, part: exercise.group).name }
        let name = Drill(exercise.group)?.name ?? exercise.group
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// Of a group the exercise that is at work, else the next new one, else a done one that is due. Of a passage what comes next.
    private func next(in part: String) -> Exercise? {
        let all = exercises(in: part)
        if let part = all.lazy.compactMap(self.smaller).first(where: isOpen) { return part }
        if subject == .passages { return all.first { !isDone($0) && isOpen($0) } ?? all.first { !$0.isOnce && isOpen($0) } }
        if part == Drill.Family.leaps.rawValue, let own = leap(all) { return own }
        // One that comes in another way is an exercise of its own.
        let others = Speeds.shared.records.keys.filter { $0.contains("~") && !$0.hasSuffix("~part") && !Speeds.shared.records[$0]!.isDone }.sorted().compactMap { id -> Exercise? in
            let parts = id.split(separator: "~").map(String.init)
            return parts.count == 2 && patterns[part]?.contains(parts[0]) == true ? Exercise(id: id, group: parts[0], variation: parts[1], keys: keysOf[parts[0]] ?? [], goal: goal(parts[0], parts[1])) : nil
        }
        // What goes wrong in music goes before what is at work.
        let called = SkillMap.shared.called(.technique)
        if !called.isEmpty, let own = all.first(where: { called[$0.group] != nil && !isDone($0) && isOpen($0) }) { return own }
        if let own = (all + others).first(where: { isBegun($0) && !isDone($0) && isOpen($0) }) { return own }
        // Five fingers in one place are the way to the scale; whoever plays that has no need of it.
        let isBeyond = isBegun(Exercise(id: "major:run", group: "major:run", keys: keysOf["major:run"] ?? [], goal: 1)) || knowsSpeed && speed("major:run") >= 180
        let new = all.first { !isBegun($0) && isOpen($0) && !(isBeyond && Drill($0.group)?.form == .five) }
        guard let due = all.filter({ isDone($0) && isOpen($0) }).min(by: { Speeds.shared.records[$0.id]!.due < Speeds.shared.records[$1.id]!.due }) else { return new }
        // What is done comes back when nothing new is left, or when it has waited as long again as it should.
        let record = Speeds.shared.records[due.id]!
        guard new == nil || today() - record.due > record.gap && Returning.shared.isOpen else { return new }
        guard Int.random(in: 0..<100) < settings.technique.varied else { return due }
        let variation = Drill.variation(due.group), own = Exercise(id: "\(due.group)~\(variation)", group: due.group, variation: variation, keys: due.keys, goal: goal(due.group, variation))
        return isOpen(own) ? own : due
    }

    /// The tempo at which leaps make room for wider ones; nothing for all else.
    func enough(_ exercise: Exercise) -> Int? {
        exercise.variation == nil && Drill(exercise.group)?.form == .reach ? min(exercise.goal, exercise.goal * settings.technique.opens / 100) : nil
    }
    /// The keys that tell how fast it goes: not those that only opened, or were taken as clean enough because other leaps were.
    private func climbed(_ exercise: Exercise) -> [Speeds.Last] {
        let speeds = Speeds.shared, first = speeds.records[exercise.id]?.first
        return exercise.keys.compactMap { speeds.last["\(exercise.id):\($0)"] }.filter { $0.day > 0 && $0.tempo != first }
    }
    private func isEnough(_ exercise: Exercise) -> Bool {
        guard let enough = enough(exercise) else { return false }
        // Of the keys that came last, as many as come on a day: the first ones, from when it was new, have to wait until all others had their turn.
        let last = exercise.keys.compactMap { Speeds.shared.last["\(exercise.id):\($0)"] }.sorted { $0.day > $1.day }, climbed = climbed(exercise).sorted { $0.day > $1.day }
        let some = climbed.isEmpty ? last : climbed, keys = keysADay != KeysADay.asItGoes ? many(exercise) : climbed.isEmpty ? exercise.keys.count : min(many(exercise), climbed.count)
        return last.count >= keys && 5 * some.prefix(keys).filter { $0.tempo >= enough }.count >= 4 * keys
    }

    /// Leaps that were clean enough on their very first day: so are some of the next ones, more of them each time in a row. They take turns with the others until they are done.
    private func stride(from exercise: Exercise) {
        guard isEnough(exercise) else { return strides = 0 }
        let next = (patterns[Drill.Family.leaps.rawValue] ?? []).drop { $0 != exercise.group }.dropFirst().filter { Speeds.shared.records[$0] == nil }.prefix(strides)
        for (index, group) in next.enumerated() { take(group, due: today() + 2 + index) }
        if !next.isEmpty { log.notice("leaps taken as clean enough: \(next.joined(separator: " "), privacy: .public)") }
        strides = max(1, 2 * strides)
    }
    /// It counts as clean at the tempo at which others come in, until it comes back.
    func take(_ group: String, due: Int) {
        Speeds.shared.take(group, keysOf[group] ?? [], tempo: Int(placingSpeed(group).rounded(.up)), due: due, settings.push)
    }

    /// Of the leaps two take turns. One goes ahead: the first in major that are not clean enough yet, so that wider ones and whole chords come soon. The other one
    /// comes after it: the same leaps in minor, and those that were enough, until they are done.
    private func leap(_ all: [Exercise]) -> Exercise? {
        let speeds = Speeds.shared, open = all.filter { !isDone($0) && isOpen($0) }
        /// The same in major, where it comes first.
        func first(_ exercise: Exercise) -> Exercise? {
            let id = "major:" + exercise.group.split(separator: ":")[1]
            return exercise.group == id ? nil : all.first { $0.group == id }
        }
        let ahead = open.first { !isEnough($0) && first($0) == nil }, after = open.filter { isEnough($0) || first($0).map(isEnough) == true }
        /// Who waits longest comes first; one in minor waits since its major was enough.
        func due(_ exercise: Exercise) -> Int { speeds.records[exercise.id]?.due ?? first(exercise).flatMap { speeds.records[$0.id]?.opened } ?? 0 }
        // One that was broken off today goes on.
        if let own = open.first(where: { speeds.climbs[$0.id].map { $0.day == today() && !$0.isOver } == true }) { return own }
        let back = after.min { due($0) < due($1) }, isBack = back != nil && (wentAhead || ahead == nil)
        lead = isBack ? nil : ahead?.group
        return isBack ? back : ahead
    }

    /// What comes next of the area that is trained, or of the weakest group of Technique, the weakest passage; nothing when all had their turn today.
    func nextTurn(_ push: Push) -> Turn? {
        // Which leaps come next hangs on how these went.
        if leaving.values.contains(Drill.Family.leaps.rawValue) {
            log.notice("no turn yet: the leaps on the page tell which ones come next")
            return nil
        }
        func isTrained(_ part: String) -> Bool { self.isTrained(part) || leaving.values.contains(part) }
        if loud > 0 {
            loud -= 1
            return .loudness
        }
        if focus == Area.dynamics { return .loudness }
        if let own = takePiece() { return .piece(own) }
        // Groups that were trained today come again when all were: another exercise of them.
        for part in focus.map({ [$0] }) ?? own.map({ (part: $0, strength: strength($0)) }).sorted(by: { (isTrained($0.part) ? 1 : 0, $0.strength) < (isTrained($1.part) ? 1 : 0, $1.strength) }).map(\.part) {
            if part == Area.dynamics {
                if isTrained(part) { continue }
                train(part)
                loud = 7
                return .loudness
            }
            guard let own = next(in: part).map(some) else { continue }
            // At a wall the whole of it goes no faster than it is clean.
            let most = Speeds.shared.stops[own.id]?.most(own.goal, settings.wall) ?? own.goal
            let isOpening = opens(own), goesOn = isOpening && own.now.count == own.keys.count && fitting(own, own.keys) == own.keys.count
            if let climb = Speeds.shared.climb(own.id, own.now, start: Int(start(own).rounded()), most: most, isNew: isNew(own) || isOpening, opens: isOpening, goesOn: goesOn, known: subject == .technique && knowsSpeed ? Int(speed(own.group).rounded()) : nil, push) {
                log.notice("turn of \(part, privacy: .public)\(self.focus == nil ? ", the weakest with \((1000 * self.strength(part)).rounded() / 1000)" : "", privacy: .public): climb \(own.id, privacy: .public) \(climb.account, privacy: .public)")
                return .climb(own, climb)
            }
            log.notice("no turn of \(own.id, privacy: .public): its keys of today had theirs")
        }
        log.notice("no turn left in \(self.focus ?? "\(self.parts.count) parts", privacy: .public)")
        return nil
    }

    // MARK: Rhythm

    /// Beats a minute at which a rhythm is done.
    func goal(rhythm item: String) -> Int { max(Climb.slowest + 1, Int((Double(settings.rhythm.most) * Rhythm.ease(item)).rounded())) }
    nonisolated static func id(rhythm item: String) -> String { "rhythm/" + item }

    /// A rhythm comes, each time in other bars, faster while it is perfect, until its first mistake; then once more from before it, and it is
    /// put away until the next day. Nothing if it was today.
    func climb(rhythm item: String) -> Climb? {
        let isNew = isUnplayed(item), id = Self.id(rhythm: item), goal = goal(rhythm: item)
        let start = isNew ? settings.push.first(Double(settings.push.firstTempo), expected: tempo(rhythm: item)) : tempo(rhythm: item)
        let climb = Speeds.shared.climb(id, [0], start: Int(start.rounded()), most: Speeds.shared.stops[id]?.most(goal, settings.wall) ?? goal, isNew: isNew, known: Int(tempo(rhythm: item).rounded()), settings.push)
        log.notice("climb \(item, privacy: .public) \(climb?.account ?? "had its turn today", privacy: .public)")
        return climb
    }

    /// The name under which the speed of an item is kept that is pushed by itself: a rhythm, a fingering.
    func pushed(_ item: String) -> String? { subject == .rhythm ? Self.id(rhythm: item) : subject == .fingers ? Self.id(fingers: item) : nil }

    /// One was begun and is not put away: it takes as long as it takes.
    var isPushing: Bool { pushed("").map { name in !isPlacing && Speeds.shared.climbs.contains { $0.key.hasPrefix(name) && $0.value.day == today() && !$0.value.isOver && leaving[$0.key] == nil } } ?? false }

    /// It was put away for today.
    func climbed(rhythm item: String, _ climb: Climb) {
        reach(item, Double(putAway(item, Self.id(rhythm: item), goal(rhythm: item), among: Rhythm.places(item))))
    }
    /// How far it is by its speed; the tempo at which it was clean.
    private func putAway(_ item: String, _ id: String, _ goal: Int, among: Int? = nil) -> Int {
        let rule = rule, speeds = Speeds.shared
        speeds.settle(id, [0], goal: Int((0.99 * Double(goal)).rounded(.down)), days: settings.goalDays, gaps: (rule.days, rule.gap), stuck: (settings.stuckTurns, settings.stuckDays))
        // At a wall it may rest for longer.
        watch(id, [0], goal, odds: among.map(Wall.Odds.among))
        let tempo = speeds.last["\(id):0"]?.tempo ?? Climb.slowest, record = speeds.records[id]!
        keep(item, isKnown: record.isDone, steps: Int(Double(tempo) / Double(goal) * Double(needed)), due: record.due)
        turnsDone += 1
        log.notice("put away \(id, privacy: .public): \(tempo) of \(goal); \(record.account(self.today()), privacy: .public)")
        return tempo
    }

    // MARK: Fingering

    nonisolated static func id(fingers item: String) -> String { "fingers/" + item }

    /// Fingers that were found come back on another day, faster while they are clean, until the first mistake. `tempo`: at which they were clean when they were found. Nothing if it was today.
    func climb(fingers item: String, tempo: Int, goal: Int) -> Climb? {
        let id = Self.id(fingers: item), most = max(Climb.slowest + 1, goal)
        return Speeds.shared.climb(id, [0], start: max(Climb.slowest, tempo * 3 / 4), most: Speeds.shared.stops[id]?.most(most, settings.wall) ?? most, settings.push)
    }

    /// It was put away for today.
    func climbed(fingers item: String, goal: Int) {
        _ = putAway(item, Self.id(fingers: item), goal)
    }

    // MARK: Progressions

    nonisolated static func id(harmony group: String) -> String { "harmony/" + group }

    /// A progression was played, in whichever key. Its tempo follows the share that was right, not a wall of the day: it counts as clean where the tempo rises after it. `places`: the chords at which it went wrong first.
    func tried(harmony item: String, at tempo: Int, share: Double, _ places: [(place: Int, hand: Int)]) {
        let group = Harmony.group(item), id = Self.id(harmony: group)
        guard subject == .harmony, !isPlacing, let (progression, _) = Harmony.split(item) else { return }
        Speeds.shared.tried(id, 0, at: tempo, off(share) >= 0, places)
        watch(id, [0], limit(harmony: group), odds: .among(progression.chords.count))
    }

    /// A pattern, or a passage in one hand or both, that was never played. Another way of playing it, more keys or less notes are not new.
    func isNew(_ exercise: Exercise) -> Bool { (exercise.isOnce || subject == .technique && exercise.variation == nil) && isUnplayed(exercise.id) }

    /// A pattern in the shape in which it is played today: that of the speed that is expected.
    func drill(_ exercise: Exercise, _ climb: Climb? = nil) -> Drill {
        let speed = climb?.before.values.min().map(Double.init) ?? (climb?.tries != nil || isNew(exercise) || opens(exercise) ? Speeds.shared.records[exercise.id]?.shape.map(Double.init) ?? speed(exercise.group) : Double((climb?.tempo ?? 0) * 4 / 3))
        return Drill(exercise.group, speed: speed, hand: nil, variation: exercise.variation)
    }

    /// The tempo of the very first time: of what is new the one that is set, in beats of the metronome, or a faster one (`Push.first`); else three quarters of what is expected.
    private func start(_ exercise: Exercise) -> Double {
        func reached(_ id: String) -> Double? { Speeds.shared.last["\(id):\(exercise.keys[0])"].map { Double($0.tempo) } }
        if isNew(exercise) || subject == .technique && opens(exercise) {
            let time = subject == .passages ? Pieces.shared.find(exercise.group + ":heart").map { $0.0.sheet.time(at: $0.1.bars.lowerBound) } : nil
            if let time { return Double(settings.push.firstTempo) * Piece.quarters(time.beats, time.unit) }
            return Speeds.shared.records[exercise.id]?.first.map(Double.init) ?? settings.push.first(Double(settings.push.firstTempo * drill(exercise).figure), expected: knowsSpeed ? speed(exercise.group) : 0)
        }
        if subject == .passages {
            if exercise.variation == "part" { return 0.75 * Double(exercise.goal) / 1.17 }
            return 0.75 * (exercise.variation == nil ? reached(exercise.group + "~own") ?? Double(exercise.goal) : Double(exercise.goal))
        }
        if exercise.variation == "part" { return 0.75 * Double(exercise.goal) / 1.17 }
        // In keys that it was not in yet it begins as one of the days before: the others tell the limit.
        if exercise.variation == nil, keysADay != KeysADay.asItGoes, keysADay < exercise.keys.count, isBegun(exercise) { return Double(settings.push.begins) / 100 * speed(exercise.group) }
        // Another way of playing it begins where the pattern itself stands.
        return 0.75 * (exercise.variation == nil ? speed(exercise.group) : 0.85 * max(speed(exercise.group), reached(exercise.group) ?? 0))
    }

    /// An exercise was put away for today.
    func climbed(_ exercise: Exercise, _ climb: Climb) {
        let rule = rule, speeds = Speeds.shared, hidden = exercise.variation == "heart" ? self.hidden(exercise) : 1, isFirst = speeds.records[exercise.id] == nil, rounds = rounds(exercise)
        // The first day after those on which its keys opened.
        let isSecond = speeds.records[exercise.id].map { record in record.count == 1 || climb.walls.isEmpty && !climb.before.isEmpty && climb.before.values.allSatisfy { $0 == record.first } && climbed(exercise).count <= climb.keys.count } == true
        Returning.shared.count(isBack: speeds.records[exercise.id]?.isDone == true)
        // By heart it is done when all of it is hidden.
        speeds.settle(exercise.id, exercise.keys, goal: hidden < 1 ? .max : Int((0.99 * Double(exercise.goal)).rounded(.down)), days: exercise.variation == "part" ? 1 : (settings.goalDays - 1) * rounds + 1, enough: enough(exercise), gaps: (rule.days, rule.gap), stuck: (settings.stuckTurns, settings.stuckDays), rounds: rounds)
        if enough(exercise) != nil {
            wentAhead = lead == exercise.group
            // The first day tells it, or the one after all keys opened.
            if climb.opens != true, wentAhead, isFirst || isSecond { stride(from: exercise) }
        }
        if exercise.variation == "part" {
            // Clean up to there, and the whole of it comes back; no better either, and it rests.
            let isStuck = speeds.records[exercise.id]!.gap == settings.stuckDays && !speeds.records[exercise.id]!.isDone
            if speeds.records[exercise.id]!.isDone { speeds.lengthen(exercise.group) } else if isStuck { speeds.lengthen(exercise.group, after: settings.stuckDays) }
            // While some keys stand at a wall they alone come: past it all keys come back, not a part of them.
        } else if exercise.variation == nil, speeds.walls[exercise.id] != nil, speeds.isStuck(exercise.id, settings.partTurns, rounds), speeds.spot(exercise.id) != nil, speeds.stops[exercise.id]?.isAtWork != true, canBeSmaller(exercise) { speeds.shorten(exercise.id) }
        for key in exercise.keys where !exercise.isOnce && exercise.variation != "part" && (exercise.variation == nil || subject == .passages) {
            guard let tempo = speeds.last["\(exercise.id):\(key)"]?.tempo else { continue }
            let share = min(1, Double(tempo) / Double(exercise.goal))
            keep(exercise.item(key), isKnown: speeds.records[exercise.id]!.isDone, steps: Int(share * Double(needed)), due: speeds.records[exercise.id]!.due)
        }
        if isFirst, subject == .technique, exercise.variation == nil { speeds.shape(exercise.id, speed(exercise.group), first: climb.opens == true ? climb.limit ?? climb.clean : nil) }
        // Where the new keys all went, nothing tells yet how fast it goes.
        if exercise.variation == nil, climb.opens != true || climb.limit != nil || climb.goesOn == true {
            let reached = Double((subject == .technique ? climbed(exercise).map(\.tempo) : exercise.keys.map { speeds.last["\(exercise.id):\($0)"]?.tempo ?? 0 }).min() ?? 0)
            // Of a passage the share of the piece's tempo.
            if reached > 0 { reach(exercise.group, subject == .passages ? reached / Double(exercise.goal) : reached) }
        }
        watch(exercise)
        train(part(of: exercise.item(exercise.keys[0])))
        owe(exercise)
        turnsDone += 1
        log.notice("put away \(exercise.id, privacy: .public): \(climb.clean ?? 0) of \(exercise.goal), walls \(climb.stand.count); \(speeds.records[exercise.id]?.account(self.today()) ?? "the whole of it comes back", privacy: .public)\(speeds.records[exercise.id + "~part"] == nil ? "" : ", a part of it stands in its place", privacy: .public)")
    }

    // MARK: At a wall

    /// The step that an exercise at a wall has today, beside the exercise itself: the trial, both ways, the place alone, or the last word.
    var wallTurn: (id: String, wall: Wall)? {
        let day = today(), stops = Speeds.shared.stops.filter { $0.value.isDue(day) }
        guard settings.wall.isOn, !isPlacing, !stops.isEmpty else { return nil }
        let ids = switch subject {
        case .fingers: path.map(Self.id(fingers:))
        case .rhythm: path.map(Self.id(rhythm:))
        case .harmony: path.map { Self.id(harmony: Harmony.group($0)) }
        default: climbs ? (focus.map { [$0] } ?? parts).flatMap { exercises(in: $0) }.map(\.id) : []
        }
        return ids.lazy.compactMap { id in stops[id].map { (id, $0) } }.first
    }
    /// The change that helped at a wall of it, in a few words.
    func advice(_ group: String) -> String? { Speeds.shared.stops[group].flatMap { [.groups, .whole, .past].contains($0.step) ? $0.words : nil } }

    /// An exercise was put away for today, or a smaller part of it: has it come to a wall, or past one?
    private func watch(_ exercise: Exercise) {
        guard exercise.variation == nil || exercise.variation == "part", let whole = exercises(in: part(of: exercise.item(exercise.keys[0]))).first(where: { $0.id == exercise.group }) else { return }
        // Leaps, and four notes in any order, are other ones each time: in all keys the same distance, or the same step, is the place.
        if subject == .technique, let drill = Drill(exercise.group), drill.isDrawn {
            return watch(exercise.group, drill.form == .orders ? Drill.everyMark : [Drill.marked], whole.goal, odds: drill.odds(in: MusicKey(rawValue: whole.keys.first ?? 7)))
        }
        watch(exercise.group, whole.keys, whole.goal)
    }
    /// `odds`: how often a place comes by chance, where the notes are others each time.
    private func watch(_ id: String, _ keys: [Int], _ goal: Int, odds: Wall.Odds? = nil) {
        guard settings.wall.isOn else { return }
        let speeds = Speeds.shared, rule = settings.wall
        if var own = speeds.stops[id] {
            if own.step == .rest, own.due <= today() { (own.step, own.since) = (.whole, today() - 1) }
            if [.whole, .seldom].contains(own.step) { own.passed(speeds.last["\(id):\(own.key)"]?.tempo ?? speeds.turns["\(id):\(own.key)"]?.last?.clean.max() ?? 0, rule) }
            if own != speeds.stops[id] {
                log.notice("wall \(id, privacy: .public): \(own.step.rawValue, privacy: .public)")
                speeds.stop(own, id)
            }
            if own.isAtWork { return }
            // It comes seldom from then on.
            if own.step == .seldom { speeds.rest(id, days: own.away) }
        }
        guard var wall = speeds.wall(id, keys, goal: goal, odds: odds, rule) else { return }
        if var own = speeds.stops[id], own.step == .whole, !own.isElsewhere(wall, near: odds?.near ?? 1) {
            own.again(rule, today(), gap: speeds.gap(id, rule.turns))
            wall = own
        }
        // The whole of it comes, not a part.
        if speeds.records[id + "~part"] != nil { speeds.lengthen(id) }
        // With a new trial it does not come seldom any more.
        if [.rest, .seldom].contains(wall.step) { speeds.rest(id, days: wall.away) } else if speeds.stops[id]?.step == .seldom { speeds.rest(id, days: 1) }
        speeds.stop(wall, id)
        log.notice("wall \(id, privacy: .public) key=\(wall.key) at \(wall.tempo) of \(goal), place \(wall.place) hand \(wall.hand): \(wall.step.rawValue, privacy: .public)")
    }

    private func canBeSmaller(_ exercise: Exercise) -> Bool {
        if subject == .passages { return (Pieces.shared.find(exercise.group + ":heart")?.1.bars.count ?? 0) > 2 }
        return Drill(exercise.group, speed: Double(exercise.goal), hand: nil, variation: nil).around(0, in: MusicKey(rawValue: exercise.keys[0])) != nil
    }

    /// The share of the notes that are hidden of a passage by heart: more with each turn.
    func hidden(_ exercise: Exercise) -> Double {
        guard let record = Speeds.shared.records[exercise.id] else { return 1 / Double(max(1, needed)) }
        return record.isDone ? 1 : min(1, Double((record.count ?? record.turns.count) + 1) / Double(max(1, needed)))
    }

    /// An exercise that is easy by now, for the loudness: one of those that go best, in a key of it.
    func simple() -> (group: String, key: Int) {
        let best = parts.flatMap { patterns[$0] ?? [] }.filter { isPlain($0) && Speeds.shared.records[$0] != nil }.sorted { strength(Exercise(id: $0, group: $0, keys: keysOf[$0] ?? [], goal: goal($0))) > strength(Exercise(id: $1, group: $1, keys: keysOf[$1] ?? [], goal: goal($1))) }.prefix(5)
        let group = best.randomElement() ?? (keysOf["major:run"] == nil ? path.first.flatMap { Drill.split($0)?.group } ?? "major:run" : "major:run"), all = keysOf[group] ?? [7]
        easyKeys = easyKeys.filter(all.contains)
        if easyKeys.isEmpty { easyKeys = all.reversed() }
        return (group, easyKeys.removeLast())
    }
    private func isPlain(_ group: String) -> Bool { Drill(group).map { [.run, .broken, .solid, .octaves, .turns].contains($0.form) } ?? false }

    /// An exercise that asked for a loudness; its speed says nothing about how fast it could be.
    func played(loudness item: String) {
        Returning.shared.count(isBack: false)
        count(of: item)
    }

    // MARK: The order of the patterns

    /// Easy ones first, and what stands in much music before what stands in little: ten times as often is worth two levels.
    static func rank(_ group: String) -> Double {
        guard let drill = Drill(group) else { return .infinity }
        return drill.source.level + drill.level - 2 * log10(1 + (figureUses[group] ?? 5))
    }
}
