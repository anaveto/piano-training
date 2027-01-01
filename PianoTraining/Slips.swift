import Foundation

/// A passage as it sounds, and the same with a mistake in it as players make them. Each made mistake can be heard, and none is another right way of
/// playing the page.
struct Slips {
    /// A key as it is struck, for a note of the page; times in seconds.
    struct Stroke: Equatable { var key: Int; let note: Int, staff: Int, tick: Int; var on: Double, off: Double, velocity: Int }

    /// `places`: where it may be pointed out, none for one of the whole passage; `note`: the one that gets the ring. `plain`: how much it changes what is
    /// heard, in decibels, or as much as that.
    struct Mistake { let kind: Finding.Kind, places: [OwnVerdict.Place], note: Int?, tick: Int, staff: Int, plain: Double, words: String }

    let piece: Piece
    /// The hand that plays; nothing for both.
    let hand: Int?
    /// Seconds of a tick.
    let tick: Double
    private(set) var right: [Stroke] = []
    /// From where to where the pedal is down.
    private var pedals: [(from: Int, to: Int)] = []
    /// The moments at which something is struck.
    private let moments: [Int]

    /// Nothing where the music has signs whose playing is a matter of taste, or where the page itself asks for a halt or another tempo: that would be no mistake.
    init?(_ piece: Piece, hand: Int?, tempo: Int) {
        let own = piece.notes.indices.filter { piece.notes[$0].key > 0 && piece.notes[$0].end > piece.notes[$0].start && (hand == nil || piece.notes[$0].staff == hand) }
        let shortest = own.map { piece.notes[$0].end - piece.notes[$0].start }.min() ?? 0, times = Set(own.map { piece.notes[$0].start }).sorted()
        guard times.count >= 5, own.count <= 120, shortest >= 60, piece.swings.isEmpty, !piece.notes.contains(where: { [.grace, .ornament, .rolled].contains($0.touch) || $0.marks.contains(.fermata) }),
              !piece.lines.contains(where: { $0.words.contains { $0.parts.contains { Sheet.Sign.changesTempo($0.text) } } }),
              !piece.lines.contains(where: { $0.glyphs.contains { Self.accents.contains($0.code) } }) else { return nil }
        // Fast notes are heard one by one.
        (self.piece, self.hand, moments, tick) = (piece, hand, times, max(60 / Double(tempo) / Double(Piece.quarter), 0.14 / Double(shortest)))
        for sign in piece.signs where [.down, .up].contains(sign.kind) {
            if let last = pedals.last, last.to == .max { pedals[pedals.count - 1].to = sign.start }
            if sign.kind == .down { pedals.append((sign.start, .max)) }
        }
        pedals = pedals.map { ($0.from, min($0.to, piece.ticks)) }
        right = played(own)
    }
    private static let accents = 0xE4A0...0xE4AF

    /// A little uneven, as a hand is; the tune above the rest, and as loud as the page says.
    private func played(_ own: [Int]) -> [Stroke] {
        let hasTune = hasTuneAbove, asked = Expression.asked(piece.signs, ticks: piece.ticks), hands = Dictionary(grouping: own) { [piece.notes[$0].staff, piece.notes[$0].start] }
        return hands.values.flatMap { chord -> [Stroke] in
            let off = Double.random(in: -0.006...0.006), top = chord.map { piece.notes[$0].key }.max()!
            return chord.map { index in
                let note = piece.notes[index], isTune = note.key == top && (note.staff == 0 || hand != nil), isEven = hand == nil && !hasTune, isFirst = part(note.start).isFirst
                let loud = (asked(note.staff, note.start) ?? 58) + (isEven ? 0 : isTune ? 8 : note.staff == 0 ? -5 : -9) + (isFirst ? 3 : 0) + Double.random(in: -2...2)
                let from = Double(note.start) * tick, length = Double(note.end - note.start) * tick
                var end = from + (note.touch == .staccato ? 0.5 * length : note.touch == .legato ? length + 0.01 : 0.95 * length)
                if let pedal = pedals.first(where: { Double($0.from) * tick <= end && end < Double($0.to) * tick }) { end = Double(pedal.to) * tick }
                return Stroke(key: note.key, note: index, staff: note.staff, tick: note.start, on: max(0, from + off), off: max(from + 0.08, end), velocity: min(110, max(24, Int(loud))))
            }
        }.sorted { ($0.tick, $0.key) < ($1.tick, $1.key) }
    }

    private func part(_ tick: Int) -> (beat: Int, bar: Int, isFirst: Bool) {
        let own = piece.part(of: tick)
        return (own.beat, own.bar, (tick - piece.upbeat) % piece.bar == 0)
    }

    // MARK: Mistakes

    private typealias Made = (mistake: Mistake, strokes: [Stroke], weight: Double)

    /// One more mistake in what is played, as plain as it is asked for or nearly so; never beside another one. `isInner`: those that hide in chords and in the key.
    func made(_ kind: Finding.Kind, in strokes: [Stroke], plain: ClosedRange<Double>, isInner: Bool = false, besides: [Mistake] = []) -> (mistake: Mistake, strokes: [Stroke])? {
        // What the whole passage has cannot be there twice, and nothing can be compared beside it.
        guard !besides.contains(where: { $0.kind == kind && !kind.hasPlace || [$0.kind, kind].contains(.covered) && [$0.kind, kind].contains(.loud) || $0.kind == .tempo && kind == .pedal }) else { return nil }
        let far = 2 * piece.pulse, all = made(kind, strokes, isInner).filter { own in own.mistake.plain >= 1 && !besides.contains { $0.kind.hasPlace && kind.hasPlace && abs($0.tick - own.mistake.tick) < far } }
        let near = all.filter { plain.contains($0.mistake.plain) }
        let some = near.isEmpty ? Array(all.sorted { off($0.mistake.plain, plain) < off($1.mistake.plain, plain) }.prefix(3)) : near
        guard !some.isEmpty else { return nil }
        var at = Double.random(in: 0..<some.reduce(0) { $0 + $1.weight })
        let one = some.first { at -= $0.weight; return at < 0 } ?? some[0]
        return (one.mistake, one.strokes)
    }

    private func off(_ plain: Double, _ range: ClosedRange<Double>) -> Double { max(range.lowerBound - plain, plain - range.upperBound, 0) }

    private func made(_ kind: Finding.Kind, _ strokes: [Stroke], _ isInner: Bool) -> [Made] {
        switch kind {
        case .missed: strokes.indices.compactMap { missed($0, strokes, isInner) }
        case .wrong: strokes.indices.flatMap { wrong($0, strokes, isInner) }
        case .extra: strokes.indices.flatMap { extra($0, strokes, isInner) }
        case .length: (0...1).flatMap { length(of: $0, strokes) }
        case .stop: stops(strokes)
        case .loud: strokes.indices.flatMap { loud($0, strokes) }
        case .covered: covered(strokes)
        case .pedal: pedal(strokes)
        case .tempo: [0.35, 0.25, 0.18, 0.12, 0.08].map { faster(strokes, $0) }
        }
    }

    private func place(_ stroke: Stroke) -> OwnVerdict.Place { .init(note: stroke.note, tick: stroke.tick, staff: stroke.staff) }
    private func mistake(_ kind: Finding.Kind, _ stroke: Stroke, _ plain: Double, _ words: String) -> Mistake {
        .init(kind: kind, places: [kind == .extra ? .init(note: nil, tick: stroke.tick, staff: stroke.staff) : place(stroke)], note: stroke.note, tick: stroke.tick, staff: stroke.staff, plain: plain, words: words)
    }
    func name(_ key: Int) -> String {
        let (note, isSign) = piece.key.written(key)
        return ["C", "D", "E", "F", "G", "A", "B"][note.step % 7] + (note.alter > 0 ? "♯" : note.alter < 0 ? "♭" : isSign ? "♮" : "")
    }

    /// What sounds just after a key was struck.
    private func sounding(_ strokes: [Stroke], at time: Double) -> [Stroke] { strokes.filter { $0.on <= time && $0.off > time } }

    /// A key of the scale: it fits, and is harder to notice.
    private func fits(_ key: Int) -> Bool { !piece.key.written(key).sign }

    private func missed(_ index: Int, _ strokes: [Stroke], _ isInner: Bool) -> Made? {
        let own = strokes[index], now = sounding(strokes, at: own.on + 0.02), rest = now.filter { $0 != own }
        // The other hand has it; or the same key was there just before, and it would sound like a tied note.
        guard own.tick != moments.first, rest.allSatisfy({ $0.key != own.key }), !strokes.contains(where: { $0.key == own.key && $0.tick < own.tick && $0.off >= own.on - 0.08 }) else { return nil }
        // After the last note nobody misses one.
        guard own.tick != moments.last || rest.contains(where: { $0.tick == own.tick }) else { return nil }
        var all = strokes
        all.remove(at: index)
        let chord = strokes.filter { $0.tick == own.tick && $0.staff == own.staff }.map(\.key)
        return (mistake(.missed, own, rest.isEmpty ? 40 : change(now, rest), "\(name(own.key)) was missing"), all, isInner && chord.count > 1 && own.key != chord.max() ? 4 : 1)
    }

    private func wrong(_ index: Int, _ strokes: [Stroke], _ isInner: Bool) -> [Made] {
        let own = strokes[index], now = sounding(strokes, at: own.on + 0.02), rest = now.filter { $0 != own }, place = moments.firstIndex(of: own.tick)!
        guard place > 0, rest.allSatisfy({ $0.key != own.key }) else { return [] }
        let beside = strokes.filter { near in near.staff == own.staff && abs(near.key - own.key) <= 12 && [place - 1, place + 1].contains { moments.indices.contains($0) && moments[$0] == near.tick } }.map(\.key)
        return Set([-2, -1, 1, 2].map { own.key + $0 } + beside).filter { new in new != own.key && 21...108 ~= new && !now.contains { $0.key == new } && !strokes.contains { $0.tick == own.tick && $0.key == new } }.map { new in
            var other = own, all = strokes
            (other.key, other.velocity) = (new, Int(0.9 * Double(own.velocity)))
            all[index] = other
            return (mistake(.wrong, own, change(now, rest + [other]), "\(name(new)) was played in place of \(name(own.key))"), all, (abs(new - own.key) < 3 ? 2 : 1) * (isInner && fits(new) ? 3 : 1))
        }
    }

    private func extra(_ index: Int, _ strokes: [Stroke], _ isInner: Bool) -> [Made] {
        let own = strokes[index], now = sounding(strokes, at: own.on + 0.02), place = moments.firstIndex(of: own.tick)!
        // One of the notes next to it would be that note, early or late.
        let near = strokes.filter { other in [place - 1, place, place + 1].contains { moments.indices.contains($0) && moments[$0] == other.tick } }.map(\.key), isOctave = now.contains { abs($0.key - own.key) == 12 && $0.tick == own.tick && $0.staff == own.staff }
        guard place > 0 else { return [] }
        return [-2, -1, 1, 2].map { own.key + $0 }.filter { new in 21...108 ~= new && !near.contains(new) && !now.contains { $0.key == new } }.map { new in
            let more = Stroke(key: new, note: own.note, staff: own.staff, tick: own.tick, on: own.on + 0.004, off: own.off, velocity: Int(0.7 * Double(own.velocity)))
            return (mistake(.extra, own, change(now, now + [more]), "\(name(new)) was struck with \(name(own.key))"), strokes + [more], (isOctave ? 3 : 1) * (isInner && fits(new) ? 3 : 1))
        }
    }

    /// The hand comes too early or too late with one of its notes, by half a step of the rhythm, and the rest is in time.
    private func length(of staff: Int, _ strokes: [Stroke]) -> [Made] {
        let own = Set(strokes.filter { $0.staff == staff }.map(\.tick)).sorted()
        guard own.count > 2 else { return [] }
        return (1..<own.count - 1).flatMap { index -> [Made] in
            let (before, now, after) = (own[index - 1], own[index], own[index + 1]), shift = Double(min(now - before, after - now)) / 2 * tick
            // Three in the time of two are never quite even.
            guard shift >= 0.06, [before, now, after].allSatisfy({ $0 % 60 == 0 }), let first = strokes.first(where: { $0.tick == now && $0.staff == staff }) else { return [] }
            return [-1.0, 1].map { side in
                let all = strokes.map { stroke -> Stroke in
                    var stroke = stroke
                    if stroke.staff == staff, stroke.tick == now {
                        stroke.on += side * shift
                        stroke.off = max(stroke.off, stroke.on + 0.08)
                    } else if stroke.staff == staff, stroke.tick < now, abs(stroke.off - first.on) < 0.06 { stroke.off = max(stroke.on + 0.05, stroke.off + side * shift) }
                    return stroke
                }
                return (mistake(.length, first, 40 * shift, "\(name(first.key)) came too \(side < 0 ? "early" : "late")"), all, 1)
            }
        }
    }

    /// The music stands still before a note, and then goes on in time.
    private func stops(_ strokes: [Stroke]) -> [Made] {
        guard moments.count > 4 else { return [] }
        return (2..<moments.count - 2).flatMap { index -> [Made] in
            let now = moments[index], here = strokes.filter { $0.tick == now }
            guard let begin = here.map(\.on).min(), let first = here.first, strokes.contains(where: { $0.tick < now && $0.off > begin - 0.1 }) else { return [] }
            return [0.8, 0.6, 0.4].map { more in
                let all = strokes.map { stroke -> Stroke in
                    var stroke = stroke
                    if stroke.tick >= now { stroke.on += more }
                    if stroke.tick >= now || stroke.off > begin - 0.1 { stroke.off += more }
                    return stroke
                }
                // Before this note, or after the one before it: both say the same.
                let places = strokes.filter { $0.tick == now || $0.tick == moments[index - 1] }.flatMap { own in (0...1).map { OwnVerdict.Place(note: own.staff == $0 ? own.note : nil, tick: own.tick, staff: $0) } }
                return (Mistake(kind: .stop, places: places, note: first.note, tick: now, staff: first.staff, plain: 15 * more, words: "The music stopped before \(name(first.key))"), all, 1)
            }
        }
    }

    private func loud(_ index: Int, _ strokes: [Stroke]) -> [Made] {
        let own = strokes[index], now = sounding(strokes, at: own.on + 0.02), rest = now.filter { $0 != own }
        guard own.tick != moments.first else { return [] }
        return [25, 35, 45].map { more in
            var other = own, all = strokes
            other.velocity = min(124, own.velocity + more)
            all[index] = other
            return (mistake(.loud, own, change(now, rest + [other]), "\(name(own.key)) stuck out"), all, 1)
        }
    }

    /// The tune is surely in the right hand: it plays single notes, mostly on the beats, too, and the left hand has chords, or no fewer notes than the tune. A tune in the left hand has chords above it
    /// or between its beats, as in Schumann's "The Happy Farmer"; where it cannot be told, both hands are equally loud and neither covers the other.
    private var hasTuneAbove: Bool {
        func chords(_ staff: Int) -> [Int: Int] { piece.notes.filter { $0.staff == staff && $0.key > 0 && $0.end > $0.start }.reduce(into: [:]) { $0[$1.start, default: 0] += 1 } }
        let right = chords(0), left = chords(1), beats = piece.begins.dropLast().filter { $0 >= 0 }
        guard !right.isEmpty, !left.isEmpty else { return false }
        let isLine = 2 * right.values.count { $0 == 1 } >= right.count, isOnBeat = 2 * beats.count { right[$0] != nil } >= beats.count
        return isLine && isOnBeat && (2 * left.values.count { $0 > 1 } >= left.count || left.count >= right.count)
    }

    /// The left hand over the tune of the right one.
    private func covered(_ strokes: [Stroke]) -> [Made] {
        guard hand == nil, hasTuneAbove, (0...1).allSatisfy({ staff in strokes.filter { $0.staff == staff }.count >= 4 }) else { return [] }
        return [22, 30, 40].map { more in
            let all = strokes.map { stroke -> Stroke in
                var stroke = stroke
                stroke.velocity = min(118, max(20, stroke.velocity + (stroke.staff == 0 ? -more / 2 : more)))
                return stroke
            }
            return (Mistake(kind: .covered, places: [], note: nil, tick: 0, staff: 0, plain: Double(more) / 4, words: "The left hand covered the tune"), all, 1)
        }
    }

    /// The pedal stays down over a change, until the next one or a beat too long.
    private func pedal(_ strokes: [Stroke]) -> [Made] {
        zip(pedals, pedals.dropFirst()).flatMap { one, next -> [Made] in
            guard next.from - one.to <= piece.pulse, let now = moments.first(where: { $0 >= one.to }), let first = strokes.first(where: { $0.tick == now }) else { return [] }
            let end = Double(one.to) * tick, held = strokes.indices.filter { strokes[$0].tick < one.to && strokes[$0].on < end && abs(strokes[$0].off - end) < 0.05 }
            let new = strokes.filter { $0.tick >= one.to && $0.tick < one.to + piece.pulse }, old = held.filter { index in !new.contains { ($0.key - strokes[index].key) % 12 == 0 } }
            guard !old.isEmpty else { return [] }
            return Set([next.to, min(next.to, one.to + piece.pulse)]).filter { $0 > one.to }.map { until in
                var all = strokes
                for index in held { all[index].off = max(all[index].off, Double(until) * tick) }
                let time = first.on + 0.05, places = strokes.filter { $0.tick >= one.to && $0.tick <= one.to + piece.pulse }.flatMap { own in (0...1).map { OwnVerdict.Place(note: own.staff == $0 ? own.note : nil, tick: own.tick, staff: $0) } }
                return (Mistake(kind: .pedal, places: places, note: first.note, tick: now, staff: first.staff, plain: change(sounding(strokes, at: time), sounding(all, at: time)), words: "The pedal stayed down over the change before \(name(first.key))"), all, 1)
            }
        }
    }

    /// From the first quarter on it gets faster and faster, by so much at the end.
    private func faster(_ strokes: [Stroke], _ more: Double) -> Made {
        let from = Double(piece.ticks) / 4 * tick, whole = Double(piece.ticks) * tick - from
        func moved(_ time: Double) -> Double { time <= from ? time : from + whole / more * log1p(more * (time - from) / whole) }
        let all = strokes.map { stroke -> Stroke in
            var stroke = stroke
            (stroke.on, stroke.off) = (moved(stroke.on), moved(stroke.off))
            return stroke
        }
        return (Mistake(kind: .tempo, places: [], note: nil, tick: 0, staff: 0, plain: 35 * more, words: "It got faster and faster"), all, 1)
    }

    // MARK: What can be heard

    /// The most that the loudness changes in one of the 24 critical bands of hearing, in decibels. A piano note is taken as ten partials that die away.
    private func change(_ a: [Stroke], _ b: [Stroke]) -> Double {
        guard let time = (a + b).map(\.on).max() else { return 0 }
        return zip(Self.bands(a, time), Self.bands(b, time)).map { abs(10 * log10($0 / $1)) }.max()!
    }

    private static func bands(_ strokes: [Stroke], _ time: Double) -> [Double] {
        strokes.reduce(into: Array(repeating: 1e-5, count: 24)) { sum, stroke in
            let gone = exp(-max(0, time - stroke.on) / 1.2) * pow(Double(stroke.velocity) / 64, 3.4)
            for (band, power) in spectra[min(108, max(21, stroke.key)) - 21].enumerated() { sum[band] += gone * power }
        }
    }

    /// The power of each key in each band, struck at 64.
    private static let spectra: [[Double]] = (21...108).map { key in
        var bands = Array(repeating: 0.0, count: 24)
        for (partial, loud) in [1, 0.7, 0.5, 0.4, 0.3, 0.22, 0.17, 0.13, 0.1, 0.08].enumerated() {
            let pitch = 440 * pow(2, Double(key - 69) / 12) * Double(partial + 1)
            guard pitch <= 12000 else { break }
            let place = 13 * atan(0.00076 * pitch) + 3.5 * atan(pow(pitch / 7500, 2))
            for band in max(0, Int(place) - 1)..<min(24, Int(place) + 4) {
                let off = Double(band) + 0.5 - place
                bands[band] += loud * loud * pow(10, -(off < 0 ? -27 * off : 12 * off) / 10)
            }
        }
        return bands
    }
}

extension Music {
    /// Its first bars beside an upbeat; nothing where a tie, a slur or another sign runs on after them. Nearly all extracts have four bars, and two are easier to compare.
    func first(_ bars: Int) -> Music? {
        let root = root.copy()
        guard let part = root.first("part"), let begin = part.first("measure") else { return nil }
        let count = bars + (begin.attributes["implicit"] == "yes" ? 1 : 0)
        guard part.all("measure").count > count else { return self }
        part.children = Array(part.all("measure").prefix(count))
        root.attributes["sung"] = nil
        let isWhole = root.attributes["octaves"] == nil && ["tie", "tied", "slur", "wedge", "pedal", "ending"].allSatisfy { name in
            let types = part.every(name).compactMap { $0.attributes["type"] }
            return 2 * types.filter { $0 == "stop" }.count == types.count
        }
        return isWhole ? Music(root: root) : nil
    }
}

extension Piece {
    /// What the foot taps to, in ticks.
    var pulse: Int { isCompound ? 3 * beat : beat }
    /// The beat and the bar of a moment, by their numbers.
    func part(of tick: Int) -> (beat: Int, bar: Int) {
        let from = tick - (upbeat == 0 ? 0 : upbeat - bar)
        return (from / pulse, from / bar)
    }
}

/// A question of Finding mistakes.
struct Slipped {
    let item: String, step: Finding.Step
    /// The extract, its name in the record, and what it is from.
    let id: String, title: String
    let slips: Slips
    /// What is to be judged, and its mistakes.
    let played: [Slips.Stroke], mistakes: [Slips.Mistake]
    /// Of two versions the wrong one: 0 for the first.
    let wrong: Int

    var right: [Slips.Stroke] { slips.right }
    var piece: Piece { slips.piece }
    /// What sounds, one after the other.
    var versions: [[Slips.Stroke]] { step.isPair ? wrong == 0 ? [played, right] : [right, played] : step == .heart ? [right, played] : [played] }
    /// Notes of the other hand are not on the page.
    var hidden: Set<Int> { slips.hand.map { hand in Set(piece.notes.indices.filter { piece.notes[$0].staff != hand }) } ?? [] }

    /// What the player has pointed out.
    struct Mark: Equatable { var place: OwnVerdict.Place?, kind: Finding.Kind? }

    /// `version`: of two the one that the player says is wrong; of one 0 for incorrect and 1 for correct. All of it has to be right: a version alone is half the time right by chance.
    func isRight(_ version: Int, _ marks: [Mark], _ near: Nearness) -> Bool {
        if step.isPair { guard version == wrong else { return false } } else {
            guard (version == 1) == mistakes.isEmpty else { return false }
            if version == 1 { return true }
        }
        return !step.asksPlace || marks.count == mistakes.count && found(marks, near).allSatisfy { $0 }
    }

    /// Which of the mistakes have a mark of their own.
    func found(_ marks: [Mark], _ near: Nearness) -> [Bool] {
        var left = marks
        return mistakes.map { mistake in
            let index = left.firstIndex { mark in
                guard !step.asksKind || mark.kind == mistake.kind else { return false }
                return mistake.places.isEmpty || mark.place.map { OwnVerdict.found([$0], .init(isCorrect: false, mistakes: mistake.places, part: piece.part), near) > 0 } == true
            }
            index.map { _ = left.remove(at: $0) }
            return index != nil
        }
    }

    /// Where the keyboard does not have all keys of the page, each one stands for its name in every octave.
    func isAnywhere(on room: Room) -> Bool { !room.hasOctaves(right.map(\.key)) }

    /// Where a key of the piano stands on the page, in order; for a key that is not there the ones right beside it.
    func places(_ key: Int, on room: Room = .whole) -> [OwnVerdict.Place] {
        let isAnywhere = isAnywhere(on: room)
        func far(_ stroke: Slips.Stroke) -> Int { let own = abs(stroke.key - key); return isAnywhere ? min(own % 12, 12 - own % 12) : own }
        let all = right.filter { far($0) == 0 }, near = all.isEmpty ? right.filter { far($0) <= 2 } : all
        return near.map { .init(note: $0.note, tick: $0.tick, staff: $0.staff) }
    }

    /// Two beats before the mistake to two beats after it, from its beginning on; all of it for one that is everywhere.
    func around(_ mistake: Slips.Mistake, _ strokes: [Slips.Stroke]) -> [Slips.Stroke] {
        guard mistake.kind.hasPlace else { return [] }
        let some = strokes.filter { $0.tick >= mistake.tick - 2 * piece.pulse && $0.tick <= mistake.tick + piece.pulse }, begin = some.map(\.on).min() ?? 0
        return some.map { var own = $0; (own.on, own.off) = (own.on - begin, own.off - begin); return own }
    }

    /// The keys that make the beat right.
    func keys(for mistake: Slips.Mistake) -> Set<Int> { Set(right.filter { $0.tick == mistake.tick && $0.staff == mistake.staff }.map(\.key)) }
    /// These keys were struck, each at its place or, where it has none of its own, in any octave.
    func has(_ wanted: Set<Int>, in pressed: Set<Int>, on room: Room) -> Bool {
        isAnywhere(on: room) ? Set(wanted.map { $0 % 12 }).isSubset(of: pressed.map { $0 % 12 }) : wanted.isSubset(of: pressed)
    }
}

extension Slipped {
    /// How plain the mistakes are, by the step and what was right of the item: at first they stand out.
    static func plain(_ step: Finding.Step, _ done: Int) -> ClosedRange<Double> {
        let done = Double(done)
        return switch step {
        case .which, .place: max(5, 9 - 2 * done)...100
        case .what: max(4, 8 - 1.5 * done)...100
        case .hands, .played: max(3, 7 - 1.5 * done)...100
        case .hard: 1.5...5
        case .alone, .heart, .own: max(2.5, 6 - done)...100
        }
    }

    /// Music that was not heard in this training yet, with the mistake that the item asks for. `level`: of the music. `isSure`: of one version none that is right.
    /// `bars`: at most, where the step does not say it; `keys`: it comes in one of these, else as it is written.
    @MainActor static func new(_ item: String, level: ClosedRange<Double>, done: Int, tempo: Int, seen: Set<String>, isSure: Bool = false, bars: Int? = nil, keys: Set<MusicKey> = Finding.everyKey, _ library: Library = .shared) -> Slipped? {
        guard let (step, kinds) = Finding.split(item), step != .own, !keys.isEmpty else { return nil }
        let bars = bars ?? step.bars
        // How many of them there are is not said.
        let count = step.isPair ? 1 : [isSure ? 1 : 0, 1, Int.random(in: 2...3)].randomElement()!, plain = plain(step, done)
        var tried = seen
        for number in 0..<60 {
            let asked = keys == Finding.everyKey ? nil : keys.randomElement()
            guard let index = SlipShelf.of(library).take(level, tried, in: asked), let engraver = library.engraver, let whole = try? library.music(index) else { return nil }
            // What cannot be used does not come once more.
            tried.insert("find " + library.id(index))
            if kinds == [.pedal], whole.root.every("pedal").isEmpty { continue }
            let key = asked ?? MusicKey(rawValue: whole.sharps + 7 + (library.extracts[index].isMinor ? 15 : 0))
            guard let music = try? whole.first(bars)?.transposed(to: key.sharps), let piece = try? engraver.engrave(music, exercise: index, key: key) else { continue }
            let hand = step.isOneHand ? Self.hand(piece) : nil
            guard !step.isOneHand || hand != nil, let slips = Slips(piece, hand: hand, tempo: tempo) else { continue }
            if hand == nil, !(0...1).allSatisfy({ staff in slips.right.contains { $0.staff == staff } }) { continue }
            var played = slips.right, mistakes: [Slips.Mistake] = []
            for _ in 0..<count {
                // Of several kinds those come most that players make most: a note too many 3.7 %, a missing one 3.5 %, a wrong key 1.6 %.
                let some = kinds.count == 3 ? kinds + [.missed, .extra] : kinds
                for kind in some.shuffled() {
                    // As plain as it is asked for, where some music has it.
                    guard let one = slips.made(kind, in: played, plain: plain, isInner: step == .hard, besides: mistakes), number >= 15 || plain.contains(one.mistake.plain) else { continue }
                    (played, mistakes) = (one.strokes, mistakes + [one.mistake])
                    break
                }
            }
            guard mistakes.count >= min(1, count) else { continue }
            mistakes.sort { $0.tick < $1.tick }
            return Slipped(item: item, step: step, id: library.id(index), title: library.title(index, most: bars), slips: slips, played: played, mistakes: mistakes, wrong: Int.random(in: 0...1))
        }
        return nil
    }

    /// The hand that has more to play of one that can play alone, mostly the one with the tune.
    private static func hand(_ piece: Piece) -> Int? {
        let times = (0...1).map { staff in Set(piece.notes.filter { $0.key > 0 && $0.staff == staff && $0.end > $0.start }.map(\.start)).count }, open = [0, 1].filter { times[$0] >= 5 }
        return open.count == 2 ? Int.random(in: 0..<4) == 0 ? 1 : 0 : open.first
    }
}

/// The extracts that this training takes: on two staves, not swung and without ornaments, by their style and level.
final class SlipShelf {
    private let library: Library
    private lazy var pool: [[(index: Int, level: Double)]] = {
        let ornaments = 1 << Library.difficulties.firstIndex(of: "ornaments")!
        return library.styles.values.map { all in
            all.filter { let own = library.extracts[$0]; return own.layout == .two && own.swing == 0 && own.marks & ornaments == 0 }.map { (index: $0, level: library.level($0, sharps: 0)) }
        }.filter { !$0.isEmpty }
    }()
    private var last: Int?

    @MainActor private static var shelves: [ObjectIdentifier: SlipShelf] = [:]
    @MainActor static func of(_ library: Library) -> SlipShelf {
        if let own = shelves[ObjectIdentifier(library)] { return own }
        let own = SlipShelf(library)
        shelves[ObjectIdentifier(library)] = own
        return own
    }
    private init(_ library: Library) { self.library = library }

    /// One of any style, each as often as the others: not harder than that, and none twice while there are others. `key`: as hard as it is there, and of its mode.
    func take(_ level: ClosedRange<Double>, _ seen: Set<String>, in key: MusicKey? = nil) -> Int? {
        let pool = key.map { key in self.pool.map { style in style.filter { library.extracts[$0.index].isMinor == key.isMinor }.map { (index: $0.index, level: library.level($0.index, sharps: key.sharps)) } } } ?? self.pool
        for wider in [0.0, 1, 3, 10] {
            let open = pool.map { style in style.filter { $0.level <= level.upperBound + wider && $0.level >= level.lowerBound - wider } }.filter { !$0.isEmpty }
            guard !open.isEmpty else { continue }
            for _ in 0..<40 {
                let index = open.randomElement()!.randomElement()!.index
                if library.extracts[index].work == last || seen.contains("find " + library.id(index)) { continue }
                last = library.extracts[index].work
                return index
            }
        }
        return pool.filter { !$0.isEmpty }.randomElement()?.randomElement()?.index
    }
}
