import Foundation

/// "Too easy" and "Too hard", on everything that is practised. Too easy: it counts as known, as if it had been learned by playing, and the next step of difficulty of its area comes next. Too hard:
/// the step before comes next, and the thing itself waits, with all that is harder in its area and was not begun, until that one is known.
enum Level: String, CaseIterable {
    case easy = "Too easy", hard = "Too hard"
    var icon: String { self == .easy ? "chevron.up.2" : "chevron.down.2" }
}

/// What a press has done.
struct Said: Equatable {
    let level: Level
    /// What was too easy or too hard, and what comes next: the item in the path of the training, or the name of the exercise and its key. Without another one the thing itself comes, in harder or easier
    /// music, or slower: `isAgain`; or nothing that is named.
    let item: String
    var next: String?
    var isAgain = false
    /// So many easier things are taken as known with it.
    var easier = 0
}

extension Course {
    // MARK: What is asked or played as an item

    /// What one press speaks of: a progression, an improvisation or a way of playing lead sheets in all keys, every chord of a kind, a step of finding mistakes; else the item.
    func thing(_ item: String) -> String {
        switch subject {
        case .harmony, .solo, .leads: group(item)
        case .chords: kind(of: item)
        // The kinds of mistakes of a step are not one harder than the other.
        case .mistakes: part(of: item)
        default: item
        }
    }
    private func rank(_ thing: String) -> Int { place[things[thing]![0]]! }
    /// Learned, or taken as learned.
    private func isThere(_ item: String) -> Bool { self[item].stage == .known || self[item].isTaken == true }

    /// In this session the player went past all that there is, in every area.
    var isPassed: Bool { !climbs && !skipped.isEmpty && path.allSatisfy(skipped.contains) }

    /// It waits until something easier is known.
    func isHeld(_ item: String) -> Bool {
        guard !walls.isEmpty, self[item].stage == .waiting, let all = things[thing(item)] else { return false }
        let own = thing(item)
        return walls.contains(own) || all.allSatisfy { self[$0].stage == .waiting } && walls.contains { isHarder(own, than: $0) }
    }

    /// How hard a thing is against the others of its area. They stand there from the easiest on, but for progressions and chords, where the frequent ones come first.
    private func hardness(_ thing: String) -> Double {
        switch subject {
        // Songs stand in their path from the easiest on.
        case .harmony, .solo: Double(Progression.sizes[String(thing.prefix { $0 != ":" })] ?? rank(thing))
        // By ear, too: "progression:I-IV-V-I", "bass:I-IV-V-I".
        case .notes: Double(Progression.sizes[String(thing.drop { $0 != ":" }.dropFirst())] ?? rank(thing))
        case .chords: Double(ChordType(rawValue: thing)?.intervals.count ?? 3) + Double(rank(thing)) / 100_000
        default: Double(rank(thing))
        }
    }
    /// Of two things of one area the first is harder. A chord only where it has as many notes and is not the more frequent one: a seldom triad is no easier than a seventh chord.
    private func isAbove(_ one: String, _ other: String) -> Bool { hardness(one) > hardness(other) && (subject != .chords || rank(one) > rank(other)) }
    /// How hard its whole area is, where the areas do not simply follow each other: the rhythm itself, how the chords lie, what is improvised with.
    private func areaLevel(_ thing: String) -> Double? {
        switch subject {
        case .rhythm: Rhythm.split(thing).flatMap { $0.skill?.level ?? $0.ratio?.level }
        case .harmony: Harmony.style(thing)?.level ?? Harmony.split(thing)?.voicing.level
        case .solo: Solo.way(thing)?.level
        default: nil
        }
    }
    /// The first of two things is harder: in the same area; in the book of Sight reading a higher grade of the same key; a harder rhythm of its group, or any after the plain ones, played in no easier way; a later way to play lead sheets; a later step of
    /// Leaving notes out.
    private func isHarder(_ one: String, than other: String) -> Bool {
        switch subject {
        case .keys: Self.key(one).flatMap { own in Self.key(other).map { own.key == $0.key && own.grade > $0.grade } } ?? false
        case .leads, .spare, .performing: rank(one) > rank(other)
        case .rhythm where part(of: one) != part(of: other):
            isAkin(one, after: other) && areaLevel(one) ?? 0 > areaLevel(other) ?? 0 && Rhythm.step(one) >= Rhythm.step(other)
        // So many notes in a row stand between the single notes of other octaves.
        case .notes where one.hasPrefix("x") != other.hasPrefix("x"): false
        default: part(of: things[one]![0]) == part(of: things[other]![0]) && isAbove(one, other)
        }
    }

    /// Of two rhythms: one group, or the other is a plain one, from which all go on.
    private func isAkin(_ one: String, after other: String) -> Bool { [.plain, Rhythm.split(one)?.skill?.group].contains(Rhythm.split(other)?.skill?.group) }

    /// What still waits: that for which it waited may be known by now, or gone with the settings.
    func look() {
        guard !climbs else { return }
        if !held.isEmpty { held = held.filter { place[$0.value] != nil && !isThere($0.value) } }
        walls = held.keys.filter { things[$0] != nil }
    }

    /// The things that are harder or easier than this one, the nearest first: those of its area, then the others.
    private func steps(_ level: Level, from item: String) -> [String] {
        let own = thing(item), at = rank(own), up = level == .easy, area = part(of: item), hard = hardness(own)
        func home(_ thing: String) -> String { part(of: things[thing]![0]) }
        if subject == .keys { return (up ? ladder : ladder.reversed()).filter { up ? isHarder($0, than: own) : isHarder(own, than: $0) } }
        let near = ladder.filter { home($0) == area && (up ? isAbove($0, own) : isAbove(own, $0)) }.map { (thing: $0, hard: hardness($0), isLike: subject != .notes || $0.hasPrefix("x") == own.hasPrefix("x")) }
            // Of those that are as easy as each other one that was begun goes before the others.
            .sorted { ($0.isLike ? 0 : 1, up ? $0.hard : -$0.hard, up || isBegun($0.thing) ? 0 : 1, rank($0.thing)) < ($1.isLike ? 0 : 1, up ? $1.hard : -$1.hard, up || isBegun($1.thing) ? 0 : 1, rank($1.thing)) }.map(\.thing)
        // Back from a rhythm an easier one of its group comes, or a plain one: two against three is no step before syncopes.
        var others = ladder.filter { home($0) != area && !isElsewhere(home($0)) && (up || subject != .rhythm || isHarder(own, than: $0)) }
        guard let height = areaLevel(own) else {
            // The stages of Playing with others stand between one another: after the last one of a step the next step comes from its first stage on, and that stands further up. A stage that is chosen by hand stays.
            others = up ? others.filter { rank($0) > at || subject == .others && settings.autoOthers } : others.filter { rank($0) < at }.reversed()
            return near + (up ? whole(others.map(home)) : others)
        }
        if subject == .rhythm, up { return near + whole(rhythms(after: own, others).map(home)) }
        let areas = others.compactMap { thing in areaLevel(thing).map { (area: home(thing), level: $0) } }.filter { up ? $0.level > height : $0.level < height }
            .enumerated().sorted { (up ? $0.element.level : -$0.element.level, $0.offset) < (up ? $1.element.level : -$1.element.level, $1.offset) }.map(\.element.area)
        // In another area the same progression, then the nearest one that is no easier on the way up and no harder on the way down: no single chord again after a whole cadence, because it lies otherwise in
        // the hand. What is easier there is no step up: it comes where nothing else is left (`say`). Of a rhythm how it begins.
        return near + whole(areas).enumerated().map { place, thing in
            let by = subject == .rhythm ? 0 : up ? hardness(thing) - hard : hard - hardness(thing), isSame = thing.prefix { $0 != ":" } == own.prefix { $0 != ":" }
            return (thing: thing, area: areas.firstIndex(of: home(thing))!, turn: isSame ? 0 : by < 0 ? 2 : 1, by: abs(by), place: place)
        }.filter { $0.turn < 2 }.sorted { ($0.area, $0.turn, $0.by, $0.place) < ($1.area, $1.turn, $1.by, $1.place) }.map(\.thing)
    }
    /// On from a rhythm the harder ones come, those of its group first, then those of its group that are as hard. None comes while an easier one of its own group is open: no two against three eighths before
    /// three to a beat. At last comes what else is open, the easiest first.
    private func rhythms(after own: String, _ others: [String]) -> [String] {
        func height(_ thing: String) -> Double { areaLevel(thing) ?? 0 }
        let at = height(own), open = others.filter { height($0) < at && !things[$0]!.contains(where: isThere) }
        func turn(_ thing: String) -> Int {
            let isNear = isAkin(thing, after: own)
            if height(thing) > at, !open.contains(where: { isHarder(thing, than: $0) }) { return isNear ? 0 : 2 }
            return isNear && height(thing) == at ? 1 : 3
        }
        return others.enumerated().map { (thing: $0.element, turn: turn($0.element), level: height($0.element), at: $0.offset) }.sorted { ($0.turn, $0.level, $0.at) < ($1.turn, $1.level, $1.at) }.map(\.thing)
    }
    private func isBegun(_ thing: String) -> Bool { things[thing]!.contains { self[$0].stage != .waiting } }
    /// All of these areas, each once and from its first step on.
    private func whole(_ areas: [String]) -> [String] {
        var met: Set<String> = []
        let all = Dictionary(grouping: ladder) { part(of: things[$0]![0]) }
        return areas.filter { met.insert($0).inserted }.flatMap { (all[$0] ?? []).map { (thing: $0, hard: hardness($0)) }.enumerated().sorted { ($0.element.hard, $0.offset) < ($1.element.hard, $1.offset) }.map(\.element.thing) }
    }

    /// The next step from an item among these things: one that was not begun or is not known yet, or the one before, whatever is known of it. Automatic practice trains one area: where nothing is left
    /// in it, it goes on to another one, if that is trained today.
    private func step(_ level: Level, from item: String, _ all: [String]) -> String? {
        var all = all
        while let next = first(level, from: item, all) {
            let there = part(of: next)
            guard let focus, there != focus, turnTo?(there) != true else { return next }
            all.removeAll { part(of: things[$0]![0]) == there }
        }
        return nil
    }
    /// A step of Performing for which nothing is there: no piece, or the cold start once a key was struck that day.
    private func lacksMusic(_ item: String) -> Bool { subject == .performing && Performing.Step(rawValue: item).map { isThere?($0, settings.performing) == false } == true }
    private func first(_ level: Level, from item: String, _ all: [String]) -> String? {
        let end = item.split(separator: ":").last, root = Chord(id: item)?.root
        func isLike(_ other: String) -> Bool { subject == .chords ? Chord(id: other)?.root == root : other.split(separator: ":").last == end }
        for thing in all {
            let open = things[thing]!.filter { !later.contains($0) }
            if level == .hard {
                // What was too hard itself is no way back.
                guard let first = open.first, !walls.contains(thing), !lacksMusic(first) else { continue }
                return open.first { isLike($0) && (self[$0].stage != .waiting || hasKey($0)) } ?? first
            }
            // Where one chord of a kind was learned the others follow by themselves.
            if subject == .chords, open.contains(where: isThere) { continue }
            guard let next = open.first(where: { !isThere($0) && !isPutAway($0) && !isHeld($0) && (hasKey($0) || self[$0].stage == .learning) }) else { continue }
            return next
        }
        return nil
    }

    /// The player says this of an item. Nothing is asked about it, and nothing else has to be done for it.
    func say(_ level: Level, of item: String) -> Said {
        let own = thing(item)
        guard !climbs, !isPlacing, let all = things[own] else { return Said(level: level, item: item) }
        var next: String?, isAgain = false, easier = 0
        if level == .easy {
            let below = ladder.filter { isHarder(own, than: $0) }, waited = held.filter { thing($0.value) == own }.keys.filter { things[$0] != nil }.sorted { rank($0) < rank($1) }
            held = held.filter { $0.key != own && !below.contains($0.key) }
            know(item, all)
            easier = take(easier: below)
            // It was called a waste of time: it is not asked between the others either, until the next session.
            skipped.formUnion(all)
            look()
            // What waited for this one is its next step.
            next = step(.easy, from: item, waited + steps(.easy, from: item))
            // Nothing harder is left: harder music, or what is still open elsewhere.
            if next == nil { isAgain = raise(item, by: 1) }
            if next == nil, !isAgain, subject != .keys { next = step(.easy, from: item, ladder) }
        } else {
            next = step(.hard, from: item, steps(.hard, from: item))
            if let next {
                giveBack(item, all)
                held[own] = next
                takeUp(next)
            } else { isAgain = ease(item) }
        }
        if let next, self[next].stage == .waiting { work(on: next) }
        wanted = next ?? (isAgain ? item : nil)
        if let wanted { skipped.subtract(things[thing(wanted)] ?? []) }
        look()
        settleDown()
        log.notice("\(level.rawValue, privacy: .public): \(self.name(item), privacy: .public), \(all.count) items; next \(next.map(self.name) ?? (isAgain ? "the same, \(level == .easy ? "harder" : "easier")" : "what has its turn"), privacy: .public)")
        return Said(level: level, item: item, next: next, isAgain: isAgain, easier: easier)
    }

    /// What is easier than something that is too easy is taken as known, as a check-up does it: it is asked once more on a later day, and nothing of it until the next session. How many of them were not
    /// known.
    private func take(easier: [String]) -> Int {
        let open = easier.filter { things[$0]!.contains { !isThere($0) } }, all = open.flatMap { things[$0]! }.filter { !isThere($0) }
        take(all)
        skipped.formUnion(easier.flatMap { things[$0]! })
        return open.count
    }
    private func take(_ all: [String]) {
        for (index, one) in all.enumerated() {
            var state = self[one]
            (state.stage, state.steps, state.shown, state.isTaken) = (.learning, max(state.steps, needed(one) - 1), true, true)
            (state.gap, state.due, state.since) = (1, today() + 1 + index / (subject.isPlayed ? 6 : 20), asked)
            set(one, state)
        }
    }

    /// As if it had been learned by playing. Of a kind of chord the one that stood there; the others are asked on later days, as after a check-up.
    private func know(_ item: String, _ all: [String]) {
        let isKind = subject == .chords, few = subject.isPlayed ? 6 : 20, gap = rule(item).days
        if subject == .harmony { know(harmony: item) }
        for (index, one) in (isKind ? [item] : subject == .harmony ? [] : all).enumerated() {
            var state = self[one]
            (state.stage, state.steps, state.misses, state.shown, state.isTaken) = (.known, needed(one), 0, true, nil)
            // In many keys not all of them come back on the same day.
            (state.gap, state.due) = (gap, today() + gap + index / few)
            set(one, state)
        }
        if isKind { take(all.filter { $0 != item && !isThere($0) }) }
        rest(all, true)
        guard let (id, keys, goal) = pushed(item) else { return }
        Speeds.shared.know(id, keys, of: keys, goal: goal, days: settings.goalDays, gap: gap, onAll: settings.room.isWhole, settings.push)
        // The next time in other bars, or from another place of the first chord.
        if subject == .rhythm {
            if case let steps = Rhythm.steps(item).count, steps > 0 { Speeds.shared.learned(step: steps - 1, of: id, isLast: true) }
            Speeds.shared.learned(bars: item)
        } else { Speeds.shared.turnPage(id, keys) }
    }

    /// It waits as one that was not begun; of the chords of a kind those that are known stay so.
    private func giveBack(_ item: String, _ all: [String]) {
        for one in all where subject != .chords || one == item || self[one].stage == .learning { set(one, nil) }
        rest(all, false)
        if let (id, keys, _) = pushed(item) { Speeds.shared.rework(id, keys) }
    }

    /// The step before is at work, from its beginning, also where it was known.
    private func takeUp(_ item: String) {
        let all = things[thing(item)]!
        for one in subject == .harmony ? all.filter({ self[$0].stage != .waiting }) + [item] : [item] { work(on: one) }
        rest(all, false)
        if let (id, keys, _) = pushed(item) { Speeds.shared.rework(id, keys) }
    }

    /// In the record of the speeds, where one is worked up to its tempo.
    private func pushed(_ item: String) -> (id: String, keys: [Int], goal: Int)? {
        switch subject {
        // In free tempo no tempo is known, nor too fast.
        case .harmony where !settings.harmony.isFree: (Self.id(harmony: group(item)), keys(harmony: group(item)), goal(harmony: group(item)))
        case .rhythm where Rhythm.split(item)?.way != Rhythm.piece: (Self.id(rhythm: item), [0], goal(rhythm: item))
        // A passage is worked up to its tempo once its fingers were found.
        case .fingers: Speeds.shared.climbs["\(Self.id(fingers: item)):0"].map { (Self.id(fingers: item), [0], $0.end) }
        default: nil
        }
    }

    /// Harder or easier music of the same kind, where the thing itself has no further step: the tunes of Lead sheets and Transposition, the real pieces of Rhythm, the pages
    /// to leave notes out of.
    private func raise(_ item: String, by step: Double) -> Bool {
        if subject == .spare, let asked = SpareStep(rawValue: item) {
            let old = pageLevel(asked), more = level(named: "~more") ?? 0
            set(level: min(1, max(-2, more + step)), of: "~more")
            return pageLevel(asked) != old
        }
        let own: (name: String, level: Double)? = [.leads, .transposing].contains(subject) ? ("~tune", tuneLevel) : subject == .others ? ("~others", duetLevel(.strict)) : subject == .rhythm && Rhythm.split(item)?.way == Rhythm.piece ? ("~piece", pieceLevel) : nil
        guard let own, case let new = min(10, max(1, own.level + step)), new != own.level else { return false }
        set(level: new, of: own.name)
        return true
    }

    /// Nothing is easier: easier music, or the same slower. What is asked begins anew, with its answer beside it, after another one.
    private func ease(_ item: String) -> Bool {
        if raise(item, by: -1) {
            work(on: item)
            return true
        }
        work(on: item)
        rest(things[thing(item)]!, false)
        if let (id, _, _) = pushed(item) {
            let key = subject == .harmony ? Harmony.key(item)?.rawValue ?? 0 : 0
            return Speeds.shared.slow(id, key, from: Speeds.shared.climbs["\(id):\(key)"]?.tempo ?? settings.push.firstTempo, slowest: max(settings.push.firstTempo / 3, least))
        }
        if [.solo, .leads, .transposing].contains(subject) {
            let name = group(item), old = tempo(harmony: name), new = max(Double(least), old * 2 / 3)
            guard new < old else { return false }
            wasTooFast(name)
            set(level: new, of: name)
            return true
        }
        var state = self[item]
        state.shown = false
        set(item, state)
        return false
    }

    /// The climb of the progression that comes first, in its own key.
    func climb(wanted item: String) -> (name: String, climb: Climb)? {
        guard wanted == item, let (id, _, goal) = pushed(item), subject == .harmony, let key = Harmony.key(item)?.rawValue else { return nil }
        let name = group(item), climb = Speeds.shared.climb(id, [key], start: Int(tempo(harmony: name).rounded()), most: goal, limit: limit, least: least, reads: settings.harmony.practice != .off, settings.push.once)
        log.notice("climb \(name, privacy: .public) \(climb?.account ?? "had its turn today", privacy: .public): the player asked for it")
        return climb.map { (name, $0) }
    }

    // MARK: Sight reading

    enum Sight { case timed, free, shifted }

    /// The levels by which music to read is chosen: a whole one up from what stands there or from the reader's own, whichever is higher, and down from the lower one. So nothing that comes next is
    /// as easy, or as hard, as this was. The keys go on as they are; an exercise of the book has a grade as well.
    /// `whole`: of whole pieces, which have a level beside that of extracts.
    func say(_ level: Level, of item: String, reading given: Double, _ kind: Sight, style: String = "", isBook: Bool = false, whole: Bool = false) -> Said {
        guard !isPlacing else { return Said(level: level, item: item) }
        let old = kind == .free ? freeLevel(whole: whole) : kind == .shifted ? shiftedLevel : self.level(style, whole: whole), least = kind == .timed ? lowest : 1
        let new = min(10, max(least, level == .easy ? max(old, given - 0.5) + 1 : min(old, given + 0.5) - 1))
        switch kind {
        case .free: set(level: min(10, max(1, freeLevel + new - old)), of: "~free")
        case .shifted: set(level: new, of: "~shifted")
        case .timed: move(to: (reader ?? old) + new - old)
        }
        log.notice("\(level.rawValue, privacy: .public): music at \(given), the level \(old) to \(new)")
        if isBook, kind == .timed, case let said = say(level, of: item), said.next != nil { return said }
        settleDown()
        return Said(level: level, item: item, isAgain: new != old)
    }

    // MARK: Technique and Pieces

    /// One exercise in one key: a step of the ladder.
    struct Rung {
        let exercise: Exercise, key: Int
        var name: String { "\(exercise.id):\(key)" }
    }

    /// Of Technique the exercises of its group in this key, or in the one with the same signature; of a passage each hand, both, every key, in the piece, by heart.
    private func rungs(_ exercise: Exercise, _ key: Int) -> [Rung] {
        guard subject == .technique else { return passage(exercise.group).flatMap { own in own.keys.map { Rung(exercise: own, key: $0) } } }
        let other = MusicKey(rawValue: key).relative.rawValue
        return exercises(in: part(of: "\(exercise.group):\(key)")).compactMap { own in
            (own.keys.first { $0 == key } ?? own.keys.first { $0 == other } ?? own.keys.first).map { Rung(exercise: own, key: $0) }
        }
    }

    /// "major:run~staccato:7", as the record of the speeds has it.
    private func rung(_ name: String) -> Rung? {
        let parts = name.split(separator: ":")
        guard climbs, parts.count > 1, let key = Int(parts.last!) else { return nil }
        let id = parts.dropLast().joined(separator: ":"), (group, variation) = Self.split(form: id)
        if subject == .passages { return passage(group).first { $0.id == id && $0.keys.contains(key) }.map { Rung(exercise: $0, key: key) } }
        guard let keys = keysOf[group], keys.contains(key), let plain = Drill(group) else { return nil }
        guard let variation else { return exercises(in: plain.family.rawValue).first { $0.id == id }.map { Rung(exercise: $0, key: key) } }
        return Rung(exercise: Exercise(id: id, group: group, variation: variation, keys: keys, goal: goal(group, variation)), key: key)
    }

    private func isThere(_ rung: Rung) -> Bool {
        let record = Speeds.shared.records[rung.exercise.id]
        if rung.exercise.isOnce { return record != nil }
        // It went on to shorter notes: what it was known in before is not that.
        return !rung.exercise.isFaster && (record?.isDone == true || Speeds.shared.last[rung.name]?.goals ?? 0 >= settings.goalDays)
    }

    /// How hard an exercise of Technique is, in whatever key: its scale, and what is done with it. In the path the frequent ones come first, whether they are harder or not.
    private func hardness(of group: String) -> (scale: Double, form: Double) { Drill(group).map { ($0.source.level, $0.level) } ?? (0, 0) }
    /// The first of them is harder: a smaller leap in a harder scale is not.
    private func isAbove(_ one: (scale: Double, form: Double), _ other: (scale: Double, form: Double)) -> Bool { one.scale >= other.scale && one.form >= other.form && one != other }

    /// The step after or before this place. A passage goes its way one by one. Of Technique the nearest one in the path that is harder, or easier, by more than next to nothing and by no more than a level,
    /// on the way back one that was begun before the others; else the one that is so by the least. Where there is none, scale and form count together; at last what is open after it, or what is easier by
    /// next to nothing. What waits itself is no step.
    private func step(_ level: Level, from at: Int, _ all: [Rung]) -> Rung? {
        let isUp = level == .easy, speeds = Speeds.shared
        func isOpen(_ rung: Rung) -> Bool { !isThere(rung) && !rung.exercise.waits && !speeds.rests(rung.exercise.id, rung.key) && !isHeld(rung.exercise, rung.key) }
        guard subject == .technique else { return isUp ? all[(at + 1)...].first(where: isOpen) : at > 0 ? all[at - 1] : nil }
        let own = hardness(of: all[at].exercise.group)
        let steps = all.enumerated().filter { $0.offset != at && (isUp ? isOpen($0.element) : !isHeld($0.element.exercise, $0.element.key)) }.map { place, rung in
            let hard = hardness(of: rung.exercise.group), by = hard.scale + hard.form - own.scale - own.form
            return (rung: rung, isOn: isUp == (place > at), isWhole: isUp ? isAbove(hard, own) : isAbove(own, hard), by: isUp ? by : -by)
        }
        let more = steps.filter { $0.by > 0.2 }, near = more.filter { $0.isOn && $0.isWhole && $0.by < 1.01 }
        let first = (isUp ? near.first : near.last { isBegun($0.rung.exercise) } ?? near.last) ?? more.filter(\.isWhole).min { $0.by < $1.by } ?? more.min { $0.by < $1.by }
        return (first ?? (isUp ? steps.first(where: \.isOn) : steps.filter { $0.by > 0.01 }.max { $0.by < $1.by }))?.rung
    }

    /// It waits until something easier is known: the exercise that was too hard, and the harder ones that were not begun; of a passage those after it.
    func isHeld(_ exercise: Exercise, _ key: Int) -> Bool {
        guard climbs, !held.isEmpty else { return false }
        let own = exercise.variation == "part" ? exercise.group : exercise.id
        for (name, other) in held {
            guard let wall = rung(name), wall.exercise.group == exercise.group || subject == .technique, let first = rung(other), !isThere(first) else { continue }
            if subject == .technique {
                if wall.exercise.id == own || wall.exercise.variation == nil && wall.exercise.group == exercise.group { return true }
                guard wall.exercise.variation == nil, exercise.variation == nil, !isBegun(exercise), let family = Drill(exercise.group)?.family, Drill(wall.exercise.group)?.family == family,
                      isAbove(hardness(of: exercise.group), hardness(of: wall.exercise.group)) else { continue }
                return true
            }
            let all = rungs(exercise, key)
            guard let at = all.firstIndex(where: { $0.name == name }), let here = all.firstIndex(where: { $0.name == "\(own):\(key)" }), here >= at else { continue }
            if here == at || Speeds.shared.last[all[here].name] == nil { return true }
        }
        return false
    }

    /// The player says this of an exercise that is worked in a key.
    func say(_ level: Level, of exercise: Exercise, _ key: Int) -> Said {
        if !isPlacing, let own = say(level, inKeys: exercise, key) { return own }
        let speeds = Speeds.shared, own = Rung(exercise: exercise, key: key), all = rungs(exercise, key), isPart = exercise.variation == "part"
        // A form of an exercise, and a part of it, stand at its place.
        let at = all.firstIndex { $0.name == own.name } ?? all.firstIndex { $0.exercise.group == exercise.group && $0.exercise.variation == nil && (subject == .technique || $0.key == key) }
        guard !isPlacing, let at else { return Said(level: level, item: own.name) }
        let isForm = subject == .technique && exercise.variation != nil && !isPart
        var next: Rung?, isAgain = false
        if level == .easy {
            held[own.name] = nil
            if isPart {
                // The whole of it comes back.
                speeds.lengthen(exercise.group)
                next = all[at]
                speeds.rework(next!.exercise.id, [next!.key])
            } else {
                speeds.know(exercise.id, [key], of: exercise.keys, goal: exercise.goal, days: settings.goalDays, gap: rule.days, onAll: settings.room.isWhole, settings.push)
                if exercise.isOnce { speeds.know(once: exercise.id) } else if !isForm { note(own) }
                let waited = held.filter { $0.value == own.name }.keys.sorted().compactMap(rung).first { !isThere($0) && !speeds.rests($0.exercise.id, $0.key) && !isHeld($0.exercise, $0.key) }
                next = waited ?? step(.easy, from: at, all)
            }
        } else {
            next = isForm ? all[at] : step(.hard, from: at, all)
            if let next {
                speeds.rework(exercise.id, [key])
                if !exercise.isOnce { set(exercise.item(key), nil) }
                held[isPart ? all[at].name : own.name] = next.name
                speeds.rework(next.exercise.id, [next.key], isOnce: next.exercise.isOnce)
                if !next.exercise.isOnce { work(on: next.exercise.item(next.key)) }
            } else {
                let first = Int((max(Double(settings.push.firstTempo) / 3, Double(least)) * per(exercise)).rounded(.up))
                isAgain = speeds.slow(exercise.id, key, from: speeds.climbs[own.name]?.tempo ?? Int(start(exercise).rounded()), slowest: first)
            }
        }
        wanted = next?.name ?? (isAgain ? own.name : nil)
        settleDown()
        log.notice("\(level.rawValue, privacy: .public): \(own.name, privacy: .public); next \(self.wanted ?? "what has its turn", privacy: .public)")
        return Said(level: level, item: own.name, next: next?.name, isAgain: isAgain)
    }

    /// The item of a key that is known; all of them once the exercise is done.
    private func note(_ own: Rung) {
        let isDone = Speeds.shared.records[own.exercise.id]?.isDone == true, due = today() + (isDone ? rule.days : 1)
        for key in isDone ? own.exercise.keys : [own.key] { keep(own.exercise.item(key), isKnown: isDone, steps: needed - 1, due: due) }
    }

    /// What the player asked for by a press goes before all else of the area.
    func turn(wanted push: Push) -> Turn? {
        guard !isBrought, let name = wanted else { return nil }
        if let own = turn(inKeys: name, push) {
            bring()
            log.notice("turn of \(name, privacy: .public): the player asked for it")
            return own
        }
        guard let own = rung(name), focus == nil || focus == part(of: "\(own.exercise.group):\(own.key)") else { return nil }
        guard let climb = Speeds.shared.climb(own.exercise.id, [own.key], start: Int(start(own.exercise).rounded()), most: own.exercise.goal, limit: limit(own.exercise), least: least, per: per(own.exercise), reads: settings[practice: subject] != .off, push.once) else {
            wanted = nil
            return nil
        }
        bring()
        log.notice("turn of \(name, privacy: .public): the player asked for it; climb \(climb.account, privacy: .public)")
        return .climb(own.exercise, climb)
    }

    /// How the page calls what comes next, or what was too easy or too hard.
    func title(_ said: String) -> String {
        if subject == .mistakes, let step = Finding.split(said)?.step { return step.name }
        guard climbs else { return subject == .harmony || subject == .solo ? name(said) : short(said) }
        if let own = title(inKeys: said) { return own }
        guard let own = rung(said) else { return said }
        let key = MusicKey(rawValue: own.key).name, form = own.exercise.variation
        if subject == .technique {
            guard let drill = Drill(own.exercise.group) else { return own.exercise.group }
            return drill.title(in: MusicKey(rawValue: own.key)) + (drill.form == .reach && drill.leap.isApart && drill.leap.fitsBoth ? ", one hand after the other" : "") + (form.map { ", \($0)" } ?? "")
        }
        let words = ["right": "right hand alone", "left": "left hand alone", "own": "both hands", "in": "with the bars around it", "heart": "by heart, \(key)"]
        return Area(subject: subject, part: own.exercise.group).name + ", " + (form.flatMap { words[$0] } ?? key)
    }
}

extension Push {
    /// For one key that is asked for: how many had their turn today, and for how long, does not count.
    var once: Push {
        var own = self
        (own.keys, own.minutes) = (0, 0)
        return own
    }
}

// MARK: What was said, and the way back

extension Course {
    /// How everything stood that a press changes: the course, the speeds, the kinds of loudness.
    func wayBack() -> () -> Void {
        let all = [remember(), Speeds.shared.remember(), Shades.shared.remember()]
        return { all.forEach { $0() } }
    }

    /// At the upper edge for some seconds: what came of it, and "Undo".
    func tell(_ said: Said, _ undo: @escaping () -> Void) {
        if said.next != nil || said.isAgain { call(.next) }
        Notices.shared.tell(.init(id: "level", text: words(said), icon: said.level.icon, button: "Undo") {
            log.notice("undone: \(said.level.rawValue, privacy: .public)")
            undo()
        })
    }

    /// At the slowest tempo there is nothing easier: it rests until the next day.
    private func isAtRest(_ item: String) -> Bool {
        if climbs, let (group, key) = Drill.split(item) { return Speeds.shared.rests(group, key.rawValue) }
        guard let (id, _, _) = pushed(item) else { return false }
        return Speeds.shared.rests(id, subject == .harmony ? Harmony.key(item)?.rawValue ?? 0 : 0)
    }

    func words(_ said: Said) -> String {
        let isEasy = said.level == .easy, next = said.next.map { "Next: \(title($0))" }
        if subject == .keys, said.next == nil { return said.isAgain ? isEasy ? "Harder music from now on" : "Easier music from now on" : isEasy ? "This is the hardest music there is" : "This is the easiest music there is" }
        let own = "“\(title(said.item))”"
        guard let next else {
            return said.isAgain ? isEasy ? "\(own): harder music comes" : subject.isPlayed && [.leads, .transposing, .spare, .others].contains(subject) ? "\(own): easier music comes" : "\(own) comes again, slower"
                : isEasy ? "\(own) counts as known: it was the hardest here" : "\(own) \(isAtRest(said.item) ? "comes again tomorrow" : "begins anew"): nothing is easier here"
        }
        return isEasy ? "\(own) counts as known\(said.easier == 0 ? "" : ", with \(said.easier) easier one\(said.easier == 1 ? "" : "s")"). \(next)" : "\(own) waits. \(next)"
    }
}

extension Statistics {
    /// For the record: what was too easy or too hard, and what came next.
    func note(_ said: Said, _ course: Course) {
        notes.add(NoteLog.Step(event: said.level.rawValue.lowercased(), training: course.subject.rawValue, area: course.focus, title: said.item, reason: said.next ?? (said.isAgain ? "the same" : nil)))
    }
}

// MARK: Chosen by hand

/// In a session with things that are chosen by hand the settings stay as they are: what is too easy gives its place to the next step, what is too hard to the one before, until the session ends.
struct Swaps {
    /// What stands in the place of each: a progression with its way, a kind of chord, a rhythm, an item.
    private(set) var places: [String: String] = [:]
    private(set) var left: Set<String> = []
    /// Of music to read: so many levels harder; of rows of notes: so many notes more; of the tempo: this part.
    private(set) var levels = 0.0, more = 0, part = 1.0
    /// This comes before the others.
    private var first: String?

    mutating func takeFirst() -> String? { defer { first = nil }; return first }

    /// `own` gives its place to `next`; without one it leaves, if it was too easy.
    mutating func put(_ next: String?, for own: String, _ level: Level) {
        let all = places.filter { $0.value == own }.map(\.key), roots = all.isEmpty ? [own] : all
        first = next
        guard let next else {
            if level == .easy { left.insert(own) }
            return
        }
        for root in roots { places[root] = root == next ? nil : next }
        left.remove(next)
    }

    /// By what the choice names it. What comes next, or nothing.
    @MainActor mutating func put(_ said: Said, _ course: Course) -> String? {
        let item = said.item
        var own = item, next = said.next
        switch course.subject {
        case .harmony, .solo, .leads: (own, next) = (course.group(item), next.map(course.group))
        case .chords:
            guard let type = Chord(id: item)?.type else { return nil }
            (own, next) = (type.rawValue, next.flatMap { Chord(id: $0)?.type.rawValue })
        case .rhythm, .transposing:
            // The way to play it, and the distance, are set for all: another rhythm comes, other music, whatever kind was chosen.
            func name(_ item: String) -> String { String(item.prefix { $0 != ":" }) }
            let isRhythm = course.subject == .rhythm, isRatio = Ratio(name(item)) != nil
            // Only music that can come: some waits for the player's own chords, for a distance, a key or more keys on the piano.
            var music = course.settings.transposing
            music.music = Set(Transposing.Kind.allCases)
            let all = isRhythm ? (isRatio ? Ratio.ready.map(\.id) : Skill.all.sorted { $0.level < $1.level }.map(\.id)) : music.list.filter { course.settings.room.takes($0, of: .transposing) }
            own = isRhythm ? name(item) : name(item) + ":0"
            next = all.firstIndex(of: own).flatMap { at in said.level == .easy ? all[(at + 1)...].first : all[..<at].last }
        // Steps are chosen, not single passages or kinds of mistakes.
        case .fingers, .mistakes: (own, next) = (course.part(of: item), next.map(course.part))
        case .notes where item.hasPrefix("x"):
            more += said.level == .easy ? 1 : -1
            return nil
        default: break
        }
        if next == nil, said.level == .hard { part *= 2 / 3 }
        put(next, for: own, said.level)
        return next
    }
    mutating func move(_ level: Level) { levels += level == .easy ? 1 : -1 }

    /// What is chosen, with what came in its place, each once; never nothing.
    func of(_ all: [String]) -> [String] {
        guard !places.isEmpty || !left.isEmpty else { return all }
        var out: [String] = []
        for own in all.map({ places[$0] ?? $0 }) where !left.contains(own) && !out.contains(own) { out.append(own) }
        return out.isEmpty ? all : out
    }
    func of(_ notes: [Int]) -> [Int] { of(notes.map { "\($0)" }).compactMap { Int($0) } }
    /// Chords by their kind, on the same root.
    func of(frequent all: [String]) -> [String] {
        let kinds = all.compactMap { Chord(id: $0)?.type.rawValue }, there = Set(of(kinds))
        let out = all.compactMap { id -> String? in
            guard let own = Chord(id: id), case let kind = places[own.type.rawValue] ?? own.type.rawValue, there.contains(kind) else { return nil }
            return kind == own.type.rawValue ? id : ChordType(rawValue: kind).map { Chord(root: own.root, type: $0, bass: nil).id }
        }
        return out.isEmpty ? all : out
    }
    func of(_ all: [(way: LeadWay, style: Style?, sharps: Int)]) -> [(way: LeadWay, style: Style?, sharps: Int)] {
        var keys: [Int] = []
        for own in all where !keys.contains(own.sharps) { keys.append(own.sharps) }
        let names = of(all.map { $0.style?.id ?? $0.way.rawValue }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } })
        return names.compactMap { name in Leads.split("\(name):0").map { (way: $0.way, style: Leads.style(name)) } }.flatMap { own in keys.map { (own.way, own.style, $0) } }
    }
    func of(_ own: Harmony) -> [Harmony.Work] {
        guard !places.isEmpty || !left.isEmpty else { return own.works }
        return of(own.works.map { "\($0.progression.id):\($0.style?.id ?? $0.voicing.rawValue)" }).compactMap(own.work)
    }
    /// Progressions in their keys, and songs.
    func of(_ own: Solo) -> [String] {
        let all = own.list, chosen = Dictionary(grouping: all, by: Harmony.group)
        guard !places.isEmpty || !left.isEmpty else { return all }
        return of(all.map(Harmony.group)).flatMap { group -> [String] in
            if let own = chosen[group] { return own }
            if let (song, way) = Songs.split(group) { return own.items(song, way) }
            guard let (progression, way) = Solo.split(group) else { return [] }
            var one = own
            (one.progressions, one.ways) = ([progression.id], [way])
            return one.list
        }
    }
    /// Technique without the climb: every exercise in every key, the first one at the end.
    func of(_ own: Technique) -> [(drill: Drill, key: MusicKey)] {
        own.list.compactMap { next -> (drill: Drill, key: MusicKey)? in
            let name = "\(next.drill.group):\(next.key.rawValue)", other = places[name] ?? name
            return left.contains(other) ? nil : other == name ? next : own.exercise(other).map { ($0.drill, $0.keys[0]) }
        }.reversed()
    }
    /// The chosen steps with the chosen kinds of mistakes.
    func of(_ own: Finding) -> [String] {
        let all = own.list
        guard !places.isEmpty || !left.isEmpty else { return all }
        var one = own
        one.chosen = Set(of(Finding.Step.allCases.map(\.rawValue).filter { step in all.contains { $0.hasPrefix(step + ":") } }))
        return one.list.isEmpty ? all : one.list
    }
    func of(_ own: Rhythm) -> Rhythm {
        var out = own
        out.skills = Set(of(own.skills.sorted()))
        if let other = places[own.ratio.id].flatMap(Ratio.init) { out.ratio = other }
        return out
    }
    /// The levels of music to read that are chosen, so many harder or easier; `lowest`: nothing is below that.
    func of(_ chosen: ClosedRange<Double>, from lowest: Double) -> (Double, Double) {
        let high = min(10, max(lowest + 0.5, chosen.upperBound + levels))
        return (min(high, max(lowest, chosen.lowerBound + levels)), high)
    }
    /// The book has its grades two by two.
    @MainActor func grade(_ chosen: Int) -> Int { levels == 0 ? chosen : min(Course.grades.last!, max(Course.grades[0], chosen + 2 * Int(levels))) }
    func count(_ chosen: Int) -> Int { max(1, chosen + more) }
    /// `least`: no slower than that by itself, but where a slower one is chosen.
    func tempo(_ chosen: Int, _ least: Int) -> Int { max(min(chosen, least), Int((Double(chosen) * part).rounded())) }
    /// The player set the tempo: it is played as it is set.
    mutating func setTempo() { part = 1 }
}

extension Harmony {
    /// A progression with its way to play it, "I-V-vi-IV:close", as it would come if it were chosen.
    func work(_ group: String) -> Work? {
        guard let (progression, voicing) = Self.split(group) else { return nil }
        var own = self
        let style = Self.style(group)
        (own.progressions, own.voicings, own.rhythms) = ([progression.id], style == nil ? [voicing] : [], style.map { [$0.id] } ?? [])
        return own.works.first
    }
}

extension Technique {
    /// An exercise in a key, "major:thirds:7", with the hands, octaves and lengths that are set.
    func exercise(_ item: String) -> Exercise? {
        guard let (group, key) = Drill.split(item), let plain = Drill(group) else { return nil }
        var own = self
        (own.materials, own.forms, own.keys, own.times) = ([plain.material], [plain.form], [key], 1)
        if plain.form == .pattern { own.patterns = [String(group.split(separator: ":")[1])] }
        if plain.form == .reach { (own.leaps, own.reaches, own.drill.leap) = ([plain.leap.kind], [plain.leap.reach], plain.leap) }
        return own.exercises.first { $0.drill.group == group && $0.keys.contains(key) }.map { Exercise(drill: $0.drill, keys: [key]) }
    }
}
