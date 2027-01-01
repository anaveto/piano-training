import Foundation

/// The note values in which the exercises of Technique come. One that is clean at 120 in quarter notes rests, and comes back in eighth notes once nearly everything else of its level is as fast; in the same way it goes on
/// to sixteenth notes. Breadth goes first: nothing runs ahead while other things are still slow.
extension Course {
    /// What an exercise is measured by, next to others.
    struct Peer {
        let form: Drill.Form, family: Drill.Family, level: Double
        /// Notes to a beat in which it comes, one after the other. Some can be written in one way alone.
        let values: [Int]
        /// Notes or chords a minute at which it is done.
        let goal: Int
    }
    /// How an exercise comes now. `waits`: it is clean at the end of its note values, and the others are not there yet. `isFaster`: it just went on to shorter notes.
    struct Stand: Equatable { var value: Int, goal: Int, waits = false, isFaster = false }

    /// How fast everything is: found out once, and kept until something of it changes.
    @MainActor final class Others {
        let speeds: Speeds, changes: Int, day: Int, held: [String: String], scale: Double
        /// What each exercise reached in its best key.
        let clean: [String: Int]
        /// What the check-up found of those that were not played since.
        let placed: [String: Double]
        /// The groups that the piano syllabus stands for.
        var inKeys: Set<Drill.Family>?
        /// By the note values the lines that go on from them to shorter ones, and by the level of the syllabus whether too much of it is still to come.
        var past: [Int: [Bool]] = [:], ahead: [Syllabus.Level: Bool] = [:]
        /// Whether an exercise waits at the end of its note values.
        var waits: [String: Bool] = [:]
        init(of course: Course, _ speeds: Speeds) {
            let clean = speeds.cleanest
            (self.speeds, changes, day, held, scale, self.clean, placed) = (speeds, speeds.changes, course.today(), course.held, course.scale, clean, course.placed(without: clean))
        }
    }
    var others: Others {
        let speeds = Speeds.shared
        if let own = gathered, own.speeds === speeds, own.changes == speeds.changes, own.day == today(), own.held == held, own.scale == scale, own.placed == placed(without: own.clean) { return own }
        let own = Others(of: self, speeds)
        gathered = own
        return own
    }

    func peer(_ group: String) -> Peer? {
        Drill(group).map { Peer(form: $0.form, family: $0.family, level: $0.source.level + $0.level, values: values($0, group), goal: goal(group)) }
    }

    /// Shorter notes begin at 60 beats, as in the piano syllabus: there the longer ones end at 120. What never gets as fast as that has none. Five fingers in one place lead to the scale, which has the sixteenth notes.
    func values(_ own: Drill, _ group: String) -> [Int] {
        let all = [1, 2, 4].map { Drill(group, speed: 0, value: $0, hand: nil, variation: nil).figure }
        return all.enumerated().filter { place, value in
            let begins = limit * value / 2
            return place == 0 || value > all[place - 1] && settings.technique.most > begins && Double(settings.technique.most) * own.pace >= Double(begins) && (own.form != .five || value < 4)
        }.map(\.element)
    }
    /// The shortest notes go up to 80 beats at least, as the octaves on the last level of the syllabus.
    func least(_ values: [Int]) -> Int { values.count > 1 ? min(settings.technique.most, limit * values.last! * 2 / 3) : 0 }

    /// Notes or chords a minute at which it is clean in these note values.
    func end(_ own: Peer, _ value: Int) -> Int { value == own.values.last ? own.goal : max(limit, settings.technique.slowest) * value }
    private func isClean(_ tempo: Int, at goal: Int) -> Bool { 100 * tempo >= 99 * goal }

    /// One that was not played yet begins in the notes in which it is as fast as the check-up lets expect, and without one in the longest.
    func stand(_ group: String, _ own: Peer, called: Set<String> = []) -> Stand {
        let tempo = others.clean[group] ?? 0, placed = others.placed, expected = tempo > 0 || placed.isEmpty || own.form == .reach ? Double(tempo) : speed(group, by: placed)
        let at = own.values.firstIndex { expected <= Double(end(own, $0)) } ?? own.values.count - 1, goal = end(own, own.values[at])
        guard tempo > 0, isClean(tempo, at: goal) else { return Stand(value: own.values[at], goal: goal) }
        // What goes wrong in music does not wait.
        if !called.contains(group), isAhead(group, own, at: goal, in: own.values[at]) { return Stand(value: own.values[at], goal: goal, waits: true) }
        guard at + 1 < own.values.count else { return Stand(value: own.values[at], goal: goal) }
        return Stand(value: own.values[at + 1], goal: end(own, own.values[at + 1]), isFaster: true)
    }

    /// The notes in which a place of it is worked that holds it up at this tempo: those in which it comes now, and shorter ones only where these end before.
    func value(_ group: String, at tempo: Int) -> Int? {
        guard let own = peers[group] else { return nil }
        let now = stand(group, own).value
        return own.values.first { $0 >= now && tempo <= end(own, $0) } ?? own.values.last
    }

    /// Whether too much of everything else that is no more than a level harder is slower. Of another kind of exercise the best one counts, or 39 finger patterns would weigh more than all else; of its own kind each one counts.
    /// With the piano syllabus each of its lines counts that goes on to shorter notes, too: it has to be past these in as many of its keys.
    private func isAhead(_ group: String, _ own: Peer, at goal: Int, in value: Int) -> Bool {
        let others = others
        if let known = others.waits[group] { return known }
        let inKeys = others.inKeys ?? Set([.scales, .chords, .arpeggios].filter { isInKeys($0.rawValue) })
        others.inKeys = inKeys
        var all: Set<String> = [], there: Set<String> = []
        for (id, other) in peers where id != group && other.level <= own.level + 1 && !inKeys.contains(other.family) {
            let name = other.form == own.form ? id : other.form.rawValue, record = Speeds.shared.records[id]
            all.insert(name)
            // One that brought nothing for some turns, and rests for that, holds nobody back.
            if isClean(others.clean[id] ?? 0, at: min(goal, other.goal)) || record.map({ $0.gap > 0 && !$0.isDone }) == true { there.insert(name) }
        }
        let lines = !goesByKeys ? [] : others.past[value] ?? Syllabus.Line.allCases.compactMap { isPast($0, value) }
        others.past[value] = lines
        let waits = isTooMuch(all.count - there.count + lines.count { !$0 }, of: all.count + lines.count)
        others.waits[group] = waits
        return waits
    }

    /// So much may be missing; of more than two one in any case, unless all of them are asked for.
    func isTooMuch(_ missing: Int, of all: Int) -> Bool { missing > max(all > 2 && settings.plan.together < 100 ? 1 : 0, all * (100 - settings.plan.together) / 100) }
}
