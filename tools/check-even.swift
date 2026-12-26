// Checks the judge of evenness with players whose faults are known: trained pianists pass, and each fault that is heard is named.
//   swiftc -O -swift-version 5 -o check-even check-even.swift(as main.swift) ../PianoTraining/Evenness.swift
//   ./check-even [recorded.json: lists of [key, milliseconds, velocity], each list one time through a figure of even notes]
import Foundation

var bad = 0
func say(_ ok: Bool, _ text: String) { if !ok { bad += 1 }; print(ok ? "ok " : "BAD", text) }
func normal(_ spread: Double) -> Double { spread * (-2 * log(Double.random(in: 1e-9...1))).squareRoot() * cos(2 * .pi * Double.random(in: 0...1)) }

/// Even notes, `four` to a beat, `length` seconds each, with a fault that changes the time and the loudness of some of them.
func play(_ count: Int, _ length: Double, four: Int = 4, hands: Int = 2, time: Double = 0, loud: Double = 0, asked: ((Int) -> Double)? = nil, fault: (_ staff: Int, _ note: Int) -> (Double, Int) = { _, _ in (0, 0) }) -> [Evenness.Stroke] {
    (0..<hands).flatMap { staff in (0..<count).map { note in
        let (late, louder) = fault(staff, note), level = asked?(note) ?? 60
        return Evenness.Stroke(id: staff * 1000 + note, staff: staff, at: Double(note) * length, after: (normal(time) + late).rounded() / 1000, velocity: Int((level + normal(loud)).rounded()) + louder,
                               beat: note / four, place: Double(note % four) / Double(four), asked: asked?(note))
    } }
}

@main struct Check {
    static func main() {
        let limits = Strict(), fast = 15.0 / 140
        func share(_ make: () -> [Evenness.Stroke], _ right: (Evenness) -> Bool) -> Int { (0..<400).filter { _ in right(Evenness(make(), limits)) }.count / 4 }
        /// `or`: the same fault in other words, where one of its notes is far off by itself.
        func named(_ name: String, _ words: String, or other: String? = nil, least: Int = 95, _ make: () -> [Evenness.Stroke]) {
            let own = share(make) { $0.problems.contains { $0.contains(words) || other.map($0.contains) == true } }
            say(own >= least, "\(name): named in \(own) of 100, as in \u{201C}\(Evenness(make(), limits).problems.joined(separator: " · "))\u{201D}")
        }
        say(Evenness(play(32, fast), limits).isClean && Evenness(play(32, fast), limits).faults.isEmpty, "exactly played: clean")
        for (name, length, least) in [("8 notes a second", 0.125, 95), ("sixteenths at 140", fast, 85), ("sixteenths at 60", 0.25, 95)] {
            // Deviations of 8.4 ms between neighbouring notes are 5.9 ms of each one.
            let make = { play(32, length, hands: 1, time: 5.9, loud: 5) }, clean = share(make, \.isClean)
            say(clean >= least, "a trained pianist, \(name): \(clean) of 100 exercises clean, \((0..<200).map { _ in Evenness(make(), limits).faults.count }.reduce(0, +) * 100 / 6400) of 100 notes yellow")
            // A session that pushes the speed ends there only if it is certain, or not clean once more.
            for (hands, least) in [(1, 95), (2, 90)] {
                func one() -> Evenness { Evenness(play(32, length, hands: hands, time: 5.9, loud: 5), limits) }
                let wrong = (0..<4000).filter { _ in let own = one(); return !own.isClean && (!own.isDoubtful || !one().isClean) }.count
                say(4000 - wrong >= 40 * least, "      \(hands == 1 ? "one hand" : "both hands"): \(Double(wrong) / 40) of 100 are taken for the limit of the day")
            }
            // What the others are blamed for, of 10,000.
            var blamed: [String: Int] = [:]
            for _ in 0..<10_000 { for text in Set(Evenness(make(), limits).problems.map { $0.contains(" of ") ? "a place in the beat" : $0.contains("uneven") ? "an uneven beat" : $0.contains("time") ? "a note out of time" : $0.contains("too") ? "a note too loud or soft" : "off the beat" }) { blamed[text, default: 0] += 1 } }
            print("      not clean for", blamed.sorted { $0.value > $1.value }.map { "\($0.key): \(Double($0.value) / 100) of 100" }.joined(separator: ", "))
        }
        for size in [15.0, 9] {
            named("the 2nd of 4 is \(Int(size)) ms late, the 3rd \(Int(size)) early, 1st and 4th exact", "2nd of 4 late") { play(32, fast, time: 3) { _, note in ([0, size, -size, 0][note % 4], 0) } }
        }
        named("the 4th of 4 early, one hand", "right hand 4th of 4 early") { play(32, fast, time: 3) { staff, note in (staff == 0 && note % 4 == 3 ? -14 : 0, 0) } }
        named("the 2nd of 3 late", "2nd of 3 late") { play(30, 0.15, four: 3, time: 4) { _, note in (note % 3 == 1 ? 18 : 0, 0) } }
        named("one beat of eight stumbles", "uneven", or: "out of time") { play(32, fast, hands: 1, time: 3) { _, note in ((12..<16).contains(note) ? [0, 17, -15, 12][note % 4] : 0, 0) } }
        named("one note 40 ms late", "out of time", least: 90) { play(32, fast, hands: 1, time: 3) { _, note in (note == 13 ? 40 : 0, 0) } }
        named("a pp round with one mf note", "1 note too loud") { play(32, fast, hands: 1, time: 3, loud: 3, asked: { _ in 32 }) { _, note in (0, note == 9 ? 36 : 0) } }
        named("an f round with one p note", "1 note too soft") { play(32, fast, hands: 1, time: 3, loud: 4, asked: { _ in 82 }) { _, note in (0, note == 20 ? -38 : 0) } }
        named("the same where no loudness is asked", "1 note too soft") { play(32, fast, hands: 1, time: 3, loud: 4) { _, note in (0, note == 20 ? -34 : 0) } }
        named("all of it 50 ms ahead of the beat", "ahead of the beat") { play(32, fast, time: 5) { _, _ in (-50, 0) } }
        named("the left hand 32 ms after the right one", "right hand first", least: 90) { play(32, fast, time: 3) { staff, _ in (staff == 1 ? 32 : 0, 0) } }
        say(share({ play(48, fast, hands: 1, time: 3) { _, note in (25 * sin(Double(note) / 48 * 2 * .pi), 0) } }, \.isClean) >= 90, "the tempo breathes by 25 ms over twelve beats: no uneven notes")
        for (name, from, to) in [("crescendo from pp to ff", 32.0, 96.0), ("diminuendo from ff to pp", 96, 32)] {
            say(share({ play(16, fast, hands: 1, time: 3, loud: 4, asked: { from + (to - from) * Double($0) / 15 }) }, \.isClean) >= 85, "a \(name) over four beats is no fault")
            say(share({ play(16, fast, hands: 1, time: 3, loud: 4, asked: { from + (to - from) * Double($0) / 15 }).map { var own = $0; own.asked = nil; return own } }, \.isClean) >= 85, "nor where no sign asks for it")
        }
        let slow = Evenness(play(8, 1, four: 1, hands: 1, time: 25), limits)
        say(slow.faults.isEmpty, "slow notes are left to the beat")
        guard CommandLine.arguments.count > 1 else { return done() }
        let recorded = try! JSONDecoder().decode([[[Double]]].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        for own in recorded {
            // No metronome: the line through all of it stands for the beat.
            let first = own[0][1], length = (own.last![1] - first) / Double(own.count - 1)
            let strokes = own.enumerated().map { Evenness.Stroke(id: $0, staff: 0, at: Double($0) * length / 1000, after: ($1[1] - first - Double($0) * length) / 1000, velocity: Int($1[2]), beat: $0 / 4, place: Double($0 % 4) / 4) }
            var free = limits
            free.judgesBeat = false
            let result = Evenness(strokes, free), yellow = result.faults.values.filter { $0.contains(.early) || $0.contains(.late) }.count
            print(String(format: "%4.0f ms a note, sixteenths at %3.0f: %2d of %d off in time, %2d in loudness: ", length, 15000 / length, yellow, own.count, result.faults.values.filter { $0.contains(.loud) || $0.contains(.soft) }.count) + result.problems.joined(separator: " · "))
        }
        done()
    }
    static func done() { print(bad == 0 ? "PASS" : "FAIL: \(bad)") }
}
