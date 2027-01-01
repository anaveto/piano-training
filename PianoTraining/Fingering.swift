import Foundation

/// Fingering: which finger takes which key, from five neighbouring keys up to a page of a hard piece. An exercise is a short passage of real music, "turn:2" the second one
/// of its stage. It is found without numbers, told to the app on five keys, compared with another way at speed, and comes back on later days until it runs at its tempo.
/// The app's own way comes from Fingers.swift; Fingerer.swift leads through an exercise.
struct Fingering: Codable, Equatable {
    /// What a choice of fingers has to deal with, in the order in which it comes: after the five keys on which all else rests, what easy music has most comes first.
    enum Stage: String, Codable, CaseIterable, Identifiable {
        case five, near, same, place, turn, chords, held, octaves, both, page

        var id: Self { self }
        var place: Int { Self.allCases.firstIndex(of: self)! }
        var name: String {
            switch self {
            case .five: "Five keys"
            case .near: "A little wider, a little closer"
            case .same: "The same key again"
            case .place: "A new place"
            case .turn: "Thumb under, finger over"
            case .chords: "Two notes and chords"
            case .held: "A key held while others play"
            case .octaves: "Octaves, and wider"
            case .both: "Both hands"
            case .page: "Hard pieces"
            }
        }
        /// What has to be decided.
        var task: String {
            switch self {
            case .five: "Which finger begins, so that the hand can stay where it is?"
            case .near: "Where does the hand open or close by a key?"
            case .same: "The same key comes again: the same finger, or at speed another one?"
            case .place: "The hand moves. Which finger lands, so that what follows lies under the hand?"
            case .turn: "Where does the thumb go under, or a finger over it?"
            case .chords: "Which fingers fit the shape of the notes struck together?"
            case .held: "One key stays down. Which fingers stay free for the others?"
            case .octaves: "Octaves and wider: 1 and 5, or 1 and 4?"
            case .both: "Fingers for both hands, played together."
            case .page: "All of it, as in a piece that you learn."
            }
        }
    }

    /// Fingers, 1 for the thumb: of each hand, for each moment, for each key from the lowest up. 0 where nothing is said.
    typealias Numbers = [[[Int]]]

    /// Without the automatic mode: the stages that come.
    var stages: Set<Stage> = [.five]
    /// Without it, and for a passage of the list: which hand plays, 2 as the passage is written; in which keys it may stand; and quarter notes a minute at which it is done, 0 as the scales go.
    var hands = 2, keys = MusicKey.major.union(MusicKey.minor), beats = 0
    /// Passages of each stage, and how many of them have to be found before the next stage opens.
    var count = 6, opens = 3
    /// Per cent of the speed at which this player's scales and pieces go by now: there a passage is done. And beats a minute at most.
    var share = 90, most = 100
    /// The app goes no slower by itself, in beats a minute; 0: no limit of its own.
    var slowest = 0
    /// That speed; whoever leads through an exercise asks the course for it.
    var speed = Speed()
    /// Two ways are compared at so many tempos: from this share of the goal, per cent, up to all of it.
    var rounds = 3, first = 50
    /// So many clean times more, and one way is the better one.
    var ahead = 2
    /// Also a way without stretching, where it is another one.
    var loose = true
    /// A run from so many notes on is played in groups first; 0 for never.
    var groups = 12
    /// A returning passage begins without numbers.
    var hides = true
    /// Seconds to see whose fingers come before each round is counted off, and to read what was said before the next passage.
    var look = 1.5, wait = 8.0
    /// Right and left hand, in white keys: the widest that was held at once, and the narrowest that was too wide; 0 while nobody asked. An octave is 7.
    var reach = [0.0, 0.0], tooWide = [0.0, 0.0]

    /// How fast this player plays by now, in notes a minute: by what was clean in all keys of a pattern in Scales and exercises, and by the passages of pieces that were at work for some turns.
    struct Speed: Codable, Equatable {
        var patterns: [String: Double] = [:], passages: [Double] = []
        /// Without either: the passages of Fingering itself, and the speed at which Scales and exercises begins.
        var found: [Double] = [], first = 120.0

        init(patterns: [String: Double] = [:], passages: [Double] = [], found: [Double] = [], first: Double = 120) { (self.patterns, self.passages, self.found, self.first) = (patterns, passages, found, first) }
        /// It is asked for anew each time, and is no setting.
        init(from decoder: Decoder) throws { self.init() }
        func encode(to encoder: Encoder) throws { _ = encoder.container(keyedBy: Key.self) }
        private enum Key: CodingKey {}

        /// The pattern that a stage goes like, where that is not a scale.
        static func like(_ stage: Stage) -> String? { stage == .chords ? "major:solid" : stage == .octaves ? "major:octaves" : nil }
        /// So much slower than a scale it goes.
        static func ease(_ stage: Stage) -> Double { like(stage).map(Course.ease) ?? 1 }
        private static func middle(_ own: [Double]) -> Double? { own.isEmpty ? nil : own.sorted()[own.count / 2] }

        /// Between the scales and the pieces where both are known. Chords and octaves as the player's own go; without any as much slower than scales as elsewhere in the app.
        func notes(_ stage: Stage) -> Double {
            let plain = patterns.filter { Drill($0.key).map { $0.form != .reach } == true }, apart: Set<Drill.Family> = [.chords, .octaves, .double], own = Self.like(stage).flatMap { Drill($0)?.family }
            let same = plain.filter { group, _ in Drill(group).map { own == nil ? !apart.contains($0.family) : $0.family == own } == true }
            let scales = Self.middle((same.isEmpty ? plain : same).map { $1 / Course.ease($0) }), pieces = Self.middle(passages)
            let speed = [scales, pieces].compactMap { $0 }
            // Nobody knows yet: a little faster than what was clean.
            return Self.ease(stage) * (speed.isEmpty ? max(first, 1.25 * (Self.middle(found) ?? 0)) : speed.reduce(0, +) / Double(speed.count))
        }
    }

    // MARK: What there is

    static var stagesThere: [Stage] { Stage.allCases.filter { fingersInPieces[$0.rawValue] != nil } }
    var items: [String] { Self.stagesThere.flatMap { stage in (1...max(1, count)).map { "\(stage.rawValue):\($0)" } } }
    /// 0 for one that was not chosen by the automatic mode (`Line.id`).
    static func split(_ item: String) -> (stage: Stage, slot: Int)? {
        let parts = item.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, let stage = Stage(rawValue: parts[0]) else { return nil }
        return (stage, Int(parts[1]) ?? 0)
    }
    static func name(_ item: String) -> String? { split(item).map { $0.stage.name + ($0.slot > 0 ? ", passage \($0.slot)" : "") } }

    /// What one hand strikes at a moment, from the lowest key up. Notes that are tied are one.
    struct Moment: Equatable {
        let tick: Int; var keys: [Int], ends: [Int], voices: [Int]
        /// Each key as the page writes it: the C♯ of D minor is no D♭, whatever the signature gives.
        var names: [Int: String] = [:]
        /// As it is printed here; where nothing is printed, as the signature has it.
        func name(_ key: Int, _ sharps: Int) -> String { names[key] ?? Fingering.name(key, sharps) }
    }

    /// A passage to find the fingers for.
    struct Line: Equatable {
        /// What the course counts it for.
        var item: String?
        let stage: Stage
        /// Where it is from: an extract, or a piece of the user's own; and its bars there.
        let source: String, from: Int
        let title: String, level: Double
        /// A hand that rests has no notes in it.
        let sheet: Sheet
        let hand: Int?
        let moments: [[Moment]]
        /// The fingers that stand in the printed score.
        var printed: Numbers
        /// The notes that the player gave to the other hand. They stay where they stand.
        let moved: [Moved]
        /// It stands in another key than in the piece.
        let isMoved: Bool
        private let text: String

        init(_ sheet: Sheet, _ stage: Stage, item: String? = nil, source: String, from: Int = 0, title: String, level: Double, hand: Int?, printed: String = "", moved: [Moved] = [], isMoved: Bool = false) {
            let own = hand.map(sheet.alone) ?? sheet, moments = [0, 1].map { own.moments(staff: $0) }
            (self.item, self.stage, self.source, self.from, self.title, self.level, self.sheet, self.hand, self.moved, self.isMoved, text) = (item, stage, source, from, title, level, own, hand, moved, isMoved, printed)
            (self.moments, self.printed) = Fingering.divided(moments, Fingering.numbers(printed, moments), moved)
        }
        func with(_ moved: [Moved]) -> Line { Line(sheet, stage, item: item, source: source, from: from, title: title, level: level, hand: hand, printed: text, moved: moved, isMoved: isMoved) }

        /// What it is kept by when the player chose it, and not the automatic mode.
        var id: String { "\(stage.rawValue):\(source)/\(from)/\(hand ?? 2)" + (isMoved ? "/\(key.rawValue)" : "") }
        /// As it was asked for: one hand of it alone, and in one of these keys where it is written in another one of the same mode. Its printed fingers were meant for the written key.
        /// Nothing where that hand rests.
        func asked(_ alone: Int?, _ keys: Set<MusicKey>) -> Line? {
            if let alone, !hands.contains(alone) { return nil }
            let other = keys.contains(key) ? nil : keys.filter { $0.isMinor == key.isMinor }.randomElement(), there = other.flatMap { try? sheet.transposed(to: $0.sharps) }
            guard there != nil || alone != nil && hand == nil else { return self }
            let halves = text.split(separator: "|", omittingEmptySubsequences: false).enumerated().map { alone == nil || $0.offset == alone ? String($0.element) : "" }
            return Line(there ?? sheet, stage, item: item, source: source, from: from, title: title + (there == nil ? "" : ", in \(other!.name)"), level: level, hand: hand ?? alone, printed: there == nil ? halves.joined(separator: "|") : "", isMoved: there != nil || isMoved)
        }

        /// The same with one more note in the other hand, or with that one back in its own. Nothing where a hand would have more than five keys at once, or one of them twice.
        func moving(_ hand: Int, _ moment: Int, _ key: Int) -> Line? {
            guard self.hand == nil, moments[hand].indices.contains(moment), let place = moments[hand][moment].keys.firstIndex(of: key) else { return nil }
            let own = moments[hand][moment], back = moved.firstIndex { $0.staff == 1 - hand && $0.tick == own.tick && $0.key == key }
            var next = moved
            if let back { next.remove(at: back) } else { next.append(.init(staff: hand, key: key, tick: own.tick, end: own.ends[place])) }
            let out = with(next)
            return out.moments.joined().allSatisfy { $0.keys.count < 6 && Set($0.keys).count == $0.keys.count } ? out : nil
        }

        var hands: [Int] { [0, 1].filter { !moments[$0].isEmpty } }
        /// The lowest and the highest key of it.
        var ends: [Int] { sheet.ends(sheet.bars.indices) }
        var sharps: Int { sheet.sharps(at: 0) }
        var density: Double { Fingering.density(sheet) }
    }
    /// The most strikes of one hand in a quarter.
    static func density(_ sheet: Sheet) -> Double {
        let time = sheet.time(at: 0)
        return Double(sheet.density) * (Piece.isCompound(time.beats, time.unit) ? 480 / (3 * 1920 / Double(time.unit)) : 1)
    }

    /// A note that the other hand takes; `staff`: the one on which it stands.
    struct Moved: Codable, Hashable {
        let staff: Int, key: Int, tick: Int, end: Int
        func holds(_ note: Piece.Note) -> Bool { note.staff == staff && note.key == key && (tick..<max(tick + 1, end)).contains(note.start) }
    }
    /// What each hand strikes when some notes went to the other one. A printed finger was meant for the hand that had the note.
    private static func divided(_ moments: [[Moment]], _ numbers: Numbers, _ moved: [Moved]) -> ([[Moment]], Numbers) {
        guard !moved.isEmpty else { return (moments, numbers) }
        var hands: [[Int: [(key: Int, end: Int, voice: Int, finger: Int)]]] = [[:], [:]], names: [Int: [Int: String]] = [:]
        for hand in 0...1 {
            for (place, moment) in moments[hand].enumerated() {
                names[moment.tick, default: [:]].merge(moment.names) { $1 }
                for (index, key) in moment.keys.enumerated() {
                    let goes = moved.contains { $0.staff == hand && $0.tick == moment.tick && $0.key == key }
                    hands[goes ? 1 - hand : hand][moment.tick, default: []].append((key, moment.ends[index], moment.voices[index], goes ? 0 : numbers[hand][place][index]))
                }
            }
        }
        let all = hands.map { own in own.sorted { $0.key < $1.key }.map { (tick: $0.key, notes: $0.value.sorted { $0.key < $1.key }) } }
        return (all.map { $0.map { .init(tick: $0.tick, keys: $0.notes.map(\.key), ends: $0.notes.map(\.end), voices: $0.notes.map(\.voice), names: names[$0.tick] ?? [:]) } }, all.map { $0.map { $0.notes.map(\.finger) } })
    }

    /// "1230|5" to numbers for each key: right hand, left hand. Nothing where they do not fit.
    static func numbers(_ text: String, _ moments: [[Moment]]) -> Numbers {
        let none = moments.map { $0.map { Array(repeating: 0, count: $0.keys.count) } }, parts = text.split(separator: "|", omittingEmptySubsequences: false).map { $0.compactMap(\.wholeNumberValue) }
        guard parts.count == 2, zip(parts, moments).allSatisfy({ $0.count == $1.reduce(0) { $0 + $1.keys.count } }) else { return none }
        return zip(parts, moments).map { own, moments in
            var rest = own[...]
            return moments.map { moment in defer { rest = rest.dropFirst(moment.keys.count) }; return Array(rest.prefix(moment.keys.count)) }
        }
    }
    static func text(_ numbers: Numbers) -> String { numbers.map { $0.joined().map(String.init).joined() }.joined(separator: "|") }

    /// Quarter notes a minute at which the passage is done.
    func tempo(_ line: Line) -> Int { beats > 0 ? max(Climb.slowest + 1, beats) : max(Climb.slowest + 1, slowest, min(most, Int((speed.notes(line.stage) * Double(share) / 100 / max(0.5, line.density)).rounded()))) }
    /// The tempos at which two ways are compared.
    func tempos(_ line: Line) -> [Int] {
        let goal = Double(tempo(line)), least = Double(min(100, max(10, first))) / 100
        return (0..<max(1, rounds)).map { max(min(slowest, Int(goal)), Int((goal * (rounds < 2 ? 1 : least + (1 - least) * Double($0) / Double(rounds - 1))).rounded())) }
    }

    // MARK: The hand

    /// From the thumb of a middle hand to its fifth finger, at most.
    private static let usual = 8.3
    func hand(_ hand: Int, isLoose: Bool = false) -> Fingers.Hand {
        let limit = tooWide[hand], wide = limit > 0 ? max(reach[hand], limit - 1) : max(Self.usual, reach[hand])
        return Fingers.Hand(size: min(1.3, max(0.7, wide / Self.usual)), most: max(reach[hand], min(7, wide)), isLoose: isLoose)
    }
    static func span(_ keys: [Int]) -> Double { keys.isEmpty ? 0 : Fingers.place(keys.max()!) - Fingers.place(keys.min()!) }
    /// The interval that a hand has to be asked about: an octave or more, wider than what it held, and not known to be too wide.
    func asks(_ line: Line) -> (hand: Int, low: Int, high: Int)? {
        for hand in line.hands {
            let own = line.moments[hand].map(\.keys).filter { let span = Self.span($0); return span > 6.9 && span > reach[hand] + 0.01 && (tooWide[hand] == 0 || span < tooWide[hand] - 0.01) }
            if let widest = own.max(by: { Self.span($0) < Self.span($1) }) { return (hand, widest.min()!, widest.max()!) }
        }
        return nil
    }
    /// It was held, or it was not.
    mutating func measured(_ hand: Int, _ keys: [Int], isHeld: Bool) {
        let span = Self.span(keys)
        if isHeld {
            reach[hand] = max(reach[hand], span)
            if tooWide[hand] <= span { tooWide[hand] = 0 }
        } else {
            tooWide[hand] = tooWide[hand] == 0 ? span : min(tooWide[hand], span)
            if reach[hand] >= span { reach[hand] = 0 }
        }
    }
    /// What a hand reaches, in words.
    func reached(_ hand: Int) -> String {
        func name(_ span: Double) -> String { ["an octave", "a ninth", "a tenth", "an eleventh", "a twelfth"][min(4, max(0, Int(span + 0.1) - 7))] }
        let held = reach[hand] > 0 ? name(reach[hand]) : nil, wide = tooWide[hand] > 0 ? "\(name(tooWide[hand])) is too wide" : nil
        return held == nil && wide == nil ? "not asked yet" : [held, wide].compactMap { $0 }.joined(separator: ", ")
    }
    func isTooWide(_ moment: Moment, _ hand: Int) -> Bool { tooWide[hand] > 0 && Self.span(moment.keys) >= tooWide[hand] - 0.01 }

    // MARK: Ways

    /// Seconds of a tick when the music is played as it is meant: fingers are chosen for that, however slowly it goes now.
    private func pace(_ line: Line) -> Double { 60 / min(100, max(30, 240 / max(0.5, line.density))) / 480 }

    /// The app's own way, or the one that does not stretch.
    func solve(_ line: Line, isLoose: Bool = false) -> Numbers {
        let seconds = pace(line)
        return [0, 1].map { hand in
            let strikes = Self.strikes(line.moments[hand], hand, seconds: seconds, bar: line.sheet.ticks(of: 0)), fingers = Fingers.solve(strikes, self.hand(hand, isLoose: isLoose))
            var id = -1
            return line.moments[hand].map { $0.keys.map { _ in id += 1; return fingers[id] ?? 0 } }
        }
    }
    private static func strikes(_ moments: [Moment], _ hand: Int, seconds: Double, bar: Int) -> [Fingers.Strike] {
        var id = -1
        let notes = moments.flatMap { moment in moment.keys.indices.map { place in id += 1; return (id: id, key: moment.keys[place], start: moment.tick, end: max(moment.tick + 1, moment.ends[place]), isLeft: hand == 1, voice: 1) } }
        return Fingers.strikes(notes, seconds: seconds, bar: bar)
    }

    /// How much less likely a way is than the app's own, a note on the average, as the network sees it: above `careless` it looks as if the fingers were not chosen.
    func doubt(_ line: Line, _ told: Numbers) -> Double {
        guard let model = Fingers.Model.shared else { return 0 }
        let own = solve(line), seconds = pace(line)
        return line.hands.map { hand -> Double in
            let chain = model.chain(Self.strikes(line.moments[hand], hand, seconds: seconds, bar: line.sheet.ticks(of: 0)))
            func score(_ numbers: [[Int]]) -> Double { model.score(chain, Dictionary(uniqueKeysWithValues: numbers.joined().enumerated().map { ($0.offset, max(1, $0.element)) })) }
            return score(own[hand]) - score(told[hand])
        }.max() ?? 0
    }
    /// tools/check-fingering.swift: where printed fingers and those of someone who runs out of them are told apart best.
    static let careless = 1.0

    /// What the hand has to deal with at each moment, with these fingers.
    static func needs(_ moments: [Moment], _ fingers: [[Int]], _ hand: Int) -> [Set<Stage>] {
        var out: [Set<Stage>] = [], lies: [Int: Int] = [:], base: Double?
        for (i, moment) in moments.enumerated() {
            var own: Set<Stage> = []
            let keys = moment.keys, now = fingers[i], places = keys.map { Fingers.place($0, hand == 1) }
            let here = zip(places, now).map { $0 - Double($1 - 1) }, middle = here.reduce(0, +) / Double(max(1, here.count))
            if keys.count > 1 { own.insert(span(keys) > 6.9 ? .octaves : .chords) }
            if moments[..<i].contains(where: { before in zip(before.keys, before.ends).contains { $1 > moment.tick + 20 && !keys.contains($0) } }) { own.insert(.held) }
            if i > 0, moments[i - 1].keys == keys { own.insert(.same) }
            // One finger on two keys, or two on one, in the same place of the hand.
            let clashes = zip(keys, now).contains { key, finger in lies.contains { $0.key == finger && $0.value != key || $0.value == key && $0.key != finger } }
            if clashes {
                if i > 0, turn(moments[i - 1], fingers[i - 1], moment, now, hand) != nil { own.insert(.turn) } else if keys != moments[max(0, i - 1)].keys || i == 0 { own.insert(abs(middle - (base ?? middle)) > 2.01 ? .place : .near) }
                (lies, base) = ([:], nil)
            }
            for (key, finger) in zip(keys, now) { lies[finger] = key }
            base = base ?? middle
            out.append(own)
        }
        return out
    }
    enum Turn { case under, over }
    /// The thumb goes under, or a finger over it, from one note to the next without a gap.
    private static func turn(_ before: Moment, _ last: [Int], _ now: Moment, _ next: [Int], _ hand: Int) -> Turn? {
        guard before.keys.count == 1, now.keys.count == 1, before.ends[0] >= now.tick - 20 else { return nil }
        let step = Fingers.place(now.keys[0], hand == 1) - Fingers.place(before.keys[0], hand == 1)
        guard abs(step) < 4.1 else { return nil }
        return step > 0 && next[0] == 1 && last[0] > 1 ? .under : step < 0 && last[0] == 1 && next[0] > 1 ? .over : nil
    }

    /// The stage of a passage for one hand: the last one that it needs; nothing for a few keys that say little.
    static func stage(_ moments: [Moment], _ fingers: [[Int]], _ hand: Int) -> Stage? {
        let all = needs(moments, fingers, hand).reduce(into: Set<Stage>()) { $0.formUnion($1) }
        return all.max { $0.place < $1.place } ?? (Set(moments.flatMap(\.keys)).count > 2 ? .five : nil)
    }

    // MARK: The answer

    struct Answer: Equatable {
        enum Kind { case pianists, same, other, wide }
        let kind: Kind
        /// Another way than the one that was told, and the one without stretching; nothing where it is none.
        var other: Numbers?, loose: Numbers?
        /// The other one, or what the player did, stands in the printed score.
        var isPrinted = false
        var title: String, text: String
    }

    func answer(_ line: Line, _ told: Numbers) -> Answer {
        let sharps = line.sharps, wide = line.hands.compactMap { hand in line.moments[hand].first { isTooWide($0, hand) } }.first
        let isPrinted = line.printed.joined().joined().filter { $0 > 0 }.count > 2, own = solve(line), other = isPrinted ? line.printed : own
        let differs = line.hands.compactMap { hand -> (hand: Int, at: Int)? in
            zip(told[hand], other[hand]).enumerated().first { _, pair in zip(pair.0, pair.1).contains { $1 > 0 && $0 != $1 } }.map { (hand, $0.offset) }
        }.min { line.moments[$0.hand][$0.at].tick < line.moments[$1.hand][$1.at].tick }
        var loose = self.loose ? solve(line, isLoose: true) : nil
        if loose == told || loose == own && !isPrinted { loose = nil }
        // Where a finger is not printed the app's own stands in what is said, never on the page.
        func why(_ hand: Int, _ at: Int, _ way: Numbers) -> String {
            let full = zip(way[hand], own[hand]).map { zip($0, $1).map { $0 > 0 ? $0 : $1 } }
            return Self.reason(line.moments[hand], full, at: at, hand, sharps)
        }
        if let wide {
            let names = wide.keys.count > 1 ? "\(wide.name(wide.keys.min()!, sharps)) and \(wide.name(wide.keys.max()!, sharps))" : "This"
            return Answer(kind: .wide, other: differs == nil ? nil : other, loose: loose, isPrinted: isPrinted, title: "Too wide for your hand",
                          text: "\(names) at once. Three ways round it that keep every note: strike the lower note first and roll up to the top; let go of it and jump, with the right pedal down; or take one note with the other hand. Here the notes may come one after the other.")
        }
        guard let differs else {
            let hand = line.hands.first { hand in Self.needs(line.moments[hand], told[hand], hand).contains { $0.contains(line.stage) } } ?? line.hands[0]
            let at = Self.needs(line.moments[hand], told[hand], hand).firstIndex { $0.contains(line.stage) } ?? 0
            return Answer(kind: isPrinted ? .pianists : .same, other: nil, loose: loose, isPrinted: isPrinted, title: isPrinted ? "Pianists do it like that" : "The app finds the same fingers", text: why(hand, at, told))
        }
        let hand = line.hands.count > 1 ? differs.hand == 0 ? "Right hand: " : "Left hand: " : ""
        return Answer(kind: .other, other: other, loose: loose, isPrinted: isPrinted, title: isPrinted ? "Another way: the one in the printed score" : "Another way",
                      text: hand + why(differs.hand, differs.at, other) + " That does not make yours wrong: of two good pianists each often takes another finger.")
    }

    static let looseText = "Without stretching: the hand moves along instead of opening, thumb and fifth finger go on black keys, too, and octaves take 1 and 5. Some teachers want it so, others do not."

    private static func finger(_ number: Int) -> String { ["", "thumb", "second finger", "third finger", "fourth finger", "fifth finger"][min(5, max(0, number))] }
    static func name(_ key: Int, _ sharps: Int) -> String { name(Sheet.Pitch(key: key, sharps: sharps)) }
    static func name(_ own: Sheet.Pitch) -> String { ["C", "D", "E", "F", "G", "A", "B"][(own.step % 7 + 7) % 7] + ([-2: "♭♭", -1: "♭", 1: "♯", 2: "♯♯"][own.alter] ?? "") }

    /// Why the fingers lie so at one moment.
    static func reason(_ moments: [Moment], _ fingers: [[Int]], at: Int, _ hand: Int, _ sharps: Int) -> String {
        let all = needs(moments, fingers, hand), needs = all[at], moment = moments[at], now = fingers[at], name = moment.name(moment.keys[0], sharps)
        if needs.contains(.turn), at > 0, let turn = turn(moments[at - 1], fingers[at - 1], moment, now, hand) {
            let isBlack = moments[at...].dropFirst().prefix(3).contains { $0.keys.contains(where: Fingers.isBlack) }
            return turn == .under ? "The thumb goes under to \(name), after the \(finger(fingers[at - 1][0])), " + (isBlack ? "so that the long fingers lie on the black keys that follow." : "so that the hand has all its fingers for what follows.")
                : "The \(finger(now[0])) goes over the thumb to \(name), and the hand comes into its new place."
        }
        if needs.contains(.octaves) {
            return Set(now).isSuperset(of: [1, 5]) ? "1 and 5 take the widest notes." : now.contains(4) ? "1 and 4 take the octave, as is usual on a black key, if the hand is wide enough. Other teachers take 1 and 5 for all." : "The outer fingers take the widest notes."
        }
        if needs.contains(.held), let held = moments[..<at].reversed().lazy.flatMap({ before in zip(before.keys, before.ends).filter { $1 > moment.tick + 20 }.map { before.name($0.0, sharps) } }).first {
            return "\(held) stays down, so \(name) goes to a finger that is free: the \(finger(now[0]))."
        }
        if needs.contains(.chords) { return "The shape decides: \(now.map(String.init).joined(separator: " ")), a finger for each key." }
        if needs.contains(.same), at > 0 {
            return fingers[at - 1] == now ? "The same key again: the same finger will do." : "The same key again, with another finger each time: so it can go faster."
        }
        if needs.contains(.place) { return "The hand moves to a new place. The \(finger(now[0])) lands on \(name), so that what follows lies under the hand." }
        if needs.contains(.near) { return "The hand shifts by a key here: the \(finger(now[0])) takes \(name), and the next notes lie under the other fingers." }
        if let next = all[at...].firstIndex(where: { !$0.isDisjoint(with: [.turn, .place, .near]) }), next > at { return "The \(finger(now[0])) on \(name) leaves fingers for what comes: the hand can stay until \(moments[next].name(moments[next].keys[0], sharps))." }
        return "The \(finger(now[0])) on \(name): each finger has its own key, and the hand stays where it is."
    }

    /// A long run in groups that each lie in one place of the hand; nothing where it is short, or no run.
    func groups(_ line: Line, _ numbers: Numbers) -> [Range<Int>] {
        guard groups > 0, let hand = line.hands.first, line.hands.count == 1, line.moments[hand].count >= groups, line.density >= 2 else { return [] }
        let needs = Self.needs(line.moments[hand], numbers[hand], hand)
        var starts = [0]
        for at in needs.indices.dropFirst() where !needs[at].isDisjoint(with: [.turn, .place, .near]) && at - starts.last! > 1 && needs.count - at > 1 || at - starts.last! == 6 { starts.append(at) }
        return starts.count < 3 ? [] : zip(starts, starts.dropFirst() + [needs.count]).map { $0..<$1 }
    }

    /// A run played group by group, the music waiting for each note; a group with a wrong key comes again. Then all of it, joined.
    struct Walk: Equatable {
        let keys: [[Int]], groups: [Range<Int>]
        /// The group at hand; as many as there are for the whole, one more when it is over.
        private(set) var group = 0
        private(set) var at = 0
        private var left: Set<Int>
        private var isWrong = false
        /// On few keys: so many half steps above the page it lies there. Each group may be played in another octave; its first key says in which one.
        private let lift: Int?
        private var octave: Int?

        init(_ keys: [[Int]], _ groups: [Range<Int>], lift: Int? = nil) { (self.keys, self.groups, left, self.lift) = (keys, groups, Set(keys.first ?? []), lift) }

        var isOver: Bool { group > groups.count }
        var isJoined: Bool { group == groups.count }
        /// What is played now.
        var range: Range<Int> { groups.indices.contains(group) ? groups[group] : 0..<keys.count }

        mutating func press(_ key: Int) {
            guard !isOver else { return }
            if let lift, octave == nil { octave = left.filter { (key - $0) % 12 == 0 }.map { key - $0 }.min { abs($0 - lift) < abs($1 - lift) } }
            guard left.remove(key - (octave ?? lift ?? 0)) != nil else { return isWrong = true }
            guard left.isEmpty else { return }
            at += 1
            if at >= range.upperBound {
                if isJoined || !isWrong { group += 1 }
                (at, isWrong, octave) = (isOver ? 0 : range.lowerBound, false, nil)
            }
            left = Set(keys.indices.contains(at) ? keys[at] : [])
        }
    }

    // MARK: Telling the fingers

    /// The fingers of one hand, given on five neighbouring white keys, C D E F G in any octave: for each moment as many as it has keys.
    struct Telling: Equatable {
        let hand: Int, counts: [Int]
        private(set) var fingers: [[Int]] = []
        /// Of the moment at hand.
        private(set) var open: [Int] = []
        /// The moment that is corrected.
        var mends: Int?

        init(_ moments: [Moment], _ hand: Int) { (self.hand, counts) = (hand, moments.map(\.keys.count)) }

        var isDone: Bool { fingers.count == counts.count && mends == nil }
        /// Which moment is told next.
        var now: Int? { mends ?? (fingers.count < counts.count ? fingers.count : nil) }
        /// The right thumb and the left fifth finger lie on C.
        static func finger(_ key: Int, _ hand: Int) -> Int? { [0, 2, 4, 5, 7].firstIndex(of: key % 12).map { hand == 0 ? $0 + 1 : 5 - $0 } }

        /// True where it says something.
        @discardableResult mutating func press(_ key: Int) -> Bool { Self.finger(key, hand).map { tell($0) } ?? false }
        @discardableResult mutating func tell(_ finger: Int) -> Bool {
            guard let now, !open.contains(finger) else { return false }
            open.append(finger)
            guard open.count == counts[now] else { return true }
            // From the lowest key up: the left hand's fifth finger lies lowest.
            let own = open.sorted { hand == 0 ? $0 < $1 : $0 > $1 }
            if mends != nil { fingers[now] = own } else { fingers.append(own) }
            (open, mends) = ([], nil)
            return true
        }
        mutating func mend(_ moment: Int) { if fingers.indices.contains(moment) { (mends, open) = (moment, []) } }
        /// Once more from the beginning.
        mutating func clear() { (fingers, open, mends) = ([], [], nil) }
    }

    // MARK: Both ways at speed

    /// Two ways in turns, slowly and then faster; who came first comes second at the next tempo. The better one was clean more often. Where they are apart by less than
    /// it takes, both come once more, at the fastest tempo at which they differed.
    struct Trial: Equatable {
        struct Round: Equatable { let way: Int, tempo: Int; var isClean: Bool?, share = 0.0 }
        private(set) var rounds: [Round]
        let ahead: Int
        private var isLonger = false
        /// The player left out the beat: nothing is compared.
        private(set) var isSkipped = false

        /// `ways`: 1 where there is no other one.
        init(_ tempos: [Int], ways: Int = 2, ahead: Int = 2) {
            self.ahead = max(1, ahead)
            rounds = tempos.enumerated().flatMap { number, tempo in (ways < 2 ? [0] : number % 2 == 0 ? [0, 1] : [1, 0]).map { Round(way: $0, tempo: tempo) } }
        }

        var next: Round? { rounds.first { $0.isClean == nil } }
        var number: Int { rounds.firstIndex { $0.isClean == nil } ?? rounds.count }
        mutating func count(_ isClean: Bool, _ share: Double) {
            guard let index = rounds.firstIndex(where: { $0.isClean == nil }) else { return }
            (rounds[index].isClean, rounds[index].share) = (isClean, share)
            guard next == nil, !isLonger, lead != 0, abs(lead) < ahead, rounds.contains(where: { $0.way == 1 }) else { return }
            isLonger = true
            let tempos = Set(rounds.map(\.tempo)).sorted(), apart = tempos.last { tempo in Set(rounds.filter { $0.tempo == tempo }.map { $0.isClean! }).count > 1 } ?? tempos.last!
            rounds += [lead > 0 ? 1 : 0, lead > 0 ? 0 : 1].map { Round(way: $0, tempo: apart) }
        }

        /// The player sets the tempo: the next round and the one of the other way beside it have it, and those after them get slower or faster as much.
        mutating func set(_ tempo: Int) {
            guard let now = next else { return }
            let isPair = !isSkipped && rounds.contains { $0.way == 1 }, begins = number - (isPair ? number % 2 : 0), share = Double(tempo) / Double(now.tempo)
            for (index, old) in rounds.enumerated().dropFirst(begins) { rounds[index] = Round(way: old.way, tempo: index < begins + (isPair ? 2 : 1) ? tempo : max(Climb.slowest, Int((Double(old.tempo) * share).rounded()))) }
        }
        /// This way was played without a beat, and that was all of it.
        mutating func skip() {
            guard let way = next?.way else { return }
            rounds.removeAll { $0.isClean == nil && $0.way == way }
            isSkipped = true
        }

        /// So many clean ones more of the player's own way.
        private var lead: Int { rounds.reduce(0) { $0 + ($1.isClean == true ? $1.way == 0 ? 1 : -1 : 0) } }
        /// 0 for the player's own, 1 for the other one; nothing where there is no difference.
        var winner: Int? { isSkipped || next != nil || abs(lead) < ahead ? nil : lead > 0 ? 0 : 1 }
        /// The fastest tempo at which a way was clean.
        func clean(_ way: Int) -> Int? { rounds.filter { $0.way == way && $0.isClean == true }.map(\.tempo).max() }
    }
}

extension Sheet {
    /// What one hand strikes, moment by moment, without grace notes.
    func moments(staff: Int) -> [Fingering.Moment] {
        var out: [Int: [Int: (end: Int, voice: Int, name: String)]] = [:], open: [Int: Int] = [:], begun = 0
        for bar in bars.indices {
            let whole = ticks(of: bar)
            var all: [(tick: Int, end: Int, pitch: Pitch, voice: Int)] = []
            for (number, voice) in bars[bar].voices.enumerated() {
                let starts = Self.starts(voice.events, bar: whole)
                for (index, event) in voice.events.enumerated() where !event.isGrace && event.gap == nil {
                    for pitch in event.pitches where (pitch.isAcross ? 1 - voice.staff : voice.staff) == staff { all.append((begun + starts[index], begun + starts[index + 1], pitch, number)) }
                }
            }
            for note in all.sorted(by: { ($0.tick, $0.pitch.key) < ($1.tick, $1.pitch.key) }) {
                let key = note.pitch.key
                if let from = open.removeValue(forKey: key), let own = out[from]?[key], abs(own.end - note.tick) < 2 {
                    out[from]![key]!.end = note.end
                    if note.pitch.isTied { open[key] = from }
                    continue
                }
                let old = out[note.tick]?[key]
                out[note.tick, default: [:]][key] = (max(note.end, old?.end ?? 0), old?.voice ?? note.voice, old?.name ?? Fingering.name(note.pitch))
                if note.pitch.isTied { open[key] = note.tick }
            }
            begun += whole
        }
        return out.sorted { $0.key < $1.key }.map { tick, own in
            let keys = own.keys.sorted()
            return Fingering.Moment(tick: tick, keys: keys, ends: keys.map { own[$0]!.end }, voices: keys.map { own[$0]!.voice }, names: own.mapValues(\.name))
        }
    }

    /// The same with nothing in the other hand.
    func alone(_ staff: Int) -> Sheet {
        var out = self
        for bar in bars.indices {
            let rest = Voice(staff: 1 - staff, events: [Event(length: Length(type: 0))]), own = bars[bar].voices.filter { $0.staff == staff }
            out.bars[bar].voices = staff == 0 ? own + [rest] : [rest] + own
            out.bars[bar].signs = bars[bar].signs?.filter { $0.name.hasPrefix("pedal ") == false }
        }
        return out
    }
}

extension Fingering.Line {
    /// Fingers can be told for it: nobody strikes more than five keys with one hand, and no note lies on the other hand's staff.
    var isFit: Bool {
        !hands.isEmpty && moments.joined().allSatisfy { $0.keys.count < 6 } && !sheet.bars.contains { $0.voices.contains { $0.events.contains { $0.pitches.contains(where: \.isAcross) } } }
    }
    var count: Int { moments.reduce(0) { $0 + $1.count } }
    var key: MusicKey { sheet.key(at: 0) }
}
