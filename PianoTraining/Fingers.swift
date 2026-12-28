import Accelerate
import Foundation

/// Which finger takes which note. The way of working it out is that of auto-fingering (https://github.com/sunstrikes/auto-fingering, Apache License 2.0,
/// Fingers-LICENSE.txt), written anew in Swift: a small network that learned from printed scores says how likely each finger is, and the costs of
/// reaching, crossing and moving decide between the ways that a hand can take. Of its weights those that came from a collection for academic use only are
/// not in this repository (`Weights`). Without: fingers that are fixed beforehand, the pedal (the fingers hold what is written), and its texts and warnings.
enum Fingers {
    /// `size`: 1 is a hand in the middle, whose thumb and fifth finger lie 8.3 white keys apart at most. `most`: so many white keys it strikes at once; 7 is an octave.
    struct Hand: Hashable {
        var size = 1.0, most = 7.0
        /// The other rules, see `Fingering.Way.loose`: the thumb and the fifth finger on black keys as readily as on white ones, no stretch between two notes.
        var isLoose = false
    }

    struct Note { let id: Int, key: Int, start: Int, end: Int, seconds: Double; var voice = 1, isTiedOn = false }
    struct Held { let id: Int, key: Int, start: Int, end: Int }
    /// What one hand strikes at a moment, from the lowest key up, and what it holds meanwhile. `phrase`: there is a silence between two of them.
    struct Strike { let isLeft: Bool, tick: Int, on: Double, phrase: Int; var bar = 0, isGrace = false; let notes: [Note]; var held: [Held] = [] }

    /// The strikes of both hands, in time. `seconds`: of a tick.
    static func strikes(_ notes: [(id: Int, key: Int, start: Int, end: Int, isLeft: Bool, voice: Int)], seconds: Double, bar: Int) -> [Strike] {
        var out: [Strike] = []
        for isLeft in [false, true] {
            var active: [Held] = [], last: Double?, phrase = 0
            for (tick, own) in Dictionary(grouping: notes.filter { $0.isLeft == isLeft }, by: \.start).sorted(by: { $0.key < $1.key }) {
                active.removeAll { $0.end <= tick }
                let on = Double(tick) * seconds
                if let last, active.isEmpty, on - last >= 1.5 { phrase += 1 }
                let struck = own.sorted { $0.key < $1.key }.map { Note(id: $0.id, key: $0.key, start: tick, end: $0.end, seconds: Double($0.end - tick) * seconds, voice: $0.voice) }
                out.append(Strike(isLeft: isLeft, tick: tick, on: on, phrase: phrase, bar: tick / max(1, bar), notes: struck, held: active.reversed()))
                active += struck.map { Held(id: $0.id, key: $0.key, start: tick, end: $0.end) }
                last = max(last ?? 0, struck.map { on + $0.seconds }.max() ?? 0)
            }
        }
        return out.sorted { ($0.tick, $0.isLeft ? 1 : 0) < ($1.tick, $1.isLeft ? 1 : 0) }
    }

    /// The finger of each note, by its `id`.
    static func solve(_ strikes: [Strike], _ hand: Hand = Hand(), _ model: Model? = .shared, _ weights: Weights? = nil) -> [Int: Int] {
        Solver(hand, weights ?? (hand.isLoose ? .loose : .usual)).solve(strikes, model)
    }

    // MARK: The keyboard

    static func isBlack(_ key: Int) -> Bool { [1, 3, 6, 8, 10].contains(key % 12) }
    private static let places = [0.5, 0.928, 1.5, 2.072, 2.5, 3.5, 3.916, 4.5, 5.0, 5.5, 6.084, 6.5]
    /// The middle of a key, in white keys.
    static func place(_ key: Int) -> Double { Double((key / 12 - 1) * 7) + places[key % 12] }
    fileprivate static func white(_ key: Int) -> Int { (key / 12 - 1) * 7 + [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6][key % 12] }
    /// The same for both hands: from the thumb to the fifth finger it rises.
    static func place(_ key: Int, _ isLeft: Bool) -> Double { isLeft ? 2 * place(62) - place(key) : place(key) }

    /// White keys between two fingers of a middle hand at most, and of any hand that takes an octave.
    private static let spans: [[Double]] = table([5.5, 6.5, 7.2, 8.3, 2.7, 4.6, 6.0, 2.4, 4.3, 2.6]), ceilings: [[Double]] = table([6.5, 6.8, 7.0, 7.0, 3.5, 5.5, 6.5, 3.0, 5.2, 3.2])
    private static func table(_ values: [Double]) -> [[Double]] {
        var out = Array(repeating: Array(repeating: 0.0, count: 6), count: 6), next = values.makeIterator()
        for a in 1...4 { for b in a + 1...5 { let own = next.next()!; (out[a][b], out[b][a]) = (own, own) } }
        return out
    }

    // MARK: The weights

    /// What a movement costs. The names are those of the original. Ten of its values were found with a collection of fingerings that may be used for academic work only;
    /// in their place stand those that the same source had set by hand before (https://github.com/shafranek-js/pianomotion-studio, `W_TEXTBOOK`). A file NAME.fingering in the app
    /// puts others there (docs/music-files.md).
    struct Weights: Codable {
        struct Vertical: Codable {
            var fingerSpacing = 1.8, spacingWeight = 1.0, depthSpan = 4.0, repeatDeviation = 6.0, doubleStopBase = 6.0, overSpanBase = 250.0, overSpanSlope = 120.0, overSpanTiebreaker = 0.01
            var thumbLoad = 14.0, nonThumbLoad = 28.0, chordStretch = 0.4, chordCramp = 0.4, chordStretchAdj = 1.2, chordAdjThreshold = 1.2, chordNaturalThreshold = 0.6, chordCrampThreshold = 0.5
            var heldStealPenalty = 400.0, heldShapeWeight = 0.6, heldInversionThumb = 8.0, finger4 = 0.35, finger5 = 0.45, thumbBlackLearned = 1.92, thumbBlackAvoid = 5.5, pinkyBlack = 0.96
            var chordVoicingScale = 1.0, chordOuterFramePenalty = 2.6, chordInnerVoicingPenalty = 1.8, chordHeldAttenuation = 0.25, octave14SmallPenalty = 3.5, octave14MediumPenalty = 1.2
        }
        struct Horizontal: Codable {
            var crossBase = 3.2, crossOffset = 2.25, crossLift = 0.28, crossLeverage = 2.0, pivotDistance = 2.15, underReach = 0.5, spanMobility = 0.125, crossWideThreshold = 2.8, crossWideSlope = 0.8, crossMax = 3.5
            var crossThumbBlackLearned = 2.4, crossThumbBlackAvoid = 6.0, awkwardCrossingBase = 24.0, awkwardCrossingDist = 3.0, awkward34Extra = 0.0, sameFingerBase = 7.5, sameFingerDist = 2.2, sameFingerVelocity = 1.0
            var sameKeyRepeatFast = 2.5, sameKeyRepeatFastThreshold = 0.2, sameKeyNewFingerSlowPenalty = 0.4, stretchLinear = 0.35, crampLinear = 0.5, stretchDeviation = 1.2, stretchDeviationThreshold = 0.65
            var fastOverSpanBase = 25.0, fastWideStretch = 5.0, repositionSec = 0.4, chordSameFingerThumbBase = 1.2, chordSameFingerThumbDist = 0.3, chordSameFingerOtherBase = 4.0, chordSameFingerOtherDist = 1.0
            var chordOuterTransitionWeight = 0.45, parallelChordShapeShift = 0.5, parallelChordSameShape = 1.5, shiftFreeBase = 0.75, shiftFreeCross = 3.5, shiftCost = 1.2, velocityThreshold = 6.0, velocitySlope = 0.25
            var ergonomicVelocityWeight = 0.05, doubleNoteScale = 1.0, doubleThirdReusePenalty = 0.9, doubleOctaveSameShapePenalty = 1.1
        }
        var vertical = Vertical(), horizontal = Horizontal()
        /// Only what is said to be as likely by the network counts, times this.
        var likely = 10.0

        /// Those of a file beside the app, where it is there.
        private static let given = Bundle.main.urls(forResourcesWithExtension: "fingering", subdirectory: nil)?.first.flatMap { try? Weights($0) }
        static let usual = given ?? Weights(), isGiven = given != nil
        /// The numbers that a file names, {"vertical": {"chordStretch": 1.6}}, and the usual ones for all others.
        init(_ file: URL) throws {
            func merge(_ own: Any, into all: Any) -> Any {
                guard let own = own as? [String: Any], let all = all as? [String: Any] else { return own }
                return all.merging(own) { merge($1, into: $0) }
            }
            let all = merge(try JSONSerialization.jsonObject(with: Data(contentsOf: file)), into: try JSONSerialization.jsonObject(with: JSONEncoder().encode(Weights())))
            self = try JSONDecoder().decode(Weights.self, from: JSONSerialization.data(withJSONObject: all))
        }
        init() {}
        /// No stretching: opening the hand costs, moving it does not. The thumb and the fifth finger lie on black keys as on white ones, and octaves take 1 and 5.
        static let loose: Weights = {
            var own = usual
            (own.vertical.thumbBlackLearned, own.vertical.thumbBlackAvoid, own.vertical.pinkyBlack, own.vertical.octave14SmallPenalty, own.vertical.octave14MediumPenalty) = (0, 0, 0, 400, 400)
            (own.horizontal.crossThumbBlackLearned, own.horizontal.crossThumbBlackAvoid, own.horizontal.doubleOctaveSameShapePenalty) = (0, 0, 0)
            (own.horizontal.stretchDeviation, own.horizontal.stretchLinear, own.horizontal.fastWideStretch, own.horizontal.shiftCost, own.likely) = (5, 1.5, 15, 0.6, 5)
            return own
        }()
    }

    // MARK: The network

    /// 108 inputs a note, 96 cells in each direction, 25 outputs: from each finger to each.
    final class Model {
        static let shared = Bundle.main.url(forResource: "Fingers-v1", withExtension: "bin").flatMap { try? Data(contentsOf: $0) }.flatMap(Model.init)
        private struct Dense { var weights: [Double], bias: [Double], columns: Int }
        private static let width = 96, inputs = 108, rows = 384
        private let forward: Dense, backward: Dense, output: Dense

        init?(_ data: Data) {
            guard data.count == 24 + 2 * Self.rows * (Self.inputs + Self.width + 8) + 25 * (2 * Self.width + 8), data.prefix(4) == Data("FCRF".utf8) else { return nil }
            var at = data.startIndex + 24
            func dense(_ columns: Int, _ rows: Int) -> Dense {
                func number(_ index: Int) -> Double { Double(Float(bitPattern: UInt32(littleEndian: data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: at - data.startIndex + 4 * index, as: UInt32.self) }))) }
                let scales = (0..<rows).map(number), bias = (rows..<2 * rows).map(number), first = at + 8 * rows
                // As the original keeps them: numbers of 32 bits.
                let weights = (0..<rows * columns).map { Double(Float(scales[$0 / columns] * Double(Int8(bitPattern: data[first + $0])))) }
                at = first + weights.count
                return Dense(weights: weights, bias: bias, columns: columns)
            }
            (forward, backward, output) = (dense(Self.inputs + Self.width, Self.rows), dense(Self.inputs + Self.width, Self.rows), dense(2 * Self.width, 25))
        }

        private func times(_ layer: Dense, _ input: [Double]) -> [Double] {
            var out = [Double](repeating: 0, count: layer.bias.count)
            vDSP_mmulD(layer.weights, 1, input, 1, &out, 1, vDSP_Length(out.count), 1, vDSP_Length(layer.columns))
            return vDSP.add(out, layer.bias)
        }

        private func run(_ layer: Dense, _ x: [[Double]], isBack: Bool, _ state: inout [[Double]]) {
            func sigmoid(_ x: Double) -> Double { 1 / (1 + exp(-x)) }
            let width = Self.width
            var cell = [Float](repeating: 0, count: width), hidden = [Double](repeating: 0, count: width)
            for index in isBack ? Array(x.indices.reversed()) : Array(x.indices) {
                let gates = times(layer, x[index] + hidden).map { Double(Float($0)) }
                for j in 0..<width {
                    cell[j] = Float(sigmoid(gates[j + width]) * Double(cell[j]) + sigmoid(gates[j]) * tanh(gates[j + 2 * width]))
                    hidden[j] = Double(Float(sigmoid(gates[j + 3 * width]) * tanh(Double(cell[j]))))
                    state[index][j + (isBack ? width : 0)] = hidden[j]
                }
            }
        }

        /// The notes of one hand in the order of the chain, with how likely each finger is after each.
        struct Chain { let ids: [Int], factors: [[Double]] }

        func chain(_ strikes: [Strike]) -> Chain {
            let isLeft = strikes.first?.isLeft ?? false, sign = isLeft ? -1 : 1
            let all = strikes.flatMap { strike in strike.notes.map { (note: $0, on: strike.on, lasts: max(strike.isGrace ? 0.08 : 0.1, $0.seconds)) } }.sorted { ($0.on, sign * $0.note.key) < ($1.on, sign * $1.note.key) }
            guard !all.isEmpty else { return Chain(ids: [], factors: []) }
            let x = Self.features(all.map(\.note.key), all.map(\.on), all.map(\.lasts), sign)
            var state = Array(repeating: [Double](repeating: 0, count: 2 * Self.width), count: x.count)
            run(forward, x, isBack: false, &state)
            run(backward, x, isBack: true, &state)
            return Chain(ids: all.map(\.note.id), factors: state.map { own in
                let out = times(output, own).map { Double(Float($0)) }, most = out.max()!
                return out.map { Double(Float(exp($0 - most))) }
            })
        }

        private static func features(_ keys: [Int], _ time: [Double], _ lasts: [Double], _ sign: Int) -> [[Double]] {
            func unit(_ x: Double) -> Double { min(1, max(-1, x)) }
            let count = keys.count, pitch = keys.map { Double(sign * $0) }, black = keys.map { isBlack($0) ? 1 : 0 }, places = keys.indices.map { sign * (2 * white(keys[$0]) + black[$0]) }
            var out = Array(repeating: [Double](repeating: 0, count: inputs), count: count), first = 0, last = 0
            for i in 0..<count {
                if i == 0 || time[i] != time[i - 1] {
                    (first, last) = (i, i)
                    while last + 1 < count, time[last + 1] == time[i] { last += 1 }
                }
                var x = out[i]
                x.replaceSubrange(0..<8, with: [1, Double(black[i]), unit(lasts[i]), Double(sign), Double(i - first) / 4, Double(last - i) / 4, unit((pitch[i] - pitch[first]) / 12), unit((pitch[last] - pitch[i]) / 12)])
                for (side, way) in [-1, 1].enumerated() {
                    let j = i + way
                    guard j >= 0, j < count else { continue }
                    let off = 8 + 28 * side, delta = places[j] - places[i], between = abs(time[j] - time[i]), gap = between - lasts[min(i, j)]
                    x.replaceSubrange(off..<off + 7, with: [1, unit(between), between == 0 ? 1 : 0, unit(2 * gap) / 2, unit(Double(delta) / 14), Double(delta.signum()), Double(black[j])])
                    x[off + 16 + min(9, max(-9, delta))] = 1
                    var low = delta, high = delta, lower = 0, higher = 0, equal = 0, held = 0, leastHeld = Int.max, mostHeld = Int.min, elapsed = 0.0
                    for k in 1...5 {
                        let other = i + way * k
                        var reach = 0
                        if other >= 0, other < count {
                            let distance = places[other] - places[i]
                            (low, high) = (min(low, distance), max(high, distance))
                            if distance < 0 { lower += 1 } else if distance > 0 { higher += 1 } else { equal += 1 }
                            elapsed = abs(time[i] - time[other])
                            if elapsed > 0.001, elapsed - lasts[min(i, other)] < -0.001 { (held, reach) = (held + 1, distance) }
                        }
                        (leastHeld, mostHeld) = (min(leastHeld, reach), max(mostHeld, reach))
                    }
                    (x[off + 26], x[off + 27]) = (unit(Double(low) / 14), unit(Double(high) / 14))
                    let difference = lasts[j] - lasts[i]
                    x.replaceSubrange(64 + 14 * side..<78 + 14 * side, with: [Double(lower) / 5, Double(higher) / 5, Double(equal) / 5, min(abs(Double(delta)) / 14, 2), gap > 0.001 ? 1 : 0, gap < -0.001 ? 1 : 0, Double(min(held, 4)) / 4,
                                                                               unit(Double(leastHeld) / 14), unit(Double(mostHeld) / 14), unit(elapsed / 2), unit(lasts[j]), abs(difference) > 0.001 ? (difference > 0 ? 1 : -1) : 0,
                                                                               between / (between + lasts[i]), between / (between + lasts[j])])
                    for k in 0..<8 { let away = (Double(delta) - Double(4 * k - 14)) / 4; x[92 + 8 * side + k] = exp(-away * away) }
                }
                out[i] = x.map { Double(Float($0)) }
            }
            return out
        }

        /// How likely each finger is on each note, whatever the others take.
        func shares(_ chain: Chain) -> [Int: [Double]] {
            func even(_ v: [Double]) -> [Double] { let sum = v.reduce(0, +); return v.map { $0 / sum } }
            var alpha = [Double](repeating: 1, count: 5), beta = alpha, before: [[Double]] = [], out: [Int: [Double]] = [:]
            for own in chain.factors {
                alpha = even((0..<5).map { j in (0..<5).reduce(0) { $0 + alpha[$1] * own[5 * $1 + j] } })
                before.append(alpha.map { Double(Float($0)) })
            }
            for (t, own) in chain.factors.enumerated().reversed() {
                out[chain.ids[t]] = even((0..<5).map { before[t][$0] * beta[$0] })
                beta = even((0..<5).map { i in (0..<5).reduce(0) { $0 + beta[$1] * own[5 * i + $1] } })
            }
            return out
        }

        /// How likely these fingers are, all of them together: the mean of the logarithms, note by note, each after those before it.
        func score(_ chain: Chain, _ fingers: [Int: Int]) -> Double {
            var alpha = [Double](repeating: 1, count: 5), sum = 0.0, before: Int?
            for (t, own) in chain.factors.enumerated() {
                let next = (0..<5).map { j in (0..<5).reduce(0) { $0 + alpha[$1] * own[5 * $1 + j] } }, all = next.reduce(0, +)
                (alpha, sum) = (next.map { $0 / all }, sum - Foundation.log(all))
                guard let finger = fingers[chain.ids[t]] else { return -.infinity }
                sum += Foundation.log(max(1e-12, before.map { own[5 * ($0 - 1) + finger - 1] } ?? (0..<5).reduce(0) { $0 + own[5 * $1 + finger - 1] }))
                before = finger
            }
            return chain.ids.isEmpty ? 0 : sum / Double(chain.ids.count)
        }
    }

    // MARK: The way of least effort

    fileprivate final class Solver {
        private let hand: Hand, v: Weights.Vertical, h: Weights.Horizontal, likely: Double, size: Double
        /// More than any stretch costs: a hand cannot do it.
        private static let never = 1e6
        private static let strength = [0, 1.1, 1, 1.1, 0.9, 0.8], ease = [0, 0.3, 1, 1.1, 0.8, 0.7], rest = [0, -2.2, -1, 0, 1, 2], middle = [0, -2.3, -1.1, -0.1, 0.85, 1.9]
        private static let shapes: [[[Int]]] = (0...5).map { count in (0..<32).filter { $0.nonzeroBitCount == count }.map { bits in (1...5).filter { bits & 1 << ($0 - 1) != 0 } }.sorted { $0.lexicographicallyPrecedes($1) } }
        private var poses: [[Int32]: Pose] = [:]

        init(_ hand: Hand, _ weights: Weights) { (self.hand, v, h, likely, size) = (hand, weights.vertical, weights.horizontal, weights.likely, hand.size) }

        private func most(_ a: Int, _ b: Int) -> Double { min(comfort(a, b), Fingers.ceilings[a][b] * hand.most / 7) }
        private func comfort(_ a: Int, _ b: Int) -> Double { Fingers.spans[a][b] * size }
        /// Between the sizes of the original: small 0.82, middle 1, large 1.18.
        private func between(_ small: Double, _ middle: Double, _ large: Double) -> Double {
            let part = max(-1.0, min(1.0, (size - 1) / 0.18))
            return part < 0 ? middle - part * (small - middle) : middle + part * (large - middle)
        }

        func solve(_ strikes: [Strike], _ model: Model?) -> [Int: Int] {
            var out: [Int: Int] = [:]
            let zones = zones(strikes)
            for isLeft in [false, true] {
                let own = strikes.indices.filter { strikes[$0].isLeft == isLeft }
                guard !own.isEmpty else { continue }
                let shares = model.map { $0.shares($0.chain(own.map { strikes[$0] })) } ?? [:]
                for (_, phrase) in Dictionary(grouping: own, by: { strikes[$0].phrase }) { path(phrase.map { strikes[$0] }, shares, phrase.map { zones[$0] }, &out) }
            }
            return out
        }

        /// The fingers for so many notes, from the lowest up.
        private func shapes(_ strike: Strike) -> [[Int]] {
            let count = strike.notes.count, keys = strike.isLeft ? strike.notes.map(\.key).reversed() : strike.notes.map(\.key)
            var all: [[Int]]
            if count <= 5 { all = Self.shapes[count] } else {
                all = count == 6 ? (abs(keys[1] - keys[0]) <= 2 ? [[1, 1, 2, 3, 4, 5]] : []) + (abs(keys[5] - keys[4]) <= 2 ? [[1, 2, 3, 4, 5, 5]] : []) : []
                if all.isEmpty { all = [[1] + (0..<count - 2).map { 2 + $0 * 3 / (count - 2) } + [5]] }
            }
            return strike.isLeft ? all.map { $0.reversed() } : all
        }

        // MARK: One position

        private func load(_ distance: Double, _ comfort: Double) -> Double { pow(min(1, distance / comfort), 8) }

        /// Two fingers at the same time.
        private func pair(_ fA: Int, _ posA: Double, _ fB: Int, _ posB: Double, _ shape: Double = 1, halfSteps: Int = .max) -> (cost: Double, isTooWide: Bool) {
            let distance = abs(posB - posA), stretch = between(1.25, 1, 0.75)
            if fA == fB { return (fA == 1 || fA == 5) && halfSteps <= 2 && distance <= 1.5 ? (v.doubleStopBase, false) : (Self.never + distance, true) }
            if distance > hand.most + 1e-6 { return (Self.never + (distance - hand.most) * 1000 + Double(5 - abs(fB - fA)) * 100, true) }
            let most = most(fA, fB), low = min(fA, fB), high = max(fA, fB), isTooWide = distance > most + 1e-6
            var cost = isTooWide ? max(v.overSpanBase, v.heldStealPenalty * 2) + (distance - most) * (v.overSpanSlope + v.overSpanTiebreaker) : 0
            if low == 1, high == 4, distance > 5.8 {
                let t = min(1, (distance - 5.8) / 1.2)
                cost += between(v.octave14SmallPenalty, v.octave14MediumPenalty, hand.isLoose ? v.octave14MediumPenalty : 0) * t * t * t * shape
            }
            cost += (low > 1 ? v.nonThumbLoad : v.thumbLoad) * load(distance, comfort(fA, fB)) * shape * stretch
            if high - low == 1, low >= 2, distance / size > v.chordAdjThreshold { cost += v.chordStretchAdj * (distance / size - v.chordAdjThreshold) * shape * stretch }
            let more = distance - Double(high - low) * size
            if more > v.chordNaturalThreshold { cost += v.chordStretch * (more - v.chordNaturalThreshold) * shape * stretch } else if more < -v.chordCrampThreshold { cost += v.chordCramp * (-v.chordCrampThreshold - more) * shape }
            return (cost, isTooWide)
        }

        /// A finger that lies on the wrong side of one that holds.
        private func inverted(_ fA: Int, _ posA: Double, _ fB: Int, _ posB: Double) -> (cost: Double, isTooWide: Bool) {
            guard fA > fB && posA < posB - 0.5 || fA < fB && posA > posB + 0.5 else { return (0, false) }
            let distance = abs(posA - posB)
            return min(fA, fB) != 1 || max(fA, fB) == 5 || distance > h.crossMax * size ? (Self.never + distance, true) : (v.heldInversionThumb, false)
        }

        /// The usual shapes of triads, sevenths and chords of an octave.
        private func voicing(_ strike: Strike, _ fingers: [Int], _ isHolding: Bool) -> Double {
            let count = strike.notes.count
            guard (2...4).contains(count), v.chordVoicingScale > 0 else { return 0 }
            let keys = strike.isLeft ? strike.notes.map(\.key).reversed() : strike.notes.map(\.key), own = strike.isLeft ? fingers.reversed() : fingers
            let wide = abs(keys[count - 1] - keys[0]), scale = v.chordVoicingScale * (isHolding ? v.chordHeldAttenuation : 1), outer = v.chordOuterFramePenalty, inner = v.chordInnerVoicingPenalty, isFramed = own[0] == 1 && own[count - 1] == 5
            let gaps = zip(keys, keys.dropFirst()).map { abs($1 - $0) }
            if count == 2 { return wide <= 4 && isFramed ? scale * outer : 0 }
            if count == 3 {
                guard (6...12).contains(wide) else { return 0 }
                let loose = scale * (isFramed ? inner : inner + outer * 0.6)
                if wide <= 9 {
                    switch (gaps[0], gaps[1]) {
                    case (3...4, 3...4): return scale * (!isFramed ? outer : own[1] != 3 ? inner : 0)
                    case (3...4, 5...6): return own == [1, 2, 5] ? 0 : loose
                    case (5...6, 3...4):
                        let isBlackBelow = strike.isLeft && isBlack(keys[2]) && !isBlack(keys[1]) && !isBlack(keys[0])
                        return own == [1, 3, 5] || isBlackBelow && own == [1, 2, 5] ? 0 : loose
                    default: return 0
                    }
                }
                guard isFramed else { return scale * outer }
                let places = keys.map { place($0, strike.isLeft) }, ratio = (places[1] - places[0]) / max(1e-6, places[2] - places[0])
                if ratio < 0.46 { return scale * (own[1] == 2 ? 0 : own[1] == 3 ? inner * 0.7 : inner) }
                if ratio <= 0.68 { return scale * (own[1] == 3 ? 0 : own[1] == 2 ? inner * 0.45 : inner) }
                return scale * (own[1] == 4 ? 0 : own[1] == 3 ? inner * 0.6 : inner)
            }
            guard (8...12).contains(wide) else { return 0 }
            var cost = isFramed ? 0 : outer
            let (a, b, c) = (gaps[0], gaps[1], gaps[2])
            if wide == 12, max(a, b, c) >= 5 {
                var isFine = true
                if c >= 5, c > b, c > a { isFine = own == [1, 2, 3, 5] } else if b >= 5, b > a, b > c { isFine = own == [1, 2, 4, 5] } else if a >= 5, a > b, a > c {
                    isFine = strike.isLeft ? own == [1, 2, 3, 5] || !keys.contains(where: isBlack) && own == [1, 2, 4, 5] : own == [1, 2, 4, 5] || isBlack(keys[1]) && own == [1, 3, 4, 5]
                }
                return scale * (cost + (isFine ? 0 : inner))
            }
            if c <= 2 { if own != [1, 2, 4, 5] { cost += own == [1, 2, 3, 5] ? inner * 0.75 : inner } } else if b <= 2 { if own != [1, 2, 3, 5] { cost += own == [1, 2, 4, 5] ? inner * 0.75 : inner } } else if a <= 2 {
                if own != [1, 2, 3, 5], !(strike.isLeft && b >= 4 && own == [1, 2, 4, 5]) { cost += own == [1, 2, 4, 5] ? inner * 0.65 : inner }
            } else if [a, b, c].allSatisfy({ (3...4).contains($0) }), own != [1, 2, 3, 5] { cost += own == [1, 2, 4, 5] ? inner * 0.5 : inner }
            return scale * cost
        }

        /// What it costs to strike these keys with these fingers, while others hold.
        private func position(_ strike: Strike, _ fingers: [Int], _ held: [(finger: Int, key: Int)]) -> (cost: Double, isTooWide: Bool) {
            let notes = strike.notes, count = notes.count, isLeft = strike.isLeft, wide = count > 1 ? notes[count - 1].key - notes[0].key : 0, isFrame = count >= 3 && wide >= 5
            let support = Double((count - 1) * wide) / v.depthSpan, depth = 1 / (1 + support * support)
            var cost = 0.0, isTooWide = false, contacts: [(finger: Int, place: Double, isBlack: Bool)] = []
            func add(_ own: (cost: Double, isTooWide: Bool)) { cost += own.cost; if own.isTooWide { isTooWide = true } }
            for i in 0..<count {
                let key = notes[i].key, f = fingers[i], own = place(key, isLeft)
                contacts.append((f, own, isBlack(key)))
                if let other = held.first(where: { $0.finger == f }), other.key != key { cost += v.heldStealPenalty }
                for other in held where other.finger != f {
                    let there = place(other.key, isLeft)
                    add(pair(other.finger, there, f, own, v.heldShapeWeight))
                    add(inverted(f, own, other.finger, there))
                }
                if f == 4 { cost += v.finger4 }
                if f == 5 { cost += v.finger5 }
                if isBlack(key) {
                    if f == 1 { cost += isFrame && i == (isLeft ? count - 1 : 0) ? v.thumbBlackLearned : v.thumbBlackLearned + (v.thumbBlackAvoid - v.thumbBlackLearned) * depth }
                    if f == 5 { cost += v.pinkyBlack * (isFrame && i == (isLeft ? 0 : count - 1) ? 0.15 : depth) }
                }
                if (3...4).contains(count), i > 0, f > 1, fingers[i - 1] > 1 {
                    let strain = Double(key - notes[i - 1].key) - Double(abs(f - fingers[i - 1])) * v.fingerSpacing
                    cost += v.spacingWeight * strain * strain
                }
                for j in i + 1..<max(i + 1, count) { add(pair(f, own, fingers[j], place(notes[j].key, isLeft), halfSteps: abs(notes[j].key - key))) }
            }
            for a in held.indices {
                for b in a + 1..<max(a + 1, held.count) {
                    let (one, two) = (place(held[a].key, isLeft), place(held[b].key, isLeft))
                    add(pair(held[a].finger, one, held[b].finger, two, v.heldShapeWeight))
                    add(inverted(held[a].finger, one, held[b].finger, two))
                }
            }
            for own in held where !(0..<count).contains(where: { fingers[$0] == own.finger && notes[$0].key == own.key }) { contacts.append((own.finger, place(own.key, isLeft), isBlack(own.key))) }
            let pose = pose(contacts)
            if pose.isFine { cost += pose.crowding + max(0, pose.comfort - pose.crowding) * 0.15 } else { add((Self.never + pose.excess, true)) }
            return (cost + voicing(strike, fingers, !held.isEmpty), isTooWide)
        }

        // MARK: Where the palm lies

        private struct Pose { var isFine = true, excess = 0.0, crowding = 0.0, comfort = 0.0 }
        private struct Contact { let finger: Int, x: Double, y: Double, ox: Double, oy: Double, reach: Double }
        private static let lengths = [0.0, 59, 75, 83, 78, 64], whiteTips = [0.0, 148, 126, 116, 124, 141], blackTips = [0.0, 108, 96, 90, 95, 105]
        private static let widths: [(middle: Double, tip: Double)] = [(0, 0), (6.2, 5.2), (4.9, 4), (5.1, 4.2), (4.7, 3.8), (4, 3.3)]
        private static let angles: [ClosedRange<Double>] = [0...0, -1.52...0.72, -0.95...0.65, -0.72...0.72, -0.62...0.78, -0.55...1.15], restAngles = [0.0, -0.58, -0.14, 0, 0.14, 0.28]

        /// Whether all these fingers can lie on their keys together, and how easily: the palm is moved and turned until it is best.
        private func pose(_ contacts: [(finger: Int, place: Double, isBlack: Bool)]) -> Pose {
            guard !contacts.isEmpty else { return Pose() }
            var isHard = false, more = 0.0
            for i in contacts.indices {
                for j in i + 1..<max(i + 1, contacts.count) {
                    let (a, b) = (contacts[i], contacts[j]), distance = abs(a.place - b.place)
                    if distance > hand.most + 1e-6 { (isHard, more) = (true, more + (distance - hand.most) * 1000) }
                    guard a.finger > b.finger && a.place < b.place - 0.5 || a.finger < b.finger && a.place > b.place + 0.5 else { continue }
                    if contacts.count >= 3 || min(a.finger, b.finger) != 1 || max(a.finger, b.finger) == 5 || distance > h.crossMax * size { (isHard, more) = (true, more + distance + 10) }
                }
            }
            var own = settled(contacts)
            if isHard { (own.isFine, own.excess) = (false, own.excess + more) }
            return own
        }

        private func settled(_ contacts: [(finger: Int, place: Double, isBlack: Bool)]) -> Pose {
            let points = contacts.map { (finger: $0.finger, x: $0.place * 23.5, y: (($0.isBlack ? Self.blackTips : Self.whiteTips)[$0.finger] - 173) * 23.5 / 24) }.sorted { ($0.x, $0.finger) < ($1.x, $1.finger) }
            let base = points[0].x, name = points.flatMap { [Int32($0.finger), Int32((($0.x - base) * 10).rounded()), Int32(($0.y * 10).rounded())] }
            if let known = poses[name] { return known }
            let open = max(-0.1, min(0.85, (points.last!.x - base - 92 * size) / (95 * size)))
            let all = points.map { point -> Contact in
                let origin: (Double, Double) = switch point.finger { case 1: (-18, 49); case 2: (-(21 + open * 4.5), 3.5); case 3: (0, 0); case 4: (20 + open * 4.5, 4.5); default: (38 + open * 11, 12.5) }
                return Contact(finger: point.finger, x: point.x - base, y: point.y, ox: origin.0 * size, oy: origin.1 * size, reach: (Self.lengths[point.finger] + (point.finger == 1 ? 41 : 0)) * size)
            }
            func seen(_ own: Contact, _ x: Double, _ y: Double, _ cosine: Double, _ sine: Double) -> (ratio: Double, forward: Double, angle: Double) {
                let dx = own.x - (x + own.ox * cosine - own.oy * sine), dy = own.y - (y + own.ox * sine + own.oy * cosine), forward = dx * sine - dy * cosine
                return ((dx * dx + dy * dy).squareRoot() / own.reach, forward, atan2(dx * cosine + dy * sine, max(1e-3, forward)))
            }
            func effort(_ x: Double, _ y: Double, _ angle: Double) -> Double {
                let turn = angle * .pi / 180, cosine = cos(turn), sine = sin(turn), lift = y / (10 * size)
                var sum = 0.02 * (angle / 10) * (angle / 10) + 0.005 * lift * lift
                for own in all {
                    let (ratio, forward, ray) = seen(own, x, y, cosine, sine), bounds = Self.angles[own.finger]
                    if ratio > 1 { sum += 1000 * (ratio - 1) * (ratio - 1) }
                    sum += (ratio - 0.78) * (ratio - 0.78)
                    if forward < 4 * size { let less = (4 * size - forward) / (10 * size); sum += 200 * less * less }
                    if ray < bounds.lowerBound || ray > bounds.upperBound {
                        let over = ray < bounds.lowerBound ? bounds.lowerBound - ray : ray - bounds.upperBound
                        sum += 15 * over + 400 * over * over
                    } else { let off = ray - Self.restAngles[own.finger]; sum += 0.15 * off * off }
                }
                return sum
            }
            let count = Double(all.count), low = -38 * size, high = 24 * size
            var x = all.reduce(0) { $0 + $1.x - $1.ox } / count, y = max(low, min(high, all.reduce(0) { $0 + $1.y - $1.oy + 0.65 * $1.reach } / count)), angle = 0.0, best = effort(x, y, angle)
            for (sx, sy, sa) in [(12.0, 10.0, 10.0), (5, 4, 4), (2, 1.5, 1.5), (0.7, 0.5, 0.5)] {
                for way in [-1.0, 1] { let next = x + way * sx * size, cost = effort(next, y, angle); if cost < best { (best, x) = (cost, next) } }
                for way in [-1.0, 1] { let next = max(low, min(high, y + way * sy * size)), cost = effort(x, next, angle); if cost < best { (best, y) = (cost, next) } }
                for way in [-1.0, 1] { let next = max(-30, min(30, angle + way * sa)), cost = effort(x, y, next); if cost < best { (best, angle) = (cost, next) } }
            }
            let turn = angle * .pi / 180, cosine = cos(turn), sine = sin(turn)
            var out = Pose()
            for own in all {
                let (ratio, forward, ray) = seen(own, x, y, cosine, sine), bounds = Self.angles[own.finger]
                if ratio > 1.02 { (out.isFine, out.excess) = (false, out.excess + (ratio - 1.02) * 100) }
                if forward < 4 * size { (out.isFine, out.excess) = (false, out.excess + (4 * size - forward) * 2) }
                if ray < bounds.lowerBound { (out.isFine, out.excess) = (false, out.excess + (bounds.lowerBound - ray) * 50) } else if ray > bounds.upperBound { (out.isFine, out.excess) = (false, out.excess + (ray - bounds.upperBound) * 50) }
            }
            let sorted = all.enumerated().sorted { ($0.element.finger, $0.offset) < ($1.element.finger, $1.offset) }.map(\.element)
            for (a, b) in zip(sorted, sorted.dropFirst()) where b.finger > a.finger {
                if b.finger == a.finger + 1 {
                    let apart = ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot(), least = (Self.widths[a.finger].tip + Self.widths[b.finger].tip) * size
                    if apart < least { let less = (least - apart) / (6 * size); out.crowding += 4 * less + 12 * less * less }
                } else {
                    let least = (a.finger..<b.finger).reduce(0) { $0 + (Self.widths[$1].middle + Self.widths[$1 + 1].middle + 5.8) * size }, less = least - max(0, (b.x - a.x) * cosine + (b.y - a.y) * sine)
                    if less > 0 { let part = less / (8 * size); out.crowding += 4.5 * part + 14 * part * part }
                }
            }
            var splay = 0.0
            for (i, a) in all.enumerated() where a.finger >= 3 {
                for b in all[(i + 1)...] where b.finger > a.finger {
                    let gap = abs((b.x - a.x) * cosine + (b.y - a.y) * sine) / Double(b.finger - a.finger)
                    if gap > 26 * size { let over = (gap - 26 * size) / (12 * size); splay += 0.35 * over * over }
                }
            }
            out.comfort = best + out.crowding + splay
            poses[name] = out
            return out
        }

        // MARK: From one position to the next

        /// The room that a stretched finger gains by taking the near edge of its key.
        private func inset(_ key: Int, _ width: Double) -> Double { max(0, min(1, (width - 129 * size) / 27)) * max(0, min(1, (1 - size) / 0.18)) * (isBlack(key) ? 3.5 : 5) }

        private func step(_ before: Note, _ from: Int, _ key: Int, _ to: Int, _ isLeft: Bool, _ dt: Double, isAlone: Bool, isAir: Bool = false) -> (cost: Double, isCrossing: Bool) {
            let d = place(key, isLeft) - place(before.key, isLeft), far = abs(d), free = dt - 0.5 * min(before.seconds, dt), isNear = far <= h.crossMax
            let isUnder = isNear && d > 0.2 && to == 1 && (2...4).contains(from), isOver = isNear && d < -0.2 && from == 1 && (2...4).contains(to)
            var cost = 0.0
            if from == to {
                if before.key != key { if !(isAir && far > h.crossMax) { cost += h.sameFingerBase + h.sameFingerDist * far + (far + 1) / free * h.sameFingerVelocity } } else if dt < h.sameKeyRepeatFastThreshold { cost += h.sameKeyRepeatFast }
                return (cost, false)
            }
            if isAlone, before.key == key, dt >= h.sameKeyRepeatFastThreshold { cost += h.sameKeyNewFingerSlowPenalty }
            if isUnder || isOver {
                let pivot = Double((isUnder ? from : to) - 3), raised = isBlack(isUnder ? before.key : key), thumb = isBlack(isUnder ? key : before.key), clear = (raised ? 1.0 : 0) - (thumb ? 1 : 0)
                cost += h.crossBase + h.crossOffset * pivot * pivot - clear * (h.crossLift + h.crossLeverage * pivot * (h.pivotDistance - far - (isUnder ? h.underReach : 0)))
                if far > h.crossWideThreshold * size { cost += (far - h.crossWideThreshold * size) * h.crossWideSlope }
                if isUnder, clear < 0 { cost += h.crossThumbBlackAvoid }
            } else if isNear, d > 0.2 && to < from || d < -0.2 && to > from {
                cost += h.awkwardCrossingBase + h.awkwardCrossingDist * far + (min(from, to) == 3 && max(from, to) == 4 ? h.awkward34Extra : 0)
            } else if far > 0.2, d > 0 && to > from || d < 0 && to < from {
                let width = far * 23.5, room = isAlone && abs(key - before.key) <= 12 ? inset(before.key, width) + inset(key, width) : 0, extra = max(0, far - room / 23.5 - most(from, to))
                if extra > 0, dt < h.repositionSec {
                    let reach = 0.5 * h.velocityThreshold * free * free / h.repositionSec, urgency = 1 - (dt / h.repositionSec) * (dt / h.repositionSec)
                    cost += h.fastOverSpanBase * urgency * urgency * extra * extra / (extra * extra + reach * reach)
                }
                cost += h.fastWideStretch * load(far, comfort(from, to)) / (1 + (dt / h.repositionSec) * (dt / h.repositionSec))
                if far <= 4 * size {
                    let off = far - Double(abs(to - from)) * size
                    if off > h.stretchDeviationThreshold { cost += (h.stretchDeviation + h.stretchLinear) * (off - h.stretchDeviationThreshold) } else if -off > h.stretchDeviationThreshold { cost += h.crampLinear * (-off - h.stretchDeviationThreshold) }
                }
            }
            return (cost, isUnder || isOver)
        }

        private func root(_ strike: Strike, _ fingers: [Int]) -> Double { zip(strike.notes, fingers).reduce(0) { $0 + place($1.0.key, strike.isLeft) - Double($1.1 - 1) } / Double(max(1, strike.notes.count)) }

        private func move(_ a: Strike, _ from: [Int], _ b: Strike, _ to: [Int]) -> Double {
            let dt = max(0.05, b.on - a.on), isLeft = b.isLeft, (many, few) = (a.notes.count, b.notes.count), isAlone = many == 1 && few == 1
            var cost = 0.0, isCrossing = false
            if isAlone {
                let own = step(a.notes[0], from[0], b.notes[0].key, to[0], isLeft, dt, isAlone: true)
                (cost, isCrossing) = own
            } else {
                let isChords = many > 1 && few > 1, isApart = isChords && (b.notes[few - 1].key <= a.notes[0].key || b.notes[0].key >= a.notes[many - 1].key)
                var sum = 0.0
                for j in 0..<few {
                    var best = 0
                    if isChords, many == few { best = j } else if isApart { best = Int((Double(j * (many - 1)) / Double(few - 1) + 0.5).rounded(.down)) } else {
                        for i in 1..<max(1, many) where abs(a.notes[i].key - b.notes[j].key) < abs(a.notes[best].key - b.notes[j].key) { best = i }
                    }
                    let own = step(a.notes[best], from[best], b.notes[j].key, to[j], isLeft, dt, isAlone: false, isAir: isChords || dt >= 0.4)
                    sum += own.cost
                    if !isChords, own.isCrossing { isCrossing = true }
                }
                cost += sum / Double(max(1, few)) * h.chordOuterTransitionWeight
                if isChords, many == few {
                    let shift = b.notes[0].key - a.notes[0].key
                    if shift != 0, (0..<few).allSatisfy({ b.notes[$0].key - a.notes[$0].key == shift }) {
                        cost += h.parallelChordShapeShift
                        if from != to, b.notes[few - 1].key - b.notes[0].key < 7, abs(shift) <= 2 { cost += h.parallelChordSameShape }
                    }
                }
                if many == 2, few == 2, dt < 0.45, h.doubleNoteScale > 0 {
                    let spans = [a.notes[1].key - a.notes[0].key, b.notes[1].key - b.notes[0].key], steps = [b.notes[0].key - a.notes[0].key, b.notes[1].key - a.notes[1].key]
                    if steps[0] != 0, steps[1] != 0, steps[0].signum() == steps[1].signum(), abs(steps[0]) <= 2, abs(steps[1]) <= 2 {
                        if spans.allSatisfy({ (3...4).contains($0) }) {
                            if !Set(from).isDisjoint(with: to) { cost += h.doubleThirdReusePenalty * h.doubleNoteScale }
                        } else if spans == [12, 12], size > 0.85 {
                            let (black, next) = (isBlack(a.notes[0].key), isBlack(b.notes[0].key)), (outer, thumb) = isLeft ? (0, 1) : (1, 0)
                            if black != next, !(from[thumb] == 1 && from[outer] == (black ? 4 : 5) && to[thumb] == 1 && to[outer] == (next ? 4 : 5)) { cost += h.doubleOctaveSameShapePenalty * h.doubleNoteScale }
                        }
                    }
                }
                if dt < 0.5 {
                    for i in 0..<many {
                        for j in 0..<few where from[i] == to[j] && a.notes[i].key != b.notes[j].key {
                            let far = abs(place(b.notes[j].key, isLeft) - place(a.notes[i].key, isLeft))
                            if isChords, far > h.crossMax { continue }
                            cost += isChords && from[i] == 1 ? h.chordSameFingerThumbBase + h.chordSameFingerThumbDist * far : h.chordSameFingerOtherBase + h.chordSameFingerOtherDist * far
                        }
                    }
                }
            }
            // How far the whole hand moves.
            let (before, now) = (root(a, from), root(b, to)), shift = abs(now - before)
            var free = isCrossing ? h.shiftFreeCross : h.shiftFreeBase
            if isAlone {
                let gap = to[0] - from[0]
                if isCrossing { free += Double(max(0, abs(gap) - 2)) } else if (now - before) * Double(gap) > 0 { free += min(1, h.spanMobility * shift) * max(0, comfort(from[0], to[0]) - Double(abs(gap))) }
            }
            cost += h.shiftCost * max(0, shift - free)
            let anchor = place(a.notes[0].key, isLeft) - Self.rest[from[0]]
            var speeds = 0.0
            for (note, f) in zip(b.notes, to) {
                let speed = abs(place(note.key, isLeft) - anchor - Self.rest[f]) / (dt + 0.1) / Self.strength[f]
                speeds += isBlack(note.key) ? speed / Self.ease[f] : speed
            }
            cost += h.ergonomicVelocityWeight * speeds / Double(max(1, few))
            return cost + h.velocitySlope * max(0, (isCrossing ? max(0, shift - free) : shift) / (dt + 0.1) - h.velocityThreshold)
        }

        // MARK: The other hand

        /// The keys that the other hand has around each strike.
        private func zones(_ strikes: [Strike]) -> [ClosedRange<Double>?] {
            let spans = strikes.map { strike in strike.notes.map { (from: strike.on - 0.12, to: strike.on + max(0, $0.seconds) + 0.12, place: place($0.key)) } }
            return strikes.map { strike in
                let end = strike.on + max(0, strike.notes.map(\.seconds).max() ?? 0)
                let near = strikes.indices.lazy.filter { strikes[$0].isLeft != strike.isLeft }.flatMap { spans[$0] }.filter { $0.from <= end && $0.to >= strike.on }.map(\.place)
                return near.min().map { $0...near.max()! }
            }
        }

        private func crowded(_ strike: Strike, _ fingers: [Int], _ zone: ClosedRange<Double>?, _ isHolding: Bool) -> Double {
            guard let zone, !strike.notes.isEmpty else { return 0 }
            let way = strike.isLeft ? -1.0 : 1, palm = zip(strike.notes, fingers).reduce(0) { $0 + place($1.0.key) - way * Self.middle[$1.1] * size } / Double(strike.notes.count)
            let over = max(0, max(0, min(palm + 2.2 * size, zone.upperBound) - max(palm - 2.2 * size, zone.lowerBound)) - 0.8)
            return (strike.notes.count == 1 && !isHolding ? 1.4 : 0.7) * over * over
        }

        // MARK: A phrase

        /// What a hand really holds: what is out of reach by now was let go.
        private func holds(_ strikes: [Strike]) -> [[Held]] {
            var gone: Set<Int> = []
            let widest = min(most(1, 5), hand.most)
            return strikes.map { strike in
                let own = strike.notes.map { place($0.key) }
                var low = own.min() ?? .infinity, high = own.max() ?? -.infinity, stays: Set<Int> = []
                for held in strike.held.enumerated().sorted(by: { ($1.element.start, $0.offset) < ($0.element.start, $1.offset) }).map(\.element) {
                    let next = place(held.key), (a, b) = (min(low, next), max(high, next))
                    if b - a > widest + 1e-6 { gone.insert(held.id) } else if !gone.contains(held.id) { stays.insert(held.id); (low, high) = (a, b) }
                }
                return strike.held.filter { stays.contains($0.id) }
            }
        }

        /// Notes of a rolled chord, which may be left to the pedal.
        private func rolled(_ strikes: [Strike]) -> Set<Int> {
            var out: Set<Int> = [], way = 0
            for (a, b) in zip(strikes, strikes.dropFirst()) {
                let dt = b.on - a.on, (low, high) = (a.notes[0].key, a.notes.last!.key), (nextLow, nextHigh) = (b.notes[0].key, b.notes.last!.key)
                guard a.bar == b.bar, dt > 0, dt < 0.08 else { way = 0; continue }
                let isUp = nextLow >= low && nextHigh > high || nextLow > low && nextHigh >= high, isDown = nextHigh <= high && nextLow < low || nextHigh < high && nextLow <= low, now = isUp && !isDown ? 1 : isDown && !isUp ? -1 : 0
                if now != 0, way == 0 || way == now { let held = Set(b.held.map(\.id)); out.formUnion(a.notes.map(\.id).filter(held.contains)) }
                way = now
            }
            return out
        }

        private func path(_ strikes: [Strike], _ shares: [Int: [Double]], _ zones: [ClosedRange<Double>?], _ out: inout [Int: Int]) {
            let held = holds(strikes), common = recurring(strikes), shapes = strikes.map(shapes), last = strikes.count - 1
            // What each shape costs by itself, and beside the network and the other hand.
            var beside: [[Double]] = [], alone: [[Double]] = [], known: [[Int]: [(cost: Double, isTooWide: Bool)]] = [:]
            for (t, strike) in strikes.enumerated() {
                let keys = strike.notes.map(\.key), own = known[keys] ?? shapes[t].map { position(strike, $0, []) }, wanted = common[t]
                known[keys] = own
                beside.append(shapes[t].map { shape in
                    var sum = 0.0
                    for (note, finger) in zip(strike.notes, shape) {
                        guard let share = shares[note.id] else { continue }
                        // The network keeps its answer as a logarithm of 32 bits.
                        let wrong = 1 - exp(min(0, Double(Float(Foundation.log(share[finger - 1])))))
                        sum += wanted.map { (wrong + (finger == $0 ? 0 : 1)) / 2 } ?? wrong
                    }
                    return likely * sum + (wanted.map { shape[0] == $0 ? 0 : v.repeatDeviation } ?? 0) + crowded(strike, shape, zones[t], !held[t].isEmpty)
                })
                let isAnyFine = own.contains { !$0.isTooWide }
                alone.append(own.indices.map { isAnyFine && own[$0].isTooWide ? .infinity : own[$0].cost + beside[t][$0] })
            }
            // Backwards: what comes after each of them at least.
            var moves: [[[Double]]] = Array(repeating: [], count: strikes.count), after = shapes.map { [Double](repeating: 0, count: $0.count) }, next = shapes.map { [Int](repeating: 0, count: $0.count) }
            for t in stride(from: last - 1, through: 0, by: -1) {
                moves[t] = shapes[t].indices.map { a in shapes[t + 1].indices.map { b in alone[t][a] == .infinity || alone[t + 1][b] == .infinity ? .infinity : move(strikes[t], shapes[t][a], strikes[t + 1], shapes[t + 1][b]) } }
                for a in shapes[t].indices {
                    var best = Double.infinity
                    for b in shapes[t + 1].indices { let all = moves[t][a][b] + alone[t + 1][b] + after[t + 1][b]; if all < best { (best, next[t][a]) = (all, b) } }
                    after[t][a] = best
                }
            }
            var chosen: [Int]?
            if held.allSatisfy(\.isEmpty) {
                var index = 0, best = Double.infinity
                for a in shapes[0].indices where alone[0][a] + after[0][a] < best { (best, index) = (alone[0][a] + after[0][a], a) }
                chosen = strikes.indices.map { t in defer { index = next[t][index] }; return index }
            } else {
                let free = rolled(zip(strikes, held).map { strike, held in var own = strike; own.held = held; return own })
                chosen = search(strikes, held, free, shapes, alone, beside, moves, after, most: max(4000, 64 * strikes.count)) ?? beam(strikes, held, free, shapes, alone, beside, moves, after)
            }
            for (t, index) in (chosen ?? []).enumerated() { for (note, finger) in zip(strikes[t].notes, shapes[t][index]) { out[note.id] = finger } }
        }

        /// Any of the fingers that hold may let go: what each choice costs.
        private func releases(_ strike: Strike, _ held: [Held], _ fingers: [Int: Int], _ free: Set<Int>) -> [(held: [(finger: Int, key: Int)], gone: [Int], cost: Double)] {
            let own = held.filter { fingers[$0.id] != nil }
            guard !own.isEmpty else { return [([], [], 0)] }
            var busy: [Int] = []
            for one in own where !busy.contains(fingers[one.id]!) { busy.append(fingers[one.id]!) }
            return (0..<1 << busy.count).map { bits in
                var stay: [(finger: Int, key: Int)] = [], gone: [Int] = [], cost = 0.0
                for one in own {
                    let finger = fingers[one.id]!
                    if bits & 1 << busy.firstIndex(of: finger)! != 0 {
                        gone.append(one.id)
                        cost += (free.contains(one.id) ? 1.8 : 120) + max(0, Double(one.end - strike.tick) / Double(max(1, one.end - one.start)))
                    } else if let index = stay.firstIndex(where: { $0.finger == finger }) { stay[index].key = one.key } else { stay.append((finger, one.key)) }
                }
                return (stay, gone, cost)
            }
        }

        private func joint(_ strike: Strike, _ shape: [Int], _ held: [(finger: Int, key: Int)]) -> Double {
            for (note, finger) in zip(strike.notes, shape) { if let other = held.first(where: { $0.finger == finger }), other.key != note.key { return .infinity } }
            let own = position(strike, shape, held)
            return !held.isEmpty && own.isTooWide ? .infinity : own.cost
        }

        private struct Node { let losses: Int, t: Int, shape: Int, cost: Double, total: Double, parent: Int, held: [Int: Int], state: [Int] }

        /// Which finger holds what the next strike finds held, after this one.
        private func carried(_ strike: Strike, _ shape: [Int], _ before: [Int: Int], _ gone: [Int], _ next: [Held]) -> (held: [Int: Int], names: [Int]) {
            var out: [Int: Int] = [:]
            let names = next.map { one -> Int in
                guard !gone.contains(one.id), let finger = strike.notes.firstIndex(where: { $0.id == one.id }).map({ shape[$0] }) ?? before[one.id] else { return 0 }
                out[one.id] = finger
                return finger
            }
            return (out, names)
        }

        /// The best way through a phrase in which fingers hold: the one that lets go least, and of these the easiest. Nothing where it takes too many steps.
        private func search(_ strikes: [Strike], _ held: [[Held]], _ free: Set<Int>, _ shapes: [[[Int]]], _ alone: [[Double]], _ beside: [[Double]], _ moves: [[[Double]]], _ after: [[Double]], most: Int) -> [Int]? {
            var nodes: [Node] = [], heap: [Int] = [], best = Array(repeating: [[Int]: Int](), count: strikes.count), steps = 0
            func isLess(_ a: Int, _ b: Int) -> Bool {
                let (a, b) = (nodes[a], nodes[b])
                return a.losses != b.losses ? a.losses < b.losses : a.total != b.total ? a.total < b.total : a.t != b.t ? a.t > b.t : a.cost < b.cost
            }
            func push(_ node: Node) {
                if let old = best[node.t][node.state], nodes[old].losses < node.losses || nodes[old].losses == node.losses && nodes[old].cost <= node.cost { return }
                best[node.t][node.state] = nodes.count
                heap.append(nodes.count)
                nodes.append(node)
                var i = heap.count - 1
                while i > 0, isLess(heap[i], heap[(i - 1) / 2]) { heap.swapAt(i, (i - 1) / 2); i = (i - 1) / 2 }
            }
            func pop() -> Int {
                let top = heap[0], last = heap.removeLast()
                guard !heap.isEmpty else { return top }
                heap[0] = last
                var i = 0
                while true {
                    var least = i
                    for child in [2 * i + 1, 2 * i + 2] where child < heap.count && isLess(heap[child], heap[least]) { least = child }
                    if least == i { return top }
                    heap.swapAt(i, least)
                    i = least
                }
            }
            func add(_ t: Int, _ index: Int, _ losses: Int, _ cost: Double, _ parent: Int, _ before: [Int: Int], _ gone: [Int]) {
                let own = t + 1 < strikes.count ? carried(strikes[t], shapes[t][index], before, gone, held[t + 1]) : ([:], [])
                push(Node(losses: losses, t: t, shape: index, cost: cost, total: cost + after[t][index], parent: parent, held: own.0, state: [index] + own.1))
            }
            for index in shapes[0].indices where alone[0][index].isFinite { add(0, index, 0, alone[0][index], -1, [:], []) }
            while !heap.isEmpty {
                let number = pop(), node = nodes[number]
                guard best[node.t][node.state] == number else { continue }
                if node.t == strikes.count - 1 {
                    var out = Array(repeating: 0, count: strikes.count), at = number
                    while at >= 0 { out[nodes[at].t] = nodes[at].shape; at = nodes[at].parent }
                    return out
                }
                steps += 1
                if steps > most { return nil }
                let t = node.t + 1
                for own in releases(strikes[t], held[t], node.held, free) {
                    for index in shapes[t].indices where alone[t][index].isFinite {
                        let here = own.held.isEmpty ? alone[t][index] : joint(strikes[t], shapes[t][index], own.held) + beside[t][index]
                        guard here.isFinite else { continue }
                        add(t, index, node.losses + own.gone.count, node.cost + here + moves[node.t][node.shape][index] + own.cost, number, node.held, own.gone)
                    }
                }
            }
            return nil
        }

        /// The same with the 28 best ways at each strike.
        private func beam(_ strikes: [Strike], _ held: [[Held]], _ free: Set<Int>, _ shapes: [[[Int]]], _ alone: [[Double]], _ beside: [[Double]], _ moves: [[[Double]]], _ after: [[Double]]) -> [Int]? {
            var layers: [[Node]] = []
            for t in strikes.indices {
                var next: [Node] = []
                for (number, before) in (t == 0 ? [nil] : layers[t - 1].map { Optional($0) }).enumerated() {
                    for own in releases(strikes[t], held[t], before?.held ?? [:], free) {
                        for index in shapes[t].indices where alone[t][index].isFinite {
                            let here = joint(strikes[t], shapes[t][index], own.held)
                            guard here.isFinite else { continue }
                            let cost = (before?.cost ?? 0) + here + beside[t][index] + (before.map { moves[t - 1][$0.shape][index] } ?? 0) + own.cost
                            let state = t + 1 < strikes.count ? carried(strikes[t], shapes[t][index], before?.held ?? [:], own.gone, held[t + 1]) : ([:], [])
                            next.append(Node(losses: (before?.losses ?? 0) + own.gone.count, t: t, shape: index, cost: cost, total: cost + after[t][index], parent: before == nil ? -1 : number, held: state.0, state: [index] + state.1))
                        }
                    }
                }
                var seen: Set<[Int]> = [], kept: [Node] = []
                for node in next.enumerated().sorted(by: { ($0.element.losses, $0.element.total, $0.element.cost, $0.offset) < ($1.element.losses, $1.element.total, $1.element.cost, $1.offset) }).map(\.element) where kept.count < 28 && seen.insert(node.state).inserted { kept.append(node) }
                layers.append(kept)
            }
            guard let end = layers.last, !end.isEmpty else { return nil }
            var at = 0
            for i in end.indices.dropFirst() where end[i].losses == end[at].losses && end[i].cost < end[at].cost { at = i }
            var out: [Int] = []
            for layer in layers.reversed() { out.append(layer[at].shape); at = layer[at].parent }
            return out.reversed()
        }

        // MARK: Runs that come again

        /// Up or down by single notes that follow each other: 1, -1, or 0 for anything else.
        private func way(_ a: Strike, _ b: Strike) -> Int {
            guard a.notes.count == 1, b.notes.count == 1, !a.isGrace, !b.isGrace, a.held.isEmpty, b.held.isEmpty else { return 0 }
            let (from, to) = (a.notes[0], b.notes[0])
            guard from.voice == to.voice, !from.isTiedOn, a.tick + from.end - from.start == b.tick else { return 0 }
            return (to.key - from.key).signum()
        }

        /// The fingers for a run that repeats itself an octave farther, or goes back the way it came: the same each time.
        private func recurring(_ strikes: [Strike]) -> [Int?] {
            var out: [Int?] = Array(repeating: nil, count: strikes.count), start = 0
            while start < strikes.count - 1 {
                let dir = way(strikes[start], strikes[start + 1])
                guard dir != 0 else { start += 1; continue }
                var end = start + 1
                while end + 1 < strikes.count, way(strikes[end], strikes[end + 1]) == dir { end += 1 }
                let first = start, length = end - first
                start = end
                func key(_ i: Int) -> Int { strikes[first + i].notes[0].key }
                guard length >= 2 else { continue }
                var period: Int?
                let whole = key(length) - key(0), octaves = whole / 12
                if octaves != 0, whole % 12 == 0, length % octaves == 0 {
                    let own = length / abs(octaves)
                    if own >= 2, (own...length).allSatisfy({ key($0) - key($0 - own) == 12 * octaves.signum() }) { period = own }
                }
                let isBack = end + length < strikes.count && (1...length).allSatisfy { way(strikes[end + $0 - 1], strikes[end + $0]) == -dir && key(length + $0) == key(length - $0) }
                if isBack { start += length }
                if !isBack, period == nil || period == length { continue }
                for (i, finger) in same(Array(strikes[first...start]), period, length).enumerated() { if let finger { out[first + i] = finger } }
            }
            return out
        }

        private func same(_ run: [Strike], _ octave: Int?, _ length: Int) -> [Int?] {
            let period = octave ?? length, join = period + 1, zero = [Double](repeating: 0, count: 5), slots = run.indices.map { t -> Int in
                let i = min(t, 2 * length - t)
                return i == 0 ? 0 : i == length ? period : i % period == 0 ? join : i % period
            }
            var visits = [Int](repeating: 0, count: period + 2), own = Array(repeating: zero, count: period + 2), edges = Array(repeating: Array(repeating: zero, count: 5), count: period), into = Array(repeating: zero, count: 5), from = into
            for t in run.indices {
                visits[slots[t]] += 1
                for a in 0..<5 { own[slots[t]][a] += position(run[t], [a + 1], []).cost }
                guard t > 0 else { continue }
                let isBack = t > length, before = slots[isBack ? t : t - 1], next = slots[isBack ? t - 1 : t]
                for a in 0..<5 {
                    for b in 0..<5 {
                        let cost = move(run[t - 1], [a + 1], run[t], [b + 1]), (x, y) = isBack ? (b, a) : (a, b)
                        if before == join { from[x][y] += cost } else if next == join { into[x][y] += cost } else { edges[before][x][y] += cost }
                    }
                }
            }
            if octave == length {
                for a in 0..<5 {
                    own[join][a] = own[0][a]
                    for i in 1..<max(1, period) { own[i][a] *= 2 }
                    for b in 0..<5 {
                        (into[a][b], from[a][b]) = (edges[period - 1][a][b], edges[0][a][b])
                        for i in 1..<max(1, period - 1) { edges[i][a][b] *= 2 }
                    }
                }
            }
            var best = Double.infinity, chosen = [Int](repeating: 1, count: period + 2)
            for pivot in 0..<(octave == nil ? 1 : 5) {
                var parent = Array(repeating: [Int](repeating: 0, count: 5), count: period + 2), cost = own[0]
                for i in 1...period {
                    cost = (0..<5).map { b in
                        var least = Double.infinity
                        for a in 0..<5 where cost[a] + edges[i - 1][a][b] < least { (least, parent[i][b]) = (cost[a] + edges[i - 1][a][b], a) }
                        return own[i][b] + least + (i == 1 ? from[pivot][b] : 0) + (i == period - 1 ? into[b][pivot] : 0)
                    }
                }
                let end = cost.min()!
                if end + own[join][pivot] >= best { continue }
                best = end + own[join][pivot]
                var j = cost.firstIndex(of: end)!
                for i in stride(from: period, through: 0, by: -1) { chosen[i] = j + 1; j = parent[i][j] }
                chosen[join] = pivot + 1
            }
            return slots.map { visits[$0] > 1 ? chosen[$0] : nil }
        }
    }
}
