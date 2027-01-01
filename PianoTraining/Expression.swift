import Foundation
import os

/// How an exercise was played apart from the right notes: the loudness that its signs ask for, the melody above the rest, the pedal.
struct Expression {
    /// A key as it was struck. Times are ticks of the music.
    struct Stroke { let tick: Int, key: Int, staff: Int, velocity: Int; var isAccented = false }
    /// What was asked for, how much of it was right, and what is said of it.
    struct Result: Equatable { var right = 0, count = 0, text = "", missed: [Miss] = [] }
    /// Where something that was asked for did not come: the page shows it at the next note of that hand, or of both.
    struct Miss: Equatable {
        enum Kind { case loud, soft, early, late, missing }
        let tick: Int, staff: Int?, kind: Kind, text: String
    }

    /// How near a loudness has to come: levels that it may be off, and the least part of a change. In reading only that there is one.
    struct Fine { var level = 1.25, change = 0.0 }

    /// How hard the keys are usually struck from ppp to fff; what the settings say.
    static var usual: [Double] { get { levels.withLock { $0 } } set { levels.withLock { $0 = newValue } } }
    private static let levels = OSAllocatedUnfairLock(initialState: [22.0, 32, 44, 56, 68, 82, 96, 110])
    /// Poco forte lies between two of them.
    static func name(_ level: Double) -> String { level == 4.5 ? "pf" : ["ppp", "pp", "p", "mp", "mf", "f", "ff", "fff"][Int(level.rounded())] }

    static func velocity(_ level: Double) -> Double {
        let low = min(6, max(0, Int(level)))
        return usual[low] + (level - Double(low)) * (usual[low + 1] - usual[low])
    }
    static func level(_ velocity: Double) -> Double {
        let low = (0...6).last { usual[$0] <= velocity } ?? 0
        return Double(low) + (velocity - usual[low]) / (usual[low + 1] - usual[low])
    }

    // MARK: Dynamics

    /// A stretch of music at one level, or from one to another.
    struct Stretch: Equatable { let start: Int, end: Int, from: Double, to: Double; var isEven: Bool { from == to } }

    private static func joined(_ signs: [Piece.Sign]) -> [Piece.Sign] {
        var out: [Piece.Sign] = [], open: [Int: Int] = [:], signs = signs
        // A hairpin that begins with the note of an "fp" goes out from what comes after that note.
        for (index, sign) in signs.enumerated().reversed() where sign.kind == .louder || sign.kind == .softer {
            guard let after = signs.lastIndex(where: { if case .level = $0.kind { $0.start == sign.start + 1 } else { false } }), after > index else { continue }
            signs.remove(at: index)
            signs.insert(Piece.Sign(kind: sign.kind, staff: sign.staff, start: sign.start + 1, end: sign.end), at: after)
        }
        for sign in signs {
            if case .level = sign.kind { open[sign.staff] = nil }
            guard sign.kind == .louder || sign.kind == .softer else { out.append(sign); continue }
            if let last = open[sign.staff], out[last].kind == sign.kind, abs(out[last].end - sign.start) <= 10 {
                out[last] = Piece.Sign(kind: sign.kind, staff: sign.staff, start: out[last].start, end: sign.end)
            } else {
                open[sign.staff] = out.count
                out.append(sign)
            }
        }
        return out
    }

    /// What the signs mean from beginning to end. A hairpin leads to the level after it, or else one level further.
    static func stretches(_ signs: [Piece.Sign], _ ticks: Int) -> [Stretch] {
        var out: [Stretch] = [], now: Double?, at = 0
        // A hairpin that goes on in the next line stands there as another one.
        let signs = joined(signs)
        func close(_ end: Int) { if let now, end > at { out.append(Stretch(start: at, end: end, from: now, to: now)) } }
        for (index, sign) in signs.enumerated() {
            switch sign.kind {
            case .level(let level):
                // Under a hairpin, at its end: known already.
                if sign.start < at { continue }
                close(sign.start)
                (now, at) = (level, sign.start)
            case .louder, .softer:
                guard sign.start >= at, sign.end > sign.start else { continue }
                close(sign.start)
                let up = sign.kind == .louder, before = now ?? (up ? 2 : 5)
                let next = signs[(index + 1)...].compactMap { other -> Double? in
                    if case .level(let level) = other.kind, other.start >= sign.end - 240, other.start <= sign.end + 480 { return level } else { return nil }
                }.first
                let to = next.map { up ? $0 > before : $0 < before } == true ? next! : min(7, max(0, before + (up ? 1 : -1)))
                out.append(Stretch(start: sign.start, end: sign.end, from: before, to: to))
                (now, at) = (to, sign.end)
            case .down, .up: continue
            }
        }
        close(ticks)
        return out
    }

    /// How hard a key is usually struck for what the signs ask for, by its staff and its tick.
    static func asked(_ signs: [Piece.Sign], ticks: Int) -> (_ staff: Int, _ tick: Int) -> Double? {
        let levels = signs.filter { ![.down, .up].contains($0.kind) }, own = (0...1).map { staff in levels.filter { $0.staff == staff } }
        let areApart = own.allSatisfy { $0.contains { if case .level = $0.kind { true } else { false } } }
        let all = own.map { stretches(areApart ? $0 : levels, ticks) }
        return { staff, tick in
            all[staff].last { tick >= $0.start && tick <= $0.end }.map { velocity($0.from + ($0.to - $0.from) * Double(tick - $0.start) / Double(max(1, $0.end - $0.start))) }
        }
    }

    /// The first level by itself, or of two hands with different ones the one against the other; each change from one level to the next, and each hairpin. `touch`: how much harder than usual this
    /// player strikes this keyboard on the whole.
    static func dynamics(_ signs: [Piece.Sign], _ strokes: [Stroke], ticks: Int, touch: Double, _ fine: Fine = Fine()) -> Result {
        var result = Result(), wrong: [String] = []
        func judge(_ right: Bool, _ text: String, _ tick: Int, _ staff: Int?, isLoud: Bool) {
            result.count += 1
            if right { result.right += 1 } else { wrong.append(text); result.missed.append(Miss(tick: tick, staff: staff, kind: isLoud ? .loud : .soft, text: text)) }
        }
        var firsts: [(level: Double, mean: Double, tick: Int, staff: Int?)] = []
        func first(_ own: (level: Double, mean: Double, tick: Int, staff: Int?)) {
            let off = Self.level(own.mean - touch) - own.level
            judge(abs(off) <= fine.level, "\(name(own.level)) too \(off > 0 ? "loud" : "soft")", own.tick, own.staff, isLoud: off > 0)
        }
        let levels = signs.filter { ![.down, .up].contains($0.kind) }, staves = Set(levels.map(\.staff))
        // Between the staves they hold for both hands, unless each hand has its own.
        for staff in staves.count > 1 && staves.allSatisfy({ staff in levels.contains { if case .level = $0.kind { $0.staff == staff } else { false } } }) ? staves.sorted().map(Optional.some) : [nil] {
            let own = strokes.filter { staff == nil || $0.staff == staff }
            func mean(_ from: Int, _ to: Int) -> Double? {
                let here = own.filter { $0.tick >= from && $0.tick < to }
                return here.count < 2 ? nil : Double(here.reduce(0) { $0 + $1.velocity }) / Double(here.count)
            }
            var last: (level: Double, mean: Double)?, strike: (level: Double, mean: Double, tick: Int)?
            /// The note of an "fp" against what follows it, however hard this player strikes: up to `end`, or where too few notes stand there for a level of their own, against the next one.
            func settle(_ strike: (level: Double, mean: Double, tick: Int)?, _ stretch: Stretch, to end: Int) {
                let rest = own.filter { $0.tick >= stretch.start && $0.tick < stretch.end }, first = rest.map(\.tick).min(), next = rest.filter { $0.tick == first }
                guard let strike, first != nil else { return }
                let after = mean(stretch.start, end) ?? Double(next.reduce(0) { $0 + $1.velocity }) / Double(next.count)
                judge(strike.mean - after >= max(3, fine.change * (velocity(strike.level) - velocity(stretch.from))), "\(name(strike.level)) no louder than the \(name(stretch.from)) after it", strike.tick, staff, isLoud: false)
            }
            let all = stretches(levels.filter { staff == nil || $0.staff == staff }, ticks)
            for (index, stretch) in all.enumerated() {
                let before = strike
                strike = nil
                if stretch.isEven, stretch.end == stretch.start + 1 {
                    let here = own.filter { $0.tick == stretch.start }.map { Double($0.velocity) }
                    if !here.isEmpty { strike = (stretch.from, here.reduce(0, +) / Double(here.count), stretch.start) }
                } else if stretch.isEven {
                    settle(before, stretch, to: stretch.end)
                    guard let mean = mean(stretch.start, stretch.end) else { continue }
                    let name = name(stretch.from)
                    if let last, last.level != stretch.from {
                        let up = stretch.from > last.level, least = max(3, fine.change * abs(velocity(stretch.from) - velocity(last.level))), change = up ? mean - last.mean : last.mean - mean
                        judge(change >= least, "\(name) \(change < 3 ? "no" : "too little") \(up ? "louder" : "softer") than before", stretch.start, staff, isLoud: !up)
                    } else if last == nil {
                        if staff == nil { first((stretch.from, mean, stretch.start, nil)) } else { firsts.append((stretch.from, mean, stretch.start, staff)) }
                    }
                    last = (stretch.from, mean)
                } else {
                    let third = max(1, (stretch.end - stretch.start) / 3), up = stretch.to > stretch.from
                    settle(before, stretch, to: stretch.start + third)
                    // The note at its end still belongs to it, unless another level begins there.
                    let leads = index + 1 == all.count || all[index + 1].from == stretch.to
                    let old = last?.level == stretch.from ? last?.mean : nil
                    last = nil
                    guard let begins = mean(stretch.start, stretch.start + third) ?? old, let ends = mean(stretch.end - third, stretch.end + (leads ? 1 : 0)) else { continue }
                    // Between the middles of its first and its last third lies two thirds of the way.
                    let least = max(3, fine.change * 2 / 3 * abs(velocity(stretch.to) - velocity(stretch.from))), change = up ? ends - begins : begins - ends
                    judge(change >= least, change < 3 ? "not \(up ? "louder" : "softer") at the \(up ? "crescendo" : "diminuendo")" : "too small a \(up ? "crescendo" : "diminuendo")", stretch.start, staff, isLoud: !up)
                    last = (stretch.to, ends)
                }
            }
        }
        if firsts.count == 2, firsts[0].level != firsts[1].level {
            let right = firsts[0].level > firsts[1].level, more = firsts[0].mean - firsts[1].mean
            judge((right ? more : -more) >= 5, "the \(right ? "right" : "left") hand no louder than the other", firsts[right ? 0 : 1].tick, firsts[right ? 0 : 1].staff, isLoud: false)
        } else { firsts.forEach(first) }
        result.text = result.count == 0 ? "no dynamics" : "dynamics \(result.right) of \(result.count)" + (wrong.isEmpty ? "" : " (\(wrong.prefix(2).joined(separator: ", ")))")
        return result
    }

    /// How much harder than usual the keys were struck under these signs; nothing without signs.
    static func touch(_ signs: [Piece.Sign], _ strokes: [Stroke], ticks: Int) -> Double? {
        let parts = stretches(signs, ticks).filter(\.isEven)
        let off = strokes.compactMap { stroke in parts.first { stroke.tick >= $0.start && stroke.tick < $0.end }.map { Double(stroke.velocity) - velocity($0.from) } }
        return off.count < 4 ? nil : off.reduce(0, +) / Double(off.count)
    }

    // MARK: Accents

    /// The notes with an accent, by staff and tick: each is louder by so much than the four nearest ones without one in the same hand, by the middle of these.
    static func accents(_ strokes: [Stroke], at accents: [Set<Int>], least: Double) -> Result {
        var result = Result()
        for (staff, ticks) in accents.enumerated() {
            let own = strokes.filter { $0.staff == staff }, plain = own.filter { !ticks.contains($0.tick) }
            for stroke in own.sorted(by: { $0.tick < $1.tick }) where ticks.contains(stroke.tick) {
                let near = plain.sorted { (abs($0.tick - stroke.tick), $0.tick) < (abs($1.tick - stroke.tick), $1.tick) }.prefix(4)
                if near.isEmpty { continue }
                result.count += 1
                if Double(stroke.velocity) - Evenness.median(near.map { Double($0.velocity) }) >= least { result.right += 1 } else {
                    result.missed.append(Miss(tick: stroke.tick, staff: staff, kind: .soft, text: "accent no louder than the notes around it"))
                }
            }
        }
        result.text = "accents \(result.right) of \(result.count)"
        return result
    }

    /// Those with an accent against the others beside them in the same hand, two before and two after. It is told and not judged: pianists strike one in
    /// four of them no harder.
    static func accents(_ strokes: [Stroke]) -> String? {
        let all = (0...1).flatMap { staff -> [Double] in
            let moments = Dictionary(grouping: strokes.filter { $0.staff == staff }, by: \.tick).sorted { $0.key < $1.key }.map { _, own in
                (isAccented: own.contains(where: \.isAccented), velocity: Double((own.contains(where: \.isAccented) ? own.filter(\.isAccented) : own).map(\.velocity).max()!))
            }
            return moments.indices.filter { moments[$0].isAccented }.compactMap { index in
                let near = moments[max(0, index - 2)...min(moments.count - 1, index + 2)].filter { !$0.isAccented }.map(\.velocity)
                return near.count < 2 ? nil : moments[index].velocity - near.reduce(0, +) / Double(near.count)
            }
        }
        guard !all.isEmpty else { return nil }
        let mean = Int((all.reduce(0, +) / Double(all.count)).rounded())
        return "accents " + (mean > 0 ? "\(mean) louder" : mean < 0 ? "\(-mean) softer" : "as loud as the rest")
    }

    // MARK: Melody

    /// The right hand's highest notes against all others, bar by bar.
    static func melody(_ strokes: [Stroke], begins: [Int], least: Int) -> Result {
        var result = Result(), all: [Double] = []
        let top = Dictionary(grouping: strokes.filter { $0.staff == 0 }, by: \.tick).mapValues { $0.max { $0.key < $1.key }!.key }
        for (_, own) in Dictionary(grouping: strokes, by: { own in begins.lastIndex { $0 <= own.tick } ?? 0 }).sorted(by: { $0.key < $1.key }) {
            let high = own.filter { $0.staff == 0 && top[$0.tick] == $0.key }, rest = own.filter { !($0.staff == 0 && top[$0.tick] == $0.key) }
            guard high.count > 1, rest.count > 1 else { continue }
            func mean(_ strokes: [Stroke]) -> Double { Double(strokes.reduce(0) { $0 + $1.velocity }) / Double(strokes.count) }
            let above = mean(high) - mean(rest)
            all.append(above)
            result.count += 1
            if above >= Double(least) { result.right += 1 } else { result.missed.append(Miss(tick: high.map(\.tick).min()!, staff: 0, kind: .soft, text: "melody not louder than the rest")) }
        }
        let mean = all.isEmpty ? 0 : Int((all.reduce(0, +) / Double(all.count)).rounded())
        result.text = all.isEmpty ? "no melody over other notes" : mean > 0 ? "melody \(mean) louder" : mean < 0 ? "melody \(-mean) softer" : "melody as loud as the rest"
        return result
    }

    /// One voice inside the hands: the highest or the lowest key of each chord against the others in the same hand, bar by bar. It is the loudest each
    /// time, and louder by so much on the whole.
    static func voice(_ strokes: [Stroke], top: Bool, bar: Int, least: Int) -> Result {
        var result = Result(), all: [Double] = []
        for staff in 0...1 {
            let chords = Dictionary(grouping: strokes.filter { $0.staff == staff }, by: \.tick).filter { $0.value.count > 1 }.mapValues { own -> Double in
                let sorted = own.sorted { $0.key < $1.key }, voice = top ? sorted.last! : sorted[0], rest = top ? sorted.dropLast() : sorted.dropFirst()
                return Double(voice.velocity) - Double(rest.reduce(0) { $0 + $1.velocity }) / Double(rest.count)
            }
            for (_, own) in Dictionary(grouping: chords, by: { $0.key / max(1, bar) }).sorted(by: { $0.key < $1.key }) {
                let above = own.map(\.value), mean = above.reduce(0, +) / Double(above.count)
                all += above
                result.count += 1
                if mean >= Double(least), above.allSatisfy({ $0 > 0 }) { result.right += 1 } else { result.missed.append(Miss(tick: own.map(\.key).min()!, staff: staff, kind: .soft, text: "\(top ? "highest" : "lowest") notes not louder than the others")) }
            }
        }
        let mean = all.isEmpty ? 0 : Int((all.reduce(0, +) / Double(all.count)).rounded()), name = top ? "highest notes" : "lowest notes"
        result.text = all.isEmpty ? "no chords" : "\(name) " + (mean > 0 ? "\(mean) louder" : mean < 0 ? "\(-mean) softer" : "as loud as the rest") + (result.right == result.count ? "" : ", enough in \(result.right) of \(result.count) bars")
        return result
    }

    // MARK: Pedal

    /// In an exercise for the pedal: it comes up as the new keys go down, a moment later at most, so that nothing is cut off and nothing runs into the
    /// next chord, and is down again before the fingers go. `struck`: when keys went down, in ticks, by the tick at which they were due.
    static func joins(_ signs: [Piece.Sign], _ moves: [(tick: Double, down: Bool)], struck: [Int: Double], second: Double) -> Result {
        var result = Result(), wrong: [(name: String, count: Int)] = [("too early", 0), ("too late", 0), ("missing", 0)]
        func miss(_ index: Int, _ tick: Int) {
            wrong[index].count += 1
            result.missed.append(Miss(tick: tick, staff: nil, kind: [.early, .late, .missing][index], text: "pedal \(wrong[index].name)"))
        }
        let own = Dictionary(grouping: signs.filter { [.down, .up].contains($0.kind) }, by: \.start).sorted { $0.key < $1.key }
        for (place, (tick, signs)) in own.enumerated() {
            let now = struck[tick] ?? Double(tick), next = place + 1 < own.count ? Double(own[place + 1].key) : .infinity, last = place > 0 ? Double(own[place - 1].key) : -.infinity, goesDown = signs.contains { $0.kind == .down }
            result.count += 1
            guard signs.contains(where: { $0.kind == .up }) else {
                // At the beginning it may be down already.
                if moves.last(where: { $0.tick <= min(now + 0.7 * second, next - earliest * second) })?.down == true { result.right += 1 } else { miss(2, tick) }
                continue
            }
            // At speed what is late here would be early at the next change.
            let after = min(latest * second, (next - Double(tick)) / 2), reach = (before: min(0.6 * second, (Double(tick) - last) / 2), after: min(0.6 * second, (next - Double(tick)) / 2))
            guard let up = moves.filter({ !$0.down && $0.tick - now >= -reach.before && $0.tick - now <= reach.after }).min(by: { abs($0.tick - now) < abs($1.tick - now) })?.tick,
                  !goesDown || moves.contains(where: { $0.down && $0.tick > up && $0.tick < min(up + 0.6 * second, next) }) else { miss(2, tick); continue }
            if goesDown, up < now - earliest * second { miss(0, tick) } else if goesDown, up > now + after { miss(1, tick) } else { result.right += 1 }
        }
        let words = wrong.filter { $0.count > 0 }.map { "\($0.name) at \($0.count)" }
        result.text = "pedal \(result.right) of \(result.count)" + (words.isEmpty ? "" : " (\(words.joined(separator: ", ")))")
        return result
    }
    /// Seconds before the new keys and after them in which the pedal may come up.
    static let earliest = 0.05, latest = 0.3

    /// `moves`: when the right pedal went down and up, in ticks. `second`: the ticks of a second. By the signs; without any the pedal may not
    /// be held into a new bass note that did not sound before.
    static func pedal(_ signs: [Piece.Sign], _ moves: [(tick: Double, down: Bool)], notes: [Piece.Note], second: Double) -> Result {
        var result = Result()
        let own = signs.filter { [.down, .up].contains($0.kind) }
        if own.isEmpty {
            // At speed no longer than half a beat: after that it is the next beat's.
            let before = min(0.15 * second, Double(Piece.quarter) / 2), after = min(0.4 * second, Double(Piece.quarter) / 2)
            let left = Dictionary(grouping: notes.filter { $0.key > 0 && $0.staff == 1 && $0.end > $0.start }, by: \.start).mapValues { $0.map(\.key).min()! }
            var heard: Set<Int> = [], since = -Double.infinity
            for tick in Set(notes.map(\.start)).sorted() {
                let now = Double(tick), new = Set(notes.filter { $0.start == tick && $0.key > 0 }.map { $0.key % 12 })
                if let lift = moves.last(where: { !$0.down && $0.tick <= now + after })?.tick, lift > since { (heard, since) = ([], lift) }
                let isDown = moves.last { $0.tick < now - 0.05 * second }?.down ?? false
                if let bass = left[tick], !heard.isEmpty || isDown, !heard.contains(bass % 12) {
                    let lifted = moves.contains { !$0.down && $0.tick > now - before && $0.tick <= now + after }
                    if isDown || lifted {
                        result.count += 1
                        if lifted { result.right += 1 } else { heard = []; result.missed.append(Miss(tick: tick, staff: 1, kind: .late, text: "pedal held into a new bass note")) }
                    }
                }
                heard.formUnion(new)
            }
            result.text = !moves.contains(where: \.down) ? "no pedal" : result.count == 0 ? "pedal clean" : "pedal changed at \(result.right) of \(result.count) new basses"
            return result
        }
        let places = Set(own.map(\.start)).sorted()
        for (place, tick) in places.enumerated() {
            let here = own.filter { $0.start == tick }.map(\.kind), now = Double(tick)
            // Never nearer to the sign before or after it.
            let last = place > 0 ? Double(tick - places[place - 1]) : .infinity, next = place + 1 < places.count ? Double(places[place + 1] - tick) : .infinity
            // Down again after it came up; where it only goes down, whatever a short one does next.
            let up = !here.contains(.up) ? nil : moves.filter { !$0.down && now - $0.tick <= min(0.35 * second, last / 2) && $0.tick - now <= min(0.35 * second, next / 2) }.min { abs($0.tick - now) < abs($1.tick - now) }, down = moves.first { $0.down && $0.tick >= (up?.tick ?? now - min(0.2 * second, last / 2)) && $0.tick <= now + min(0.7 * second, next) }
            result.count += 1
            if (!here.contains(.up) || up != nil) && (!here.contains(.down) || down != nil) { result.right += 1 } else {
                let isUp = here.contains(.up) && up == nil
                result.missed.append(Miss(tick: tick, staff: nil, kind: isUp ? .late : .missing, text: "pedal not \(isUp ? "up" : "down") at its sign"))
            }
        }
        result.text = "pedal \(result.right) of \(result.count)"
        return result
    }
}
