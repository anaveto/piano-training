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
    struct Step { let target: Target, item: String, notes: Int }
    static let steps: [Int: [Line: [Step]]] = Dictionary(uniqueKeysWithValues: keys.map { key in
        (key.rawValue, Dictionary(uniqueKeysWithValues: Line.allCases.filter { $0.suits(key) }.map { line in
            (line, line.targets(in: key).map { Step(target: $0, item: "\($0.id):\($0.key(key).rawValue)", notes: $0.notes) })
        }))
    })
    /// The line to which an exercise belongs, by its name without a key.
    static let lines = Dictionary(steps.values.flatMap { $0 }.flatMap { line, all in all.map { ($0.target.id, line) } }) { first, _ in first }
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
    /// Who plays the scales of a level in the check-up has what lies below that level, in every key.
    private var passed: Int { Syllabus.Line.legato.targets(in: Syllabus.keys[0]).last { Double($0.notes) <= scale }?.level.rawValue ?? 0 }

    /// How many steps of a line are reached in a key. The older scale counts where one octave is asked for.
    func step(_ line: Syllabus.Line, _ key: MusicKey) -> Int {
        let passed = passed, older = line == .legato ? clean(older(key)) : 0
        return (steps(line, key).lastIndex { $0.target.level.rawValue < passed || max(clean($0.item), $0.target.octaves == 1 ? older : 0) >= $0.notes } ?? -1) + 1
    }

    /// What is open in a key and lies on the keyboard: the lines that begin at the level of its scale or below. One that was begun is at most a level ahead of the scale.
    func lines(in key: MusicKey) -> [Syllabus.Line] {
        let scale = steps(.legato, key), level = scale[min(step(.legato, key), scale.count - 1)].target.level.rawValue
        return Syllabus.Line.allCases.filter { line in
            let at = step(line, key)
            guard let next = steps(line, key).dropFirst(at).first else { return false }
            return next.target.level.rawValue <= level + (at > 0 ? 1 : 0) && settings.room.takes(next.item, of: .technique)
        }
    }

    /// The last day on which a line was played in a key.
    private func day(_ line: Syllabus.Line, _ key: MusicKey) -> Int { (steps(line, key).map(\.item) + (line == .legato ? [older(key)] : [])).compactMap { Speeds.shared.last[$0]?.day }.max() ?? -1 }

    private static func line(_ item: String) -> Syllabus.Line? { item.lastIndex(of: ":").flatMap { Syllabus.lines[String(item[..<$0])] } }
    /// The lines that had their turn today, in whichever key.
    private var played: Set<Syllabus.Line> { Set(Speeds.shared.climbs.filter { $0.value.day == today() && $0.value.isOver }.keys.compactMap(Self.line)) }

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
            let all = steps(line, key).dropFirst(step(line, key))
            guard let next = all.first, settings.room.takes(next.item, of: .technique) else { return nil }
            let climb = Speeds.shared.climbs[next.item].flatMap { $0.day == today() && !$0.isOver ? $0 : nil }, own = exercise(Array(all), climb?.per), push = daily(settings.push)
            guard Speeds.shared.nextKey(own.id, own.keys, most: own.goal, per: own.drill!.perBeat, push) != nil else { return nil }
            return (KeyTurn(visit: visit, key: key, target: next.target, exercise: own, isMidway: climb != nil), day(line, key), place)
        }
        return open.min { ($0.turn.isMidway ? 0 : 1, $0.day, $0.place) < ($1.turn.isMidway ? 0 : 1, $1.day, $1.place) }?.turn
    }

    /// The first of these steps. Reached without a mistake it goes on to the tempo of the next level, as long as the notes stay the same. `per`: the note values in which it was begun.
    private func exercise(_ all: [Syllabus.Step], _ per: Double?) -> Exercise {
        let same = all.prefix { $0.item == all[0].item }, own = same.first { $0.target.drill.perBeat == per } ?? all[0], id = own.target.id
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
              let climb = Speeds.shared.climb(own.id, own.keys, start: start(own), most: own.goal, least: least, per: own.drill!.perBeat, reads: settings[practice: subject] != .off, daily(push)) else { return nil }
        // Closed and opened again the app goes on in the same key.
        if !visits.contains(where: { $0.key == turn.visit.key }) { begin(turn.visit) }
        log.notice("key of the day: \(turn.key.name, privacy: .public), \(turn.target.line.rawValue, privacy: .public), \(turn.target.level.name, privacy: .public): climb \(own.id, privacy: .public) \(climb.account, privacy: .public)")
        return .climb(own, climb)
    }

    /// It was put away for the day.
    func climbed(_ line: Syllabus.Line, _ exercise: Exercise, _ climb: Climb) {
        let item = "\(exercise.id):\(climb.key)"
        Returning.shared.count(isBack: false)
        if let own = visits.first(where: { visit in visit.left.contains(line.rawValue) && steps(line, MusicKey(rawValue: visit.key)).contains { $0.item == item } }) { putAway(line, ofKey: own.key) }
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

    // MARK: Beside the other groups

    /// The syllabus has the scales, chords and arpeggios: these groups come once all of it is reached, or where the rest does not lie on the keyboard.
    func isInKeys(_ part: String) -> Bool { goesByKeys && [Drill.Family.scales, .chords, .arpeggios].contains { $0.rawValue == part } && Syllabus.keys.contains { !lines(in: $0).isEmpty } }

    /// Those that may come now. While the key of the day has something left it is one a day, which waited for as many days of practice as are set, or in which something goes wrong in music.
    var groups: [String] {
        guard goesByKeys else { return parts.filter { $0 != Area.keys } }
        let all = parts.filter { $0 != Area.keys && !isInKeys($0) }
        guard hasWork(Area.keys) else { return all }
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
        let all = Syllabus.keys.flatMap { key in lines(in: key).map { (day: day($0, key), key: key, step: steps($0, key)[step($0, key)]) } }.filter { $0.day >= 0 }
        return all.enumerated().sorted { (-$0.element.day, $0.offset) < (-$1.element.day, $1.offset) }.map { ($0.element.step.target.drill.title(in: $0.element.key), min(1, Double(clean($0.element.step.item)) / Double($0.element.step.notes))) }
    }

    /// How far all keys are, of all levels.
    var keyStrength: Double {
        let all = Syllabus.keys.flatMap { key in Syllabus.Line.allCases.map { (step($0, key), steps($0, key).count) } }
        return Double(all.reduce(0) { $0 + $1.0 }) / Double(max(1, all.reduce(0) { $0 + $1.1 }))
    }
}
