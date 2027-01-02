import Foundation

/// "Too easy" and "Too hard", on everything that is practised: they are for the level and the kind of exercise, never for the tempo. Too easy: all of this level, and what is easier in the training, counts as known and does not
/// come any more; a harder level comes. Too hard: the level before comes, pressed again the one before that, through all kinds of exercise down to the easiest; what is as hard or harder waits until that is known.
enum Level: String, CaseIterable {
    case easy = "Too easy", hard = "Too hard"
    var icon: String { self == .easy ? "chevron.up.2" : "chevron.down.2" }
}

/// What a press has done.
struct Said: Equatable {
    let level: Level
    /// What was too easy or too hard, and what comes next: the item in the path of the training, or the name of the exercise and its key. Without another one the thing itself comes, in harder or easier
    /// music: `isAgain`; or nothing that is named.
    let item: String
    var next: String?
    var isAgain = false
    /// So many other things of this level and below were not known yet, and count as known with it.
    var easier = 0
    /// Nothing harder or easier is left in the training: the one that has it.
    var beside: Subject?
}

extension Course {
    // MARK: What is asked or played as an item

    /// What is one thing on the way from easy to hard: a progression, an improvisation or a way of playing lead sheets in all keys, every chord of a kind, a step of finding mistakes; else the item.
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
    private func home(_ thing: String) -> String { part(of: things[thing]![0]) }
    /// Learned, or taken as learned.
    private func isThere(_ item: String) -> Bool { self[item].stage == .known || self[item].isTaken == true }
    private func isBegun(_ thing: String) -> Bool { things[thing]!.contains { self[$0].stage != .waiting } }

    /// In this session the player went past all that there is, in every area.
    var isPassed: Bool { !climbs && !skipped.isEmpty && path.allSatisfy { skipped.contains($0) || isPast($0) || $0 == Finding.own && isPutAway($0) } }

    /// Its level was too easy: it does not come any more.
    func isPast(_ item: String) -> Bool { !passed.isEmpty && passed.contains(thing(item)) }
    /// It waits until something easier is known: what was too hard, and all that is as hard or harder and not known.
    func isHeld(_ item: String) -> Bool {
        guard let wall, self[item].stage != .known, case let own = thing(item), let level = levelOf[own] else { return false }
        return level >= wall || held[own] != nil
    }

    /// What still waits: that for which it waited may be known by now, or gone with the settings.
    func look() {
        guard !climbs else { return }
        if !held.isEmpty { held = held.filter { place[$0.value] != nil && !isThere($0.value) } }
        // Within the lowest level what is easier may stand beside it: then it waits by itself, with all that is above.
        wall = held.compactMap { own, next in levelOf[own].map { $0 == levelOf[thing(next)] ? $0 + 1 : $0 } }.min()
    }

    /// The next level up or down from a thing, as its things with the best one first. Its own kind goes on as long as it has a step there, and the nearest other kind follows; a level that only another kind has is not passed over.
    private func steps(_ level: Level, from own: String) -> [String] {
        let isUp = level == .easy, at = levelOf[own]!, kind = home(own), area = Set([kind]), waited = isUp ? waited(for: own) : []
        func isLike(_ thing: String) -> Bool {
            switch subject {
            // The book has each grade in every key; rows of single notes get longer.
            case .keys: thing.split(separator: ":").last == own.split(separator: ":").last
            case .notes: thing.hasPrefix("x") == own.hasPrefix("x")
            default: true
            }
        }
        let all = ladder.filter { (isUp ? levelOf[$0]! > at || waited.contains($0) : levelOf[$0]! < at) && !isElsewhere(home($0)) }
        return all.map { thing -> (thing: String, turn: [Int]) in
            let far = abs(levelOf[thing]! - at), isSame = area.contains(home(thing)), by = isUp ? rank(thing) : -rank(thing)
            // One level farther in its own kind is as near as the next one in another; what was too easy before is that far.
            return (thing, [waited.contains(thing) ? 0 : 1, isSame && !passed.contains(thing) ? max(1, far - 1) : far, isSame ? 0 : 1, far, isLike(thing) ? 0 : 1, passed.contains(thing) ? 1 : 0, isUp || isBegun(thing) ? 0 : 1, by])
        }.sorted { $0.turn.lexicographicallyPrecedes($1.turn) }.map(\.thing)
    }

    /// Where no level is below, its own has easier things, too: the easiest one first.
    private func easier(than own: String) -> [String] { ladder.filter { levelOf[$0] == levelOf[own] && rank($0) < rank(own) && !isElsewhere(home($0)) } }
    /// For one who comes from a harder training, where nothing is below this level: the area that begins nearest below it and has something left to learn, also where it had its turn today. Nothing where there are no such areas.
    func area(below level: Int, but isOff: (String) -> Bool) -> String? {
        guard !climbs, subject != .keys else { return nil }
        let first = Dictionary(ladder.filter { !things[$0]!.allSatisfy(isThere) }.map { (home($0), levelOf[$0]!) }, uniquingKeysWith: min)
        let open = parts.filter { first[$0] != nil && !isOff($0) && hasWork($0) }, easier = open.filter { first[$0]! < level }
        return easier.max { first[$0]! < first[$1]! } ?? open.min { first[$0]! < first[$1]! }
    }
    /// What waits until this is known.
    private func waited(for own: String) -> Set<String> { Set(held.filter { thing($0.value) == own }.keys) }

    /// The first of these things that can come. Automatic practice trains one area: where the next step stands in another one, it goes on there, if that is trained.
    private func step(_ level: Level, from item: String, _ all: [String]) -> String? {
        var all = all
        while let next = first(level, from: item, all) {
            let there = part(of: next)
            guard let focus, there != focus, turnTo?(there) != true else { return next }
            all.removeAll { home($0) == there }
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
                guard let first = open.first, held[thing] == nil, !lacksMusic(first) else { continue }
                return open.first { isLike($0) && (self[$0].stage != .waiting || hasKey($0)) } ?? first
            }
            // Where one chord of a kind was learned the others follow by themselves.
            if subject == .chords, open.contains(where: isThere) { continue }
            guard let next = open.first(where: { !isThere($0) && !isPutAway($0) && !isHeld($0) && !lacksMusic($0) && (hasKey($0) || self[$0].stage == .learning) }) else { continue }
            return next
        }
        return nil
    }

    /// The player says this of an item. Nothing is asked about it, and nothing else has to be done for it.
    func say(_ level: Level, of item: String) -> Said {
        let own = thing(item)
        guard !climbs, !isPlacing, let all = things[own], let at = levelOf[own] else { return Said(level: level, item: item) }
        var said = Said(level: level, item: item)
        if level == .easy {
            // In the lowest level what was too hard after it is next: that, and what is harder than that, is not too easy.
            let next = steps(.easy, from: own), end = waited(for: own).filter { levelOf[$0] == at }.map(rank).min() ?? .max
            let level = ladder.filter { (levelOf[$0]! < at || levelOf[$0]! == at && rank($0) < end) && !isElsewhere(home($0)) }
            held = held.filter { levelOf[$0.key].map { $0 > at } == true }
            said.easier = pass(level) - 1
            look()
            said.next = step(.easy, from: item, next)
            // Nothing harder is left: harder music of the same kind.
            if said.next == nil, raise(item, by: 1) {
                said.isAgain = true
                unpass { $0 == own }
                work(on: item)
            }
        } else {
            said.next = step(.hard, from: item, steps(.hard, from: own)) ?? step(.hard, from: item, easier(than: own))
            if let next = said.next {
                giveBack(item, all)
                held[own] = next
                let from = levelOf[thing(next)]!
                unpass { levelOf[$0]! >= from }
                takeUp(next)
            } else { said.isAgain = ease(item) }
        }
        if let next = said.next, self[next].stage == .waiting { work(on: next) }
        wanted = said.next ?? (said.isAgain ? item : nil)
        if let wanted { skipped.subtract(things[thing(wanted)] ?? []) } else { said.beside = subject.beside(level) }
        look()
        settleDown()
        log.notice("\(level.rawValue, privacy: .public): \(self.name(item), privacy: .public), level \(at); next \(said.next.map { "\(self.name($0)), level \(self.levelOf[self.thing($0)] ?? 0)" } ?? (said.isAgain ? "the same, \(level == .easy ? "harder" : "easier") music" : "what has its turn"), privacy: .public)")
        return said
    }

    /// These count as known, and do not come any more. How many of them were not.
    private func pass(_ all: [String]) -> Int {
        let new = all.filter { !passed.contains($0) && !things[$0]!.allSatisfy { self[$0].stage == .known } }.count
        for item in all.lazy.filter({ !self.passed.contains($0) }).flatMap({ self.things[$0]! }) {
            // What was never played is only taken as known: should it come after all, then as something new, at the tempo at which it would have come.
            var state = self[item]
            (state.stage, state.steps, state.misses, state.isTaken) = (.known, max(state.steps, needed(item)), 0, isMet(state) ? nil : true)
            state.shown = true
            (state.gap, state.due) = (max(state.gap, rule(item).days), Self.never)
            set(item, state)
        }
        passed.formUnion(all)
        skipped.formUnion(all.flatMap { things[$0]! })
        return new
    }
    /// It was played or asked, and not only taken as learned.
    func isMet(_ state: Item) -> Bool { state.shown && state.isTaken != true }
    /// A day that does not come.
    static let never = 1_000_000

    /// These are no longer too easy: what is known of them comes back after days, as all else.
    private func unpass(_ fits: (String) -> Bool) {
        let back = passed.filter { levelOf[$0] != nil && fits($0) }
        passed.subtract(back)
        for (index, item) in back.sorted().flatMap({ things[$0]! }).enumerated() where self[item].due == Self.never {
            var state = self[item]
            state.due = today() + state.gap + index / (subject.isPlayed ? 6 : 20)
            set(item, state)
        }
        skipped.subtract(back.flatMap { things[$0]! })
    }

    /// It waits as one that was not begun; of the chords of a kind those that are known stay so.
    private func giveBack(_ item: String, _ all: [String]) {
        for one in all where subject != .chords || one == item || self[one].stage == .learning { set(one, nil) }
        rest(all, false)
        if let (id, keys) = pushed(item) { Speeds.shared.rework(id, keys) }
    }

    /// The step before is at work, from its beginning, also where it was known.
    private func takeUp(_ item: String) {
        let all = things[thing(item)]!
        for one in subject == .harmony ? all.filter({ self[$0].stage != .waiting }) + [item] : [item] { work(on: one) }
        rest(all, false)
        if let (id, keys) = pushed(item) { Speeds.shared.rework(id, keys) }
    }

    /// In the record of the speeds, where one is worked up to its tempo.
    private func pushed(_ item: String) -> (id: String, keys: [Int])? {
        switch subject {
        case .harmony where !settings.harmony.isFree: (Self.id(harmony: group(item)), keys(harmony: group(item)))
        case .rhythm where Rhythm.split(item)?.way != Rhythm.piece: (Self.id(rhythm: item), [0])
        // A passage is worked up to its tempo once its fingers were found.
        case .fingers: Speeds.shared.climbs["\(Self.id(fingers: item)):0"].map { _ in (Self.id(fingers: item), [0]) }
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

    /// Nothing is easier here: easier music, where there is some. Else it begins anew at its tempo, and a question with its answer beside it, after another one.
    private func ease(_ item: String) -> Bool {
        let isEasier = raise(item, by: -1)
        work(on: item)
        guard !isEasier else { return true }
        rest(things[thing(item)]!, false)
        if let (id, keys) = pushed(item) { Speeds.shared.rework(id, keys) } else if !subject.isPlayed {
            var state = self[item]
            state.shown = false
            set(item, state)
        }
        return false
    }

    /// The climb of the progression that comes first, in its own key.
    func climb(wanted item: String) -> (name: String, climb: Climb)? {
        guard wanted == item, subject == .harmony, let (id, _) = pushed(item), let key = Harmony.key(item)?.rawValue else { return nil }
        let name = group(item), climb = Speeds.shared.climb(id, [key], start: Int(tempo(harmony: name).rounded()), most: goal(harmony: name), limit: limit, least: least, reads: settings.harmony.practice != .off, settings.push.once)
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
        return Said(level: level, item: item, isAgain: new != old, beside: new == old ? subject.beside(level) : nil)
    }

    // MARK: Technique and Pieces

    /// One exercise in one key: a step of the ladder.
    struct Rung {
        let exercise: Exercise, key: Int
        var name: String { "\(exercise.id):\(key)" }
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
        if isPast(rung.exercise) { return true }
        let record = Speeds.shared.records[rung.exercise.id]
        if rung.exercise.isOnce { return record != nil }
        // It went on to shorter notes: what it was known in before is not that.
        return !rung.exercise.isFaster && (record?.isDone == true || Speeds.shared.last[rung.name]?.goals ?? 0 >= settings.goalDays)
    }

    /// Its level was too easy: it does not come any more. Of a passage its own step alone.
    func isPast(_ exercise: Exercise) -> Bool { !passed.isEmpty && passed.contains(subject == .technique ? exercise.group : exercise.id) }

    /// How hard an exercise of Technique is, in whatever key: its scale, and what is done with it. In the path the frequent ones come first, whether they are harder or not.
    func height(ofGroup group: String) -> Double { Drill(group).map { max(0, $0.source.level + $0.level) } ?? 0 }
    func level(ofGroup group: String) -> Int { Int(min(Double(Self.topLevel), height(ofGroup: group))) }

    /// The next level of Technique up or down, in its own group as long as that has a step there; a passage goes its way one by one.
    private func step(_ level: Level, from own: Rung) -> Rung? {
        let isUp = level == .easy
        func isOpen(_ exercise: Exercise, _ key: Int) -> Bool { !isThere(Rung(exercise: exercise, key: key)) && !exercise.waits && !Speeds.shared.rests(exercise.id, key) && !isHeld(exercise, key) }
        guard subject == .technique else {
            let all = passage(own.exercise.group).flatMap { one in one.keys.map { Rung(exercise: one, key: $0) } }, id = own.exercise.variation == "part" ? own.exercise.group : own.exercise.id
            guard let at = all.firstIndex(where: { $0.exercise.id == id && $0.key == own.key }) ?? all.firstIndex(where: { $0.exercise.id == id }) else { return nil }
            // By hand a step is easier or harder, in another key it is the same one.
            return isUp ? all[(at + 1)...].first { $0.exercise.id != id && isOpen($0.exercise, $0.key) } : all[..<at].last { $0.exercise.id != id }
        }
        let at = self.level(ofGroup: own.exercise.group), family = Drill(own.exercise.group)?.family.rawValue, other = MusicKey(rawValue: own.key).relative.rawValue
        let here = height(ofGroup: own.exercise.group)
        // Where no level is below, its own has easier exercises, too: the easiest one comes.
        func all(_ isLowest: Bool) -> [(rung: Rung, turn: [Int], part: String)] { Drill.Family.allCases.map(\.rawValue).filter { focus == nil || $0 == focus || turnTo != nil }.enumerated().flatMap { place, part in exercises(in: part).enumerated().compactMap { rank, exercise -> (rung: Rung, turn: [Int], part: String)? in
            let there = self.level(ofGroup: exercise.group), far = abs(there - at), isSame = part == family
            guard isUp ? there > at : isLowest ? there == at && height(ofGroup: exercise.group) < here : there < at, let key = exercise.keys.first(where: { $0 == own.key }) ?? exercise.keys.first(where: { $0 == other }) ?? exercise.keys.first, isUp ? isOpen(exercise, key) : held["\(exercise.id):\(key)"] == nil else { return nil }
            if isLowest { return (Rung(exercise: exercise, key: key), [Int(100 * height(ofGroup: exercise.group)), place, rank], part) }
            return (Rung(exercise: exercise, key: key), [isSame && !isPast(exercise) ? max(1, far - 1) : far, isSame ? 0 : 1, far, isUp || isBegun(exercise) ? 0 : 1, place, isUp ? rank : -rank], part)
        } }.sorted { $0.turn.lexicographicallyPrecedes($1.turn) } }
        for next in isUp ? all(false) : all(false) + all(true) { if focus == nil || next.part == focus || turnTo?(next.part) == true { return next.rung } }
        return nil
    }

    /// It waits until something easier is known: the exercise that was too hard, and all that is as hard or harder and not known; of a passage what comes after it.
    func isHeld(_ exercise: Exercise, _ key: Int) -> Bool {
        guard climbs, !held.isEmpty, !isThere(Rung(exercise: exercise, key: key)) else { return false }
        let own = exercise.variation == "part" ? exercise.group : exercise.id
        return held.contains { name, other in
            guard let wall = rung(name), let first = rung(other), !isThere(first), first.exercise.id != own else { return false }
            if subject == .technique {
                let here = level(ofGroup: exercise.group), top = level(ofGroup: wall.exercise.group)
                return here > top || here == top && (level(ofGroup: first.exercise.group) < top || height(ofGroup: exercise.group) >= height(ofGroup: wall.exercise.group))
            }
            let all = passage(exercise.group).map(\.id)
            guard wall.exercise.group == exercise.group, let at = all.firstIndex(of: wall.exercise.id), let here = all.firstIndex(of: own) else { return false }
            return here >= at
        }
    }

    /// The player says this of an exercise that is worked in a key. Its tempo stays as it is.
    func say(_ level: Level, of exercise: Exercise, _ key: Int) -> Said {
        if !isPlacing, let own = say(level, inKeys: exercise, key) { return own }
        let speeds = Speeds.shared, own = Rung(exercise: exercise, key: key)
        var said = Said(level: level, item: own.name)
        guard !isPlacing else { return said }
        var next: Rung?
        if level == .easy, exercise.variation == "part" {
            // The whole of it comes back.
            speeds.lengthen(exercise.group)
            next = (subject == .technique ? exercises(in: part(of: "\(exercise.group):\(key)")) : passage(exercise.group)).first { $0.id == exercise.group }.map { Rung(exercise: $0, key: key) }
            next.map { speeds.rework($0.exercise.id, [$0.key]) }
        } else if level == .easy {
            let at = self.level(ofGroup: exercise.group), waited = held.filter { $0.value == own.name }.keys.sorted().compactMap(rung).first
            // In the lowest level what was too hard after it is next: that, and what is harder than that, is not too easy.
            let end = waited.flatMap { self.level(ofGroup: $0.exercise.group) == at ? height(ofGroup: $0.exercise.group) : nil } ?? .infinity
            let all = subject == .technique ? Set(patterns.values.joined().filter { self.level(ofGroup: $0) < at || self.level(ofGroup: $0) == at && height(ofGroup: $0) < end }) : [exercise.id]
            said.easier = all.subtracting(passed).count - 1
            held = held.filter { rung($0.key).map { wall in subject == .technique ? self.level(ofGroup: wall.exercise.group) > at : wall.exercise.id != exercise.id } == true }
            passed.formUnion(all)
            next = waited.flatMap { isThere($0) || speeds.rests($0.exercise.id, $0.key) || isHeld($0.exercise, $0.key) ? nil : $0 } ?? step(.easy, from: own)
        } else {
            next = step(.hard, from: own)
            if let next {
                speeds.rework(exercise.id, [key])
                if !exercise.isOnce { set(exercise.item(key), nil) }
                held[exercise.variation == "part" || subject == .technique ? "\(exercise.group):\(key)" : own.name] = next.name
                let from = self.level(ofGroup: next.exercise.group)
                passed = subject == .technique ? passed.filter { self.level(ofGroup: $0) < from } : passed.subtracting([next.exercise.id, exercise.id])
                speeds.rework(next.exercise.id, [next.key], isOnce: next.exercise.isOnce)
                if !next.exercise.isOnce { work(on: next.exercise.item(next.key)) }
            }
        }
        (said.next, wanted) = (next?.name, next?.name)
        if next == nil { said.beside = subject.beside(level) }
        settleDown()
        log.notice("\(level.rawValue, privacy: .public): \(own.name, privacy: .public); next \(self.wanted ?? "what has its turn", privacy: .public)")
        return said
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
        var said = said
        // Automatic practice goes on in the easier or harder training; one that does not come today is not named there.
        let back = said.beside.flatMap { passTo?($0, said.level) }
        if passTo != nil, back == nil { said.beside = nil }
        // What begins anew does so at once, too, where nothing else of its area is left.
        if said.next != nil || said.isAgain || said.level == .hard && back == nil && !isAtRest(said.item) { call(.next) }
        Notices.shared.tell(.init(id: "level", text: words(said, goesOn: back != nil), icon: said.level.icon, button: "Undo") { [self, said] in
            log.notice("undone: \(said.level.rawValue, privacy: .public)")
            undo()
            guard let back else { return }
            // Its page may be gone by now.
            if subject != .keys, wanted == nil { wanted = said.item }
            back()
        })
    }

    /// It had its turn today, and rests until the next day.
    private func isAtRest(_ item: String) -> Bool {
        if climbs, let (group, key) = Drill.split(item) { return Speeds.shared.rests(group, key.rawValue) }
        guard let (id, _) = pushed(item) else { return false }
        return Speeds.shared.rests(id, subject == .harmony ? Harmony.key(item)?.rawValue ?? 0 : 0)
    }

    /// `goesOn`: Automatic practice goes on in the training that is easier or harder.
    func words(_ said: Said, goesOn: Bool = false) -> String {
        let isEasy = said.level == .easy, next = said.next.map { "Next: \(title($0))" }, beside = said.beside.map { ". \(goesOn ? "Next" : isEasy ? "Harder" : "Easier"): \($0.title)" } ?? ""
        if subject == .keys, said.next == nil { return said.isAgain ? isEasy ? "Harder music from now on" : "Easier music from now on" : (isEasy ? "This is the hardest music there is" : "This is the easiest music there is") + beside }
        // A song has its quotation marks.
        let name = title(said.item), own = name.contains("“") ? name : "“\(name)”"
        guard let next else {
            return said.isAgain ? "\(own): \(isEasy ? "harder" : "easier") music comes" : isEasy ? "\(own) counts as known: it was the hardest here\(beside)" : "\(own) \(goesOn ? "waits" : isAtRest(said.item) ? "comes again tomorrow" : "begins anew"): nothing is easier here\(beside)"
        }
        return isEasy ? "\(own) counts as known\(said.easier < 1 ? "" : ", with all of its level: \(said.easier) more"). \(next)" : "\(own) waits. \(next)"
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
    /// Of music to read: so many levels harder; of rows of notes: so many notes more.
    private(set) var levels = 0.0, more = 0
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
        // Which other kinds come is chosen: several notes get one more or one less, and where no note is harder alone, two of the chosen ones follow each other.
        case .notes where Int(item) == nil || next.map { Int($0) == nil } == true:
            let old = Int(item) == nil ? Int(String(item.reversed().prefix { $0.isNumber }.reversed())) ?? 1 : 1, new = min(item.hasPrefix("r:") ? 8 : .max, max(1, old + (said.level == .easy ? 1 : -1)))
            (more, places, left) = (more + new - old, [:], [])
            return new == old || new == 1 ? nil : (Int(item) == nil ? String(item.prefix(item.count - "\(old)".count)) : "x") + "\(new)"
        default: break
        }
        put(next, for: own, said.level)
        leave(said, course, next)
        return next
    }
    /// All of its level goes with it: what is no harder than what was too easy, and what is no easier than what was too hard.
    @MainActor private mutating func leave(_ said: Said, _ course: Course, _ next: String?) {
        guard next != nil || said.level == .easy, let at = course.levelOf[course.thing(said.item)] else { return }
        // Within the lowest level only the thing itself was too hard.
        let isSame = said.next.map { course.levelOf[course.thing($0)] == at } ?? false
        let all = course.ladder.filter { said.level == .easy ? course.levelOf[$0]! <= at : isSame ? course.levelOf[$0]! > at || $0 == course.thing(said.item) : course.levelOf[$0]! >= at }
        let names: [String] = switch course.subject {
        case .harmony, .solo, .leads, .chords, .mistakes, .byEar, .shift, .theory, .others: all
        case .notes: all.filter { !$0.hasPrefix("x") }
        // A rhythm leaves with its last way to be played.
        case .rhythm: Array(Set(all.map(Self.first)).subtracting(course.ladder.filter { !all.contains($0) }.map(Self.first)))
        default: []
        }
        left.formUnion(names.filter { $0 != next })
    }
    private static func first(_ item: String) -> String { String(item.prefix { $0 != ":" }) }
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
