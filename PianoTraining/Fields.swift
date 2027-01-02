import Foundation

/// What a day of Automatic practice changes between: some minutes in one of them, then another one.
enum Field: String, Codable, CaseIterable, Identifiable {
    case technique, pieces, reading, improvising, ear, theory, rhythm

    var id: Self { self }
    var name: String { self == .ear ? "Listening" : rawValue.capitalized }

    /// Where an area belongs: an exercise made in Technique is technique.
    @MainActor init(_ area: Area) {
        self = switch area.home {
        case .technique, .fingers: .technique
        case .passages, .performing: .pieces
        case .keys, .spare, .transposing: .reading
        case .solo, .leads, .others: .improvising
        case .notes, .byEar, .shift, .mistakes, .rapid: .ear
        case .chords, .theory, .harmony: .theory
        case .rhythm: .rhythm
        }
    }

    /// The trainings that take turns in it. The exercises that the user made stand beside those of the app.
    var subjects: [Subject] {
        switch self {
        case .technique: [.technique, .fingers, .passages]
        case .pieces: [.passages, .performing]
        case .reading: [.keys, .spare, .transposing]
        case .improvising: [.solo, .leads, .others]
        case .ear: [.byEar, .shift, .notes, .mistakes, .rapid]
        case .theory: [.theory, .chords, .harmony]
        case .rhythm: [.rhythm]
        }
    }
}

/// How a day is shared out.
struct Plan: Codable, Equatable {
    /// So many other fields come before one has its turn again.
    var between = 2
    /// Questions of one kind or melodies in free tempo in a row, then something else.
    var round = 12
    /// The groups of Technique that the piano syllabus does not have come beside the key of the day after so many days of practice each.
    var others = 24
    /// An exercise that is clean at 120 comes in shorter notes once so many per cent of the others of its level are as fast.
    var together = 80
    /// So much of a hundred minutes each field is to have: the app's own choice. The syllabus of 2015 gives technique 24 marks of 100 and listening 10, as here, but pieces 56 and reading 10 (page 97); improvising and theory stand where other schools examine them.
    var technique = 22, pieces = 22, reading = 23, improvising = 11, ear = 9, theory = 9, rhythm = 4

    private static let shares: [Field: WritableKeyPath<Plan, Int>] = [.technique: \.technique, .pieces: \.pieces, .reading: \.reading, .improvising: \.improvising, .ear: \.ear, .theory: \.theory, .rhythm: \.rhythm]
    subscript(_ field: Field) -> Int {
        get { self[keyPath: Self.shares[field]!] }
        set { self[keyPath: Self.shares[field]!] = newValue }
    }
}

/// What Automatic practice did, so that a break in the day changes nothing of what may come.
@MainActor
final class Turns {
    /// `isLeft`: the player went on before anything of it was finished.
    struct Session: Codable, Equatable { let field: Field; var seconds = 0.0, lines: [String: Int] = [:], isLeft = false }
    struct Day: Codable, Equatable { var day: Int, sessions: [Session] = [], count = 0 }

    static var shared = Turns()
    private(set) var day: Day
    /// The number of the last turn of a field, a training or an area: the day, and its place in it.
    private(set) var last: [String: Int]
    /// The seconds of each field on the last days.
    private(set) var seconds: [Int: [Field: Double]]
    /// Those of reading with extracts and with whole pieces, by area, on the same days.
    private(set) var reading: [Int: [String: Double]]
    private let isKept: Bool
    /// What was begun last, with its number before that.
    private var given: [String: Int?] = [:]
    /// The time is shared out over so many days.
    static let days = 7

    private struct Saved: Codable { var day: Day, last: [String: Int], seconds: [Int: [Field: Double]], reading: [Int: [String: Double]]? }

    init(isKept: Bool = true) {
        self.isKept = isKept
        let saved = isKept ? Kept.defaults(Saved.self, "practiceTurns", "the turns of Automatic practice") : nil
        (day, last, seconds, reading) = (saved?.day ?? Day(day: 0), saved?.last ?? [:], saved?.seconds ?? [:], saved?.reading ?? [:])
    }
    func keep() { if isKept { Kept.set(Saved(day: day, last: last, seconds: seconds, reading: reading), "practiceTurns") } }

    static func number(_ day: Int, _ place: Int = 0) -> Int { 1000 * day + min(999, place) }

    func sessions(_ today: Int) -> [Session] { day.day == today ? day.sessions : [] }

    /// A session begins, or something else of its field in the same one.
    func begin(_ field: Field, _ line: String, _ area: String, isNew: Bool, _ today: Int) {
        if day.day != today { day = Day(day: today) }
        if isNew || day.sessions.last?.field != field { day.sessions.append(Session(field: field)) }
        day.sessions[day.sessions.count - 1].lines[line, default: 0] += 1
        day.count += 1
        let all = [field.rawValue, "line." + line, area]
        given = Dictionary(all.map { ($0, last[$0]) }) { first, _ in first }
        for id in all { last[id] = Self.number(today, day.count) }
        keep()
    }

    /// What was begun last was left before anything of it was finished: it waits as long as before. As long as the player goes on, the session stays one of its field.
    func giveBack() {
        for (id, number) in given { last[id] = number }
        if let own = day.sessions.last, own.lines.values.reduce(0, +) == 1 { day.sessions[day.sessions.count - 1].isLeft = true }
        given = [:]
        keep()
    }

    /// `part`: the area of Sight reading at hand.
    func spend(_ time: Double, _ field: Field, _ today: Int, part: String? = nil) {
        guard time > 0 else { return }
        if let part { reading[today, default: [:]][part, default: 0] += time }
        reading = reading.filter { $0.key > today - Self.days }
        seconds[today, default: [:]][field, default: 0] += time
        seconds = seconds.filter { $0.key > today - Self.days }
        if day.day == today, day.sessions.last?.field == field { day.sessions[day.sessions.count - 1].seconds += time }
    }

    /// The seconds that an area of Sight reading had in the last days.
    func time(_ part: String) -> Double { reading.values.reduce(0) { $0 + ($1[part] ?? 0) } }

    /// Of a hundred minutes of the last days so many.
    func part(_ field: Field) -> Double {
        let all = seconds.values.reduce(0) { $0 + $1.values.reduce(0, +) }
        return all == 0 ? 0 : 100 * seconds.values.reduce(0) { $0 + ($1[field] ?? 0) } / all
    }
}

/// Which session comes next, and what of its field.
@MainActor
struct Rota {
    let courses: [Subject: Course]
    /// All of them, also those that are left out for today: what waits for a training asks these.
    let all: [Subject: Course]
    let turns: Turns
    let settings: Settings
    let without: Set<Subject>
    /// How often each was left in this session before anything of it was finished.
    var skipped: [String: Int] = [:]
    /// The steps of pieces that were played in this session.
    var steps: [PieceTurns.Step] = []

    /// How long one thing takes with all its tries, in seconds: as the logs up to 2 January 2027 have it, until this player's own time is known.
    /// A whole piece as an extract, by its bars: half of those of up to three minutes have more than 18 to 20 in place of four.
    static let usual: [String: Double] = ["round notes": 64, "round chords": 49, "round theory": 192, "byEar": 57, "round byEar": 100, "keys": 55, "keys free": 52, "keys \(Area.pieces)": 600, "keys \(Area.freePieces)": 240, "transposing": 100, "rhythm": 222, "technique": 240, "technique Dynamics": 240, "technique \(Area.keys)": 90, "passages": 220, "harmony": 300, "round harmony": 300]

    private var today: Int { courses.values.first?.today() ?? 0 }
    /// Other music or other questions each time: it may come again on the same day.
    static func isEndless(_ subject: Subject, _ part: String) -> Bool { [.keys, .spare, .transposing, .chords, .mistakes, .rapid].contains(subject) || [.byEar, .shift].contains(subject) && [Quiz.Kind.melody, .whole, .phrase, .memory].contains { $0.rawValue == part } }

    /// Over within some seconds, so that some of them in a row are one thing: questions, melodies that are looked for and progressions in free tempo.
    static func isBrief(_ subject: Subject, _ settings: Settings) -> Bool { [.notes, .chords, .theory, .mistakes].contains(subject) || subject == .byEar && settings.byEar.isFree || subject == .shift || subject == .harmony && settings.harmony.isFree }

    /// What can come is looked up once for each decision.
    final class Memo { var open: [String: [Practice.Need]] = [:], level: [Field: Double?] = [:] }
    let memo = Memo()
    private func open(_ subject: Subject, _ field: Field) -> [Practice.Need] {
        let id = subject.rawValue + field.rawValue
        if let own = memo.open[id] { return own }
        let own = found(subject, field) + (field == .pieces ? whole() : [])
        memo.open[id] = own
        return own
    }

    /// What can come of a training, each of its areas with the number of its last turn. `isMade`: the exercises that the user made in Technique, else the bars of pieces.
    private func found(_ subject: Subject, _ field: Field) -> [Practice.Need] {
        guard let course = courses[subject], !course.isEmpty else { return [] }
        if Practice.waits(subject, all) {
            // Who cannot read chord symbols yet improvises on two notes, the same over all chords.
            let few = Area(subject: .solo, part: SoloWay.few.rawValue)
            guard subject == .solo, course.parts.contains(few.part), !few.isOff(settings), course.hasWork(few.part) else { return [] }
            return [need(course, few.part, .free, "Two notes, until you can read chord symbols")]
        }
        if course.awaitsPlacement { return subject == .passages || Area(subject: subject, part: "").isOff(settings) ? [] : [Practice.Need(subject: subject, part: nil, kind: .checkUp, strength: 0, reason: "Check-up: finds where to begin", last: -2)] }
        var list = course.areas(new: settings.practiceNew, skipped: Set(course.parts.filter { skipped["\(subject.rawValue).\($0)"] != nil })).filter { Field($0.area) == field && ($0.area.isOwn || !without.contains($0.area.home)) }.map { own in
            var need = need(course, own.area.part, .area, "")
            // A new one has its turn when all others had theirs since the last new one.
            need.last = own.isNew ? course.lastNew * 1000 : need.last
            (need.isMidway, need.isNew) = (course.isMidway(own.area.part), own.isNew)
            return need
        }
        // Of Leaving notes out one step is worked on at a time, and a whole tune by ear comes once the phrases go well.
        for part in course.parts where subject != .spare && Self.isEndless(subject, part) && (!Quiz.isWhole(part) || course.hasWork(part)) && !Area(subject: subject, part: part).isOff(settings) && !list.contains(where: { $0.part == part }) {
            var need = need(course, part, course.isTrained(part) ? .free : .area, "Other music each time")
            if course.last(part) == nil { (need.last, need.isNew) = (course.lastNew * 1000, true) }
            list.append(need)
        }
        // When each area had its turn, all of them together.
        if list.isEmpty, [.solo, .leads, .spare, .others].contains(subject), !course.isSpent { list = [need(course, nil, .free, "It never runs out")] }
        return list
    }

    /// The next step of a piece that is learned in cycles; a new one by the level of reading in free tempo, once that was found.
    private func whole() -> [Practice.Need] {
        guard courses[.passages] != nil, !without.contains(.passages), !settings.practiceWithout.contains(Subject.passages.rawValue) else { return [] }
        let begins = Area(subject: .passages, part: Area.whole).id, left = Set((Array(skipped.keys) + settings.practiceWithoutAreas).filter { $0.hasPrefix(begins) }.map { String($0.dropFirst(begins.count)) })
        guard let step = PieceTurns.shared.next(after: steps, level: all[.keys].flatMap { $0.awaitsPlacement ? nil : $0.freeLevel }, without: left, settings) else { return [] }
        let part = Area.whole + step.id
        return [Practice.Need(subject: .passages, part: part, kind: .piece, strength: Pieces.shared[step.id]?.way?.wholes.last?.share ?? 0, reason: step.reason, last: turns.last[begins + step.id] ?? -1, piece: step)]
    }

    private func need(_ course: Course, _ part: String?, _ kind: Practice.Kind, _ reason: String) -> Practice.Need {
        let id = Area(subject: course.subject, part: part ?? "").id, day = part.map(course.last) ?? course.lastDay
        return Practice.Need(subject: course.subject, part: part, kind: kind, strength: 0, reason: reason, last: max(turns.last[id] ?? -1, day.map { Turns.number($0) } ?? -1))
    }

    /// With how firm it is and why it comes. To work that out for all that could come takes longer than the choice, which does not ask for it.
    private func told(_ need: Practice.Need) -> Practice.Need {
        guard need.kind != .checkUp, need.piece == nil, let course = courses[need.subject] else { return need }
        var own = need
        own.strength = need.part.map(course.strength) ?? course.strength
        if need.reason.isEmpty { own.reason = reason(course, own) }
        return own
    }

    private func reason(_ course: Course, _ own: Practice.Need) -> String {
        let share = SkillReport.percent(own.strength), learned = own.strength < 0.005 ? "not learned yet" : "\(share) learned"
        if own.area.isOwn { return "Added by you: " + learned }
        if let call = course.call(own.area.part) { return "Goes wrong in music: \(call.ability.name.replacingOccurrences(of: "In music: ", with: "")), \(SkillReport.percent(call.share)) right" }
        if own.part == Area.keys, let words = course.keyWords { return words }
        guard !own.isNew, let last = course.last(own.area.part) else { return "New: " + learned }
        let days = today - last
        return "\(learned.prefix(1).uppercased() + learned.dropFirst()), last worked on \(days <= 1 ? "yesterday" : "\(days) days ago")"
    }

    /// The two ways of reading take turns as two trainings do, exercises that the user made with those of the app, and whole pieces with bars of them.
    static func line(_ need: Practice.Need) -> String { need.subject.rawValue + (need.piece != nil ? " whole" : need.area.readsFree ? " free" : need.subject == .passages && need.area.home == .technique ? " made" : "") }

    /// Of each training of a field what waited longest. `rests`: what was worked yesterday does not come, nor what was skipped, nor what was learned and comes back once that had its share of the day.
    /// `least`: of extracts and whole pieces the one with less of it comes.
    private func lines(_ field: Field, rests: Bool, but done: Practice.Need? = nil, least: ((Practice.Need) -> Double)? = nil) -> [(line: String, need: Practice.Need)] {
        let least = least ?? { turns.time($0.part ?? "") }
        var out: [(line: String, need: Practice.Need)] = []
        for own in field.subjects.flatMap({ open($0, field) }) where done.map({ ($0.subject, $0.part) != (own.subject, own.part) }) ?? true {
            if rests, own.last >= Turns.number(today - 1), !own.isNew, !Self.isEndless(own.subject, own.part ?? ""), own.part != Area.keys, own.kind == .area, !own.isMidway { continue }
            if skipped[own.id] ?? 0 > (rests ? 0 : 1) { continue }
            if rests, own.kind == .area, !Returning.shared.isOpen, courses[own.subject]?.hasOnlyBack(own.part ?? "") == true { continue }
            let line = Self.line(own)
            if let at = out.firstIndex(where: { $0.line == line }) {
                // Extracts and whole pieces have one turn together, and as much time: what had less of it in the last days comes.
                if own.subject == .keys { if least(own) < least(out[at].need) { out[at].need = own }; continue }
                if (own.isMidway ? -3 : own.last) < (out[at].need.isMidway ? -3 : out[at].need.last) { out[at].need = own }
            } else { out.append((line, own)) }
        }
        return out
    }
    private func waited(_ line: String, _ need: Practice.Need) -> Int { need.kind == .checkUp ? -2 : max(turns.last["line." + line] ?? -1, turns.last["line." + line] == nil ? need.last : -1) }

    /// With what a session of the field begins: the training that waited longest, first one that had no turn today. Nothing of yesterday while there is something else.
    func start(_ field: Field, strict: Int) -> Practice.Need? {
        lines(field, rests: strict > 0).filter { strict < 2 || (turns.last["line." + $0.line] ?? -1) < Turns.number(today) }.enumerated().min { (waited($0.element.line, $0.element.need), $0.offset) < (waited($1.element.line, $1.element.need), $1.offset) }?.element.need
    }

    /// What follows in the same session after `spent` seconds: of the training that had the fewest turns in it, as long as that brings the end nearer to `most`.
    /// `but`: the one that is put away.
    func follow(_ session: Turns.Session, _ spent: Double, most: Double, but done: Practice.Need?, length: @escaping (Practice.Need) -> Double) -> Practice.Need? {
        // The run with the metronome follows the free one at once: it takes its tempo.
        func turn(_ own: (line: String, need: Practice.Need)) -> Int { own.need.piece?.kind == .metronome ? -1 : session.lines[own.line] ?? 0 }
        func sorted(_ all: [(line: String, need: Practice.Need)]) -> [Practice.Need] {
            all.enumerated().sorted { (turn($0.element), waited($0.element.line, $0.element.need), $0.offset) < (turn($1.element), waited($1.element.line, $1.element.need), $1.offset) }.map(\.element.need)
        }
        for rests in [true, false] {
            // Is a whole piece too long for the rest of the time, an extract comes in its place.
            let all = sorted(lines(session.field, rests: rests, but: done)) + sorted(lines(session.field, rests: rests, but: done, least: length))
            if let own = all.first(where: { spent + length($0) / 2 < most }) { return told(own) }
            // What waits and is too long for the rest of the time begins the next session of the field: nothing of yesterday comes in its place.
            if !all.isEmpty { return nil }
        }
        return nil
    }

    /// What comes of one training when it is asked for, whether or not it had its turn: what waited longest. Nothing where it is switched off or left out today.
    /// `below`: the lowest level of the training in which nothing is easier; the one that begins nearest below it goes before what waited longer.
    func first(of subject: Subject, below level: Int? = nil) -> Practice.Need? {
        guard let course = courses[subject] else { return nil }
        let isOff = { Area(subject: subject, part: $0).isOff(settings) }
        if let level, !course.awaitsPlacement, !Practice.waits(subject, all), let part = course.area(below: level, but: isOff) { return told(need(course, part, .area, "")) }
        for rests in [true, false] {
            let all = lines(Field(Area(subject: subject, part: "")), rests: rests).filter { $0.need.subject == subject }
            if let own = all.enumerated().min(by: { (waited($0.element.line, $0.element.need), $0.offset) < (waited($1.element.line, $1.element.need), $1.offset) }) { return told(own.element.need) }
        }
        guard !course.awaitsPlacement, !Practice.waits(subject, all) else { return nil }
        return course.parts.filter { !isOff($0) && course.hasWork($0) }.min { course.last($0) ?? -1 < course.last($1) ?? -1 }.map { told(need(course, $0, .area, "")) }
    }

    /// The shortest of what can follow in the same session after `own`.
    func shortest(_ field: Field, after own: Practice.Need, but done: Practice.Need?, length: @escaping (Practice.Need) -> Double) -> Double? {
        let all = lines(field, rests: true, but: done, least: length)
        // What was worked yesterday comes only where nothing else waits.
        return (all.contains { $0.need.id != own.id } ? all : lines(field, rests: false, but: done, least: length)).map { length($0.need) }.min()
    }

    /// All that waits for its turn, without what never runs out.
    var waiting: [Practice.Need] { Field.allCases.flatMap { field in field.subjects.flatMap { open($0, field) } }.filter { $0.kind != .free }.enumerated().sorted { ($0.element.last, $0.offset) < ($1.element.last, $1.offset) }.map { told($0.element) } }

    /// The sessions of the day. One that was left before anything was finished is none when the player begins anew.
    private var had: [Turns.Session] { turns.sessions(today).filter { !$0.isLeft || !skipped.isEmpty } }

    /// The fields that have something, without those that had their turn too short ago.
    private func fields(between: Int) -> [Field] {
        let near = had.suffix(between).map(\.field)
        return Field.allCases.filter { !near.contains($0) && settings.plan[$0] > 0 }
    }

    /// Of a hundred minutes; where there are no pieces yet, theirs go to reading.
    private func shares(_ open: [Field]) -> [Field: Double] {
        var own = Dictionary(uniqueKeysWithValues: open.map { ($0, Double(settings.plan[$0]) * weakness($0)) })
        if own[.pieces] == nil, own[.reading] != nil { own[.reading]! += Double(settings.plan.pieces) * weakness(.reading) }
        let all = own.values.reduce(0, +)
        return own.mapValues { 100 * $0 / max(1, all) }
    }

    /// Twice as much for each level that a field lies behind the others.
    private func weakness(_ field: Field) -> Double {
        guard let own = level(field) else { return 1 }
        let others = Field.allCases.filter { $0 != field }.compactMap(level)
        return others.isEmpty ? 1 : min(4, max(1, pow(2, others.reduce(0, +) / Double(others.count) - own)))
    }
    func level(_ field: Field) -> Double? {
        if let own = memo.level[field] { return own }
        let own = field.subjects.compactMap { subject in courses[subject].flatMap { $0.awaitsPlacement ? nil : $0.level } }.min()
        memo.level.updateValue(own, forKey: field)
        return own
    }

    /// The first check-up that waits in these fields, by the order of the trainings. `isAsked`: only one that was asked for or begun.
    private func checkUp(_ fields: [Field], isAsked: Bool = false) -> Practice.Need? {
        let all = fields.flatMap { lines($0, rests: false) }.map(\.need).filter { $0.kind == .checkUp && (!isAsked || courses[$0.subject]?.isPlacing == true) }
        return Self.checks.lazy.compactMap { subject in all.first { $0.subject == subject } }.first
    }

    /// What comes next. A check-up that was asked for comes first, as its page says. What was broken off goes on. Technique opens the day, and comes whenever it may while the key of the day has something left. Else the field that waited longest, by days, of those the weakest; when each had its turn, the one
    /// that is farthest behind its share of the time. None comes again before others had theirs: as many as are set, or as there are.
    func next() -> Practice.Need? {
        let had = self.had, open = Field.allCases.filter { settings.plan[$0] > 0 && start($0, strict: 0) != nil }, shares = shares(open)
        func behind(_ field: Field) -> Double { (shares[field] ?? 0) - turns.part(field) }
        func day(_ field: Field) -> Int {
            let days = field.subjects.compactMap { courses[$0]?.lastDay }.max() ?? -1
            return max((turns.last[field.rawValue] ?? -1000) / 1000, days)
        }
        if let own = checkUp(open, isAsked: true) { return with(own) }
        if let field = had.last?.field, let own = lines(field, rests: false).first(where: \.need.isMidway)?.need { return with(own, had.last) }
        for between in stride(from: settings.plan.between, through: 0, by: -1) {
            let some = fields(between: between).filter(open.contains)
            guard !some.isEmpty else { continue }
            if let own = checkUp(some) { return with(own) }
            if some.contains(.technique), had.isEmpty || courses[.technique]?.keyTurn != nil, let own = start(.technique, strict: had.isEmpty ? 2 : 1) { return with(own) }
            let weak = Dictionary(uniqueKeysWithValues: some.map { ($0, weakness($0)) })
            let missing = some.filter { field in !had.contains { $0.field == field } }.sorted { (day($0), -weak[$0]!, -behind($0)) < (day($1), -weak[$1]!, -behind($1)) }, every = some.sorted { behind($0) > behind($1) }
            for (list, ways) in [(missing, [2, 1, 0]), (every, [1, 0])] { for strict in ways { for field in list { if let own = start(field, strict: strict) { return with(own) } } } }
        }
        return nil
    }
    private func with(_ need: Practice.Need, _ session: Turns.Session? = nil) -> Practice.Need {
        var own = told(need)
        own.goesOn = session != nil
        return own
    }

    /// The trainings in the order in which they have their check-up.
    static let checks: [Subject] = [.notes, .chords, .theory, .rhythm, .byEar, .shift, .keys, .spare, .mistakes, .technique, .fingers, .harmony, .leads, .transposing, .solo, .others]
}

extension Course {
    /// How far the player is, on the levels of the piano syllabus: up to there nearly all is firm. Nothing where the app has no such measure.
    var level: Double? {
        /// Goes up while so much of each step is firm as in a training that goes well.
        func reached(_ steps: [(level: Double, items: [String])]) -> Double {
            var own = 0.0
            for step in steps {
                let there = step.items.filter(path.contains)
                guard 100 * there.count(where: isFirm) >= settings.practiceLow * there.count else { break }
                own = step.level
            }
            return own
        }
        switch subject {
        case .keys: return reader.map(Scale.reading.level)
        case .leads: return Scale.lead.level(tuneLevel)
        case .rhythm:
            let steps = Dictionary(grouping: Skill.all.filter { $0.bars.isEmpty }, by: \.level)
            return reached(steps.keys.sorted().map { level in (level, steps[level]!.compactMap { members[$0.id]?.first }) })
        case .notes:
            // What the examiners ask by ear at each level: intervals up, and kinds of chords.
            return reached([(1, ["interval:u3", "interval:u4", "chord::0", "chord:m:0"]), (2, ["interval:u7"]), (3, ["interval:u5"]), (4, ["interval:u12"]), (5, ["interval:u8", "interval:u9", "chord:7:0"]), (6, ["interval:u1", "interval:u2", "chord:dim7:0"]),
                            (7, ["interval:u10", "interval:u11", "chord:aug:0"]), (8, ["interval:u6"]), (10, ["interval:u13", "interval:u14", "chord:maj7:0", "chord:m7:0"])])
        case .byEar: return reached((1...12).map { (Scale.melody.level(Double($0)), ["melody:\($0)"]) })
        default: return nil
        }
    }
}
