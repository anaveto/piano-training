// Chord notation and Progressions side by side (Together.swift): the common measure, what waits for what, and the order in which Automatic practice brings both.
//   tools/session/build.sh OUT tools/check-together.swift
//   check-together FOLDER [songs|jazz|both] [days]
import Foundation
import os

let log = Logger(OSLog.disabled)
UserDefaults.standard.register(defaults: ["checkUp": false])
UserDefaults.standard.setVolatileDomain(["openBlock": Data(), "notToday": [String: Any]()], forName: UserDefaults.argumentDomain)
var bad = 0
func expect(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", name); if !ok { bad += 1 } }

@MainActor func go() {
    let root = CommandLine.folder(1), days = CommandLine.arguments.count > 3 ? CommandLine.count(3) : 40
    let sources: [ChordSource] = CommandLine.arguments.count > 2 ? [["songs": .songs, "jazz": .jazz, "both": .both][CommandLine.arguments[2]] ?? stop("“\(CommandLine.arguments[2])” is none of songs, jazz, both")] : [.both, .songs, .jazz]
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
        var settings = Settings(); settings.chordSource = source; settings.practiceLength = 40
        var day = 200, clock = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 18))!
        (Speeds.shared, Shades.shared, Returning.shared) = (Speeds(isKept: false), Shades(isKept: false), Returning(isKept: false))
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
            }
        }
        func reads(_ own: Progression, _ key: MusicKey) -> Bool {
            own.chords.allSatisfy { chord in let id = "\((Together.tonic(key) + chord.semitones) % 12):\(chord.type.rawValue)"; return !chords.path.contains(id) || chords.isFirm(id) }
        }
        func missed(_ item: String, _ share: Double) -> Bool {
            guard harmony[item].stage == .waiting, let (own, _) = Harmony.split(item), let key = Harmony.key(item), Together.share(own, in: key, source) > share, reads(own, key) else { return false }
            return !harmony.path.contains { harmony[$0].stage != .waiting && !harmony.isNew($0) && Harmony.split($0)!.progression.id == own.id }
        }
        for number in 0..<days {
            let begin = clock, practice = Practice(courses, statistics, settings)
            practice.now = { clock }; practice.start()
            while practice.stage != .done, clock.timeIntervalSince(begin) < 7200, let block = practice.block, let course = courses[block.subject] {
                clock += 4; practice.begin(); practice.practise(); course.begin()
                var rounds = 0, goesOn: String?
                while practice.stage == .training {
                    rounds += 1
                    if practice.isOver() || rounds > 3000 { practice.finish(share: nil); break }
                    if block.subject == .chords {
                        let item = course.next(), right = Double.random(in: 0..<1) > 0.05
                        clock += 4; course.answer(chord: item, right: right, seconds: 1.5)
                        practice.practise(); look(number + 1)
                        continue
                    }
                    // In free tempo, 19 of 20 right: what the player knows when the key opens.
                    if settings.harmony.isFree {
                        let item = course.next(), isNew = course.isNew(item), share = rounds % 20 == 0 ? 0.5 : 1
                        if isNew, let own = Harmony.split(item)?.progression, let key = Harmony.key(item), !reads(own, key) { unread.append(Harmony.name(item) ?? item) }
                        clock += 25; course.played(harmony: item, share: share)
                        practice.practise(); look(number + 1)
                        continue
                    }
                    // As in the app: one key at a time up its ladder, 19 of 20 rounds clean at any tempo.
                    let group = course.begun ?? goesOn.flatMap { course.climb(harmony: $0) == nil ? nil : $0 } ?? Harmony.group(course.next()), id = Course.id(harmony: group)
                    goesOn = group
                    guard var climb = course.climb(harmony: group) else { rounds = 3000; continue }
                    // What the player knows when the key opens: it counts as begun once it is put away.
                    let item = "\(group):\(climb.key)"
                    if Speeds.shared.last["\(id):\(climb.key)"] == nil, let own = Harmony.split(item)?.progression, !reads(own, MusicKey(rawValue: climb.key)) { unread.append(Harmony.name(item) ?? item) }
                    while !climb.isOver {
                        let tempo = climb.tempo, turn: Climb.Turn = if case .free = climb.round { .free } else { Double.random(in: 0..<1) > 0.05 ? .clean : .mistake }
                        let seconds = 32 * 60 / Double(tempo); clock += seconds; climb.seconds += seconds
                        _ = climb.count(turn, settings.push, isLate: Speeds.shared.climbs(today: id).filter { $0.key != climb.key }.reduce(climb.seconds) { $0 + $1.seconds } >= 600)
                        _ = Speeds.shared.keep(climb, of: id, clean: turn == .clean ? tempo : nil)
                        course.played(harmony: "\(group):\(climb.key)", share: 1, climb: climb)
                        practice.practise(); look(number + 1)
                    }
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
    if LeadBook.isThere { leadSheets(root.appending(path: "leads"), days); realSongs(root.appending(path: "real"), days) } else { print("no tunes here: Lead sheets are not checked") }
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

/// Progressions in real songs: chords, progressions and lead sheets in Automatic practice, tunes as the reader brings them, with a player who misses one in twenty. Each
/// progression that is firm has its tune within days, where there is one.
@MainActor func realSongs(_ root: URL, _ days: Int) {
    var settings = Settings(); settings.practiceLength = 40
    var day = 200, clock = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 18))!
    (Speeds.shared, Shades.shared) = (Speeds(isKept: false), Shades(isKept: false))
    Speeds.shared.today = { day }; Shades.shared.today = { day }
    let statistics = Statistics(root.appending(path: "statistics")), book = LeadBook.shared
    func course(_ subject: Subject, _ name: String = "course") -> Course { let own = Course(subject, settings, root.appending(path: name)); own.today = { day }; return own }

    /// Eight bars, or whole tunes where there are none.
    func inTunes(_ own: Progression) -> [LeadBook.Place: Set<Int>] { let all = Together.places(of: own), eight = all.filter { $0.key.extract != nil }; return eight.isEmpty ? all : eight }
    // Two that become firm one after the other: the later one first, in its key, eight bars and then all of the tune; what else stands in it needs no other one.
    let harmony = course(.harmony, "alone"), leads = course(.leads, "alone")
    func learn(_ id: String, _ key: MusicKey) {
        let item = "\(id):\(Voicing.position.rawValue):\(key.rawValue)"
        harmony.keep(item, isKnown: false, steps: 0, due: day)
        for _ in 0..<200 where !harmony.isFirm(item) { harmony.played(harmony: item, share: 1); day += 1 }
    }
    let g = MusicKey(rawValue: 8), f = MusicKey(rawValue: 6)
    expect("nothing is firm: no tune", Together.turn(leads) == nil)
    leads.sequences = { Together.sequences(harmony) }
    expect("nothing is firm yet: no tune", Together.turn(leads) == nil)
    learn("I-IV-V-I", f); learn("I-V-vi-IV", g)
    expect("the newest first: \(Together.sequences(harmony).map { $0.name(numbers: false) })", Together.sequences(harmony).map { $0.name(numbers: false) } == ["I V vi IV in G", "I IV V I in F"])
    var turns: [String] = [], ids: [LeadBook.Place] = []
    while let turn = Together.turn(leads), turns.count < 12 {
        turns.append("\(turn.sequence.name(numbers: false)) (\(turn.item)): \(book.tunes[turn.place.tune].title), \(book.music(turn.place).bars.count) bars"); ids.append(turn.place)
        // The first time does not go well: the same comes again.
        leads.sing(turn, share: turns.count == 1 ? 0.3 : 1)
    }
    expect("in a real song: \(turns)", turns.count == 5 && ids[0] == ids[1] && ids[1].extract != nil && ids[2] == .init(tune: ids[0].tune, extract: nil) && turns.prefix(3).allSatisfy { $0.hasPrefix("I V vi IV in G (position:1)") }
           && turns.suffix(2).allSatisfy { $0.hasPrefix("I IV V I in F (position:-1)") } && ids[4] == .init(tune: ids[3].tune, extract: nil))
    expect("by number: \(Together.sequences(harmony)[0].name(numbers: true))", Together.sequences(harmony)[0].name(numbers: true) == "1 5 6- 4 in G")
    // Only with chords that are firm; and none in a check-up.
    let anew = course(.leads, "anew"); anew.sequences = leads.sequences
    anew.knows = { ["7:", "0:", "2:", "4:m"].contains($0) }
    let few = Together.turn(anew)
    expect("with four firm chords: \(few.map { "\($0.sequence.name(numbers: false)): \(book.tunes[$0.place.tune].title)" } ?? "none")", few.map { !book.known([$0.place], sharps: $0.sharps, anew.knows!).isEmpty } ?? true)
    anew.knows = { _ in false }
    expect("with no firm chord: none", Together.turn(anew) == nil)
    // Where it stands in no eight bars it gets the whole tune at once, and has had it when that went well.
    let long = course(.leads, "long"), only = Progression.all.filter { own in own.chords.count > 1 && !Together.places(of: own).isEmpty && !Together.places(of: own).contains { $0.key.extract != nil } }
    print("   only in whole tunes: \(only.map(\.title))")
    if let own = only.first {
        long.sequences = { [Together.Sequence(progression: own, key: own.keys[7], way: .position)] }
        let first = Together.turn(long)
        if let first { long.sing(first, share: 0.3) }
        let second = Together.turn(long)
        if let second { long.sing(second, share: 1) }
        expect("\(own.title): all of \(first.map { book.tunes[$0.place.tune].title } ?? "no tune"), once more after it went wrong, then done", first?.place.extract == nil && first?.isLast == true && first?.place == second?.place && Together.turn(long) == nil)
    }
    // A sequence stands in the key of the tune or in the relative one.
    let odd = Progression.all.filter { $0.chords.count > 1 && $0.isTriads && $0.group != .blues }.filter { own in Together.places(of: own).contains { place, shifts in !shifts.isSubset(of: [0, book.tunes[place.tune].minor ? 3 : 9]) } }
    expect("triads stand in the key of the tune or in the relative one, in no third: \(odd.map(\.title))", odd.isEmpty)
    // "In a song" on the page of Progressions: whatever is firm in Lead sheets, eight bars and then all of the tune; the next time another one.
    var some = settings
    expect("its page, automatic: the firm ones", Together.played(harmony, some).map(\.id) == Together.sequences(harmony).map(\.id))
    let new = course(.harmony, "new"), start = Together.played(new, some)
    expect("before anything was played the first of all: \(start.map { $0.name(numbers: false) })", start.count == 1)
    (some.autoHarmony, some.harmony.progressions, some.harmony.voicings, some.harmony.keys) = (false, ["I-V-vi-IV", "I*2"], [.shell, .close, .root], [g])
    let mine = Together.played(new, some)
    expect("by hand: the chosen ones, no single chord: \(mine.map { $0.name(numbers: false) })", mine.map { $0.name(numbers: false) } == ["I V vi IV in G"] && mine[0].way == .block)
    let songs = course(.leads, "songs"); var came: [Int] = []
    for _ in 0..<3 {
        let next = Together.songs(for: mine[0], songs, not: [])
        came.append(next[0].place.tune)
        expect("eight bars and all of \(book.tunes[next[0].place.tune].title)", next.count == 2 && next[0].place.extract != nil && next[1].place == .init(tune: next[0].place.tune, extract: nil) && next[1].goesOn && next.allSatisfy { $0.item == "block:1" })
        for one in next { songs.sing(one, share: 1) }
        expect("it had its song", songs.sung(mine[0].id)?.isDone == true)
    }
    expect("another tune each time", zip(came, came.dropFirst()).allSatisfy { $0 != $1 })
    expect("those that a tune has", Together.inSongs(mine, settings.leads).count == 1)

    // Weeks of Automatic practice.
    var courses: [Subject: Course] = [:]
    for subject in [Subject.chords, .harmony, .leads] { courses[subject] = course(subject) }
    let (reads, own) = (courses[.harmony]!, courses[.leads]!)
    var firm: [String: (day: Int, name: String, own: Progression)] = [:], sung: [String: Int] = [:], whole: [String: Int] = [:], tried = 0, tunes = 0, spent = 0.0, most = 0.0, older = 0, loose = 0, elsewhere = 0, firsts: [String] = [], again = 0, had: Set<Int> = [], recent: [LeadBook.Place] = []
    for number in 1...days {
        let begin = clock, practice = Practice(courses, statistics, settings)
        practice.now = { clock }; practice.start()
        while practice.stage != .done, clock.timeIntervalSince(begin) < 7200, let block = practice.block, let course = courses[block.subject] {
            clock += 4; practice.begin(); practice.practise(); course.begin()
            var rounds = 0, wasTurn = false
            while practice.stage == .training {
                rounds += 1
                if practice.isOver() || rounds > 3000 { practice.finish(share: nil); break }
                let right = Double.random(in: 0..<1) > 0.05
                if block.subject == .leads {
                    let from = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID), turn = wasTurn ? nil : Together.turn(own, not: recent), took = Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - from) / 1e6
                    (spent, most, tried) = (spent + took, max(most, took), tried + 1)
                    wasTurn = turn != nil
                    if let turn {
                        tunes += 1; recent = (recent + [turn.place]).suffix(60)
                        let list = Together.sequences(reads)
                        if own.sung(turn.id) == nil {
                            if !had.insert(turn.place.tune).inserted { again += 1 }
                            if firsts.count < 40 { firsts.append("\(turn.sequence.name(numbers: false)): \(book.tunes[turn.place.tune].title)") }
                            if Together.tonic(turn.sequence.key) != Together.tonic(list.first { $0.id == turn.id }!.key) { elsewhere += 1 }
                            // A newer one without a tune, that has tunes with firm chords in its own key.
                            if list.prefix(while: { $0.id != turn.id }).contains(where: { newer in own.sung(newer.id) == nil && inTunes(newer.progression).contains { place, shifts in shifts.contains { shift in
                                (-7...7).contains { sharps in (Together.tonic(MusicKey(rawValue: sharps + (book.tunes[place.tune].minor ? 22 : 7))) + shift - Together.tonic(newer.key)) % 12 == 0 && !book.known([place], sharps: sharps, own.knows!).isEmpty } } } }) { older += 1 }
                        }
                        if book.known([turn.place], sharps: turn.sharps, own.knows!).isEmpty { loose += 1 }
                        clock += turn.place.extract == nil ? 90 : 28
                        own.played(harmony: turn.item, share: right ? 1 : 0.3); own.sing(turn, share: right ? 1 : 0.3)
                        for one in list where sung[one.id] == nil && own.sung(one.id).map({ $0.turns > 0 }) == true { sung[one.id] = number }
                        for one in list where whole[one.id] == nil && own.sung(one.id)?.isDone == true { whole[one.id] = number }
                    } else { clock += 28; own.played(harmony: own.next(), share: right ? 1 : 0.8) }
                } else {
                    let item = course.next()
                    clock += block.subject == .chords ? 4 : 28
                    if block.subject == .chords { course.answer(chord: item, right: right, seconds: 1.5) } else { course.played(harmony: item, share: right ? 1 : 0.8) }
                }
                practice.practise()
            }
            for one in Together.sequences(reads) where firm[one.id] == nil { firm[one.id] = (number, one.name(numbers: false), one.progression) }
        }
        day += 1
        clock = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: clock))! + 18 * 3600
    }
    let with = firm.filter { id, state in !Together.places(of: state.own).isEmpty }, without = Set(firm.filter { with[$0.key] == nil }.map(\.value.own.title)).sorted()
    let waits = with.compactMap { id, state in sung[id].map { $0 - state.day } }.sorted(), open = with.filter { sung[$0.key] == nil }.map { (name: $0.value.name, days: days - $0.value.day) }.sorted { $0.days > $1.days }
    print("   first ones: \(firsts.joined(separator: " | ")); \(had.count) tunes, \(again) times one that another progression had")
    print("   \(firm.count) progressions became firm in a key in \(days) days, the first on day \(firm.values.map(\.day).min() ?? -1); \(sung.count) had eight bars of a tune, \(whole.count) all of what there is; \(tunes) of \(tried) exercises were for them, \(elsewhere) in another key; without a tune in the app: \(without)")
    print("   the look for a tune: \((10 * spent / Double(max(1, tried))).rounded() / 10) ms of the processor in the middle, \(most.rounded()) at the most")
    expect("each has a tune within days: \(waits.last ?? -1) at the most, \(waits.isEmpty ? -1 : waits[waits.count / 2]) in the middle; still to come \(open.prefix(5))", !waits.isEmpty && waits.last! <= 5 && open.allSatisfy { $0.days <= 5 })
    expect("the newest first: \(older) came before a newer one with a tune in its key; \(loose) tunes with a chord that is not firm", older == 0 && loose == 0)
    expect("no song is looked for outside of a session", own.sequences == nil)
}
MainActor.assumeIsolated { go() }
