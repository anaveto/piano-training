import Foundation

/// What was heard, or stands there as chord symbols, is looked for on the keys, without a beat: every note in its order, however long it takes. It is over when the last one is found.
/// A wrong key takes nothing away: the next one that fits goes on where the search stood. Whoever begins again, or goes back some notes, is followed.
struct Seeking {
    /// What a key was. `open`: it may begin the music again, or be a wrong one; the next key tells.
    enum Sort { case right, wrong, open }
    /// How the keys stand for the notes: as they sounded; all of them in one octave, whichever it is; each in any octave, one key for all notes of its tone; the same, and each note
    /// needs a key of its own: a chord with the root in both hands is there with both of them.
    enum Octaves { case same, one, any, each }
    /// The hands from some step on: what of the step at hand is still to be struck, the octave, and the keys that led there.
    private struct Run { var step: Int, left: Set<Int>, shift: Int?, keys: [Int] = [] }
    /// Keys struck so soon after the last one of a chord belong to it.
    static let together = 0.15

    /// What is struck together, one after the other; and the tones, 0 to 11, that are neither asked for nor wrong with each.
    private let steps: [Set<Int>], free: [Set<Int>], octaves: Octaves
    private var main: Run
    /// Begun again: from the start or, once a key was wrong, from any step before.
    private var others: [Run] = []
    /// After a wrong key: played on as if it had stood for its note. The step that would come next, whether the last key fitted, and the steps that did not.
    private var on: (step: Int, fits: Bool, wrong: Set<Int>)?
    /// The steps that the first key did not find.
    private var missed: Set<Int> = []
    /// Each key, with the step that was looked for as it was struck.
    private(set) var sorts: [Sort] = []
    private(set) var stood: [Int] = []
    private var last = -Double.infinity

    init(_ steps: [Set<Int>], free: [Set<Int>] = [], octaves: Octaves) {
        (self.steps, self.free, self.octaves) = (steps, free.isEmpty ? steps.map { _ in [] } : free, octaves)
        main = Run(step: 0, left: steps.first ?? [], shift: nil)
    }

    /// The step that is looked for.
    var next: Int { main.step }
    var isFound: Bool { main.step >= steps.count }
    /// Played on to the last note, which was right, but not all before it.
    var isThrough: Bool { !isFound && on.map { $0.step >= steps.count && $0.fits } == true }
    /// The share of the notes that the first key found. A long search for one of them counts once.
    var share: Double { steps.isEmpty ? 0 : 1 - Double((isThrough ? missed.union(on!.wrong) : missed).count) / Double(steps.count) }
    /// The step that is looked for had a wrong key.
    var isMissed: Bool { missed.contains(main.step) }
    /// A step that was found counts as one that was not, for another reason.
    mutating func miss(_ step: Int) { missed.insert(step) }
    /// It is heard once more: what was played on is over.
    mutating func rest() { settle(); on = nil }
    /// What was wrong while it was played on counts once it came to its end. Where the search goes on at the note that it stood at, nobody played on: a line that has the same notes twice only looked like it.
    private mutating func settle() { if isThrough { missed.formUnion(on!.wrong) } }

    /// The note among these that a key stands for, and the octave that all would have.
    private func match(_ key: Int, _ notes: Set<Int>, _ shift: Int?) -> (note: Int, shift: Int?)? {
        func near(_ notes: [Int]) -> Int? { notes.filter { ($0 - key) % 12 == 0 }.min { abs($0 - key) < abs($1 - key) } }
        switch octaves {
        case .same: return notes.contains(key) ? (key, 0) : nil
        case .any, .each: return near(Array(notes)).map { ($0, nil) }
        case .one:
            if let shift { return notes.contains(key - shift) ? (key - shift, shift) : nil }
            return near(Array(notes)).map { ($0, key - $0) }
        }
    }

    /// Whether the key fits there; then the run is one key further.
    private func goes(_ run: inout Run, _ key: Int, _ number: Int) -> Bool {
        guard run.step < steps.count, let own = match(key, run.left, run.shift) else { return false }
        run.left = run.left.filter { $0 != own.note && (octaves != .any || ($0 - key) % 12 != 0) }
        run.shift = own.shift
        run.keys.append(number)
        if run.left.isEmpty { (run.step, run.left) = (run.step + 1, run.step + 1 < steps.count ? steps[run.step + 1] : []) }
        return true
    }

    /// A key at this time. The sorts of those before it may change with it.
    @discardableResult mutating func hear(_ key: Int, at time: Double) -> Sort {
        guard !isFound else { return .right }
        let number = sorts.count, step = main.step, isSoon = time - last < Self.together
        last = time
        sorts.append(.open)
        stood.append(step)
        // A tone of a chord once more, in another octave too, or one that is neither asked for nor wrong.
        func isMore(_ of: Int, _ left: Set<Int>) -> Bool { steps[of].count > 1 && match(key, steps[of], main.shift) != nil && match(key, left, main.shift) == nil }
        // Where each note needs its key, the next chord takes the one that it asks for.
        func isAsked() -> Bool { octaves == .each && match(key, main.left, main.shift) != nil }
        if main.left != steps[step] ? isMore(step, main.left) : step > 0 && isSoon && !isAsked() && isMore(step - 1, []) { sorts[number] = .right; return .right }
        if free[step].contains((key % 12 + 12) % 12), match(key, main.left, main.shift) == nil { sorts[number] = .right; return .right }

        var next: [Run] = [], ended: [Run] = []
        for var run in others { if goes(&run, key, number) { next.append(run) } else { ended.append(run) } }
        if step > 0 {
            for first in missed.contains(step) ? 0..<step : 0..<1 {
                // Only from the start on in another octave.
                var run = Run(step: first, left: steps[first], shift: first == 0 ? nil : main.shift)
                if goes(&run, key, number) { next.append(run) }
            }
        }
        // Of two that stand at the same place the longer one has the keys of the other.
        others = next.enumerated().filter { index, run in !next.enumerated().contains { $0.offset != index && $0.element.step == run.step && $0.element.left == run.left && $0.element.shift == run.shift && ($0.element.keys.count, $0.offset) > (run.keys.count, index) } }.map(\.element)
        for run in others where run.keys.count > 1 { run.keys.forEach { sorts[$0] = .right } }
        // One note alone does not settle the octave: after it the key that sounded is right, too.
        if step == 1, main.left == steps[1], octaves == .one, match(key, main.left, main.shift) == nil, main.left.contains(key) { main.shift = 0 }
        let isNext = goes(&main, key, number)
        // Begun again in another octave it goes on there.
        if !isNext, let ahead = others.filter({ $0.step > main.step }).max(by: { $0.step < $1.step }) { main = Run(step: ahead.step, left: ahead.left, shift: ahead.shift) }
        if isNext || main.step > step {
            sorts[number] = .right
            // The search went on where it stood. Where a note comes twice, the same key may be the next one of what is played on.
            if main.step > step, !follows(key) {
                if !isNext { settle() }
                on = nil
            }
        } else {
            goOn(key, number, step, from: ended.filter { $0.keys.count > 1 }.map(\.step).max())
        }
        ended.forEach { end($0) }
        // Nothing can begin again any more.
        if isFound { others.forEach { end($0) }; others = [] }
        return sorts[number]
    }

    /// The key is the next one of what is played on.
    private mutating func follows(_ key: Int) -> Bool {
        guard let own = on, own.step < steps.count, match(key, steps[own.step], main.shift) != nil else { return false }
        on = (own.step + 1, true, own.wrong)
        return true
    }

    /// A key that was not looked for: right where the music is played on, else wrong, unless it begins again there. `from`: how far it had come when it was begun again.
    private mutating func goOn(_ key: Int, _ number: Int, _ step: Int, from broken: Int?) {
        // Of chords nobody can say for which note a wrong key stood.
        let isLine = steps.allSatisfy { $0.count == 1 }
        if follows(key) { sorts[number] = .right; return }
        if others.contains(where: { $0.keys.contains(number) }) { return }
        sorts[number] = .wrong
        settle()
        missed.insert(step)
        guard isLine else { return }
        if let broken { on = (broken + 1, false, [broken]) } else if let own = on, own.step < steps.count { on = (own.step + 1, false, own.wrong.union([own.step])) } else { on = (step + 1, false, []) }
    }

    /// A run that led nowhere: one key alone was no beginning, but a wrong one.
    private mutating func end(_ run: Run) {
        guard run.keys.count == 1, sorts[run.keys[0]] == .open else { return }
        sorts[run.keys[0]] = .wrong
        missed.insert(stood[run.keys[0]])
    }
}
