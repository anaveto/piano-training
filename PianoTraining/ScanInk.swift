import CoreGraphics
import CoreText
import Foundation

/// The black and white of a page in a picture: its spots, its staves with their clefs, and how much a place looks like a sign.
/// Shapes and distances only, no model.
final class ScanInk {
    let width: Int, height: Int
    /// 1 where there is ink.
    private(set) var black: [UInt8]
    /// From one line of a staff to the next.
    private(set) var space: Double

    /// Ink from edge to edge in one row.
    struct Run { let y: Int, from: Int, to: Int; var spot = 0 }
    /// Ink that holds together.
    struct Spot {
        var left = Int.max, top = Int.max, right = 0, bottom = 0, area = 0, sumX = 0.0, sumY = 0.0
        var width: Int { right - left }
        var height: Int { bottom - top }
        var x: Double { sumX / Double(area) }
        var y: Double { sumY / Double(area) }
    }
    struct Clef { let x: Double, sign: String, likeness: Double }
    /// Followed from left to right: `ys` is its top line at `xs`.
    struct Staff {
        let xs: [Double], ys: [Double]
        /// From one of its lines to the next: in a photo not the same all over the page.
        var gap: Double
        /// How much more ink its lines have than the paper between them, 0 to 1: in 156 pictures without music at most 0.43, in 190 pages of music, blurred ones too,
        /// the strongest staff has 0.72 or more.
        var strength = 1.0
        /// `hints` are less clear.
        var clefs: [Clef] = [], hints: [Clef] = []
        var left: Double { xs[0] }
        var right: Double { xs[xs.count - 1] }
        var middle: Double { ScanInk.median(ys) }
        func top(at x: Double) -> Double {
            // Past its ends it goes on as it leans.
            guard let next = xs.firstIndex(where: { $0 >= x }), next > 0 else { let end = x <= xs[0] ? 0 : xs.count - 1; return ys[end] + (x - xs[end]) * (ys[ys.count - 1] - ys[0]) / max(1, xs[xs.count - 1] - xs[0]) }
            return ys[next - 1] + (ys[next] - ys[next - 1]) * (x - xs[next - 1]) / (xs[next] - xs[next - 1])
        }
        /// The clef that holds there.
        func clef(at x: Double) -> Clef? { clefs.last { $0.x <= x + 1 } }
    }

    private(set) var runs: [Run] = []
    private var rows: [Int] = []
    private(set) lazy var spots: [Spot] = findSpots()
    private(set) var staves: [Staff] = []
    /// Its lines are too pale for ink: the picture is blurred, the print worn or the sheet leans.
    private(set) var isPale = false
    /// The page with its paper made even: 255 is paper.
    private let even: [UInt8]
    /// How dark each point is, from 0 to 1: a blurred figure says more so than in black and white.
    private(set) lazy var shade: Shape = {
        var out = Shape(width, height)
        for i in even.indices { out.values[i] = Float(255 - even[i]) / 255 }
        return out
    }()
    /// How many points it takes from paper to ink at the steepest edges, the rim of the picture left out: 2 to 3 in a sharp one.
    private(set) lazy var edge: Double = {
        var steps = [Int](repeating: 0, count: 256), levels = steps, count = 0
        for y in height / 10..<height - height / 10 - 1 { for x in width / 10..<width - width / 10 - 1 where x > 0 && y > 0 {
            let i = y * width + x
            steps[max(abs(Int(even[i + 1]) - Int(even[i - 1])), abs(Int(even[i + width]) - Int(even[i - width]))) / 2] += 1
            levels[Int(even[i])] += 1
            count += 1
        } }
        func value(_ all: [Int], _ share: Double) -> Double { var sum = 0; return Double(all.firstIndex { sum += $0; return Double(sum) >= share * Double(count) } ?? 255) }
        return (255 - value(levels, 0.01)) / max(1, value(steps, 0.995))
    }()
    /// Its edges are soft; pale lines alone are a worn print, or a sheet that leans. A few bars taken from close by have wide edges, too, and so has much that is no music:
    /// leaves have lines that are taken for staves, and a soft background. What is blurred as much as 10 points is so whatever it shows.
    private(set) lazy var isBlurred = staves.contains { $0.strength > 0.55 || edge > 10 } && edge > (staves.contains { !$0.clefs.isEmpty } ? max(4.3, 0.2 * space) : 4.3)
    /// 1 where there is ink, or a thin line that is only darker than what is around it.
    private(set) lazy var fine: [UInt8] = {
        let mean = Self.box(even.map(Float.init), width, height, max(5, Int(1.2 * space) | 1))
        return black.indices.map { black[$0] == 1 || Float(even[$0]) < mean[$0] - 12 ? 1 : 0 }
    }()
    /// Without the lines of the staves.
    private(set) lazy var signs: Shape = withoutStaves()

    static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted(), half = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[half] : (sorted[half - 1] + sorted[half]) / 2
    }

    // MARK: Ink and paper

    init?(_ picture: CGImage) {
        let (width, height) = (picture.width, picture.height), count = width * height
        guard width > 100, height > 100 else { return nil }
        var pixels = [UInt8](repeating: 255, count: 4 * count)
        guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 4 * width, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        var gray = [Float](repeating: 255, count: count)
        for i in 0..<count { gray[i] = (0.114 * Float(pixels[4 * i]) + 0.587 * Float(pixels[4 * i + 1]) + 0.299 * Float(pixels[4 * i + 2])).rounded() }
        // The brightness of the paper is taken out: a photo is not lit evenly.
        let around = max(31, width / 16 | 1), mean = Self.box(gray, width, height, around)
        var bright = [Float](repeating: 0, count: count), isBright = bright
        for i in 0..<count where gray[i] >= mean[i] { (bright[i], isBright[i]) = (gray[i], 1) }
        bright = Self.box(bright, width, height, around)
        isBright = Self.box(isBright, width, height, around)
        var even = [UInt8](repeating: 255, count: count), histogram = [Double](repeating: 0, count: 256)
        for i in 0..<count {
            even[i] = UInt8(min(255, max(0, 255 * gray[i] / max(1, bright[i] / max(0.001, isBright[i])))))
            histogram[Int(even[i])] += 1
        }
        // Otsu: the limit that parts light from dark best.
        let all = histogram.enumerated().reduce(0) { $0 + Double($1.offset) * $1.element }
        var (limit, best, dark, sum) = (0, -1.0, 0.0, 0.0)
        for level in 0..<256 {
            dark += histogram[level]
            sum += Double(level) * histogram[level]
            let light = Double(count) - dark
            guard dark > 0, light > 0 else { continue }
            let apart = sum / dark - (all - sum) / light, value = dark * light * apart * apart
            if value > best { (best, limit) = (value, level) }
        }
        let black = even.map { $0 <= limit ? UInt8(1) : 0 }
        (self.width, self.height, self.black, self.even, space) = (width, height, black, even, Self.space(black, width, height))
        guard space >= 5 else { return nil }
        (runs, rows) = Self.runs(black, width, height)
        staves = findStaves(runs, space)
        // In a blurred photo the lines are too pale for ink.
        let paler = Self.space(fine, width, height), thin = Self.runs(fine, width, height), pale = paler >= 5 ? findStaves(thin.runs, paler, long: 1, [0.91, 0.94, 0.97, 1, 1.03, 1.06, 1.09, 1.12]) : []
        if pale.count >= 2 * max(1, staves.count) { (staves, space, isPale, self.black, runs, rows) = (pale, paler, true, fine, thin.runs, thin.rows) } else {
            // On a sheet that leans the lines stand wider at one end of the page.
            let own = staves
            staves = (own + pale.filter { new in !own.contains { other in new.xs.contains { other.left...other.right ~= $0 && abs(other.top(at: $0) - new.top(at: $0)) < 5 * space } } }).sorted { $0.middle < $1.middle }
        }
        for index in staves.indices { (staves[index].clefs, staves[index].hints) = clefs(of: staves[index]) }
    }

    /// From edge to edge in each row, and where each row begins.
    private static func runs(_ black: [UInt8], _ width: Int, _ height: Int) -> (runs: [Run], rows: [Int]) {
        var runs: [Run] = [], rows: [Int] = []
        for y in 0..<height {
            rows.append(runs.count)
            var x = 0
            while x < width {
                guard black[y * width + x] == 1 else { x += 1; continue }
                let from = x
                while x < width, black[y * width + x] == 1 { x += 1 }
                runs.append(Run(y: y, from: from, to: x))
            }
        }
        rows.append(runs.count)
        return (runs, rows)
    }

    /// The mean of a square around each point; the edges are mirrored.
    private static func box(_ values: [Float], _ width: Int, _ height: Int, _ size: Int) -> [Float] {
        let half = size / 2, share = 1 / Float(size)
        func mirrored(_ i: Int, _ n: Int) -> Int { let i = i < 0 ? -i : i; return i < n ? i : max(0, 2 * n - 2 - i) }
        var across = values, out = values
        for y in 0..<height {
            var sum: Float = 0
            for x in -half...half { sum += values[y * width + mirrored(x, width)] }
            for x in 0..<width {
                across[y * width + x] = sum * share
                sum += values[y * width + mirrored(x + half + 1, width)] - values[y * width + mirrored(x - half, width)]
            }
        }
        var sums = [Float](repeating: 0, count: width)
        for y in -half...half { let row = mirrored(y, height) * width; for x in 0..<width { sums[x] += across[row + x] } }
        for y in 0..<height {
            let row = y * width, next = mirrored(y + half + 1, height) * width, last = mirrored(y - half, height) * width
            for x in 0..<width {
                out[row + x] = sums[x] * share
                sums[x] += across[next + x] - across[last + x]
            }
        }
        return out
    }

    /// The commonest sum of a black run and the white one below it.
    private static func space(_ black: [UInt8], _ width: Int, _ height: Int) -> Double {
        var counts = [Double](repeating: 0, count: 201)
        for x in stride(from: 0, to: width, by: 7) {
            var edges: [Int] = []
            for y in 1..<height where black[y * width + x] != black[(y - 1) * width + x] { edges.append(y - 1) }
            guard edges.count > 2 else { continue }
            for i in 0..<edges.count - 2 where black[(edges[i] + 1) * width + x] == 1 {
                let sum = edges[i + 2] - edges[i]
                if sum < 200, 2 * (edges[i + 1] - edges[i]) < sum { counts[sum] += 1 }
            }
        }
        for i in 0..<6 { counts[i] = 0 }
        let most = counts.indices.max { counts[$0] < counts[$1] }!
        guard most > 5, most < 200, counts[most] > 0 else { return 0 }
        let near = (most - 1)...(most + 1)
        return near.reduce(0) { $0 + Double($1) * counts[$1] } / near.reduce(0) { $0 + counts[$1] }
    }

    // MARK: Spots

    private func findSpots() -> [Spot] {
        var parent = Array(runs.indices)
        func root(_ i: Int) -> Int {
            var i = i
            while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }
            return i
        }
        for y in 1..<height {
            var above = rows[y - 1]
            for i in rows[y]..<rows[y + 1] {
                // At the latest it stops at this one itself.
                while runs[above].to < runs[i].from { above += 1 }
                var j = above
                while j < rows[y], runs[j].from <= runs[i].to {
                    let (a, b) = (root(i), root(j))
                    if a != b { parent[max(a, b)] = min(a, b) }
                    j += 1
                }
            }
        }
        var out: [Spot] = [], number: [Int: Int] = [:]
        for i in runs.indices {
            let own = root(i), at = number[own] ?? out.count
            if at == out.count { number[own] = at; out.append(Spot()) }
            let run = runs[i], length = run.to - run.from
            out[at].left = min(out[at].left, run.from); out[at].right = max(out[at].right, run.to)
            out[at].top = min(out[at].top, run.y); out[at].bottom = max(out[at].bottom, run.y + 1)
            out[at].area += length
            out[at].sumX += Double(length) * Double(run.from + run.to - 1) / 2; out[at].sumY += Double(length * run.y)
            runs[i].spot = at
        }
        return out
    }

    /// One spot alone, at most this wide from its left edge.
    func shape(of number: Int, width most: Int) -> Shape {
        let spot = spots[number], wide = min(most, spot.width)
        var out = Shape(wide, spot.height)
        for y in spot.top..<spot.bottom {
            for run in runs[rows[y]..<rows[y + 1]] where run.spot == number && run.from < spot.left + wide {
                for x in run.from..<min(run.to, spot.left + wide) { out.values[(y - spot.top) * wide + x - spot.left] = 1 }
            }
        }
        return out
    }

    // MARK: Staves

    /// Five level lines at an even distance, followed from strip to strip.
    private func findStaves(_ runs: [Run], _ u: Double, long: Double = 2.5, _ stretches: [Double] = [0.97, 1, 1.03]) -> [Staff] {
        let step = max(8, Int(2 * u)), half = Int(3 * u), long = max(3, Int(long * u)), centres = Array(stride(from: half, to: width - half, by: step))
        guard centres.count > 5 else { return [] }
        // The share of long level ink in each row of a strip.
        var share = [[Float]](repeating: [Float](repeating: 0, count: height), count: centres.count)
        for run in runs where run.to - run.from >= long {
            for strip in max(0, (run.from - 2 * half) / step)..<centres.count {
                let from = centres[strip] - half
                if from >= run.to { break }
                let overlap = min(run.to, from + 2 * half) - max(run.from, from)
                if overlap > 0 { share[strip][run.y] += Float(overlap) / Float(2 * half) }
            }
        }
        // How well a staff would begin at each row; a line may lean by a point, one of five may be broken.
        let fits: [[Float]] = share.map { strip in
            var wide = strip
            let lean = max(1, Int(u / 9))
            for y in lean..<height - lean { wide[y] = strip[(y - lean)...(y + lean)].max()! }
            var out = [Float](repeating: 0, count: height)
            for distance in stretches.map({ $0 * u }) {
                let offsets = (0..<5).map { Int((Double($0) * distance).rounded()) }
                for y in 0..<max(0, height - offsets[4] - 1) where wide[y] + wide[y + offsets[1]] + wide[y + offsets[2]] > 0.5 {
                    let five = offsets.map { wide[y + $0] }.sorted()
                    out[y] = max(out[y], five[1] / 2 + five.reduce(0, +) / 10)
                }
            }
            return out
        }
        var seeds: [(value: Float, strip: Int, y: Int)] = []
        for strip in centres.indices {
            var row = fits[strip]
            while let y = row.indices.max(by: { row[$0] < row[$1] }), row[y] >= 0.6 {
                seeds.append((row[y], strip, y))
                for near in max(0, y - Int(5 * u))...min(height - 1, y + Int(5 * u)) { row[near] = 0 }
            }
        }
        var used = Set<Int>(), found: [Staff] = [], inks: [Double] = []
        for seed in seeds.sorted(by: { $0.value > $1.value }) where !used.contains(seed.strip * height + seed.y) {
            var points = [seed.strip: Double(seed.y)]
            for way in [1, -1] {
                var (y, lean, missed, strip) = (Double(seed.y), 0.0, 0, seed.strip + way)
                while centres.indices.contains(strip), missed < 4 {
                    let guess = y + lean * Double(way), from = max(0, Int(guess - 0.45 * u)), to = min(height, Int(guess + 0.45 * u) + 2)
                    guard from < to else { break }
                    let best = (from..<to).max { fits[strip][$0] < fits[strip][$1] }!
                    if fits[strip][best] >= 0.4 {
                        lean = 0.7 * lean + 0.3 * (Double(best) - y) * Double(way)
                        (y, missed) = (Double(best), 0)
                        points[strip] = y
                    } else { (y, missed) = (guess, missed + 1) }
                    strip += way
                }
            }
            let strips = points.keys.sorted()
            for strip in strips { for y in max(0, Int(points[strip]!) - Int(4.5 * u))..<Int(points[strip]!) + Int(4.5 * u) { used.insert(strip * height + y) } }
            guard Double(strips.count * step) >= 12 * u else { continue }
            // Where one line is worn the row above or below may have been taken for it.
            func ink(_ line: Double, _ gap: Double) -> Float {
                strips.reduce(0) { sum, strip in let y = Int((points[strip]! + line * gap).rounded()); return sum + (max(0, min(height, y - 1))..<max(0, min(height, y + 2))).reduce(0) { max($0, share[strip][$1]) } } / Float(strips.count)
            }
            let gap = stretches.map { $0 * u }.max { a, b in (1...4).reduce(0) { $0 + ink(Double($1), a) } < (1...4).reduce(0) { $0 + ink(Double($1), b) } }!
            // Between its lines there is paper: a dark table beside the page has lines everywhere.
            var value: Float = 0
            for line in 0..<5 { value += ink(Double(line), gap) / 5 }
            for line in 0..<4 { value -= ink(Double(line) + 0.5, gap) / 4 }
            inks.append(Double(value))
            let off = ink(-1, gap) > ink(4, gap) + 0.2 ? -gap : ink(5, gap) > ink(0, gap) + 0.2 ? gap : 0, ys = strips.map { points[$0]! + off }
            found.append(Staff(xs: strips.map { Double(centres[$0]) }, ys: ys.indices.map { Self.median(Array(ys[max(0, $0 - 2)..<min(ys.count, $0 + 3)])) }, gap: gap, strength: Double(value)))
        }
        // The edge of the paper may look like one; its lines are much weaker.
        let usual = Self.median(inks)
        found = zip(found, inks).filter { $0.1 > 0.6 * usual }.map(\.0)
        // A worn staff is found in pieces, one behind the other at one height.
        found = found.sorted { $0.left < $1.left }.reduce(into: []) { all, new in
            if let i = all.firstIndex(where: { $0.right < new.left && abs($0.top(at: new.left) - new.top(at: new.left)) < 1.5 * u }) { all[i] = Staff(xs: all[i].xs + new.xs, ys: all[i].ys + new.ys, gap: all[i].gap, strength: max(all[i].strength, new.strength)) } else { all.append(new) }
        }
        // Pieces of a staff that is there already, and what is much shorter than the others, are none.
        let longest = found.map { $0.right - $0.left }.max() ?? 0
        var kept: [Staff] = []
        for staff in found.sorted(by: { $0.right - $0.left > $1.right - $1.left }) where staff.right - staff.left >= 0.35 * longest {
            if !kept.contains(where: { other in staff.xs.contains { other.left...other.right ~= $0 && abs(other.top(at: $0) - staff.top(at: $0)) < 5 * u } }) { kept.append(staff) }
        }
        return kept.sorted { $0.middle < $1.middle }
    }

    private func withoutStaves() -> Shape {
        let long = Int(3 * space), high = max(2, Int((0.24 * space).rounded())) + 1
        var isLine = [Bool](repeating: false, count: width * height), below = [Int32](repeating: 0, count: width * height)
        for run in runs where run.to - run.from >= long { for y in max(0, run.y - 1)...min(height - 1, run.y + 1) { for x in run.from..<run.to { isLine[y * width + x] = true } } }
        // How long the upright run of ink is that a point belongs to.
        for x in 0..<width { below[x] = Int32(black[x]) }
        for i in width..<width * height where black[i] == 1 { below[i] = below[i - width] + 1 }
        for i in stride(from: width * (height - 1) - 1, through: 0, by: -1) where black[i] == 1 && black[i + width] == 1 { below[i] = below[i + width] }
        var out = Shape(width, height)
        for i in black.indices where black[i] == 1 && !(isLine[i] && below[i] < high) { out.values[i] = 1 }
        return out
    }

    // MARK: Likeness

    /// A small picture: 1 is ink.
    struct Shape {
        let width: Int, height: Int
        var values: [Float]
        /// The height of the note that the sign belongs to, from the top.
        var line = 0.0
        init(_ width: Int, _ height: Int) { (self.width, self.height, values) = (width, height, [Float](repeating: 0, count: width * height)) }

        /// Softened, so that a point more or less does not count.
        func soft(_ sigma: Double) -> Shape {
            let half = Int((8 * sigma + 1).rounded()) / 2, raw = (-half...half).map { Float(exp(-Double($0 * $0) / (2 * sigma * sigma))) }, sum = raw.reduce(0, +), kernel = raw.map { $0 / sum }
            func mirrored(_ i: Int, _ n: Int) -> Int { let i = i < 0 ? -i : i; return min(n - 1, i < n ? i : max(0, 2 * n - 2 - i)) }
            var across = self, out = self
            for y in 0..<height { for x in 0..<width { var s: Float = 0; for k in -half...half { s += kernel[k + half] * values[y * width + mirrored(x + k, width)] }; across.values[y * width + x] = s } }
            for y in 0..<height { for x in 0..<width { var s: Float = 0; for k in -half...half { s += kernel[k + half] * across.values[mirrored(y + k, height) * width + x] }; out.values[y * width + x] = s } }
            return out
        }

        /// The part from there on, as large as asked for; what lies outside is paper.
        func part(_ left: Int, _ top: Int, _ width: Int, _ height: Int) -> Shape {
            var out = Shape(max(1, width), max(1, height))
            for y in max(0, -top)..<max(max(0, -top), min(out.height, self.height - top)) {
                for x in max(0, -left)..<max(max(0, -left), min(out.width, self.width - left)) { out.values[y * out.width + x] = values[(top + y) * self.width + left + x] }
            }
            return out
        }

        /// Half as large.
        var halved: Shape {
            var out = Shape(width / 2, height / 2)
            for y in 0..<out.height { for x in 0..<out.width { let i = 2 * y * width + 2 * x; out.values[y * out.width + x] = (values[i] + values[i + 1] + values[i + width] + values[i + width + 1]) / 4 } }
            return out
        }

        /// How alike this shape and the other are where its corner is laid there: 1 is the same, 0 nothing in common.
        func likeness(of shape: Shape, _ left: Int, _ top: Int) -> Double {
            guard left >= 0, top >= 0, left + shape.width <= width, top + shape.height <= height else { return 0 }
            var (a, b, aa, bb, ab): (Float, Float, Float, Float, Float) = (0, 0, 0, 0, 0)
            values.withUnsafeBufferPointer { own in
                shape.values.withUnsafeBufferPointer { other in
                    for y in 0..<shape.height {
                        let row = (top + y) * width + left, line = y * shape.width
                        for x in 0..<shape.width {
                            let (p, q) = (own[row + x], other[line + x])
                            a += p; b += q; aa += p * p; bb += q * q; ab += p * q
                        }
                    }
                }
            }
            let n = Float(shape.values.count), under = (aa - a * a / n) * (bb - b * b / n)
            return under > 1e-6 ? Double((ab - a * b / n) / under.squareRoot()) : 0
        }

        /// The white places that ink closes in.
        var holes: Int {
            let (w, h) = (width + 2, height + 2)
            var open = [Bool](repeating: true, count: w * h), count = -1
            for y in 0..<height { for x in 0..<width where values[y * width + x] > 0 { open[(y + 1) * w + x + 1] = false } }
            for start in open.indices where open[start] {
                count += 1
                var stack = [start]
                open[start] = false
                while let i = stack.popLast() {
                    for (next, isIn) in [(i - 1, i % w > 0), (i + 1, i % w < w - 1), (i - w, i >= w), (i + w, i < w * (h - 1))] where isIn && open[next] { open[next] = false; stack.append(next) }
                }
            }
            return count
        }
    }

    private static let font: CTFont? = Bundle.main.url(forResource: "Bravura", withExtension: "otf").flatMap { CTFontManagerCreateFontDescriptorsFromURL($0 as CFURL) as? [CTFontDescriptor] }?.first.map { CTFontCreateWithFontDescriptor($0, 4, nil) }

    /// A sign of the music font with this distance of the lines.
    static func sign(_ code: UInt16, space: Double, edge: Int) -> Shape? {
        var character = code, glyph = CGGlyph()
        guard let font, CTFontGetGlyphsForCharacters(font, &character, &glyph, 1), let path = CTFontCreatePathForGlyph(font, glyph, nil) else { return nil }
        return drawn(path, scale: space, edge: edge)
    }

    /// Filled, with so much paper around it.
    static func drawn(_ path: CGPath, scale: Double, edge: Int) -> Shape? {
        let box = path.boundingBoxOfPath, width = Int((box.width * scale).rounded()) + 2 * edge, height = Int((box.height * scale).rounded()) + 2 * edge
        guard width > 2 * edge, height > 2 * edge else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.translateBy(x: Double(edge) - box.minX * scale, y: Double(edge) - box.minY * scale)
        context.scaleBy(x: scale, y: scale)
        context.addPath(path)
        context.fillPath()
        var out = Shape(width, height)
        out.values = pixels.map { Float($0) / 255 }
        out.line = box.maxY * scale + Double(edge)
        return out
    }

    /// This shape at another size, softened, with nothing but its form left.
    static func figure(_ shape: Shape, _ width: Int, _ height: Int) -> [Float] {
        var small = Shape(width, height)
        let (dx, dy) = (Double(shape.width) / Double(width), Double(shape.height) / Double(height))
        for y in 0..<height {
            for x in 0..<width {
                var (sum, all) = (0.0, 0.0)
                for b in Int(Double(y) * dy)..<max(Int(Double(y) * dy) + 1, Int((Double(y + 1) * dy).rounded(.up))) where b < shape.height {
                    let high = max(0, min(Double(b + 1), Double(y + 1) * dy) - max(Double(b), Double(y) * dy))
                    for a in Int(Double(x) * dx)..<max(Int(Double(x) * dx) + 1, Int((Double(x + 1) * dx).rounded(.up))) where a < shape.width {
                        let part = high * max(0, min(Double(a + 1), Double(x + 1) * dx) - max(Double(a), Double(x) * dx))
                        sum += part * Double(shape.values[b * shape.width + a]); all += part
                    }
                }
                small.values[y * width + x] = all > 0 ? Float(sum / all) : 0
            }
        }
        let soft = small.soft(1).values, mean = soft.reduce(0, +) / Float(soft.count), size = soft.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }.squareRoot()
        return soft.map { size > 0 ? ($0 - mean) / size : 0 }
    }

    // MARK: Turns

    /// The turns above the staves: they look like one of the font's. A clear one stays the same when it is turned round. An inverted one is upside down, or has a stroke through it and is higher.
    private(set) lazy var turns: [(x: Double, y: Double, staff: Double, isClear: Bool, isInverted: Bool)] = {
        let u = space, drawn = [UInt16(0xE567), 0xE568, 0xE569].compactMap { Self.sign($0, space: 40, edge: 0).map { Self.figure($0, 24, 16) } }
        guard drawn.count == 3 else { return [] }
        return spots.indices.compactMap { i in
            let s = spots[i], (w, h) = (Double(s.width), Double(s.height)), x = Double(s.left) + w / 2, y = Double(s.top) + h / 2
            let isHigh = w / h < 1.35
            guard (1.2 * u...2.8 * u).contains(w), (isHigh ? 0.95 * u...2.2 * u : 0.55 * u...1.5 * u).contains(h), (0.95...3).contains(w / h),
                  let under = staves.firstIndex(where: { $0.left <= x && x <= $0.right + u && (0.2 * u...8.5 * u).contains($0.top(at: x) - y) }) else { return nil }
            // Between the hands it may stand below the upper staff.
            let staff = under % 2 == 1 && y - staves[under - 1].top(at: x) - 4 * u < staves[under].top(at: x) - y ? staves[under - 1] : staves[under]
            let own = Self.figure(shape(of: i, width: s.width), 24, 16)
            func like(_ other: [Float]) -> Float { zip(own, other).reduce(0) { $0 + $1.0 * $1.1 } }
            // With the stroke it is 0.95 and more like the font's, a trill and a mordent at most 0.52.
            if isHigh { return like(drawn[2]) > 0.7 ? (x, y, staff.middle, true, true) : nil }
            let isInverted = like(drawn[1]) > like(drawn[0]), best = like(drawn[isInverted ? 1 : 0]), other = like(drawn[isInverted ? 0 : 1])
            guard best > 0.35 else { return nil }
            return (x, y, staff.middle, best > other + 0.15 && like(own.reversed()) > 0.8 && Double(s.area) < 0.62 * w * h, isInverted)
        }
    }()

    // MARK: Clefs

    /// The clefs of one staff from left to right: each has to stand on its own line. A change of clef is smaller, and has to be clearer.
    private func clefs(of staff: Staff) -> (clear: [Clef], hints: [Clef]) {
        let half = halves, u = space / 2
        var found: [Clef] = [], hints: [Clef] = []
        for (sign, code, line) in [("G", UInt16(0xE050), 3.0), ("F", 0xE062, 1.0)] {
            for size in [0.67, 0.75, 0.85, 1.0] {
                guard let shape = Self.sign(code, space: size * u, edge: 2)?.soft(1) else { continue }
                for left in max(0, Int((staff.left - 2 * space) / 2) - shape.width / 2)..<max(1, min(half.width - shape.width, Int((staff.right + 2 * space) / 2))) {
                    let x = 2 * (Double(left) + Double(shape.width) / 2), y = (staff.top(at: x) + line * space) / 2 - shape.line, isFirst = x < staff.left + 4 * space
                    for top in Int((y - 0.45 * u).rounded(.up))...max(Int((y - 0.45 * u).rounded(.up)), Int(y + 0.45 * u)) {
                        let value = half.likeness(of: shape, left, top)
                        if value >= (isFirst ? sign == "G" ? 0.72 : size < 0.7 ? 0.78 : 0.74 : 0.8), isFirst || size >= 0.7 { found.append(Clef(x: x, sign: sign, likeness: value)) } else if value >= 0.62 { hints.append(Clef(x: x, sign: sign, likeness: value)) }
                    }
                }
            }
        }
        var kept: [Clef] = []
        for clef in found.sorted(by: { $0.likeness > $1.likeness }) where kept.allSatisfy({ abs($0.x - clef.x) > 1.5 * space }) { kept.append(clef) }
        return (kept.sorted { $0.x < $1.x }, hints)
    }
    private lazy var halves: Shape = signs.halved.soft(0.8)
}
