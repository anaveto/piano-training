import Foundation

/// The automatic mode of Technique and Pieces: one exercise in one key at a time is worked to its end for the day (Push.swift), then the next
/// key, until the exercise had its time; over the days until it is clean in all keys at the tempo that is wanted.
extension Course {
    struct Exercise {
        /// In the record of the speeds: "major:run", "major:run~staccato", "3f2a91bc/1", "3f2a91bc/1~heart".
        let id: String
        /// The pattern or the passage.
        let group: String
        /// Something else about it: "staccato"; of a passage "right", "left", "own", "in" or "heart".
        var variation: String?
        let keys: [Int]
        /// Notes or chords a minute, for a passage quarter notes, at which it is done.
        let goal: Int
        /// A technical test, in the note values of its level, and the name of that.
        var drill: Drill?
        var level: String?
        /// Of Technique the notes to a beat in which it comes now; it waits for the others, or just went on to shorter notes (NoteValues.swift).
        var value: Int?
        var waits = false, isFaster = false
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
        guard subject == .technique else { return passage(part) }
        let called = Set(SkillMap.shared.called(.technique).keys)
        return (patterns[part] ?? []).map { group in
            let own = stand(group, peers[group]!, called: called)
            return Exercise(id: group, group: group, keys: keysOf[group] ?? [], goal: own.goal, value: own.value, waits: own.waits, isFaster: own.isFaster)
        }
    }

    /// Notes a minute at which an exercise of Technique is done: what is set for a scale, less for chords, octaves and the like.
    func goal(_ group: String, _ variation: String? = nil) -> Int {
        // Five fingers in one place are done at half the speed of the scale: the scale itself is what comes next.
        guard let own = Drill(group) else { return settings.technique.most }
        let most = Double(settings.technique.most) * Self.ease(group) * (own.form == .five ? 0.5 : 1) * (variation == nil ? 1 : 0.85)
        // What never has more notes to a beat is done where its beat ends; and nothing below the slowest tempo that is set. 
        let all = variation == nil ? values(own, group) : [], figure = all.last ?? Drill(group, speed: most, hand: nil, variation: variation).figure
        return max(settings.technique.slowest * figure, min(max(Int(most.rounded()), least(all)), limit * figure))
    }
    /// Beats a minute at which all that is no real piece ends; more only where the user set a faster goal.
    var limit: Int {
        switch subject { case .technique: max(Climb.fastest, settings.technique.most / 4); case .rhythm: max(Climb.fastest, settings.rhythm.most); case .harmony: max(Climb.fastest, settings.harmony.most); default: Climb.fastest }
    }
    /// A real piece goes on to its own tempo.
    func limit(_ exercise: Exercise) -> Int { subject == .passages && !Pieces.shared.isExercise(exercise.group) ? Climb.unlimited : limit }
    nonisolated static func ease(_ group: String) -> Double { Drill(group).map { $0.pace * pow(0.97, $0.source.level - 1) } ?? 1 }

    /// Both hands in its own key, which finds the tempo, where the player wants it each hand by itself before that; then in every key. When that is done, with the bars around it, and by heart.
    func passage(_ excerpt: String) -> [Exercise] {
        guard let (piece, own, _) = Pieces.shared.find(excerpt + ":heart") else { return [] }
        let items = members[excerpt] ?? [], keys = items.compactMap { Int($0.split(separator: ":").last!) }, metre = piece.sheet.time(at: own.bars.lowerBound)
        // An exercise that was made is no piece: its tempo ends where that of all others does, at its fastest place.
        let fastest = piece.sheet.bends(Array(own.bars)).map { max($0.from, $0.to) }.max() ?? 1
        let goal = piece.isExercise == true ? min(piece.sheet.tempo, Int(Double(limit) * Piece.quarters(metre.beats, metre.unit) / max(1, fastest))) : piece.sheet.tempo
        func one(_ variation: String?, _ keys: [Int]) -> Exercise {
            Exercise(id: excerpt + (variation.map { "~" + $0 } ?? ""), group: excerpt, variation: variation, keys: keys, goal: goal)
        }
        let apart = settings.pieces.apart && (own.apart != nil || piece.staves(own.bars).count > 1)
        return (apart ? ["right", "left"] : []).map { one($0, Array(keys.prefix(1))) } + [one("own", Array(keys.prefix(1))), one(nil, keys)] + (items.contains(excerpt + ":in") ? [one("in", [99])] : []) + (items.contains(excerpt + ":heart") ? [one("heart", keys)] : [])
    }

    /// So many turns it takes until each key that was begun had one, by how many had theirs today.
    private func rounds(_ exercise: Exercise) -> Int {
        let worked = max(1, Speeds.shared.climbs(today: exercise.id).count), begun = exercise.keys.filter { Speeds.shared.last["\(exercise.id):\($0)"] != nil }.count
        return max(1, (begun + worked - 1) / worked)
    }
    func isDone(_ exercise: Exercise) -> Bool {
        if isPast(exercise) { return true }
        guard let record = Speeds.shared.records[exercise.id] else { return false }
        return record.isDone && !exercise.isFaster || exercise.isOnce
    }

    /// It was begun.
    func isBegun(_ exercise: Exercise) -> Bool { Speeds.shared.records[exercise.id] != nil || exercise.keys.contains { Speeds.shared.last["\(exercise.id):\($0)"] != nil } }

    /// A smaller part of it that comes in its place, because it brought nothing for some turns: where it goes wrong, up to somewhat faster than the whole was clean.
    func smaller(_ exercise: Exercise) -> Exercise? {
        guard exercise.variation == nil, Speeds.shared.records[exercise.id + "~part"] != nil else { return nil }
        let met = exercise.keys.filter { Speeds.shared.last["\(exercise.id):\($0)"] != nil }, keys = met.isEmpty ? exercise.keys : met
        let clean = keys.compactMap { Speeds.shared.last["\(exercise.id):\($0)"]?.tempo }.filter { $0 > 0 }.max() ?? exercise.goal
        return Exercise(id: exercise.id + "~part", group: exercise.group, variation: "part", keys: keys, goal: min(exercise.goal, Int(1.17 * Double(clean))), value: exercise.value)
    }

    /// In Automatic practice an exercise has its turn in one key a day, whatever was reached in it.
    func daily(_ push: Push) -> Push { var own = push; if hasOneKey { own.keys = 1 }; return own }
    /// The key that is worked now; none when the exercise had its turn today.
    private func nextKey(_ exercise: Exercise) -> Int? { Speeds.shared.nextKey(exercise.id, open(exercise.id, exercise.keys).filter { !isHeld(exercise, $0) }, most: exercise.goal, per: per(exercise), daily(settings.push)) }
    /// It was begun today, and a key of it still has its turn: nothing else comes before that.
    func isOpenToday(_ exercise: Exercise) -> Bool { !Speeds.shared.climbs(today: exercise.id).isEmpty && isOpen(exercise) }

    /// It can come today.
    func isOpen(_ exercise: Exercise) -> Bool {
        if isPast(exercise) { return false }
        let speeds = Speeds.shared
        if speeds.restsElsewhere(exercise.id) || nextKey(exercise) == nil || exercise.variation == nil && speeds.records[exercise.id + "~part"] != nil { return false }
        if exercise.isOnce { return speeds.records[exercise.id] == nil }
        let record = speeds.records[exercise.id], isOver = record?.isDone == true
        if exercise.waits, !isOver { return false }
        if let record, record.due > today(), !(isOver && exercise.isFaster) { return false }
        guard subject == .passages, exercise.variation != "part", let own = passage(exercise.group).first(where: { $0.variation == nil }) else { return true }
        // In every key once these have had their turn; the rest when it is done there.
        return exercise.variation == nil ? passage(exercise.group).allSatisfy { !$0.isOnce || isDone($0) } : isDone(own)
    }

    /// What was not played yet counts by the speed that the check-up found; leaps only once they were passed: no speed of the fingers says that they are met.
    func strength(_ exercise: Exercise) -> Double {
        if isPast(exercise) { return 1 }
        return Speeds.shared.share(exercise.id, exercise.keys, goal: exercise.goal, expected: subject == .technique && knowsSpeed && Drill(exercise.group)?.form != .reach ? speed(exercise.group) : 0)
    }

    /// How often a leap comes in music, a third of the time in minor; nothing for all else, which was not counted.
    func often(_ exercise: Exercise) -> Double? {
        guard subject == .technique, let drill = Drill(exercise.group), drill.form == .reach else { return nil }
        return drill.leap.often * (drill.source.isMinor ? 0.33 : 0.67)
    }

    /// The exercises that were begun and are not done yet, with how far each is on the way to its tempo in all keys.
    var atWork: [(name: String, share: Double)] {
        keyWork + own.flatMap(exercises).filter { isBegun($0) && !isDone($0) }.map { (title($0), Speeds.shared.share($0.id, $0.keys, goal: $0.goal, expected: 0)) }
    }

    /// The next one that was not begun: of Technique in the key of the day, else in the weakest group.
    var newest: String? {
        if let own = keyTurn { return own.target.drill.title(in: own.key) }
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
        if let own = all.first(where: isOpenToday) { return own }
        if let part = all.lazy.compactMap(self.smaller).first(where: isOpen) { return part }
        if subject == .passages { return all.first { !isDone($0) && isOpen($0) } ?? all.first { !$0.isOnce && isOpen($0) } }
        if part == Drill.Family.leaps.rawValue, let own = leap(all) { return own }
        // One that comes in another way is an exercise of its own. A way that is no longer given does not come again.
        let others = Speeds.shared.records.keys.filter { $0.contains("~") && !$0.hasSuffix("~part") && !Speeds.shared.records[$0]!.isDone }.sorted().compactMap { id -> Exercise? in
            let parts = id.split(separator: "~").map(String.init)
            guard parts.count == 2 else { return nil }   // no fault: no name has more than one ~, so there are always two
            return patterns[part]?.contains(parts[0]) == true && Drill.variations(parts[0]).contains(parts[1]) ? Exercise(id: id, group: parts[0], variation: parts[1], keys: keysOf[parts[0]] ?? [], goal: goal(parts[0], parts[1])) : nil
        }
        // What goes wrong in music goes before what is at work.
        let called = SkillMap.shared.called(.technique)
        if !called.isEmpty, let own = all.first(where: { called[$0.group] != nil && !isDone($0) && isOpen($0) }) { return own }
        if let own = (all + others).first(where: { isBegun($0) && !isDone($0) && isOpen($0) }) { return own }
        // Five fingers in one place are the way to the scale; whoever plays that has no need of it.
        let isBeyond = isBegun(Exercise(id: "major:run", group: "major:run", keys: keysOf["major:run"] ?? [], goal: 1)) || knowsSpeed && speed("major:run") >= 180
        let fresh = all.filter { !isBegun($0) && isOpen($0) && !(isBeyond && Drill($0.group)?.form == .five) }, begun = all.filter(isBegun).compactMap { peers[$0.group] }
        // A kind of which there was nothing yet comes first, no more than a level harder than what there was.
        let kinds = Set(begun.map(\.form)), hardest = (begun + fresh.prefix(1).compactMap { peers[$0.group] }).map(\.level).max() ?? 0
        let new = fresh.first { own in peers[own.group].map { $0.level <= hardest + 1 && !kinds.contains($0.form) } == true } ?? fresh.first
        guard let due = all.filter({ isDone($0) && isOpen($0) }).min(by: { Speeds.shared.records[$0.id]!.due < Speeds.shared.records[$1.id]!.due }) else { return new }
        // What is done comes back when nothing new is left, or when it has waited as long again as it should.
        let record = Speeds.shared.records[due.id]!
        guard new == nil || today() - record.due > record.gap && Returning.shared.isOpen else { return new }
        guard Int.random(in: 0..<100) < settings.technique.varied else { return due }
        let variation = Drill.variations(due.group).randomElement()!, own = Exercise(id: "\(due.group)~\(variation)", group: due.group, variation: variation, keys: due.keys, goal: goal(due.group, variation))
        return isOpen(own) ? own : due
    }

    /// The tempo at which leaps make room for wider ones; nothing for all else.
    func enough(_ exercise: Exercise) -> Int? {
        exercise.variation == nil && Drill(exercise.group)?.form == .reach ? min(exercise.goal, exercise.goal * settings.technique.opens / 100) : nil
    }
    /// The keys that were played, not only taken as clean enough because other leaps were.
    private func climbed(_ exercise: Exercise) -> [Speeds.Last] { exercise.keys.compactMap { Speeds.shared.last["\(exercise.id):\($0)"] }.filter { $0.day > 0 } }
    private func isEnough(_ exercise: Exercise) -> Bool {
        guard let enough = enough(exercise) else { return false }
        let climbed = climbed(exercise), begun = climbed.isEmpty ? exercise.keys.compactMap { Speeds.shared.last["\(exercise.id):\($0)"] } : climbed
        return !begun.isEmpty && 5 * begun.filter { $0.tempo >= enough }.count >= 4 * begun.count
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
        let back = after.min { due($0) < due($1) }, isBack = back != nil && (wentAhead || ahead == nil)
        lead = isBack ? nil : ahead?.group
        return isBack ? back : ahead
    }

    /// What comes next of the area that is trained, or in the key of the day, then of the weakest group of Technique, the weakest passage; nothing when all had their turn today.
    func nextTurn(_ push: Push) -> Turn? {
        if loudness != nil || focus == Area.dynamics { return .loudness }
        if let own = turn(wanted: push) { return own }
        if let own = takePiece() { return .piece(own) }
        if focus == nil || focus == Area.keys, let own = nextInKey(push) { return own }
        // What was begun goes on until it is put away.
        let order = focus.map { [$0] } ?? own.filter { !isInKeys($0) }.map { (part: $0, strength: strength($0)) }.sorted { (isTrained($0.part) ? 1 : 0, $0.strength) < (isTrained($1.part) ? 1 : 0, $1.strength) }.map(\.part)
        let begun = order.first(where: isMidway)
        // Groups that were trained today come again when all were: another exercise of them.
        for part in (begun.map { [$0] } ?? []) + order {
            if part == Area.dynamics {
                if isTrained(part) { continue }
                train(part)
                return .loudness
            }
            guard let own = next(in: part) else { continue }
            if let climb = Speeds.shared.climb(own.id, open(own.id, own.keys).filter { !isHeld(own, $0) }, start: Int(start(own).rounded()), most: most(own.id, own.goal), limit: limit(own), least: least, per: per(own), reads: settings[practice: subject] != .off, isHeld: isAtWall(own.id), daily(push)) {
                log.notice("turn of \(part, privacy: .public)\(self.focus == nil ? ", the weakest with \((1000 * self.strength(part)).rounded() / 1000)" : "", privacy: .public): climb \(own.id, privacy: .public) \(climb.account, privacy: .public)")
                return .climb(own, climb)
            }
            log.notice("no turn of \(own.id, privacy: .public): its keys of today had theirs")
        }
        log.notice("no turn left in \(self.focus ?? "\(self.parts.count) parts", privacy: .public)")
        return anyway ? extra(push) : nil
    }

    /// What had its turn today, each exercise once more; of a part that rests for longer the one that is at work.
    private func extra(_ push: Push) -> Turn? {
        for part in focus.map({ [$0] }) ?? own where part != Area.dynamics {
            let all = part == Area.keys ? keysToday : exercises(in: part), had = all.filter { !Speeds.shared.climbs(today: $0.id).isEmpty }
            for own in had.isEmpty ? [all.last(where: isBegun) ?? all.first].compactMap({ $0 }) : had {
                guard let climb = Speeds.shared.climb(anyway: own.id, own.keys, start: Int(start(own).rounded()), most: own.goal, limit: limit(own), least: least, per: per(own), had: skipped, push) else { continue }
                log.notice("\(own.id, privacy: .public) once more today: climb \(climb.account, privacy: .public)")
                return .climb(own, climb)
            }
        }
        return nil
    }

    /// What is done on a smaller keyboard, in the keys that lie on it, is at work again where there are more.
    func reopen() {
        for (id, record) in Speeds.shared.records {
            guard let only = record.only else { continue }
            let group = id.split(separator: "~").first.map(String.init) ?? id
            let keys = switch subject {
            case .harmony: id.hasPrefix(Self.id(harmony: "")) ? keys(harmony: String(id.dropFirst(Self.id(harmony: "").count))) : []
            case .technique: keysOf[group] ?? []
            case .passages: members[group] == nil ? [] : passage(group).first { $0.id == id }?.keys ?? []
            default: [Int]()
            }
            if !keys.allSatisfy(only.contains) { Speeds.shared.reopen(id) }
        }
    }

    /// Everything of it had its turn today, or rests for longer.
    var isResting: Bool { !own.isEmpty && !own.contains { $0 == Area.dynamics ? !isTrained($0) : !isInKeys($0) && hasWork($0) } }

    // MARK: Rhythm

    /// Beats a minute at which a rhythm is done.
    func goal(rhythm name: String) -> Int {
        let (item, form) = Self.split(form: name)
        return max(Climb.slowest + 1, settings.rhythm.slowest, Int((goal(ofOneBeat: item) * Double(beats(rhythm: item)) * (form == nil ? 1 : 0.85)).rounded()))
    }
    private func goal(ofOneBeat item: String) -> Double { most(rhythm: item) * Rhythm.ease(item) }
    /// The fastest tempo at which a rhythm begins: what gets faster by itself ends at the one that is set. A real piece is as fast as it is.
    func most(rhythm item: String) -> Double {
        guard let own = Rhythm.split(item), own.way != Rhythm.piece, own.skill?.getsFaster == true else { return Double(settings.rhythm.most) }
        return (Double(settings.rhythm.most) / settings.rhythm.bending.fastest).rounded(.down)
    }
    /// So many beats have a round of one rhythm against another: where it would be done below the slowest tempo in one beat it is written over more of them. The notes are as fast, and the metronome is not as slow.
    func beats(rhythm item: String) -> Int {
        guard let own = Rhythm.split(item), own.ratio != nil, own.way != Rhythm.piece else { return 1 }
        return (1...4).first { Double($0) * goal(ofOneBeat: item) >= Double(settings.rhythm.slowest) } ?? 4
    }
    nonisolated static func id(rhythm item: String) -> String { "rhythm/" + item }

    /// "eighths:1~one": what it is, and the form in which it comes. Each form is an exercise of its own, with its own notes.
    static func split(form name: String) -> (item: String, form: String?) {
        let parts = name.split(separator: "~", maxSplits: 1).map(String.init)
        return (parts[0], parts.count > 1 ? parts[1] : nil)
    }
    /// One that goes well comes in another form, so often as is set: the one that is at work, else one that was not begun, else the one that waited longest.
    private func drawn(_ name: String, _ id: (String) -> String, _ forms: [String], _ varied: Int) -> String {
        guard Int.random(in: 0..<100) < varied else { return name }
        let speeds = Speeds.shared, all = forms.map { "\(name)~\($0)" }.map { (name: $0, record: speeds.records[id($0)], isBegun: speeds.knows(id($0))) }.filter { $0.record?.due ?? 0 <= today() }
        return (all.first { $0.isBegun && $0.record?.isDone != true } ?? all.filter { !$0.isBegun }.randomElement() ?? all.min { $0.record!.due < $1.record!.due })?.name ?? name
    }
    /// One that goes well waits as long as the form of it that had its turn.
    func rest(_ item: String, until due: Int) {
        let own = self[item]
        keep(item, isKnown: own.stage == .known, steps: own.steps, due: max(own.due, due))
    }

    /// The ratios with which one takes turns: the others that go well.
    func others(than ratio: Ratio) -> [Ratio] { path.filter(isFirm).compactMap { Rhythm.split($0)?.ratio }.filter { $0.right != ratio.right || $0.left != ratio.left } }
    func drawn(rhythm item: String) -> String {
        // The harder forms wait until the figure went through all its steps.
        if step(rhythm: item) != nil { return item }
        // Real pieces and simple notes are kinds of their own. Scales in both hands lie on 49 keys.
        guard isFirm(item), let own = Rhythm.split(item), own.way != Rhythm.piece, own.way != (own.ratio == nil ? Rhythm.notes : 1) else { return item }
        return drawn(item, Self.id(rhythm:), ["one", "five"] + (settings.room.keys < 49 ? [] : ["scale"]) + (own.ratio.map { others(than: $0).isEmpty } == false ? ["turns"] : []), settings.rhythm.varied)
    }

    /// The step at which a rhythm stands (`Rhythm.steps`): the first that is not learned. Nothing where all are, and for a form of it: then it comes in mixed bars, others each time.
    /// What was learned before there were steps, or by the check-up, does not begin with them, and bars of that time are worked until they are learned.
    func step(rhythm name: String) -> Int? {
        let speeds = Speeds.shared, id = Self.id(rhythm: name), count = Rhythm.steps(name).count
        guard !isPlacing, count > 0 else { return nil }
        if let learned = speeds.steps(id) { return learned < count ? learned : nil }
        if let kept = speeds.bars[name] { return kept.step }
        let state = self[name], record = speeds.records[id]
        return state.stage == .known || state.isTaken == true || record?.isDone == true || record?.atGoal ?? 0 >= settings.goalDays ? nil : 0
    }

    /// A rhythm comes, the same bars each time, until it is put away for the day. Nothing if it was today.
    func climb(rhythm item: String) -> Climb? {
        let form = Self.split(form: item).form, id = Self.id(rhythm: item), isNew = form == nil ? isUnplayed(item) : !Speeds.shared.knows(id)
        // Each further step begins as a new day does, below the tempo of the one before.
        let next = (step(rhythm: item) ?? 0) > 0 ? goal(rhythm: item) * settings.push.begins / 100 : nil, first = isNew || form != nil ? settings.push.firstTempo : Int(tempo(rhythm: item).rounded())
        let climb = Speeds.shared.climb(id, [0], start: isHeld(id) ? first : next ?? first, most: most(id, goal(rhythm: item)), limit: limit, least: least, reads: settings.rhythm.practice != .off, isHeld: isHeld(id), settings.push)
        log.notice("climb \(item, privacy: .public) \(climb?.account ?? "had its turn today", privacy: .public)")
        return climb
    }

    /// The name under which the speed of an item is kept that is pushed by itself: a rhythm, a progression in all its keys, a fingering.
    func pushed(_ item: String) -> String? {
        switch subject {
        case .rhythm: Self.id(rhythm: item)
        case .harmony: Self.id(harmony: item)
        case .fingers: Self.id(fingers: item)
        default: nil
        }
    }

    /// The one of them that was begun today and is not put away, with its form: it goes on, also after a new start of the app.
    var begun: String? { begun(in: focus) }
    func begun(in area: String?) -> String? {
        guard let start = pushed(""), !isPlacing else { return nil }
        return Speeds.shared.climbs.filter { $0.key.hasPrefix(start) && $0.value.day == today() && !$0.value.isOver }.keys.sorted().lazy.map { key in
            let own = key.dropFirst(start.count).split(separator: ":"), name = own.dropLast().joined(separator: ":"), item = Self.split(form: name).item
            return (name: name, item: self.subject == .harmony ? "\(item):\(own.last ?? "")" : item)
        }.first { own in (subject != .harmony || !settings.harmony.isFree(own.name)) && path.contains(own.item) && area.map { part(of: own.item) == $0 } != false }?.name
    }
    /// One was begun and is not put away.
    var isPushing: Bool { begun != nil }
    /// One after the other is worked to its end for the day, and `turnsDone` counts them.
    var worksOneByOne: Bool { [.rhythm, .fingers].contains(subject) || subject == .harmony && !settings.harmony.isFree }

    /// It was put away for today.
    func climbed(rhythm item: String, _ climb: Climb) {
        let steps = Rhythm.steps(item), step = step(rhythm: item), next = step.map { $0 + (climb.isLearned ? 1 : 0) }
        putAway(item, Self.id(rhythm: item), goal(rhythm: item), among: Rhythm.places(Self.split(form: item).item), steps: step.flatMap { step in next.map { (step, $0, steps) } }, isLearned: climb.isLearned)
        // After the last step mixed bars come until they were perfect once at the full tempo, and then others.
        if step == nil, !steps.isEmpty, climb.isLearned { Speeds.shared.learned(bars: item) }
    }
    /// How far it is by its speed. `isLearned`: today it was clean at the tempo that is wanted; a day of few slips leaves that tempo to it, and its bars stay. `among`: so many places of it can go wrong, where its notes are others each time. `steps`: the step of a rhythm that was played, the one that comes next, and all of them.
    private func putAway(_ item: String, _ id: String, _ goal: Int, among: Int? = nil, steps: (step: Int, next: Int, all: [Rhythm.Step])? = nil, isLearned: Bool = true) {
        let rule = rule, speeds = Speeds.shared, hasMore = steps.map { $0.next < $0.all.count } ?? false
        // It is not done before its last step is learned.
        speeds.settle(id, [0], goal: Int((0.99 * Double(goal)).rounded(.down)), days: hasMore ? nil : settings.goalDays, gaps: (rule.days, rule.gap), stuck: (settings.stuckTurns, settings.stuckDays))
        let form = Self.split(form: item).form
        // At a wall it may rest for longer.
        if form == nil { watch(id, [0], goal, odds: among.map(Wall.Odds.among)) }
        let tempo = max(Climb.slowest, speeds.last["\(id):0"]?.tempo ?? 0), record = speeds.records[id]!
        if form != nil { rest(Self.split(form: item).item, until: record.due) } else {
            if subject == .rhythm { reach(item, Double(tempo)) }
            keep(item, isKnown: record.isDone, isClean: tempo >= min(settings.push.firstTempo, goal), steps: Int(Double(tempo) / Double(goal) * Double(needed)), due: record.due)
        }
        // Learned: other bars the next time, those of the next step, or the same ones swung.
        if let steps, steps.next > steps.step {
            if hasMore, steps.all[steps.next] == .swung, let own = speeds.bars[item] { speeds.keep(own.swung(steps.next), of: item) } else { speeds.learned(bars: item) }
            speeds.learned(step: steps.step, of: id, isLast: !hasMore)
        } else if steps == nil, record.isDone, isLearned { speeds.learned(bars: item) }
        turnsDone += 1
        log.notice("put away \(id, privacy: .public): \(tempo) of \(goal)\(steps.map { ", step \($0.step + 1) of \($0.all.count)\($0.next == $0.step ? "" : " learned")" } ?? "", privacy: .public); \(record.account(self.today()), privacy: .public)")
    }

    // MARK: Fingering

    nonisolated static func id(fingers item: String) -> String { "fingers/" + item }

    /// Fingers that were found come back on another day, faster while they are clean, until the first mistake, up to the tempo of the passage. `tempo`: at which they were clean when they were found. Nothing if it was today.
    func climb(fingers item: String, tempo: Int, goal: Int) -> Climb? {
        let id = Self.id(fingers: item), most = max(Climb.slowest + 1, goal)
        return Speeds.shared.climb(id, [0], start: max(least, tempo * 3 / 4), most: self.most(id, most), limit: Climb.unlimited, least: least, isHeld: isHeld(id), settings.push)
    }

    /// It was put away for today.
    func climbed(fingers item: String, goal: Int) {
        putAway(item, Self.id(fingers: item), goal)
    }

    // MARK: Progressions

    nonisolated static func id(harmony group: String) -> String { "harmony/" + group }
    /// Quarter notes a minute at which a progression is done; in a style no more than its songs have.
    func goal(harmony name: String) -> Int {
        let (group, form) = Self.split(form: name), goal = Int((Double(settings.harmony.most) * Harmony.pace(group) * (form == nil ? 1 : 0.85)).rounded())
        return max(Climb.slowest + 1, settings.harmony.slowest, min(goal, Harmony.style(group)?.tempo.upperBound ?? goal))
    }
    func keys(harmony name: String) -> [Int] {
        let group = Self.split(form: name).item
        return path.filter { Harmony.group($0) == group }.compactMap { Harmony.key($0)?.rawValue }
    }
    /// Those in which its chords are known; all of them where nothing waits for a chord.
    private func openKeys(harmony name: String) -> [Int] {
        let group = Self.split(form: name).item, known = path.filter { Harmony.group($0) == group && !later.contains($0) }.compactMap { Harmony.key($0)?.rawValue }
        return open(Self.id(harmony: name), known.isEmpty ? keys(harmony: name) : known)
    }
    /// In free tempo one that goes well comes with the numerals alone, note by note, or with the left hand of a piece: that one is music with a beat, and is worked with the metronome.
    func form(harmony item: String) -> String? {
        guard isFirm(item), let voicing = Harmony.split(item)?.voicing, Int.random(in: 0..<100) < settings.harmony.varied else { return nil }
        return (["numerals", "broken"] + (voicing == .close ? settings.harmony.fitting.map { "own.\($0.id)" } : [])).randomElement()
    }

    /// With the numerals alone, in another rhythm, or with the left hand of a piece. A style has its own rhythm.
    func drawn(harmony item: String) -> String {
        let group = Harmony.group(item), own = settings.harmony
        guard isFirm(item), let voicing = Harmony.split(item)?.voicing else { return group }
        return drawn(group, Self.id(harmony:), Harmony.style(group) != nil ? ["numerals"] : ["numerals", "quarters", "charleston", "broken"] + (voicing == .close ? own.fitting.map { "own.\($0.id)" } : []), own.varied)
    }

    /// A progression comes in one key, with the same notes each time, until it is put away for the day; then in the next key, in Automatic practice on another day.
    func climb(harmony group: String) -> Climb? {
        let form = Self.split(form: group).form, id = Self.id(harmony: group)
        let climb = Speeds.shared.climb(id, openKeys(harmony: group), start: form == nil ? Int(tempo(harmony: group).rounded()) : settings.push.firstTempo, most: most(id, goal(harmony: group)), limit: limit, least: least, reads: settings.harmony.practice != .off, isHeld: isAtWall(id), daily(settings.push))
        log.notice("climb \(group, privacy: .public) \(climb?.account ?? "had its turn today", privacy: .public)")
        return climb
    }

    /// A key of it was put away for today, and with it the progression where no other key has its turn.
    func climbed(harmony group: String, _ climb: Climb) {
        guard Speeds.shared.nextKey(Self.id(harmony: group), openKeys(harmony: group), most: goal(harmony: group), daily(settings.push)) == nil else { return }
        putAway(harmony: group)
    }

    /// The turn was over before each key of a progression had its own: with the keys that had one it is put away, or it would stand where it is and make no room for others.
    func putAwayLeft(in area: String? = nil, until day: Int) {
        guard subject == .harmony, !isPlacing else { return }
        for id in Speeds.shared.left(Self.id(harmony: ""), until: day) {
            let name = String(id.dropFirst(Self.id(harmony: "").count)), item = path.first { Harmony.group($0) == Self.split(form: name).item }
            if let item, area == nil || part(of: item) == area { putAway(harmony: name) }
        }
    }

    private func putAway(harmony group: String) {
        let rule = rule, speeds = Speeds.shared, id = Self.id(harmony: group), keys = keys(harmony: group), goal = goal(harmony: group)
        let worked = max(1, speeds.climbs(today: id).count), begun = keys.filter { speeds.last["\(id):\($0)"] != nil }.count
        speeds.settle(id, keys, goal: Int((0.99 * Double(goal)).rounded(.down)), days: settings.goalDays, gaps: (rule.days, rule.gap), stuck: (settings.stuckTurns, settings.stuckDays), rounds: max(1, (begun + worked - 1) / worked), onAll: settings.room.isWhole)
        // At a wall it may rest for longer. The place is a chord, in whichever key.
        if Self.split(form: group).form == nil, let (progression, _) = Harmony.split(group) { watch(id, [0], goal, odds: .among(progression.chords.count)) }
        let record = speeds.records[id]!, tempos = keys.compactMap { key in speeds.last["\(id):\(key)"].map { (key, max(Climb.slowest, $0.tempo)) } }
        let (plain, form) = Self.split(form: group)
        if form != nil { for key in keys { rest("\(plain):\(key)", until: record.due) } } else if let least = tempos.map(\.1).min() { reach(group, Double(least)) }
        for (key, tempo) in tempos where form == nil { keep("\(group):\(key)", isKnown: record.isDone, isClean: tempo >= min(settings.push.firstTempo, goal), steps: Int(Double(tempo) / Double(goal) * Double(needed)), due: record.due) }
        if record.isDone { speeds.turnPage(id, keys) }
        turnsDone += 1
        log.notice("put away \(id, privacy: .public): \(record.account(self.today()), privacy: .public)")
    }

    /// A pattern, or a passage in one hand or both, that was never played. Another way of playing it, more keys or less notes are not new.
    func isNew(_ exercise: Exercise) -> Bool { (exercise.isOnce || subject == .technique && exercise.variation == nil) && isUnplayed(exercise.id) }

    /// A pattern in the shape in which it is played today: that of the speed that is expected.
    func drill(_ exercise: Exercise, _ climb: Climb? = nil) -> Drill {
        if let own = exercise.drill { return own }
        let speed = climb?.before.map(Double.init) ?? (climb == nil || climb!.isNew ? speed(exercise.group) : Double(climb!.tempo * 4 / 3))
        return Drill(exercise.group, speed: speed, value: exercise.value.map { climb.map { Int($0.per) } ?? $0 }, hand: nil, variation: exercise.variation)
    }

    /// Notes, or of a passage quarter notes, to a beat of the metronome.
    func per(_ exercise: Exercise) -> Double {
        if let own = exercise.drill?.perBeat ?? exercise.value.map(Double.init) { return own }
        guard subject == .passages else { return Double(Drill(exercise.group, speed: speed(exercise.group), hand: nil, variation: exercise.variation).figure) }
        return Pieces.shared.find(exercise.group + ":heart").map { $0.0.sheet.time(at: $0.1.bars.lowerBound) }.map { Piece.quarters($0.beats, $0.unit) } ?? 1
    }

    /// The tempo of the very first time: of what is new the one that is set, in beats of the metronome; else three quarters of what is expected.
    func start(_ exercise: Exercise) -> Double {
        func reached(_ id: String) -> Double? { Speeds.shared.last["\(id):\(exercise.keys[0])"].map { Double($0.tempo) } }
        if isNew(exercise) { return Double(settings.push.firstTempo) * per(exercise) }
        if subject == .passages {
            if exercise.variation == "part" { return 0.75 * Double(exercise.goal) / 1.17 }
            return 0.75 * (exercise.variation == nil ? reached(exercise.group + "~own") ?? Double(exercise.goal) : Double(exercise.goal))
        }
        if exercise.variation == "part" { return 0.75 * Double(exercise.goal) / 1.17 }
        // Another way of playing it begins where the pattern itself stands.
        return 0.75 * (exercise.variation == nil ? speed(exercise.group) : 0.85 * max(speed(exercise.group), reached(exercise.group) ?? 0))
    }

    /// A key of an exercise was put away for today, and with it the exercise where no other key has its turn.
    func climbed(_ exercise: Exercise, _ climb: Climb) {
        if let line = Syllabus.lines[exercise.id] { return climbed(line, exercise, climb) }
        guard nextKey(exercise) == nil else { return }
        let rule = rule, speeds = Speeds.shared, hidden = exercise.variation == "heart" ? self.hidden(exercise) : 1, isFirst = speeds.records[exercise.id] == nil, rounds = rounds(exercise)
        Returning.shared.count(isBack: speeds.records[exercise.id]?.isDone == true)
        // By heart it is done when all of it is hidden.
        speeds.settle(exercise.id, exercise.keys, goal: Int((0.99 * Double(exercise.goal)).rounded(.down)), days: hidden < 1 ? nil : exercise.variation == "part" ? 1 : settings.goalDays, isEnough: isEnough(exercise), gaps: (rule.days, rule.gap), stuck: (settings.stuckTurns, settings.stuckDays), rounds: rounds, onAll: settings.room.isWhole)
        if enough(exercise) != nil {
            wentAhead = lead == exercise.group
            if isFirst, wentAhead { stride(from: exercise) }
        }
        if exercise.variation == "part" {
            // Clean up to there, and the whole of it comes back; no better either, and it rests.
            let isStuck = speeds.records[exercise.id]!.gap == settings.stuckDays && !speeds.records[exercise.id]!.isDone
            if speeds.records[exercise.id]!.isDone { speeds.lengthen(exercise.group) } else if isStuck { speeds.lengthen(exercise.group, after: settings.stuckDays) }
        } else if exercise.variation == nil, speeds.isStuck(exercise.id, settings.partTurns, rounds), speeds.spot(exercise.id) != nil, !isHeld(exercise.id), canBeSmaller(exercise) { speeds.shorten(exercise.id) }
        // Of an exercise with several passages the next one, once this one is learned.
        if speeds.records[exercise.id]?.isDone == true { speeds.turnPage(exercise.id, exercise.keys) }
        for key in exercise.keys where !exercise.isOnce && exercise.variation != "part" && (exercise.variation == nil || subject == .passages) {
            guard let tempo = speeds.last["\(exercise.id):\(key)"]?.tempo else { continue }
            let share = min(1, Double(tempo) / Double(exercise.goal))
            keep(exercise.item(key), isKnown: speeds.records[exercise.id]!.isDone, steps: Int(share * Double(needed)), due: speeds.records[exercise.id]!.due)
        }
        if exercise.variation == nil {
            let tempos = subject == .technique ? climbed(exercise).map(\.tempo).filter { $0 > 0 } : exercise.keys.map { speeds.last["\(exercise.id):\($0)"]?.tempo ?? 0 }, reached = Double(tempos.min() ?? 0)
            // Of a passage the share of the piece's tempo.
            if reached > 0 { reach(exercise.group, subject == .passages ? reached / Double(exercise.goal) : reached) }
        }
        watch(exercise)
        train(part(of: exercise.item(exercise.keys[0])))
        owe(exercise)
        turnsDone += 1
        log.notice("put away \(exercise.id, privacy: .public): \(climb.fastest ?? 0) of \(exercise.goal); \(speeds.records[exercise.id]?.account(self.today()) ?? "the whole of it comes back", privacy: .public)\(speeds.records[exercise.id + "~part"] == nil ? "" : ", a part of it stands in its place", privacy: .public)")
    }

    // MARK: At a wall

    /// One of it is worked on: the whole of it goes no faster than it is clean, and no key opens.
    func isAtWall(_ id: String) -> Bool { settings.wall.isOn && Speeds.shared.stops[id]?.isAtWork == true }
    func most(_ id: String, _ goal: Int) -> Int { isAtWall(id) ? Speeds.shared.stops[id]!.most(goal, settings.wall) : goal }
    private func open(_ id: String, _ keys: [Int]) -> [Int] {
        let met = isHeld(id) ? keys.filter { Speeds.shared.last["\(id):\($0)"] != nil } : []
        return met.isEmpty ? keys : met
    }

    /// The step that an exercise at a wall has today, beside the exercise itself: the trial, both ways, the place alone, or the last word.
    var wallTurn: (id: String, wall: Wall)? {
        let day = today(), stops = Speeds.shared.stops.filter { $0.value.isDue(day) }
        guard settings.wall.isOn, !isPlacing, !stops.isEmpty else { return nil }
        let ids = switch subject {
        case .fingers: path.map(Self.id(fingers:))
        case .rhythm: path.map(Self.id(rhythm:))
        // Without a beat there is no tempo at which it could stop.
        case .harmony: path.filter { !settings.harmony.isFree($0) }.map { Self.id(harmony: Harmony.group($0)) }
        default: climbs ? (focus.map { [$0] } ?? parts).flatMap { exercises(in: $0) }.map(\.id) : []
        }
        if focus == nil || focus == Area.keys, let own = keyWall { return own }
        // One that needs more keys than there are waits.
        return ids.lazy.compactMap { id in stops[id].map { (id, $0) } }.first { settings.room.isWhole || walled($0.0, $0.1) != nil }
    }
    /// The same of an exercise of the key of the day, on a day on which it did not come yet.
    var keyWall: (id: String, wall: Wall)? {
        guard goesByKeys, settings.wall.isOn, !isPlacing else { return nil }
        let day = today(), speeds = Speeds.shared
        return speeds.stops.filter { Syllabus.lines[$0.key] != nil && $0.value.isDue(day) && speeds.turns(inKeys: $0.key).last?.day != day }.sorted { ($0.value.due, $0.key) < ($1.value.due, $1.key) }.lazy
            .map { (id: $0.key, wall: $0.value) }.first { self.settings.room.isWhole || self.walled($0.id, $0.wall) != nil }
    }
    /// A wall of it has a rest, or every change was tried and it comes seldom.
    func rests(atWall id: String) -> Bool {
        guard settings.wall.isOn, let own = Speeds.shared.stops[id], [.rest, .seldom].contains(own.step) else { return false }
        return Speeds.shared.records[id]?.due ?? 0 > today()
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
    /// `odds`: how often a place comes by chance, where the notes are others each time. `inKeys`: an exercise of the key of the day, which was played in this key.
    func watch(_ id: String, _ keys: [Int], _ goal: Int, odds: Wall.Odds? = nil, inKeys: Bool = false) {
        guard settings.wall.isOn else { return }
        let speeds = Speeds.shared, rule = settings.wall
        if var own = speeds.stops[id] {
            if own.step == .rest, own.due <= today() { (own.step, own.since) = (.whole, today() - 1) }
            // The turns of a progression stand together, in whichever key they were: their name is that of no key. Of the key of the day the last turn counts.
            let last = subject == .harmony || inKeys ? nil : speeds.last["\(id):\(own.key)"]?.tempo
            if [.whole, .seldom].contains(own.step) { own.passed(last ?? speeds.turns["\(id):\(inKeys ? keys[0] : own.key)"]?.last?.clean.max() ?? 0, rule) }
            if own != speeds.stops[id] {
                log.notice("wall \(id, privacy: .public): \(own.step.rawValue, privacy: .public)")
                speeds.stop(own, id)
            }
            if own.isAtWork { return }
            // It comes seldom from then on.
            if own.step == .seldom { speeds.rest(id, days: own.away) }
        }
        guard var wall = inKeys ? speeds.wall(inKeys: id, keys[0], goal: goal, rule) : speeds.wall(id, keys, goal: goal, odds: odds, rule) else { return }
        if var own = speeds.stops[id], own.step == .whole, !own.isElsewhere(wall, near: odds?.near ?? 1, inKeys: inKeys) {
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
    func played(loudness item: String, isRight: Bool, seconds: Double) {
        Returning.shared.count(isBack: false)
        count(of: item)
        guard var own = loudness else { return }
        (own.right, own.misses, own.seconds) = (own.right + (isRight ? 1 : 0), isRight ? 0 : own.misses + 1, own.seconds + seconds)
        loudness = own.right >= Self.twice || own.misses >= Climb.tries || settings.push.minutes > 0 && own.seconds >= Double(60 * settings.push.minutes) ? nil : own
    }

    // MARK: The order of the patterns

    /// Easy ones first, and what stands in much music before what stands in little: ten times as often is worth two levels.
    static func rank(_ group: String) -> Double {
        guard let drill = Drill(group) else { return .infinity }
        // Five fingers in one place are counted nowhere: they are worth what the scale is that they lead to, and so stand before it.
        let uses = figureUses[group] ?? (drill.form == .five ? figureUses["\(drill.material):run"] : nil) ?? 5
        return drill.source.level + drill.level - 2 * log10(1 + uses)
    }
}
