import Foundation

/// A key whose turn it is: the day on which it was begun, and the lines that are still to come in it.
struct KeyVisit: Codable, Equatable {
    /// As in `MusicKey`.
    let key: Int
    let day: Int
    var left: [String]
}

extension Syllabus {
    /// What is asked for in one key, with the name under which `Speeds` keeps its tempo there.
    struct Step {
        let target: Target, item: String, notes: Int
        /// "major:pentascale-1-apart:7@100"
        var name: String { "\(item)@\(notes)" }
    }
    static let steps: [Int: [Line: [Step]]] = Dictionary(uniqueKeysWithValues: keys.map { key in
        (key.rawValue, Dictionary(uniqueKeysWithValues: Line.allCases.filter { $0.suits(key) }.map { line in
            (line, line.targets(in: key).map { Step(target: $0, item: "\($0.id):\($0.key(key).rawValue)", notes: $0.notes) })
        }))
    })
    /// The line to which an exercise belongs, by its name without a key.
    static let lines = Dictionary(steps.values.flatMap { $0 }.flatMap { line, all in all.map { ($0.target.id, line) } }) { first, _ in first }
    /// The notes a minute of each exercise on the first level that has it.
    static let least = Dictionary(steps.values.flatMap { $0.values.joined() }.map { ($0.target.id, $0.notes) }, uniquingKeysWith: min)
    /// How an exercise is written on the first level that asks for this tempo.
    static func drill(_ id: String, at tempo: Int) -> Drill? {
        let all = targets[id] ?? []
        return (all.filter { $0.notes >= tempo }.min { $0.notes < $1.notes } ?? all.max { $0.notes < $1.notes })?.drill
    }
    private static let targets = Dictionary(grouping: steps.values.flatMap { $0.values.joined() }.map(\.target), by: \.id)
}

/// Technique by the piano syllabus (Syllabus.swift), key by key. A day begins one key, with one exercise of each line that is open in it, and what a day leaves of its key comes before the next one. In each key each line goes by itself from
/// level to level.
extension Course {
    struct KeyTurn {
        let visit: KeyVisit, key: MusicKey, target: Syllabus.Target, exercise: Exercise
        /// It was begun today and is not put away.
        let isMidway: Bool
    }

    /// Whoever chooses the exercises has these alone, and who switches this area off has the groups as they are.
    var goesByKeys: Bool { subject == .technique && !settings.technique.chosen && !(settings.leavesAreas && Area(subject: subject, part: Area.keys).isOff(settings)) }

    private func steps(_ line: Syllabus.Line, _ key: MusicKey) -> [Syllabus.Step] { Syllabus.steps[key.rawValue]?[line] ?? [] }

    /// Notes a minute that were clean.
    private func clean(_ item: String) -> Int { max(Speeds.shared.last[item]?.tempo ?? 0, Speeds.shared.best[item]?.tempo ?? 0) }
    /// The scale that the app had before there were levels.
    private func older(_ key: MusicKey) -> String { "\(key.isMinor ? "harmonic" : "major"):run:\(key.rawValue)" }
    /// Below this level all is there, in every key: who plays the scales of a level in the check-up has what lies below it, and what was too easy is no longer asked for.
    private var asksFrom: Int { max(Int(level(named: Self.examined) ?? 0), Syllabus.Line.legato.targets(in: Syllabus.keys[0]).last { Double($0.notes) <= scale }?.level.rawValue ?? 0) }
    private static let examined = "~exam"
    /// From this level on all waits, in every key: the easiest one that was too hard.
    private var waitsFrom: Int { held.keys.compactMap { $0.hasPrefix(Self.examined) ? Int($0.dropFirst(Self.examined.count)) : nil }.min() ?? .max }

    /// How many steps of a line are reached in a key. The older scale counts where one octave is asked for.
    func step(_ line: Syllabus.Line, _ key: MusicKey) -> Int {
        let all = steps(line, key), first = asksFrom, older = line == .legato ? clean(older(key)) : 0
        if let back = all.firstIndex(where: { $0.name == held[wall(line, key)] }) { return back }
        return (all.lastIndex { $0.target.level.rawValue < first || max(clean($0.item), $0.target.octaves == 1 ? older : 0) >= $0.notes } ?? -1) + 1
    }
    /// The steps that are still to come; of a line that was too hard the one before alone. Shorter notes than before wait for the other exercises, unless the player asked for them.
    private func open(_ line: Syllabus.Line, _ key: MusicKey, isAsked: Bool = false) -> [Syllabus.Step] {
        let top = waitsFrom, all = steps(line, key).filter { $0.target.level.rawValue < top }, at = step(line, key)
        // The easier step stands in another line: this one waits for it.
        if let easier = held[wall(line, key)] { return all.contains { $0.name == easier } ? Array(all.dropFirst(at).prefix(1)) : [] }
        guard at < all.count else { return [] }
        let end = isAsked ? nil : all.indices.dropFirst(max(1, at)).first { all[$0].target.length > all[$0 - 1].target.length && !isBegun(all[$0], after: all[$0 - 1]) && isAhead(all[$0 - 1].target.level) }
        return Array(all[min(at, end ?? all.count)..<(end ?? all.count)])
    }
    /// It was clean faster than the step before it asks for, or is at work today.
    private func isBegun(_ step: Syllabus.Step, after other: Syllabus.Step) -> Bool {
        clean(step.item) > (step.item == other.item ? other.notes : 0) || Speeds.shared.climbs[step.item].map { $0.day == today() && !$0.isOver && $0.per >= step.target.drill.perBeat } == true
    }
    /// Too much of what the syllabus asks for up to this level is still to come, all lines and keys together. What does not lie on the keyboard is not waited for.
    private func isAhead(_ level: Syllabus.Level) -> Bool {
        let others = others
        if let known = others.ahead[level] { return known }
        let all = Syllabus.keys.flatMap { key in
            Syllabus.Line.allCases.compactMap { line -> Bool? in
                let own = steps(line, key).prefix { $0.target.level <= level && settings.room.takes($0.item, of: .technique) }
                return own.isEmpty ? nil : step(line, key) >= own.count
            }
        }, isAhead = isTooMuch(all.count { !$0 }, of: all.count)
        others.ahead[level] = isAhead
        return isAhead
    }
    /// Whether a line is past these note values in most of its keys; nothing of one that has no shorter ones after them.
    func isPast(_ line: Syllabus.Line, _ value: Int) -> Bool? {
        let all = Syllabus.keys.compactMap { key -> Bool? in
            let own = steps(line, key)
            guard own.first?.target.length ?? 4 <= value, let next = own.firstIndex(where: { $0.target.length > value }), settings.room.takes(own[next].item, of: .technique) else { return nil }
            return step(line, key) >= next
        }
        return all.isEmpty ? nil : !isTooMuch(all.count { !$0 }, of: all.count)
    }
    /// The name under which a line of a key waits for an easier step.
    private func wall(_ line: Syllabus.Line, _ key: MusicKey) -> String { "\(line.rawValue):\(key.rawValue)" }

    /// What is open in a key and lies on the keyboard: the lines that begin at the level of its scale or below. One that was begun is at most a level ahead of the scale.
    func lines(in key: MusicKey) -> [Syllabus.Line] {
        let scale = steps(.legato, key), level = scale[min(step(.legato, key), scale.count - 1)].target.level.rawValue
        return Syllabus.Line.allCases.filter { line in
            let at = step(line, key)
            guard let next = open(line, key).first else { return false }
            return next.target.level.rawValue <= level + (at > 0 ? 1 : 0) && settings.room.takes(next.item, of: .technique) && !rests(atWall: next.target.id)
        }
    }

    /// The last day on which a line was played in a key; `ofLevels`: the older scale does not count.
    private func day(_ line: Syllabus.Line, _ key: MusicKey, ofLevels: Bool = false) -> Int { (steps(line, key).map(\.item) + (line == .legato && !ofLevels ? [older(key)] : [])).compactMap { Speeds.shared.last[$0]?.day }.max() ?? -1 }

    private static func line(_ item: String) -> Syllabus.Line? { item.lastIndex(of: ":").flatMap { Syllabus.lines[String(item[..<$0])] } }
    /// The lines that had their turn today, in whichever key, and those of which the place at a wall had it.
    private var played: Set<Syllabus.Line> {
        let day = today(), walls = settings.wall.isOn ? Speeds.shared.stops.filter { $0.value.isWorked(on: day) }.keys.compactMap { Syllabus.lines[$0] } : []
        return Set(Speeds.shared.climbs.filter { $0.value.day == day && $0.value.isOver }.keys.compactMap(Self.line)).union(walls)
    }

    /// The key that waited longest, of several the first one of the syllabus. A chromatic scale is the same in major and minor: the other one of the two has it on another round.
    private var nextVisit: KeyVisit? {
        let left = Set(visits.map(\.key)), all = Syllabus.keys.enumerated().filter { !left.contains($0.element.rawValue) }.map { (key: $0.element, place: $0.offset, day: lastTurn(ofKey: $0.element.rawValue) ?? day(.legato, $0.element)) }
        return all.sorted { ($0.day, $0.place) < ($1.day, $1.place) }.lazy.map { own in
            KeyVisit(key: own.key.rawValue, day: self.today(), left: self.lines(in: own.key).filter { $0 != .chromatic || self.day($0, own.key) < self.today() - 1 }.map(\.rawValue))
        }.first { !$0.left.isEmpty }
    }

    /// What comes now: the rest of the keys that were begun, then one new key a day. Nothing once that had its turn.
    var keyTurn: KeyTurn? {
        guard goesByKeys else { return nil }
        let played = played, turns = visits.compactMap { turn(of: $0, played) }
        if let own = turns.first(where: \.isMidway) ?? turns.first { return own }
        guard !visits.contains(where: { $0.day == today() }) else { return nil }
        return nextVisit.flatMap { turn(of: $0, played) }
    }

    /// The line of a key that waited longest, and none that was played today in another key.
    private func turn(of visit: KeyVisit, _ played: Set<Syllabus.Line>) -> KeyTurn? {
        let key = MusicKey(rawValue: visit.key)
        let open = visit.left.compactMap(Syllabus.Line.init).filter { !played.contains($0) }.enumerated().compactMap { place, line -> (turn: KeyTurn, day: Int, place: Int)? in
            let all = open(line, key)
            guard let next = all.first, settings.room.takes(next.item, of: .technique), !rests(atWall: next.target.id) else { return nil }
            let climb = Speeds.shared.climbs[next.item].flatMap { $0.day == today() && !$0.isOver ? $0 : nil }, own = exercise(all, climb?.per), push = daily(settings.push)
            guard Speeds.shared.nextKey(own.id, own.keys, most: most(own.id, own.goal), per: own.drill!.perBeat, push) != nil else { return nil }
            return (KeyTurn(visit: visit, key: key, target: next.target, exercise: own, isMidway: climb != nil), day(line, key), place)
        }
        return open.min { ($0.turn.isMidway ? 0 : 1, $0.day, $0.place) < ($1.turn.isMidway ? 0 : 1, $1.day, $1.place) }?.turn
    }

    /// The first of these steps. Reached without a mistake it goes on to the tempo of the next level, as long as the notes and their values stay the same. `per`: the note values in which it was begun.
    private func exercise(_ all: [Syllabus.Step], _ per: Double?) -> Exercise {
        let same = all.prefix { $0.item == all[0].item && $0.target.length == all[0].target.length }, own = same.first { $0.target.drill.perBeat == per } ?? all[0], id = own.target.id
        return Exercise(id: id, group: id, keys: [Int(own.item.split(separator: ":").last!)!], goal: same.map(\.notes).max()!, drill: own.target.drill, level: own.target.level.name)
    }

    /// Where it begins in a key in which it was never played: at a share of what was clean in the last key, or in the last exercise of chords or of single notes, and no faster than the first tempo.
    private func start(_ exercise: Exercise) -> Int {
        func isOfChords(_ id: String) -> Bool? { Syllabus.drills[id].map { [.solid, .full].contains($0.form) } }
        let all = Speeds.shared.last.filter { $0.value.tempo > 0 && $0.value.day > 0 }.map { (id: String($0.key.prefix(upTo: $0.key.lastIndex(of: ":") ?? $0.key.endIndex)), day: $0.value.day, tempo: $0.value.tempo) }
        func latest(_ some: (String) -> Bool) -> Int? { all.filter { some($0.id) }.max { ($0.day, $0.tempo) < ($1.day, $1.tempo) }?.tempo }
        let known = latest { $0 == exercise.id } ?? latest { isOfChords($0) == isOfChords(exercise.id) }, first = Double(settings.push.firstTempo) * exercise.drill!.perBeat
        return Int(min(first, known.map { Double(settings.push.known * $0) / 100 } ?? first).rounded())
    }

    func nextInKey(_ push: Push) -> Turn? {
        guard let turn = keyTurn, case let own = turn.exercise,
              let climb = Speeds.shared.climb(own.id, own.keys, start: start(own), most: most(own.id, own.goal), least: least, per: own.drill!.perBeat, reads: settings[practice: subject] != .off, isHeld: isAtWall(own.id), daily(push)) else { return nil }
        // Closed and opened again the app goes on in the same key.
        if !visits.contains(where: { $0.key == turn.visit.key }) { begin(turn.visit) }
        log.notice("key of the day: \(turn.key.name, privacy: .public), \(turn.target.line.rawValue, privacy: .public), \(turn.target.level.name, privacy: .public): climb \(own.id, privacy: .public) \(climb.account, privacy: .public)")
        return .climb(own, climb)
    }

    /// It was put away for the day.
    func climbed(_ line: Syllabus.Line, _ exercise: Exercise, _ climb: Climb) {
        let item = "\(exercise.id):\(climb.key)"
        Returning.shared.count(isBack: false)
        if let key = home(of: item, line) {
            // The easier step is there again: what was too hard is open.
            let back = steps(line, key).filter { $0.item == item && climb.fastest ?? 0 >= $0.notes }.map(\.name)
            held = held.filter { !back.contains($0.value) }
            putAway(line, ofKey: key.rawValue)
        }
        watch(exercise.id, [climb.key], exercise.goal, inKeys: true)
        // The keys that were begun do not wait for what rests now.
        if rests(atWall: exercise.id) { leave(line) { key in steps(line, MusicKey(rawValue: key)).contains { $0.target.id == exercise.id } } }
        owe(exercise)
        turnsDone += 1
        log.notice("put away \(item, privacy: .public): \(climb.fastest ?? 0) of \(exercise.goal)")
    }

    /// What was played today, for "Play it anyway".
    var keysToday: [Exercise] {
        Speeds.shared.climbs.filter { $0.value.day == today() }.sorted { $0.key < $1.key }.compactMap { item, climb in
            guard let line = Self.line(item), let all = Syllabus.steps.values.lazy.compactMap({ $0[line] }).first(where: { $0.contains { $0.item == item } }) else { return nil }
            return exercise(all.filter { $0.item == item }, climb.per)
        }
    }

    /// The keys in which an exercise was clean at the tempo that the syllabus asks for, on the day on which it was played last, and how many notes a minute that were. None where it was slower.
    func reached(inKeys id: String) -> (keys: Set<MusicKey>, speed: Int) {
        let all = Speeds.shared.last.filter { $0.key.hasPrefix(id + ":") && $0.value.day > 0 }, day = all.values.map(\.day).max(), own = all.filter { $0.value.day == day && $0.value.tempo >= Syllabus.least[id] ?? .max }
        return (Set(own.keys.compactMap { $0.split(separator: ":").last.flatMap { Int($0) } }.map { MusicKey(rawValue: $0) }), own.values.map(\.tempo).max() ?? 0)
    }

    // MARK: Too easy, too hard (Levels.swift)

    /// The key in which an exercise was played: one of those at work first, as a chromatic scale belongs to two.
    private func home(of item: String, _ line: Syllabus.Line) -> MusicKey? {
        (visits.filter { $0.left.contains(line.rawValue) }.map { MusicKey(rawValue: $0.key) } + Syllabus.keys).first { steps(line, $0).contains { $0.item == item } }
    }
    private func place(_ name: String) -> (line: Syllabus.Line, key: MusicKey)? {
        let item = String(name.prefix { $0 != "@" })
        return Self.line(item).flatMap { line in home(of: item, line).map { (line, $0) } }
    }

    /// Too easy: all that the syllabus asks for up to this level counts as reached, in every key, and an exercise of the next level comes at once. Too hard: one of the level before, and this level waits in every key until that is reached
    /// again. What is the same exercise, only faster or slower, is no step.
    func say(_ level: Level, inKeys exercise: Exercise, _ key: Int) -> Said? {
        let item = "\(exercise.id):\(key)", speeds = Speeds.shared
        guard let now = Syllabus.Level.allCases.first(where: { $0.name == exercise.level })?.rawValue, let (line, home) = place(item) else { return nil }
        var said = Said(level: level, item: item)
        // Its own line goes on before the others.
        let all = ([line] + Syllabus.Line.allCases.filter { $0 != line && $0.suits(home) }).enumerated().flatMap { place, line in
            steps(line, home).filter { $0.target.id != exercise.id && settings.room.takes($0.item, of: .technique) }.map { (step: $0, line: line, level: $0.target.level.rawValue, place: place) }
        }
        held = held.filter { !$0.value.hasPrefix(item + "@") }
        var next: (step: Syllabus.Step, line: Syllabus.Line, level: Int, place: Int)?
        if level == .easy {
            held = held.filter { Int($0.key.dropFirst(Self.examined.count)).map { $0 > now } ?? false && $0.key.hasPrefix(Self.examined) }
            next = all.filter { $0.level > now && $0.level < waitsFrom }.min { ($0.level, $0.place) < ($1.level, $1.place) }
            set(level: Double(next?.level ?? now + 1), of: Self.examined)
        } else {
            next = all.filter { $0.level < now }.max { ($0.level, -$0.place) < ($1.level, -$1.place) }
            if let next {
                set(level: Double(min(asksFrom, next.level)), of: Self.examined)
                (held[Self.examined + "\(now)"], held[wall(next.line, home)]) = (next.step.name, next.step.name)
                if next.line != line { held[wall(line, home)] = next.step.name }
                speeds.rework(exercise.id, [key])
            }
        }
        if let next { speeds.rework(next.step.target.id, [Int(next.step.item.split(separator: ":").last!)!]) } else if level == .easy { putAway(line, ofKey: home.rawValue) }
        (said.next, wanted) = (next?.step.name, next?.step.name)
        others.ahead = [:]
        settleDown()
        log.notice("\(level.rawValue, privacy: .public): \(item, privacy: .public), level \(now); next \(self.wanted ?? "what has its turn", privacy: .public)")
        return said
    }

    /// What the player asked for by a press: that step of its line, also where the same exercise as before, only faster, would stand before it. After "Undo" the exercise has no step in its name: another one of its level may stand before it.
    func turn(inKeys name: String, _ push: Push) -> Turn? {
        guard goesByKeys, focus == nil || focus == Area.keys, let (line, key) = place(name), case let there = open(line, key, isAsked: true), !there.isEmpty,
              case let own = exercise((there.firstIndex { $0.name == name } ?? there.firstIndex { $0.item == name }).map { Array(there[$0...]) } ?? there, nil),
              let climb = Speeds.shared.climb(own.id, own.keys, start: start(own), most: own.goal, least: least, per: own.drill!.perBeat, reads: settings[practice: subject] != .off, push.once) else { return nil }
        return .climb(own, climb)
    }

    /// How the page calls an exercise, and a step with its level.
    func title(inKeys name: String) -> String? {
        guard let (line, key) = place(name), case let item = name.prefix(while: { $0 != "@" }), let own = steps(line, key).first(where: { $0.name == name || $0.item == item }) else { return nil }
        let title = own.target.drill.title(in: key)
        return name.contains("@") ? "\(title), \(steps(line, key).first { $0.name == name }!.target.level.name)" : title
    }

    // MARK: Beside the other groups

    /// The syllabus has the scales, chords and arpeggios: these groups come once all of it is reached, or where the rest does not lie on the keyboard.
    func isInKeys(_ part: String) -> Bool { goesByKeys && [Drill.Family.scales, .chords, .arpeggios].contains { $0.rawValue == part } && Syllabus.keys.contains { !lines(in: $0).isEmpty } }

    /// Those that may come now. While the key of the day has something left it is one a day, which waited for as many days of practice as are set, or in which something goes wrong in music.
    var groups: [String] {
        guard goesByKeys else { return parts.filter { $0 != Area.keys } }
        let all = parts.filter { $0 != Area.keys && !isInKeys($0) }
        guard keyTurn != nil else { return all }
        return all.contains(where: isTrained) ? [] : all.filter { call($0) != nil || waited($0) >= settings.plan.others }
    }

    // MARK: What the pages say

    /// Why it comes, on the card.
    var keyWords: String? {
        guard let turn = keyTurn else { return nil }
        let count = turn.visit.left.count, isBegun = visits.contains { $0.key == turn.visit.key }
        return "\(turn.key.isMinor ? "\(turn.key.name.dropLast()) minor" : "\(turn.key.name) major"): \(count) exercise\(count == 1 ? "" : "s")\(isBegun ? " left" : "")"
    }

    /// The exercises that were begun in a key, with how far each is on the way to the tempo of its level, the last ones first.
    var keyWork: [(name: String, share: Double)] {
        guard goesByKeys else { return [] }
        let all = Syllabus.keys.flatMap { key in lines(in: key).map { (day: day($0, key, ofLevels: true), key: key, step: steps($0, key)[step($0, key)]) } }.filter { $0.day >= 0 }
        return all.enumerated().sorted { (-$0.element.day, $0.offset) < (-$1.element.day, $1.offset) }.map { ($0.element.step.target.drill.title(in: $0.element.key), min(1, Double(clean($0.element.step.item)) / Double($0.element.step.notes))) }
    }

    /// How far all keys are, of all levels.
    var keyStrength: Double {
        let all = Syllabus.keys.flatMap { key in Syllabus.Line.allCases.map { (step($0, key), steps($0, key).count) } }
        return Double(all.reduce(0) { $0 + $1.0 }) / Double(max(1, all.reduce(0) { $0 + $1.1 }))
    }
}
