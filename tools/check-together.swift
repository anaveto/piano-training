// Chord notation and Progressions side by side (Together.swift): the common measure, what waits for what, and the order in which Automatic practice brings both.
//   swiftc -swift-version 5 -o check-together check-together.swift(as main.swift) ../PianoTraining/{…}.swift (the files that check-practice.swift names)
// check-together FOLDER [songs|jazz|both] [days]
import Foundation
import os

let log = Logger(OSLog.disabled)
UserDefaults.standard.register(defaults: ["checkUp": false])
UserDefaults.standard.setVolatileDomain(["openBlock": Data(), "notToday": [String: Any]()], forName: UserDefaults.argumentDomain)
var bad = 0
func expect(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", name); if !ok { bad += 1 } }

@MainActor func go() {
    let root = URL(fileURLWithPath: CommandLine.arguments[1]), days = CommandLine.arguments.count > 3 ? Int(CommandLine.arguments[3])! : 40
    let sources: [ChordSource] = CommandLine.arguments.count > 2 ? [["songs": .songs, "jazz": .jazz, "both": .both][CommandLine.arguments[2]]!] : [.both, .songs, .jazz]
    func own(_ id: String) -> Progression { Progression.all.first { $0.id == id }! }
    func key(_ name: String) -> MusicKey { (0..<30).map { MusicKey(rawValue: $0) }.first { $0.name == name }! }
    let g = key("G")

    // The measure.
    expect("songs: G before C before D", Together.share(chord: "7:", .songs) > Together.share(chord: "0:", .songs) && Together.share(chord: "0:", .songs) > Together.share(chord: "2:", .songs))
    expect("songs: I and V in G come before A7 and B♭m", Together.share(own("I*2-V*2"), in: g, .songs) > max(Together.share(chord: "9:7", .songs), Together.share(chord: "10:m", .songs)))
    expect("jazz: ii V I in F comes before F♯7", Together.share(own("ii7-V7-Imaj7*2"), in: key("F"), .jazz) > Together.share(chord: "6:7", .jazz))
    expect("keys that sound the same have the same, and one of the two is hardly written", Together.tonic(key("C♭")) == Together.tonic(key("B")) && Together.spelled(key("B")) > 0.8 && Together.spelled(key("C♭")) < 0.2)
    let keys = (0..<30).map { MusicKey(rawValue: $0) }
    // Chords by number, as bands in Nashville write them.
    func numbers(_ words: String, isMinor: Bool = false) -> String { words.split(separator: " ").map { Numeral(String($0)).number(isMinor: isMinor) }.joined(separator: " ") }
    expect("numbers: \(numbers("I V/3 vi I/5 IV I/3 ii7 V7 ♭VII Imaj7"))", numbers("I V/3 vi I/5 IV I/3 ii7 V7 ♭VII Imaj7") == "1 5/7 6- 1/5 4 1/3 2-7 57 ♭7 1maj7")
    expect("numbers in minor: \(numbers("i ♭VI ♭III ♭VII iv V7", isMinor: true))", numbers("i ♭VI ♭III ♭VII iv V7", isMinor: true) == "6- 4 1 5 2- 37")
    let written = Set(Progression.all.flatMap { own in own.chords.map { $0.number(isMinor: own.isMinor) } })
    expect("numbers: each of \(written.count) has its place, and no m is left", written.allSatisfy { one in one.contains { "1234567".contains($0) } && !one.replacingOccurrences(of: "maj", with: "").contains("m") })
    expect("every progression has a share in every key", Progression.all.allSatisfy { own in keys.filter { $0.isMinor == own.isMinor }.allSatisfy { key in [ChordSource.both, .songs, .jazz].allSatisfy { Together.share(own, in: key, $0) > 0 } } })

    for source in sources {
        // Two trainings alone in Automatic practice, with a player who misses one in twenty.
        var settings = Settings(); settings.chordSource = source; settings.harmony.source = source; settings.practiceLength = 40
        var day = 200, clock = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 18))!
        (Speeds.shared, Shades.shared) = (Speeds(isKept: false), Shades(isKept: false))
        Speeds.shared.today = { day }; Shades.shared.today = { day }
        let folder = root.appending(path: "\(source)"), statistics = Statistics(folder.appending(path: "statistics"))
        var courses: [Subject: Course] = [:]
        for subject in [Subject.chords, .harmony] { courses[subject] = Course(subject, settings, folder.appending(path: "course")); courses[subject]!.today = { day } }
        let chords = courses[.chords]!, harmony = courses[.harmony]!
        var seen = (0, 0), begunChords: Set<String> = [], begunItems: Set<String> = [], order: [(name: String, share: Double, day: Int)] = [], early = 0, unread: [String] = [], late: [String] = []
        /// What was begun since the last time.
        func look(_ number: Int) {
            let state = (chords.path.count - chords.items(.waiting).count, harmony.items(.learning).filter { !harmony.isNew($0) }.count + harmony.items(.known).count)
            guard state != seen else { return }
            seen = state
            for item in chords.path where chords[item].stage != .waiting && begunChords.insert(item).inserted {
                let share = Together.share(chord: item, source)
                order.append((chords.name(item), share, number))
                guard !Practice.waits(.harmony, courses) else { early += 1; continue }
                // A progression that more songs have, all of whose chords are firm, and that was not begun.
                if let first = harmony.path.first(where: { missed($0, share) }) { late.append("\(chords.name(item)) before \(Harmony.name(first)!)") }
            }
            for item in harmony.path where harmony[item].stage != .waiting && !harmony.isNew(item) && begunItems.insert(item).inserted {
                let (own, _) = Harmony.split(item)!, key = Harmony.key(item)!
                order.append((Harmony.name(item)!, Together.share(own, in: key, source), number))
                if !reads(own, key) { unread.append(Harmony.name(item)!) }
            }
        }
        func reads(_ own: Progression, _ key: MusicKey) -> Bool {
            own.chords.allSatisfy { chord in let id = "\((Together.tonic(key) + chord.semitones) % 12):\(chord.type.rawValue)"; return !chords.path.contains(id) || chords.isFirm(id) }
        }
        func missed(_ item: String, _ share: Double) -> Bool {
            guard harmony[item].stage == .waiting, let (own, _) = Harmony.split(item), let key = Harmony.key(item), Together.share(own, in: key, source) > share, reads(own, key) else { return false }
            return !harmony.path.contains { harmony[$0].stage != .waiting && !harmony.isNew($0) && Harmony.split($0)!.progression.id == own.id && Together.tonic(Harmony.key($0)!) == Together.tonic(key) }
        }
        for number in 0..<days {
            let begin = clock, practice = Practice(courses, statistics, settings)
            practice.now = { clock }; practice.start()
            while practice.stage != .done, clock.timeIntervalSince(begin) < 7200, let block = practice.block, let course = courses[block.subject] {
                clock += 4; practice.begin(); practice.practise(); course.begin()
                var rounds = 0
                while practice.stage == .training {
                    rounds += 1
                    if practice.isOver() || rounds > 3000 { practice.finish(share: nil); break }
                    let item = course.next(), right = Double.random(in: 0..<1) > 0.05
                    clock += block.subject == .chords ? 4 : 28
                    if block.subject == .chords { course.answer(chord: item, right: right, seconds: 1.5) } else { course.played(harmony: item, share: right ? 1 : 0.8) }
                    practice.practise(); look(number + 1)
                }
            }
            day += 1
            clock = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: clock))! + 18 * 3600
        }
        let isFirst = { (own: (name: String, share: Double, day: Int)) in own.name.contains(",") }
        print("  ", source, "\(begunChords.count) chords and \(begunItems.count) progressions begun in \(days) days; \(early) chords before the first progression could come")
        print("  ", order.prefix(60).map { "\($0.name) (\(Int($0.share.rounded())), day \($0.day))" }.joined(separator: " | "))
        expect("\(source): progressions come, the first on day \(order.first(where: isFirst)?.day ?? -1)", begunItems.count > 3)
        expect("\(source): no progression before its chords \(unread.prefix(3))", unread.isEmpty)
        expect("\(source): no chord before a progression that more have \(late.count) \(late.prefix(4))", late.isEmpty)
        expect("\(source): nothing is held back outside of a session", chords.later.isEmpty && harmony.later.isEmpty)
        let from = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
        for _ in 0..<50 { _ = Together.later(chords, harmony) }
        let spent = Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - from) / 50e6
        print("   what waits for what: \((10 * spent).rounded() / 10) ms of the processor")
    }
    if LeadBook.isThere { leadSheets(root.appending(path: "leads"), days) } else { print("no tunes here: Lead sheets are not checked") }
    print(bad == 0 ? "all checks passed" : "\(bad) BAD")
    exit(bad == 0 ? 0 : 1)
}

/// Chord notation and Lead sheets in Automatic practice: no key begins before it has a tune whose chords are firm. Without Chord notation nothing waits.
@MainActor func leadSheets(_ root: URL, _ days: Int) {
    for reads in [true, false] {
        var settings = Settings(); settings.practiceLength = 40
        var day = 200, clock = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 18))!
        (Speeds.shared, Shades.shared) = (Speeds(isKept: false), Shades(isKept: false))
        Speeds.shared.today = { day }; Shades.shared.today = { day }
        let folder = root.appending(path: "\(reads)"), statistics = Statistics(folder.appending(path: "statistics")), book = LeadBook.shared
        var courses: [Subject: Course] = [:]
        for subject in reads ? [Subject.chords, .leads] : [.leads] { courses[subject] = Course(subject, settings, folder.appending(path: "course")); courses[subject]!.today = { day } }
        let leads = courses[.leads]!
        var begun: [(item: String, day: Int, tunes: Int)] = [], early: [String] = [], loose = 0
        for number in 0..<days {
            let begin = clock, practice = Practice(courses, statistics, settings)
            practice.now = { clock }; practice.start()
            while practice.stage != .done, clock.timeIntervalSince(begin) < 7200, let block = practice.block, let course = courses[block.subject] {
                clock += 4; practice.begin(); practice.practise(); course.begin()
                var rounds = 0
                while practice.stage == .training {
                    rounds += 1
                    if practice.isOver() || rounds > 3000 { practice.finish(share: nil); break }
                    let item = course.next(), right = Double.random(in: 0..<1) > 0.05
                    clock += block.subject == .chords ? 4 : 28
                    if block.subject == .chords { course.answer(chord: item, right: right, seconds: 1.5) } else {
                        let own = Leads.split(item)!, all = book.takes(settings.leads, whole: own.way.isWhole), some = course.knows.map { book.known(all, sharps: own.sharps, $0) } ?? all
                        if reads, course.knows == nil { loose += 1 }
                        if !begun.contains(where: { $0.item == item }) {
                            begun.append((item, number + 1, some.count))
                            if some.isEmpty { early.append(item) }
                        }
                        course.played(harmony: item, share: right ? 1 : 0.8)
                    }
                    practice.practise()
                }
            }
            day += 1
            clock = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: clock))! + 18 * 3600
        }
        print("   lead sheets \(reads ? "with" : "without") Chord notation: \(begun.count) begun in \(days) days:", begun.prefix(24).map { "\($0.item) (day \($0.day), \($0.tunes) tunes)" }.joined(separator: " | "))
        expect("tunes \(reads ? "wait for their chords" : "come at once"): the first on day \(begun.first?.day ?? -1), none without a tune \(early.prefix(4)), \(loose) without a look at the chords", !begun.isEmpty && early.isEmpty && loose == 0 && (reads || begun[0].day == 1 && begun[0].tunes == book.all.count))
        expect("nothing is held back outside of a session", leads.later.isEmpty && leads.knows == nil)
    }
}
MainActor.assumeIsolated { go() }
