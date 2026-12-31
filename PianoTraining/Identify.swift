import Compression
import Foundation
import simd

/// Finds pieces by a few of their notes. The file (work: scripts/identify/pack.py) holds typed scores and recordings turned into notes.
/// First the top voice is compared with all of them, then whole chords around the best places, with the evenness of the rhythm.
final class Identifier: @unchecked Sendable {
    struct Piece {
        /// `checked`: an editor's name, or that of the list and nobody against it; `unsure`: made by a program from the title of a recording, or in dispute.
        enum Source: Int { case unsure, uploader, checked }
        /// Its number in the list of the repertoire.
        let id: String?, composer: String, title: String, source: Source
    }
    /// A key, in seconds.
    struct Note: Equatable { var time: Double, key: Int, length: Double }
    struct Match {
        let piece: Int
        /// From 0 to 1; how uneven the time is against that of the piece.
        let score: Double, unevenness: Double
        /// The passage: chords of the item.
        let item: Int, range: Range<Int>, shift: Int
        var worth: Double { score - 0.15 * unevenness }
    }
    struct Item { let piece: Int, events: Int, notes: Int, start: Int, packed: (Int, Int) }

    let pieces: [Piece], items: [Item]
    private let typed: Int, file: Data
    /// The top voices one after the other, 255 between two of them, and where each item begins.
    private let tops: UnsafeMutablePointer<UInt8>, count: Int, starts: [Int]
    private static let margin = 1024

    /// Unpacks everything once: 0.3 s on the Mac.
    init?(_ url: URL?, cores: Int = 4) {
        guard let url, let file = try? Data(contentsOf: url, options: .alwaysMapped), file.count > 20, file.prefix(4) == Data("IDN1".utf8) else { return nil }
        func number(_ at: Int) -> Int { file.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: at, as: UInt32.self))) } }
        let names = number(4), all = number(8)
        guard let text = try? (Data(file[20..<20 + names]) as NSData).decompressed(using: .lzma) as Data else { return nil }
        pieces = String(decoding: text, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false).map { line in
            let own = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            return Piece(id: own[0].isEmpty ? nil : own[0], composer: own[1], title: own[2], source: Piece.Source(rawValue: Int(own[3]) ?? 0) ?? .unsure)
        }
        var items: [Item] = [], at = 20 + names + 20 * all
        items.reserveCapacity(all)
        for index in 0..<all {
            let own = 20 + names + 20 * index, packed = (number(own + 12), number(own + 16))
            items.append(Item(piece: number(own), events: number(own + 4), notes: number(own + 8), start: at, packed: packed))
            at += packed.0 + packed.1
        }
        guard at <= file.count else { return nil }
        (self.items, self.file, typed) = (items, file, number(12))
        // Each item with the sign after it.
        var room = [0]
        for item in items { room.append(room.last! + item.events + 1) }
        nonisolated(unsafe) let wide = UnsafeMutablePointer<UInt8>.allocate(capacity: room.last!), lengths = UnsafeMutablePointer<Int>.allocate(capacity: all)
        defer { wide.deallocate(); lengths.deallocate() }
        let parts = 64, own = items, places = room
        Self.together(parts, cores) { part in
            for index in all * part / parts..<all * (part + 1) / parts {
                let out = wide + places[index], item = own[index]
                var events = [UInt8](repeating: 0, count: item.events), count = 0
                Self.unpack(file, item.start, item.packed.0, &events)
                let keys = Self.keys(file, item)
                var event = -1, top: UInt8 = 0
                func end() { if event >= 0, events[event] > 127 { out[count] = top; count += 1 } }
                for key in keys {
                    if key > 127 { end(); event += 1 }
                    top = key & 127
                }
                end()
                out[count] = 255
                lengths[index] = count + 1
            }
        }
        var starts = [0]
        for index in 0..<all { starts.append(starts.last! + lengths[index]) }
        count = starts.last!
        let tops = UnsafeMutablePointer<UInt8>.allocate(capacity: count + 2 * Self.margin)
        tops.initialize(repeating: 255, count: count + 2 * Self.margin)
        for index in 0..<all { (tops + Self.margin + starts[index]).update(from: wide + room[index], count: lengths[index]) }
        (self.tops, self.starts) = (tops, starts)
    }

    deinit { tops.deallocate() }

    private static func unpack(_ file: Data, _ start: Int, _ length: Int, _ out: inout [UInt8]) {
        withUnsafeTemporaryAllocation(byteCount: compression_decode_scratch_buffer_size(COMPRESSION_ZLIB), alignment: 16) { room in
            file.withUnsafeBytes { raw in _ = out.withUnsafeMutableBufferPointer { compression_decode_buffer($0.baseAddress!, $0.count, raw.bindMemory(to: UInt8.self).baseAddress! + start, length, room.baseAddress, COMPRESSION_ZLIB) } }
        }
    }
    private static func keys(_ file: Data, _ item: Item) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: item.notes)
        unpack(file, item.start + item.packed.0, item.packed.1, &out)
        return out
    }

    private static func together(_ count: Int, _ cores: Int, _ work: @escaping @Sendable (Int) -> Void) {
        guard cores > 1 else { return (0..<count).forEach(work) }
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = cores
        queue.qualityOfService = .userInitiated
        for index in 0..<count { queue.addOperation { work(index) } }
        queue.waitUntilAllOperationsAreFinished()
    }

    /// For the log: the figures of a match and what it is.
    func line(_ match: Match) -> String {
        guard match.piece >= 0 else { return String(format: "%.2f named by the user, ", match.worth) + "\(-match.piece)" }
        let piece = pieces[match.piece]
        return String(format: "%.2f ", match.worth) + (piece.id ?? "\(piece.composer): \(piece.title)") + " (\(piece.source), item \(match.item))"
    }
    /// Its times are those of a score, in quarters.
    func isTyped(_ item: Int) -> Bool { 0..<typed ~= item }
    /// All of an item.
    func notes(of item: Int) -> [Note] { notes(Match(piece: items[item].piece, score: 1, unevenness: 0, item: item, range: 0..<items[item].events, shift: 0)) }

    // MARK: What is looked for

    /// Notes as chords: `starts` in `keys`, the lowest first.
    struct Chords {
        var starts: [Int] = [0], times: [Double] = [], keys: [UInt8] = [], tops: [UInt8] = []
        var count: Int { times.count }

        /// Keys struck within `apart` belong together. A chord under a key that is still held is not in the top voice.
        init(_ notes: [Note], apart: Double = 0.035) {
            // Whole milliseconds do not come out even as fractions of a second.
            let notes = notes.sorted { ($0.time, $0.key) < ($1.time, $1.key) }, apart = apart + 1e-6
            var held: [(key: Int, end: Double, length: Double)] = [], first = 0
            while first < notes.count {
                let begin = notes[first].time
                var last = first
                while last < notes.count, notes[last].time - begin <= 2 * apart, last == first || notes[last].time - notes[last - 1].time <= apart { last += 1 }
                let own = notes[first..<last], top = own.map(\.key).max()!
                held.removeAll { $0.end <= begin }
                if !held.contains(where: { $0.key > top && $0.end - begin > max($0.length / 4, 2 * apart) }) {
                    tops.append(UInt8(top))
                    let long = own.filter { $0.key == top }.max { $0.time + $0.length < $1.time + $1.length }!
                    if held.count == 16 { held.removeLast() }
                    held.append((top, long.time + long.length, long.length))
                }
                times.append(begin)
                keys += own.map { UInt8($0.key) }.sorted()
                starts.append(keys.count)
                first = last
            }
        }
    }

    /// The passage of an item, unpacked.
    struct Score: Sendable {
        fileprivate var starts: [Int32] = [], times: [Float] = [], keys: [UInt8] = [], tops: [Int32] = []

        fileprivate init() {}
        /// Of notes that the user played or photographed.
        init(_ notes: [Note]) {
            let chords = Chords(notes)
            (starts, times, keys) = (chords.starts.map(Int32.init), chords.times.map(Float.init), chords.keys)
        }
    }
    private static let steps: [Float] = (0..<128).map { 0.02 * exp(Float($0) / 20) }

    private func score(_ number: Int) -> Score {
        let item = items[number]
        var events = [UInt8](repeating: 0, count: item.events), out = Score()
        Self.unpack(file, item.start, item.packed.0, &events)
        out.keys = Self.keys(file, item)
        out.starts.reserveCapacity(item.events + 1)
        out.times.reserveCapacity(item.events)
        out.keys.withUnsafeMutableBufferPointer { keys in for index in keys.indices where keys[index] > 127 { out.starts.append(Int32(index)); keys[index] &= 127 } }
        out.starts.append(Int32(item.notes))
        var time: Float = 0
        for (index, event) in events.enumerated() {
            time += Self.steps[Int(event & 127)]
            out.times.append(time)
            if event > 127 { out.tops.append(Int32(index)) }
        }
        return out
    }

    /// The notes of a passage, to be heard.
    func notes(_ match: Match, known: [Score] = []) -> [Note] {
        let own = match.item < 0 ? known[-1 - match.item] : score(match.item), range = match.range.clamped(to: 0..<own.times.count)
        guard let first = range.first else { return [] }
        return range.flatMap { event -> [Note] in
            let on = own.times[event], next = event + 1 < own.times.count ? own.times[event + 1] - on : 0.5
            return own.keys[Int(own.starts[event])..<Int(own.starts[event + 1])].map { Note(time: Double(on - own.times[first]), key: Int($0), length: Double(min(1.5, max(0.12, next)))) }
        }
    }

    // MARK: Search

    /// Every piece that has something in common with the notes, the likeliest first, each once. `shifts`: half steps up, for another key.
    /// A page of music and a long recording are looked at in up to four parts: a piece counts by what it has of all of them.
    /// `known`: what the user named, compared too; as matches they have the numbers -1, -2 and so on.
    func find(_ notes: [Note], isPage: Bool = false, shifts: [Int] = [0], known: [Score] = [], cores: Int = 4) -> [Match] {
        let size = isPage ? 100 : 200
        guard notes.count > (isPage ? 130 : 400) else { return Self.once(raw(notes, shifts: shifts, known: known, cores: cores)) }
        let notes = notes.sorted { ($0.time, $0.key) < ($1.time, $1.key) }, count = min(4, (notes.count + size - 1) / size)
        var sums: [Int: (score: Double, unevenness: Double, best: Match)] = [:]
        for part in 0..<count {
            let start = (notes.count - size) * part / (count - 1)
            for match in Self.once(raw(Array(notes[start..<start + size]), shifts: shifts, known: known, cores: cores)).prefix(1000) {
                let own = sums[match.piece] ?? (0, 0, match)
                sums[match.piece] = (own.score + match.score, own.unevenness + match.unevenness, own.best.worth >= match.worth ? own.best : match)
            }
        }
        return sums.map { Match(piece: $0, score: $1.score / Double(count), unevenness: $1.unevenness / Double(count), item: $1.best.item, range: $1.best.range, shift: $1.best.shift) }
            .sorted { ($1.worth, $0.piece) < ($0.worth, $1.piece) }
    }

    /// Of each piece the best match.
    static func once(_ found: [Match]) -> [Match] {
        var best: [Int: Match] = [:]
        for match in found where best[match.piece].map({ match.worth > $0.worth }) ?? true { best[match.piece] = match }
        return best.values.sorted { ($1.worth, $0.piece) < ($0.worth, $1.piece) }
    }

    /// Of each item its best place.
    func raw(_ notes: [Note], shifts: [Int] = [0], known: [Score] = [], cores: Int = 4) -> [Match] {
        let chords = Chords(notes), most = notes.count <= 10 ? 6000 : 2000
        guard chords.tops.count > 1 else { return [] }
        let best = Best()
        for shift in shifts {
            let line = chords.tops.prefix(120).map { UInt8(clamping: Int($0) + shift) }, levels = UnsafeMutablePointer<Int8>.allocate(capacity: count)
            defer { levels.deallocate() }
            align(line, levels, cores)
            // The typed scores and the recordings each have their own number of places.
            let border = starts[typed], places = places(levels, 0..<border, most) + places(levels, border..<count, most)
            var of: [Int: [Int]] = [:], order: [Int] = []
            for (item, place) in places {
                if of[item] == nil { order.append(item) }
                of[item, default: []].append(place)
            }
            let parts = max(1, min(order.count, 32)), all = order, wanted = of
            best.take(known.enumerated().compactMap { number, score in compare(chords, score, -1 - number, 0, score.times.count, shift) })
            Self.together(parts, cores) { [self] part in
                var own: [Match] = []
                for item in all[all.count * part / parts..<all.count * (part + 1) / parts] {
                    let score = score(item)
                    var top: Match?
                    for place in wanted[item]! { if let match = compare(chords, score, item, near: place - starts[item], shift), top.map({ match.score > $0.score }) ?? true { top = match } }
                    if let top { own.append(top) }
                }
                best.take(own)
            }
        }
        return best.all.values.sorted { ($1.worth, $0.item) < ($0.worth, $1.item) }
    }

    /// Pieces that begin with these notes, of some pieces only: each is compared, however little stands out in it.
    func beginning(_ notes: [Note], of pieces: Set<Int>, cores: Int = 4) -> [Match] {
        let chords = Chords(notes), own = items.indices.filter { pieces.contains(items[$0].piece) }, parts = max(1, min(own.count, 32)), best = Best()
        guard chords.tops.count > 1 else { return [] }
        Self.together(parts, cores) { [self] part in
            best.take(own[own.count * part / parts..<own.count * (part + 1) / parts].compactMap { item in
                compare(chords, score(item), item, near: chords.tops.count + 1, 0)
            })
        }
        return best.all.values.filter { $0.range.lowerBound <= 3 }.sorted { ($1.worth, $0.item) < ($0.worth, $1.item) }
    }

    /// Of each item the best match, from several threads.
    private final class Best: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var all: [Int: Match] = [:]
        func take(_ own: [Match]) { lock.withLock { for match in own where all[match.item].map({ match.worth > $0.worth }) ?? true { all[match.item] = match } } }
    }

    /// For each place of the top voices how much of `line` ends there: +1 for the same key, -1 for another one, one too many or missing. 16 places at once.
    private func align(_ line: [UInt8], _ out: UnsafeMutablePointer<Int8>, _ cores: Int) {
        let size = line.count, over = 3 * size + 8, parts = cores > 1 ? 4 * cores : 1, all = count, base = UnsafePointer(tops + Self.margin)
        nonisolated(unsafe) let out = out, tops = base
        Self.together(parts, cores) { part in
            let from = all * part / parts, count = all * (part + 1) / parts - from, lane = (count + 15) / 16, begin = tops + from
            let row = UnsafeMutablePointer<SIMD16<Int8>>.allocate(capacity: size + 1), wanted = UnsafeMutablePointer<SIMD16<UInt8>>.allocate(capacity: size)
            defer { row.deallocate(); wanted.deallocate() }
            row.initialize(repeating: .zero, count: size + 1)
            for index in 0..<size { wanted[index] = SIMD16(repeating: line[index]) }
            let one = SIMD16<Int8>(repeating: 1), less = SIMD16<Int8>(repeating: -1)
            for step in -over..<lane {
                var signs = SIMD16<UInt8>(repeating: 255)
                for index in 0..<16 {
                    let place = index * lane + step
                    if from + place >= -Self.margin, place < count { signs[index] = begin[place] }
                }
                let ends = signs .== 255
                var before = SIMD16<Int8>.zero, left = SIMD16<Int8>.zero, best = SIMD16<Int8>.zero
                for index in 0..<size {
                    let up = row[index + 1]
                    var here = before &+ less.replacing(with: one, where: signs .== wanted[index])
                    here = simd_max(simd_max(here, up &- one), simd_max(left &- one, .zero))
                    here.replace(with: 0, where: ends)
                    (before, left, row[index + 1]) = (up, here, here)
                    best = simd_max(best, here)
                }
                if step >= 0 { for index in 0..<16 where index * lane + step < count { out[from + index * lane + step] = best[index] } }
            }
        }
    }

    private func item(at place: Int) -> Int {
        var (low, high) = (0, items.count)
        while low + 1 < high { let middle = (low + high) / 2; if starts[middle] <= place { low = middle } else { high = middle } }
        return low
    }

    /// The best places, at most `most`, three in an item and those not side by side.
    private func places(_ levels: UnsafeMutablePointer<Int8>, _ range: Range<Int>, _ most: Int) -> [(item: Int, place: Int)] {
        var counts = [Int](repeating: 0, count: 128), sum = 0
        counts.withUnsafeMutableBufferPointer { counts in for place in range { counts[Int(levels[place])] += 1 } }
        var low = counts.lastIndex { $0 > 0 } ?? 0
        while low > 1, sum + counts[low] <= 2 * most { sum += counts[low]; low -= 1 }
        low = max(low, 1)
        var all: [Int] = [], lowest: [Int] = []
        let bound = SIMD16<Int8>(repeating: Int8(low))
        for first in stride(from: range.lowerBound, to: range.upperBound, by: 16) {
            let last = min(first + 16, range.upperBound)
            // Nearly everywhere nothing is as good.
            if last == first + 16, simd_reduce_max(simd_max(UnsafeRawPointer(levels + first).loadUnaligned(as: SIMD16<Int8>.self), bound &- 1)) < Int8(low) { continue }
            for place in first..<last where levels[place] >= low { if levels[place] == low { lowest.append(place) } else { all.append(place) } }
        }
        // Of too many equal ones some, evenly.
        if all.count + lowest.count > 6 * most { lowest = stride(from: 0, to: lowest.count, by: max(1, lowest.count / (2 * most))).map { lowest[$0] } }
        all = (all + lowest).sorted { (levels[$1], $0) < (levels[$0], $1) }
        var of: [Int: [Int]] = [:], out: [(Int, Int)] = []
        for place in all {
            let item = self.item(at: place)
            if let own = of[item], own.count == 3 || own.contains(where: { abs($0 - place) <= 6 }) { continue }
            of[item, default: []].append(place)
            out.append((item, place))
            if out.count == most { break }
        }
        return out
    }

    /// Whole chords, the bass too: 2 for a key that both have, -1.5 for one that is missing, -0.5 for one too many between the lowest and the highest that were played.
    private func compare(_ asked: Chords, _ score: Score, _ item: Int, near place: Int, _ shift: Int) -> Match? {
        let last = score.tops.count - 1
        guard last >= 0 else { return nil }
        return compare(asked, score, item, max(0, Int(score.tops[max(0, place - 2 * asked.tops.count - 3)]) - 4), Int(score.tops[min(last, place + 3)]) + 1, shift)
    }

    private func compare(_ asked: Chords, _ score: Score, _ item: Int, _ from: Int, _ to: Int, _ shift: Int) -> Match? {
        let width = to - from, height = asked.count
        guard width > 0 else { return nil }
        typealias Keys = (low: UInt64, high: UInt64)
        func bit(_ key: Int, _ keys: inout Keys) { if key >= 0, key < 64 { keys.low |= 1 << UInt64(key) } else if key >= 64, key < 128 { keys.high |= 1 << UInt64(key - 64) } }
        func size(_ low: UInt64, _ high: UInt64) -> Float { Float(low.nonzeroBitCount + high.nonzeroBitCount) }
        var span: Keys = (0, 0)
        for key in Int(asked.keys.min()!) - 1...Int(asked.keys.max()!) + 1 { bit(key, &span) }
        let missing: Float = 1.5, extra: Float = 0.5, row = width + 1
        return withUnsafeTemporaryAllocation(of: Keys.self, capacity: width) { chords -> Match? in
            withUnsafeTemporaryAllocation(of: Float.self, capacity: width) { skipped -> Match? in
                withUnsafeTemporaryAllocation(of: Float.self, capacity: (height + 1) * row) { values -> Match? in
                    withUnsafeTemporaryAllocation(of: UInt16.self, capacity: (height + 1) * row) { ways -> Match? in
                        for index in 0..<width {
                            var own: Keys = (0, 0)
                            for note in Int(score.starts[from + index])..<Int(score.starts[from + index + 1]) { bit(Int(score.keys[note]) - shift, &own) }
                            chords[index] = own
                            skipped[index] = extra * size(own.low & span.low, own.high & span.high) + 0.05
                        }
                        values.initialize(repeating: 0)
                        ways.initialize(repeating: 0)
                        var best: Float = 0, end = (0, 0), before: Keys = (0, 0)
                        for line in 1...height {
                            var wanted: Keys = (0, 0)
                            for note in asked.starts[line - 1]..<asked.starts[line] { bit(Int(asked.keys[note]), &wanted) }
                            let count = size(wanted.low, wanted.high), isApart = wanted.low & before.low == 0 && wanted.high & before.high == 0
                            for column in 1...width {
                                let own = chords[column - 1], hits = size(wanted.low & own.low, wanted.high & own.high), more = size(own.low & ~wanted.low & span.low, own.high & ~wanted.high & span.high)
                                let gain = 2 * hits - missing * (count - hits), place = line * row + column
                                var value: Float = 0, way: UInt16 = 0
                                if hits > 0 { let new = values[place - row - 1] + gain - extra * more; if new > value { (value, way) = (new, 1) } }
                                var new = values[place - row] - missing * count
                                if new > value { (value, way) = (new, 2) }
                                new = values[place - 1] - skipped[column - 1]
                                if new > value { (value, way) = (new, 3) }
                                // A chord of the piece that was struck one key after the other.
                                if hits > 0, isApart, ways[place - row] & 255 == 1 {
                                    new = values[place - row] + gain + min(extra * hits, extra * more)
                                    if new > value { (value, way) = (new, 4) }
                                }
                                values[place] = value
                                ways[place] = way
                                if value > best { (best, end) = (value, (line, column)) }
                            }
                            before = wanted
                        }
                        guard best > 0 else { return nil }
                        var (line, column) = end, steps: [(Float, Float)] = []
                        while line > 0, column > 0, ways[line * row + column] != 0 {
                            let way = ways[line * row + column]
                            if way == 1 || way == 4 { steps.append((Float(asked.times[line - 1]), score.times[from + column - 1])) }
                            if way != 3 { line -= 1 }
                            if way == 1 || way == 3 { column -= 1 }
                        }
                        // How far the steps are from an even tempo, in logarithms.
                        let ratios = zip(steps, steps.dropFirst()).compactMap { later, sooner -> Float? in
                            let a = later.0 - sooner.0, b = later.1 - sooner.1
                            return a > 0 && b > 0 ? logf(a / b) : nil
                        }, middle = ratios.count > 1 ? ratios.sorted()[ratios.count / 2] : 0
                        let uneven = ratios.count > 1 ? ratios.reduce(0) { $0 + min(1.5, abs($1 - middle)) } / Float(ratios.count) : 0.5
                        return Match(piece: item < 0 ? item : items[item].piece, score: Double(best) / Double(2 * asked.keys.count), unevenness: Double(uneven), item: item, range: from + column..<from + end.1, shift: shift)
                    }
                }
            }
        }
    }
}

/// What may be said about the matches.
enum Likelihood {
    /// The least worth of a likely match, by the number of notes. Of excerpts of pieces that were taken out of the collection 1.1 to 1.4 in 100 still
    /// had a likely match (12,774 excerpts, half of them with slips), and in place of a piece that is there another one was named 1 to 4 times in 1000.
    private static let bounds: [(notes: Int, worth: Double)] = [(20, 0.95), (40, 0.85), (80, 0.7), (200, 0.65), (400, 0.55), (401, 0.65)]
    private static let page = 0.35

    static func bound(_ notes: [Identifier.Note], isPage: Bool) -> Double? {
        // A trill or one key again and again stands in many pieces.
        let tops = Identifier.Chords(notes).tops, runs = Set(zip(tops, zip(tops.dropFirst(), tops.dropFirst(2))).map { [$0, $1.0, $1.1] }).count
        guard runs >= 8 else { return nil }
        return isPage ? page : bounds.last { notes.count >= $0.notes }?.worth
    }

    /// How many of the matches are likely, from the first one on.
    static func likely(_ matches: [Identifier.Match], _ notes: [Identifier.Note], isPage: Bool) -> Int {
        guard let bound = bound(notes, isPage: isPage) else { return 0 }
        return matches.prefix { $0.worth >= bound }.count
    }
}

/// What was played, in several goes if need be.
struct Heard {
    private(set) var notes: [Identifier.Note] = []
    private var down: [Int: Int] = [:]
    /// What is taken from the time of the clock; nothing before the first key.
    private var zero: Double?

    /// Goes on a second after what is there.
    mutating func begin() { zero = nil }

    mutating func key(_ key: Int, _ isDown: Bool, _ time: Double) {
        // Struck again, it ends what it still held.
        if let index = down.removeValue(forKey: key), let zero { notes[index].length = max(0.02, time - zero - notes[index].time) }
        if isDown {
            let from = zero ?? time - (notes.map { $0.time + $0.length }.max().map { $0 + 1 } ?? 0)
            zero = from
            down[key] = notes.count
            notes.append(.init(time: time - from, key: key, length: 0.1))
        }
    }

    mutating func end() { (down, zero) = ([:], nil) }
}

/// Pieces that the search did not find and the user named: what was played or read of them is compared from then on.
struct Known: Codable, Identifiable {
    /// The number in the user's list.
    let id: String
    var title: String, composer: String
    /// Time, key and length of each.
    let notes: [[Double]]

    init(id: String, title: String, composer: String, _ notes: [Identifier.Note]) {
        (self.id, self.title, self.composer) = (id, title, composer)
        self.notes = notes.map { [($0.time * 1000).rounded() / 1000, Double($0.key), ($0.length * 1000).rounded() / 1000] }
    }
    var score: Identifier.Score { .init(notes.filter { $0.count == 3 }.map { .init(time: $0[0], key: Int($0[1]), length: $0[2]) }) }

    static func read(_ folder: URL = .applicationSupportDirectory) -> [Known] { Kept.read([Known].self, folder.appending(path: "known.json"), "the pieces that you named") ?? [] }
    static func write(_ all: [Known], _ folder: URL = .applicationSupportDirectory) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Kept.write(JSONEncoder().encode(all), to: folder.appending(path: "known.json"))
    }
}

/// The composer and the number in the words above the music. Titles alone are too often those of other pieces (work: identify.md).
struct Heading {
    private let words: Set<String>, numbers: [String]

    init(_ lines: [String]) {
        let text = lines.joined(separator: " \n ").folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en"))
        words = Set(PieceList.split(text))
        // As the numbers of the list end: "op25-11", "bwv774", "k545".
        var found: [String] = []
        func each(_ pattern: String, _ take: ([String?]) -> Void) {
            guard let search = try? NSRegularExpression(pattern: pattern) else { return }
            for hit in search.matches(in: text, range: NSRange(text.startIndex..., in: text)) { take((1..<hit.numberOfRanges).map { Range(hit.range(at: $0), in: text).map { String(text[$0]) } }) }
        }
        let number = "(?:no?[.ºo°r]*|n[.ºo°r]+|/|,)\\s*"
        each("\\b(?:op|opus|oeuvre)[.:;,]?\\s*(\\d{1,3})(?:[a-z]?[\\s,.]*\(number)(\\d{1,2})\\b)?") { parts in
            guard let own = parts[0] else { return }
            var inner = parts[1], isGuess = false
            // "Op. 10" on one line, "No. 3" on another.
            if inner == nil { var all: Set<String> = []; each("\\bn[.ºo°r]+\\s*(\\d{1,2})\\b") { if let one = $0[0] { all.insert(one) } }; if all.count == 1 { (inner, isGuess) = (all.first, true) } }
            found.append("op\(own)" + (inner.map { "-\($0)" } ?? ""))
            // "Sonata No. 8, Op. 13": the number may be that of the sonata.
            if isGuess { found.append("op\(own)") }
        }
        each("\\bbwv\\.?\\s*(anh\\.?\\s*)?(\\d{1,4})") { found.append("bwv" + ($0[0] == nil ? "" : "anh") + ($0[1] ?? "")) }
        each("\\b(?:kv|k)[.\\s]{0,3}(\\d{1,3})\\b") { found.append("k" + ($0[0] ?? "")) }
        each("\\bd[.\\s]{0,2}(\\d{2,3})(?:[\\s,.]*\(number)(\\d{1,2})\\b)?") { found.append("d" + ($0[0] ?? "") + ($0[1].map { "-\($0)" } ?? "")) }
        each("\\bhob[.\\s]*xvi\\s*[:/.]?\\s*(\\d{1,2})") { found.append("hobxvi-" + ($0[0] ?? "")) }
        each("\\bwoo\\.?\\s*(\\d{1,3})") { found.append("woo" + ($0[0] ?? "")) }
        numbers = found
    }

    /// The piece that both name.
    func work(in list: PieceList) -> ListedPiece? {
        guard !numbers.isEmpty else { return nil }
        let composers = Set(list.composers.indices.filter { index in
            let own = PieceList.split(list.composers[index].name).filter { $0.count > 3 }
            return !own.isEmpty && own.allSatisfy(words.contains)
        })
        for number in numbers {
            let found = list.works.filter { composers.contains($0.c) && $0.id.hasSuffix("-" + number) }
            if found.count == 1 { return found[0] }
        }
        return nil
    }
}
