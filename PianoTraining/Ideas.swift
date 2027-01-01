import Foundation

/// What is done with an idea that was heard, from copying it to one's own. Each step begins with playing it back.
enum SoloStep: String, Codable, CaseIterable, Identifiable {
    case copy, change, manner, own
    var id: String { rawValue }
    var name: String { ["copy": "Copy it", "change": "Change one thing", "manner": "Play one like it", "own": "Play your own"][rawValue]! }
}

/// The one thing that is changed.
enum SoloChange: String, CaseIterable {
    case rhythm, end, place
    var task: String { ["rhythm": "Change its rhythm, and keep its notes", "end": "Keep it, but change its last bar", "place": "Take it through all the chords"][rawValue]! }
}

/// Something short to copy, from the tunes of the app (tools/sight-reading/make-ideas.py).
struct Idea {
    enum Kind {
        /// A bar over one chord, which can be moved to any other; `place`: its first note, in steps of the scale over the chord's root.
        case bar(SoloExercise.Motif, place: Int)
        /// Over all the chords of a progression; keys in half steps from the tonic.
        case phrase([SoloExercise.Note])
    }
    let id: String, kind: Kind
    /// In how many tunes it is, and the name of one of them.
    let count: Int, tune: String

    var isBar: Bool { if case .bar = kind { true } else { false } }
    var source: String { isBar ? "in \(count) tunes" : "from \(tune)" }
}

enum Ideas {
    /// The checks set another file.
    nonisolated(unsafe) static var file = Bundle.main.url(forResource: "Tunes", withExtension: "ideas")
    /// The frequent ones first, the shorter ones of those before the others.
    static let all: (bars: [Idea], phrases: [String: [Idea]]) = {
        guard let file, let text = try? String(contentsOf: file, encoding: .utf8) else { return ([], [:]) }
        var bars: [Idea] = [], phrases: [String: [Idea]] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            if parts.count == 7, parts[0] == "bar", let count = Int(parts[1]), let end = Double(parts[4]), let place = Int(parts[5]) {
                let motif = SoloExercise.Motif(beats: parts[2].split(separator: ",").compactMap { Double($0) }, steps: parts[3].split(separator: ",").compactMap { Int($0) }, end: end)
                guard !motif.beats.isEmpty, motif.beats.count == motif.steps.count else { continue }
                bars.append(Idea(id: "idea:\(parts[2]):\(parts[3])", kind: .bar(motif, place: place), count: count, tune: parts[6]))
            } else if parts.count == 5, parts[0] == "phrase", let count = Int(parts[1]) {
                let notes = parts[3].split(separator: ";").compactMap { note -> SoloExercise.Note? in
                    let own = note.split(separator: "/").compactMap { Double($0) }
                    return own.count == 3 ? SoloExercise.Note(key: Int(own[0]), on: own[1], off: own[2], force: 1.25) : nil
                }
                phrases[parts[2], default: []].append(Idea(id: "idea:\(parts[2]):\(phrases[parts[2]]?.count ?? 0)", kind: .phrase(notes), count: count, tune: parts[4]))
            }
        }
        return (bars, phrases)
    }()

    /// Those for a progression and a way of playing, in their order: at first bars that go from chord to chord, then phrases in between.
    /// `notes`: over each chord just so many different ones; 0 for any number, those with three and more first where the notes of the chord are asked for.
    static func order(_ progression: Progression, _ way: SoloWay, notes: Int = 0) -> [Idea] {
        // No tune of the app has an altered scale.
        guard !way.isOnSongs, way != .altered else { return [] }
        let some = all.bars.filter { own in
            guard case .bar(let motif, _) = own.kind else { return false }
            if notes > 0 { return Set(motif.steps).count == notes }
            return way == .few ? Set(motif.steps).count <= 2 : ![.motif, .fours].contains(way) || motif.beats.count > 2
        }
        func isWide(_ own: Idea) -> Bool { if case .bar(let motif, _) = own.kind { Set(motif.steps).count > 2 } else { true } }
        let bars = way == .tones && notes == 0 ? some.filter(isWide) + some.filter { !isWide($0) } : some
        let phrases = notes > 0 || [.few, .motif].contains(way) ? [] : all.phrases[progression.id] ?? [], begin = way == .fours ? 0 : min(6, bars.count)
        var out = Array(bars[..<begin])
        for index in 0..<max(bars.count - begin, phrases.count) {
            if index < phrases.count { out.append(phrases[index]) }
            if begin + index < bars.count { out.append(bars[begin + index]) }
        }
        return out
    }
}

extension SoloExercise {
    /// An idea over the chords, `bars` of them; nil where it is not what the way of playing asks for.
    static func line(_ idea: Idea, _ moments: [Moment], _ bars: Int, _ way: SoloWay, in key: MusicKey, notes: Int = 0) -> [Note]? {
        func moment(_ beat: Double) -> Moment { moments[moments.lastIndex { $0.from <= beat } ?? 0] }
        func allowed(_ own: Moment) -> Set<Int> { way == .tones || way == .few ? own.tones : own.scale }
        var out: [Note] = []
        switch idea.kind {
        case .bar(let motif, let place):
            var last = 71
            for bar in 0..<bars {
                let from = Double(4 * bar), own = moment(from), scale = (43...100).filter { own.scale.contains($0 % 12) }
                // As far over the root as in the tunes; in a scale with more notes, or of two alone, from a note of the chord.
                let starts = scale.indices.filter { index in
                    guard own.scale.count == 7 else { return own.tones.contains(scale[index] % 12) }
                    return index >= place && scale[index - place] % 12 == own.root
                }
                func far(_ index: Int) -> Int { abs(scale[index] - last) + (abs(scale[index] - 71) > 7 ? 5 : 0) }
                let steps = way == .few ? motif.steps.map { $0.signum() } : motif.steps
                guard let begin = starts.filter({ index in steps.allSatisfy { scale.indices.contains(index + $0) } }).min(by: { (far($0), $0) < (far($1), $1) }) else { return nil }
                last = scale[begin]
                for (index, beat) in motif.beats.enumerated() {
                    // Over a chord that came in the middle of the bar its nearest note.
                    let here = moment(from + beat), open = allowed(here), off = index + 1 < motif.beats.count ? motif.beats[index + 1] : motif.end
                    var key = scale[begin + steps[index]]
                    if here.from != own.from, !open.contains(key % 12) {
                        let around = [key - 1, key + 1, key - 2, key + 2]
                        guard let fits = around.first(where: { open.contains($0 % 12) }) else { return nil }
                        key = fits
                    }
                    out.append(Note(key: key, on: from + beat, off: from + off, force: 1.25))
                }
            }
        case .phrase(let notes):
            let home = ((key.sharps * 7) % 12 + 12 + (key.isMinor ? 9 : 0)) % 12, middle = Double(notes.map(\.key).reduce(0, +)) / Double(max(1, notes.count)), long = (notes.map(\.off).max() ?? 4) / 4
            // In the octave that is nearest to the middle of the right hand.
            let up = home + 12 * Int(((71 - middle - Double(home)) / 12).rounded()), least = Int(long.rounded(.up)), own = [1, 2, 4, 8].first { $0 >= least && bars % $0 == 0 } ?? bars
            // A progression of two bars goes round twice.
            for start in stride(from: 0, to: bars, by: own) {
                out += notes.map { Note(key: $0.key + up, on: $0.on + Double(4 * start), off: $0.off + Double(4 * start), force: 1.25) }
            }
        }
        guard !out.isEmpty, out.allSatisfy({ (55...93).contains($0.key) && moment($0.on).scale.contains($0.key % 12) }) else { return nil }
        switch way {
        case .tones, .few:
            let isBounded = notes == 0 || moments.allSatisfy { own in Set(out.filter { $0.on >= own.from && $0.on < own.to }.map { $0.key % 12 }).count <= notes }
            return isBounded && out.allSatisfy { moment($0.on).tones.contains($0.key % 12) } ? out : nil
        // Else it belongs to the notes of the chord.
        case .scale: return out.contains { !moment($0.on).tones.contains($0.key % 12) } ? out : nil
        case .guide:
            return moments.allSatisfy { own in out.first { $0.on >= own.from && $0.on < own.to }.map { own.guide.contains($0.key % 12) && $0.on == own.from } ?? false } ? out : nil
        default: return out
        }
    }

    // MARK: What is said of a step

    /// The second time round counts: the first one is there to get to know it.
    func judged(step hits: [Hit], isWritten: Bool = true) -> Result {
        let hits = hits.filter { $0.beat > -0.55 && $0.beat < beats }, border = border, met = matched(hits.filter { $0.beat < border }, [0]), first = met.fits, own = hits.filter { $0.beat >= border }
        // How the idea was played back, by which it comes again: in copying alone the second time as well.
        let line = met.met / Double(max(1, met.asked + first.filter { $0 == 0 }.count))
        guard !own.isEmpty else { return Result(fits: first, right: 0, count: 1, text: "nothing was played after the first time", wrong: [copied], line: step == .copy ? 0 : line) }
        if step == .copy {
            let copy = matched(own, [copied])
            return Result(fits: first + copy.fits, right: copy.met, count: max(1, copy.asked + copy.fits.filter { $0 == 0 }.count), text: ["\(Int(copy.met.rounded(.down))) of \(copy.asked) notes of the idea", isWritten ? named(copy.flaws) : nil].compactMap { $0 }.joined(separator: " · "),
                          wrong: copy.wrong, half: copy.half)
        }
        let rest = judged(own: own, from: copied), gaps = gaps(own + (step == .change && change == .place ? [] : silent.map { Hit(key: 0, beat: $0.beat + copied, end: $0.end! + copied) }), from: copied), good = rest.count == 0 ? 0 : rest.right / Double(rest.count)
        // From the beginning of the second time on.
        let played = upper(own.map { Hit(key: $0.key, beat: $0.beat - copied, end: $0.end.map { $0 - copied }) }, under: 7).line
        var share = good * (1 - gaps.beats / round), words: [String] = []
        switch step {
        case .change:
            let (isKept, isNew, text) = changed(played)
            share *= (isKept ? 1 : 0.5) * (isNew ? 1 : 0.5)
            words = text
        default:
            let isCopy = copied(played, 0..<round).map { $0 > Self.copy } ?? false, isDense = isDense(played.count), isNear = isNear(played)
            share *= (isCopy ? 0.5 : 1) * (isDense ? 1 : 0.75) * (isNear ? 1 : 0.75)
            words = [isCopy ? "it is the idea as it was" : isDense ? "about as many notes as the idea" : "\(played.count) notes, the idea has \(self.line.count)"] + (isNear ? [] : ["not where the idea is"])
        }
        words += [gaps.count == 0 ? "without a gap" : "\(gaps.count) gap\(gaps.count == 1 ? "" : "s")", rest.text]
        return Result(fits: first + rest.fits, right: share * Double(own.count), count: own.count, text: words.joined(separator: " · "), wrong: gaps.at + rest.wrong, line: line)
    }

    /// Three fifths of the idea's notes to one and two thirds as many.
    private func isDense(_ count: Int) -> Bool { let own = Double(line.count); return Double(count) >= min(own - 1, 0.6 * own) - 0.01 && Double(count) <= max(own + 2, own / 0.6) + 0.01 }

    /// Not further than a fourth over and under the idea, in any octave.
    private func isNear(_ played: [Hit]) -> Bool {
        guard let low = line.map(\.key).min(), let high = line.map(\.key).max(), let least = played.map(\.key).min(), let most = played.map(\.key).max() else { return false }
        return (-3...3).contains { least + 12 * $0 >= low - 5 && most + 12 * $0 <= high + 5 }
    }

    /// Whether what should stay is there, and whether what should change is no copy.
    private func changed(_ played: [Hit]) -> (isKept: Bool, isNew: Bool, words: [String]) {
        switch change {
        case .rhythm:
            // The same notes in their order; and of the places where one begins, one of seven or more is another.
            let kept = inOrder(line.map { $0.key % 12 }, played.map { $0.key % 12 }), same = 2 * Double(together(line.map(\.on), played.map(\.beat))) / Double(max(1, line.count + played.count))
            return (kept >= 0.6, same <= 0.86, [same <= 0.86 ? "another rhythm" : "the rhythm is as it was", kept >= 0.6 ? "the notes of the idea" : "not the notes of the idea"])
        case .end:
            let kept = copied(played, 0..<round - 4) ?? 0, end = copied(played, round - 4..<round)
            return (kept >= 0.6, (end ?? 1) <= Self.copy, [end == nil ? "the end is missing" : end! <= Self.copy ? "another end" : "the end is as it was", kept >= 0.6 ? "the rest is the idea" : "the rest is not the idea"])
        case .place:
            // In each bar its rhythm, and up and down as it goes.
            let first = line.filter { $0.on < 4 }, bars = Int(round / 4), early = edge(4)
            let there = (0..<bars).filter { bar in
                let own = played.filter { $0.beat >= Double(4 * bar) - (bar == 0 ? 0.3 : early) && $0.beat < Double(4 * bar + 4) - early }
                guard own.count == first.count, zip(own, first).allSatisfy({ abs($0.beat - Double(4 * bar) - $1.on) <= 0.35 }) else { return false }
                let turns = zip(own, own.dropFirst()).map { ($1.key - $0.key).signum() }, wanted = zip(first, first.dropFirst()).map { ($1.key - $0.key).signum() }
                return 2 * zip(turns, wanted).filter { $0 == $1 }.count >= wanted.count
            }.count
            let isKept = 4 * there >= 3 * bars, isNew = played.contains { $0.beat >= 4 - early }
            return (isKept, isNew, ["the idea in \(there) of \(bars) bars"])
        }
    }

    /// The longest row that both have, of the longer one's notes.
    private func inOrder(_ one: [Int], _ other: [Int]) -> Double {
        var row = Array(repeating: 0, count: other.count + 1)
        for own in one {
            var before = 0
            for index in other.indices { let old = row[index + 1]; row[index + 1] = own == other[index] ? before + 1 : max(old, row[index]); before = old }
        }
        // A note that is struck again is a change of the rhythm.
        let plain = other.indices.filter { $0 == 0 || other[$0] != other[$0 - 1] }.count, least = one.indices.filter { $0 == 0 || one[$0] != one[$0 - 1] }.count
        return Double(row.last!) / Double(max(1, max(min(one.count, max(least, row.last!)), min(other.count, max(plain, row.last!)))))
    }

    /// Notes that begin at the same time, each counted once.
    private func together(_ one: [Double], _ other: [Double]) -> Int {
        var left = other
        return one.filter { beat in
            guard let index = left.indices.filter({ abs(left[$0] - beat) <= 0.3 }).min(by: { abs(left[$0] - beat) < abs(left[$1] - beat) }) else { return false }
            left.remove(at: index)
            return true
        }.count
    }
}
