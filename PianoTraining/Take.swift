import Foundation

/// What is said of one take of a piece, played freely: the end, the stops and what came after them, the notes, the tempo, in this order. Bars are counted from 0.
struct Outcome: Codable, Equatable {
    /// How it went on after a slip: with the next note, farther on, or with something that was played before.
    enum Way: String, Codable { case on, ahead, back }
    /// `bar`: what should have come next; `to`: what came. `seconds`: how long it stood still, 0 for less than a second.
    struct Slip: Codable, Equatable { var bar: Int, seconds = 0.0, way = Way.on, to: Int }

    var isReached = false
    /// Where it began, and where it ended.
    var first = 0, last = 0
    var slips: [Slip] = []
    /// Of the notes in the bars that were played, the part that came.
    var share = 0.0
    /// Quarter notes a minute, and how much faster the last third was than the first: 1 for the same; nothing where the page changes the tempo, or too little was played to tell.
    var tempo = 0.0, drift: Double?
    var seconds = 0.0

    var wentBack: Bool { slips.contains { $0.way == .back } }
    var stops: [Slip] { slips.filter { $0.seconds > 0 } }

    /// The bars around the slips, to be practised: three at the most, those that are near each other together.
    func hard(of count: Int) -> [Range<Int>] {
        slips.map { max(0, min($0.bar, $0.way == .back ? $0.bar : $0.to) - 1)..<min(count, $0.bar + 2) }.filter { !$0.isEmpty }.sorted { $0.lowerBound < $1.lowerBound }.reduce(into: [Range<Int>]()) { all, own in
            if let last = all.last, last.upperBound >= own.lowerBound, max(last.upperBound, own.upperBound) - last.lowerBound <= 8 { all[all.count - 1] = last.lowerBound..<max(last.upperBound, own.upperBound) } else { all.append(own) }
        }.prefix(3).map(\.self)
    }
}

/// A sheet to be followed: its chords in quarter notes, and what may happen between them without being a slip.
struct Terrain {
    struct Chord {
        var at = 0.0, low: UInt64 = 0, high: UInt64 = 0, count: Float = 0
        /// The keys around a note with a trill or a turn.
        var around: (low: UInt64, high: UInt64) = (0, 0)
        mutating func add(_ key: Int) {
            if key < 64 { low |= 1 << UInt64(max(0, key)) } else { high |= 1 << UInt64(min(63, key - 64)) }
            count = Float(low.nonzeroBitCount + high.nonzeroBitCount)
        }
        func same(_ low: UInt64, _ high: UInt64) -> Int { (self.low & low).nonzeroBitCount + (self.high & high).nonzeroBitCount }
    }

    let sheet: Sheet, notes: [Sheet.Sounding], chords: [Chord]
    /// The first note of each chord, and the end of the last one.
    let firsts: [Int]
    /// Where each bar begins, and the end of the last one.
    let bars: [Double]
    /// The chords after which time may pass: a fermata, a rest, the end of a section.
    private(set) var loose: Set<Int> = []
    /// After its first beat the page asks for another tempo: a later one that is faster or slower may be as written.
    let changesTempo: Bool
    /// Jumps that the page asks for: from the chord before a repeat sign to where it leads.
    private(set) var links: [(from: Int, to: Int)] = []
    /// The first and the last chord of what is to be played, and the one at which it ends after a da capo.
    let start: Int, goal: Int, fine: Int?

    /// `part`: the bars that are to be played; `sections`: the first bars of the sections; `jumps`: from the end of a bar to the beginning of another one; `fine`: the last bar after a da capo.
    init(_ sheet: Sheet, of part: Range<Int>? = nil, sections: some Sequence<Int> = [], jumps: [Jump] = [], fine: Int? = nil) {
        self.sheet = sheet
        notes = sheet.sounding(tempo: 60, .plain).sorted { ($0.on, $0.key) < ($1.on, $1.key) }
        bars = sheet.begins.map { Double($0) / 480 }
        var chords: [Chord] = [], firsts: [Int] = []
        for (index, note) in notes.enumerated() {
            if chords.isEmpty || note.on - chords[chords.count - 1].at > 0.01 { chords.append(Chord(at: note.on)); firsts.append(index) }
            chords[chords.count - 1].add(note.key)
        }
        /// The last chord that begins at a place or before it.
        func chord(_ at: Double) -> Int? {
            let next = chords.partitioningPlace { $0.at > at + 0.01 }
            return next > 0 ? next - 1 : nil
        }
        // What sounds is written longer than a staccato note lasts: rests are looked for on the page.
        var ends: [(from: Double, to: Double)] = []
        for (number, bar) in sheet.bars.enumerated() {
            let whole = sheet.ticks(of: number)
            for voice in bar.voices {
                let starts = Sheet.starts(voice.events, bar: whole)
                for (index, event) in voice.events.enumerated() where event.gap == nil {
                    let from = bars[number] + Double(starts[index]) / 480, to = bars[number] + Double(starts[index + 1]) / 480
                    if !event.pitches.isEmpty { ends.append((from, to)) }
                    if !event.marks.isDisjoint(with: ["fermata", "caesura"]), let first = chord(from) { for own in first..<chords.count where own == first || chords[own].at < to - 0.01 { loose.insert(own) } }
                    if !event.marks.isDisjoint(with: ["trill-mark", "wavy-line", "turn", "inverted-turn", "delayed-turn", "delayed-inverted-turn", "mordent", "inverted-mordent", "schleifer"]), let own = chord(from) {
                        for pitch in event.pitches { for key in pitch.key - 2...pitch.key + 2 {
                            var both = Chord()
                            both.add(key)
                            (chords[own].around.low, chords[own].around.high) = (chords[own].around.low | both.low, chords[own].around.high | both.high)
                        } }
                    }
                }
            }
        }
        ends.sort { $0.from < $1.from }
        var reach = 0.0, next = 0
        for own in chords.indices.dropLast() {
            while next < ends.count, ends[next].from <= chords[own].at + 0.01 { reach = max(reach, ends[next].to); next += 1 }
            if reach < chords[own + 1].at - 0.2 { loose.insert(own) }
        }
        let bars = bars, part = part ?? 0..<sheet.bars.count
        for bar in sections where bar > 0 && bar < sheet.bars.count { if let own = chord(bars[bar] - 0.02) { loose.insert(own) } }
        for jump in jumps where jump.from < sheet.bars.count && jump.to < sheet.bars.count {
            guard let from = chord(bars[jump.from + 1] - 0.02) else { continue }
            // What is repeated of the bars that are played begins with them.
            let to = chords.partitioningPlace { $0.at >= bars[part.contains(jump.from) ? max(jump.to, part.lowerBound) : jump.to] - 0.01 }
            if to < chords.count { links.append((from, to)); loose.insert(from) }
        }
        (self.chords, self.firsts) = (chords, firsts + [notes.count])
        start = max(0, min(chords.count - 1, chords.partitioningPlace { $0.at >= bars[part.lowerBound] - 0.01 }))
        goal = max(start, part.upperBound < sheet.bars.count ? chord(bars[part.upperBound] - 0.02) ?? 0 : chords.count - 1)
        // At the first beat it is the tempo of the whole.
        changesTempo = part.contains { bar in sheet.bars[bar].signs?.contains { (bar > part.lowerBound || $0.tick > 0) && ($0.speed != nil || $0.name == "tempo" || Sheet.Sign.changesTempo($0.text ?? "")) } == true }
        self.fine = fine.flatMap { $0 + 1 < sheet.bars.count ? chord(bars[$0 + 1] - 0.02) : nil }
    }

    /// A repeat sign and the like: after the bar `from` comes the bar `to`.
    struct Jump: Codable, Equatable { let from: Int, to: Int }

    func bar(_ chord: Int) -> Int { max(0, min(bars.count - 2, bars.partitioningPlace { $0 > chords[chord].at + 0.01 } - 1)) }
}

private extension Array {
    /// The first place from which on it holds.
    func partitioningPlace(_ holds: (Element) -> Bool) -> Int {
        var (low, high) = (0, count)
        while low < high { let middle = (low + high) / 2; if holds(self[middle]) { high = middle } else { low = middle + 1 } }
        return low
    }
}

/// The way of a player through a sheet, chord by chord as it is heard: the next one, one that is wrong or too many, some that are left out, or a
/// jump elsewhere, each at its price; the cheapest way as a whole holds (after Nakamura, arXiv 1404.2313). It follows while the playing goes on.
struct Route {
    struct Heard { var time: Double, low: UInt64 = 0, high: UInt64 = 0, count: Float = 0, strokes: Range<Int> }

    private let ground: Terrain
    private(set) var heard: [Heard] = []
    /// Points for being at each chord, the first place before all of them; the same before the last one that was heard. It begins at the place before the first chord that is to be played.
    private var row: [Float], before: [Float]
    /// How each place was reached by what was heard, and from where a jump came.
    private var ways: [[UInt8]] = [], tops: [Int] = []
    private var sources: [Int: [Int]] = [:]
    /// A jump costs as much as six chords left out: it is found after two or three chords.
    private static let jump: Float = 3, far: Float = 0.5, gap: Float = 0.5
    private static let leap: UInt8 = 255, link: UInt8 = 200

    init(_ ground: Terrain) {
        self.ground = ground
        row = Array(repeating: -.infinity, count: ground.chords.count + 1)
        row[ground.start] = 0
        before = row
        for (number, link) in ground.links.enumerated().prefix(50) { sources[link.to + 1, default: []].append(number) }
    }

    /// The chord that was reached; none before the first one.
    var place: Int? { let top = Self.top(row); return top == ground.start ? nil : top - 1 }

    mutating func hear(_ key: Int, at time: Double) {
        let number = heard.last?.strokes.upperBound ?? 0
        var own = Terrain.Chord()
        own.add(key)
        if let last = heard.last, time - last.time < 0.045, last.low & own.low == 0, last.high & own.high == 0 {
            // One more key of the same chord.
            ways.removeLast(); tops.removeLast()
            (heard[heard.count - 1].low, heard[heard.count - 1].high, heard[heard.count - 1].count) = (last.low | own.low, last.high | own.high, last.count + 1)
            heard[heard.count - 1].strokes = last.strokes.lowerBound..<number + 1
        } else {
            before = row
            heard.append(Heard(time: time, low: own.low, high: own.high, count: 1, strokes: number..<number + 1))
        }
        step()
    }

    private static func top(_ row: [Float]) -> Int {
        row.withUnsafeBufferPointer { row in
            var best = 0
            for i in 1..<row.count where row[i] > row[best] { best = i }
            return best
        }
    }

    private mutating func step() {
        let own = heard[heard.count - 1], count = ground.chords.count, top = Self.top(before), height = before[top] - Self.jump
        var way = [UInt8](repeating: 0, count: count + 1)
        row[0] = before[0] - Self.gap
        ground.chords.withUnsafeBufferPointer { chords in before.withUnsafeBufferPointer { before in row.withUnsafeMutableBufferPointer { row in way.withUnsafeMutableBufferPointer { way in
            var skip = -Float.infinity, far: UInt8 = 2
            for i in 1..<count + 1 {
                let chord = chords[i - 1], same = chord.same(own.low, own.high), fits = same > 0 ? 4 * Float(same) / (chord.count + own.count) - 1 : -1
                if i > 1 { if before[i - 2] >= skip { (skip, far) = (before[i - 2] - Self.gap, 2) } else { (skip, far) = (skip - Self.gap, min(far + 1, Self.link - 1)) } }
                var best = before[i - 1] + fits, code: UInt8 = 1
                if same > 0, skip + fits > best { (best, code) = (skip + fits, far) }
                let isThere = same > 0 || (chord.around.low & own.low) | (chord.around.high & own.high) != 0, stay = before[i] - (isThere ? 0 : Self.gap)
                if stay > best { (best, code) = (stay, 0) }
                if same > 0 {
                    let leap = height - Self.far * min(1, Float(abs(i - top)) / 256) + fits
                    if leap > best { (best, code) = (leap, Self.leap) }
                }
                (row[i], way[i]) = (best, code)
            }
        } } } }
        for (to, numbers) in sources {
            let chord = ground.chords[to - 1], same = chord.same(own.low, own.high)
            guard same > 0 else { continue }
            for number in numbers {
                let points = before[ground.links[number].from + 1] + 4 * Float(same) / (chord.count + own.count) - 1
                if points > row[to] { (row[to], way[to]) = (points, Self.link + UInt8(number)) }
            }
        }
        ways.append(way)
        tops.append(top)
    }

    enum Step { case stay, on(Int), jump, written }

    /// For each chord that was heard the chord of the sheet, -1 before the first one, and how it was reached.
    var steps: [(chord: Int, step: Step)] {
        var out: [(chord: Int, step: Step)] = [], place = Self.top(row)
        for index in heard.indices.reversed() {
            let way = ways[index][place]
            switch way {
            case 0: out.append((place - 1, .stay))
            case Self.leap: out.append((place - 1, .jump)); place = tops[index]
            case Self.link..<Self.leap: out.append((place - 1, .written)); place = ground.links[Int(way - Self.link)].from + 1
            default: out.append((place - 1, .on(Int(way)))); place -= Int(way)
            }
        }
        return out.reversed()
    }
}

/// A take as it was heard: its runs through the sheet one after the other, when each chord was played, and what there is to say of it.
struct Judge {
    /// Chords of the sheet that followed each other, and how the run came after the one before it: by the page's own will (nothing), or elsewhere.
    struct Run { var chords: ClosedRange<Int>, heard: ClosedRange<Int>, way: Outcome.Way?, isFirst = false }

    let runs: [Run]
    /// When which chord was played, one after the other.
    let moments: [(chord: Int, time: Double, run: Int)]
    let verdict: Outcome
    private let ground: Terrain

    /// `strokes` by their beginning, in seconds.
    init(_ strokes: [Stroke], on ground: Terrain, _ limits: Performing = Performing()) {
        self.ground = ground
        (runs, moments, verdict) = Self.judge(strokes, ground, limits)
    }

    private static func judge(_ strokes: [Stroke], _ ground: Terrain, _ limits: Performing) -> (runs: [Run], moments: [(chord: Int, time: Double, run: Int)], verdict: Outcome) {
        var verdict = Outcome(), runs: [Run] = [], moments: [(chord: Int, time: Double, run: Int)] = []
        guard let begin = strokes.first?.on, !ground.chords.isEmpty else { return (runs, moments, verdict) }
        verdict.seconds = (strokes.map(\.off).max() ?? begin) - begin
        var route = Route(ground)
        for stroke in strokes { route.hear(stroke.key, at: stroke.on) }
        let heard = route.heard
        for (index, own) in route.steps.enumerated() where own.chord >= 0 {
            switch own.step {
            case .stay: if !runs.isEmpty { runs[runs.count - 1].heard = runs[runs.count - 1].heard.lowerBound...index }
            case .on(let far) where !runs.isEmpty && far <= limits.again:
                runs[runs.count - 1].chords = runs[runs.count - 1].chords.lowerBound...own.chord
                runs[runs.count - 1].heard = runs[runs.count - 1].heard.lowerBound...index
            case .on, .jump:
                let last = runs.last?.chords.upperBound
                let way: Outcome.Way? = last.map { own.chord > $0 + limits.again ? .ahead : own.chord + limits.again <= $0 + 1 ? .back : .on }
                runs.append(Run(chords: own.chord...own.chord, heard: index...index, way: way, isFirst: last == nil))
            case .written: runs.append(Run(chords: own.chord...own.chord, heard: index...index, way: nil))
            }
        }
        guard !runs.isEmpty else { return (runs, moments, verdict) }

        // Each run by itself, note by note.
        var done = Set<Int>(), seen = Set<Int>()
        for (number, run) in runs.enumerated() {
            let own = heard[run.heard.lowerBound].strokes.lowerBound..<heard[run.heard.upperBound].strokes.upperBound, notes = ground.firsts[run.chords.lowerBound]..<ground.firsts[run.chords.upperBound + 1]
            seen.formUnion(run.chords)
            if let laid = Laid(Array(strokes[own]), on: Array(ground.notes[notes])) {
                done.formUnion(laid.pairs.map { $0.note + notes.lowerBound })
                moments += laid.places.map { place in (ground.chord(at: place.at), place.time, number) }
            } else {
                // Too few for that: the first stroke of each note.
                var used = Set<Int>()
                for chord in run.chords {
                    var time: Double?
                    for note in ground.firsts[chord]..<ground.firsts[chord + 1] {
                        guard let stroke = own.first(where: { strokes[$0].key == ground.notes[note].key && !used.contains($0) }) else { continue }
                        used.insert(stroke); done.insert(note)
                        time = min(time ?? .infinity, strokes[stroke].on)
                    }
                    if let time { moments.append((chord, max(time, moments.last.flatMap { $0.run == number ? $0.time : nil } ?? time), number)) }
                }
            }
        }
        let due = seen.reduce(0) { $0 + ground.firsts[$1 + 1] - ground.firsts[$1] }
        verdict.share = due == 0 ? 0 : Double(seen.reduce(0) { $0 + (ground.firsts[$1]..<ground.firsts[$1 + 1]).count(where: done.contains) }) / Double(due)
        let last = runs[runs.count - 1].chords.upperBound
        // After a da capo the end is at its own place.
        let whole = runs.firstIndex { $0.chords.upperBound >= ground.goal - 1 }
        if let whole { verdict.isReached = ground.fine.map { whole == runs.count - 1 || last >= $0 - 1 } ?? true }
        (verdict.first, verdict.last) = (ground.bar(runs[0].chords.lowerBound), verdict.isReached ? ground.bar(ground.goal) : ground.bar(last))
        guard moments.count > 1 else { return (runs, moments, verdict) }

        // Seconds for a quarter note, as they are around each step.
        let steps = zip(moments, moments.dropFirst()).map { a, b -> (rate: Double, long: Double)? in
            let long = ground.chords[b.chord].at - ground.chords[a.chord].at
            return a.run == b.run && long > 0.01 ? ((b.time - a.time) / long, long) : nil
        }
        func middle(_ all: some Sequence<(rate: Double, long: Double)?>) -> Double? {
            let own = all.compactMap { $0 }.sorted { $0.rate < $1.rate }, half = own.reduce(0) { $0 + $1.long } / 2
            var sum = 0.0
            return own.first { sum += $0.long; return sum >= half }?.rate
        }
        guard let usual = middle(steps) else { return (runs, moments, verdict) }
        verdict.tempo = usual > 0 ? 60 / usual : 0
        let third = steps.count / 3
        if third >= 4, !ground.changesTempo, let early = middle(steps[..<third]), let late = middle(steps[(steps.count - third)...]), late > 0 { verdict.drift = early / late }

        for index in steps.indices {
            let (a, b) = (moments[index], moments[index + 1]), isSame = a.run == b.run, way = isSame ? .on : runs[b.run].way
            var around = Array(steps[max(0, index - 16)..<index]) + Array(steps[index + 1..<min(steps.count, index + 17)])
            if around.compactMap({ $0 }).count < 6 { around = [(usual, 1)] }
            // What the page gives for the step: to the next chord, wherever the playing went.
            let next = isSame ? b.chord : min(ground.chords.count - 1, a.chord + 1), long = max(0.05, ground.chords[next].at - ground.chords[a.chord].at) * (middle(around) ?? usual)
            let isLoose = (a.chord..<max(a.chord + 1, isSame ? b.chord : 0)).contains(where: ground.loose.contains), wait = b.time - a.time, lost = wait - long
            let isStop = lost >= (isLoose ? limits.pause : limits.stop) && wait > 2 * long
            guard isStop || way == .back || way == .ahead else { continue }
            let slip = Outcome.Slip(bar: ground.bar(next), seconds: isStop || lost >= 1 ? lost : 0, way: way ?? .on, to: ground.bar(b.chord))
            // Stood still, tried a note, and then went elsewhere: that is one.
            if let before = verdict.slips.last, before.way == .on, slip.way != .on, before.to == slip.bar, index > 0, moments[index].time - moments[index - 1].time >= before.seconds { verdict.slips.removeLast() }
            verdict.slips.append(slip)
        }
        return (runs, moments, verdict)
    }

    /// When a bar, or the first one after it that has a note, was begun, after so many seconds.
    func time(of bar: Int, after: Double = -.infinity) -> Double? {
        moments.first { $0.time >= after && ground.bar($0.chord) >= bar }?.time
    }

    /// Something happened at a time, in a bar: whether the next bar came within so many bars' time, and nothing was played again until then.
    func goesOn(after time: Double, in bar: Int, _ limits: Performing) -> Bool {
        let next = bar + 1, quarter = verdict.tempo > 0 ? 60 / verdict.tempo : 1
        guard next < ground.bars.count - 1, ground.chords[ground.goal].at >= ground.bars[next] else { return verdict.isReached }
        let long = (ground.bars[next] - ground.bars[bar] + Double(limits.within - 1) * (ground.bars[next + 1] - ground.bars[next])) * quarter
        guard let came = self.time(of: next, after: time), came - time <= long + limits.stop else { return false }
        return !zip(moments, moments.dropFirst()).contains { $1.time > time && $1.time <= came && $0.run != $1.run && runs[$1.run].way == .back }
    }

    /// A place was named, and the first key came after so many seconds: what was wrong with it, or nothing. `end`: so many bars are played of the piece.
    func start(in bar: Int, after seconds: Double, to end: Int, _ limits: Performing) -> String? {
        func name(_ bar: Int) -> String { ground.sheet.name(bar..<bar + 1) }
        guard !moments.isEmpty else { return "no bar of it was heard" }
        if abs(verdict.first - bar) > 1 { return "begun in \(name(verdict.first))" }
        if seconds > limits.begin { return "begun after \(Int(seconds.rounded())) seconds" }
        if let slip = verdict.slips.first(where: { $0.bar < bar + limits.bars }) { return slip.way == .back ? "back to \(name(slip.to))" : "a stop in \(name(slip.bar))" }
        return verdict.last + 1 < min(end, bar + limits.bars) ? "only to \(name(verdict.last))" : nil
    }
}

private extension Terrain {
    func chord(at place: Double) -> Int { max(0, chords.partitioningPlace { $0.at > place + 0.01 } - 1) }
}

extension Sheet {
    /// "To the end. One stop in bar 23, 3 seconds, then on."
    func line(_ verdict: Outcome) -> String {
        func bar(_ index: Int) -> String { let own = number(min(index, bars.count - 1)); return own == 0 ? "the upbeat" : "bar \(own)" }
        func seconds(_ slip: Outcome.Slip) -> String { counted(max(1, Int(slip.seconds.rounded())), "second") }
        let end = verdict.isReached ? "To the end" + (verdict.last < bars.count - 1 ? " of \(bar(verdict.last))" : "") : "To \(bar(verdict.last))", slips = verdict.slips
        guard !slips.isEmpty else { return end + (verdict.isReached ? ", without a stop." : ".") }
        func then(_ slip: Outcome.Slip) -> String {
            switch slip.way {
            case .on: "then on"
            case .ahead: "then on from \(bar(slip.to))"
            case .back: slip.to == slip.bar ? "then \(bar(slip.bar)) again" : "then back to \(bar(slip.to))"
            }
        }
        if slips.count == 1, let own = slips.first {
            if own.seconds > 0 { return "\(end). One stop in \(bar(own.bar)), \(seconds(own)), \(then(own))." }
            return "\(end). In \(bar(own.bar)) " + (own.way == .back ? own.to == own.bar ? "some notes again." : "back to \(bar(own.to))." : "on from \(bar(own.to)).")
        }
        let stops = verdict.stops, back = slips.filter { $0.way == .back }, ahead = slips.filter { $0.way == .ahead }
        func list(_ slips: [Outcome.Slip], _ place: (Outcome.Slip) -> Int) -> String {
            let all = slips.map { number(min(place($0), bars.count - 1)) }.reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }, shown = all.prefix(5).map(String.init)
            return "bar\(all.count == 1 ? "" : "s") " + (all.count > 5 ? shown.joined(separator: ", ") + " and more" : shown.count == 1 ? shown[0] : shown.dropLast().joined(separator: ", ") + " and " + shown.last!)
        }
        var parts = [end]
        if let longest = stops.max(by: { $0.seconds < $1.seconds }) { parts.append(stops.count == 1 ? "One stop in \(bar(longest.bar)), \(seconds(longest))" : "\(stops.count) stops, in \(list(stops, \.bar)), the longest \(seconds(longest))") }
        if !back.isEmpty { parts.append("Played again from \(list(back, \.to))") }
        if !ahead.isEmpty { parts.append("Bars left out after \(list(ahead) { max(0, $0.bar - 1) })") }
        if back.isEmpty, ahead.isEmpty { parts.append("Then on each time") }
        return parts.joined(separator: ". ") + "."
    }

    /// The notes and the tempo, which count least.
    func more(_ verdict: Outcome, _ limits: Performing) -> String {
        let held = Double(limits.held) / 100
        return (["\(Int((100 * verdict.share).rounded())) of 100 notes."] + [verdict.drift.map { drift in
            let way = drift > 1 ? "faster" : "slower", much = max(drift, 1 / drift)
            return much > 1 + held ? "It got \(way)." : much > 1.05 ? "It got a little \(way)." : "The tempo held."
        }].compactMap(\.self)).joined(separator: " ")
    }
}

extension Outcome {
    /// It went back to the very beginning.
    var beganAgain: Bool { slips.contains { $0.way == .back && $0.to <= first + 1 } }
}

extension Performing.Step {
    /// What a step wants of one take, or of all pieces of a programme. Going on and Starting anywhere have more to say of it (Performer.swift).
    func isRight(_ all: [Outcome]) -> Bool {
        !all.isEmpty && all.allSatisfy { own in
            switch self {
            case .take, .cold, .recital: own.isReached && !own.wentBack
            case .heart, .listeners: own.isReached
            case .row: own.isReached && !own.beganAgain
            case .on, .start: !own.wentBack
            }
        }
    }
}
