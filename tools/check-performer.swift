// The course of a take (Performer.swift) with a clock and a keyboard of its own: what the first key begins, that no pedal ends it, the end after some silence, "Done" and leaving,
// the page that goes dark, the places that are named, several pieces, the hall, the help, and that only the first take of a day is the cold one.
//   tools/session/build.sh OUT tools/check-performer.swift; HOMEDIR=(an empty folder) OUT, beside it the .scores and a folder `data`, see Engraver.swift
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func expect(_ name: String, _ isRight: Bool, _ more: String = "") { print(isRight ? "ok  " : "BAD ", name, more); if !isRight { bad += 1 } }

/// Sixteen bars in quarters, no two alike; the left hand has whole notes.
func music(_ seed: Int) -> Sheet {
    var state = UInt64(seed) &* 0x9E3779B97F4A7C15 | 1
    func next(_ most: Int) -> Int { state = state &* 6364136223846793005 &+ 1442695040888963407; return Int(state >> 33) % most }
    let high = ["C5", "D5", "E5", "F5", "G5", "A5", "B5", "C6"], low = ["C3", "D3", "E3", "F3", "G3", "A3"]
    return sheet([(0, (0..<16).map { _ in (0..<4).map { _ in high[next(8)] + ":4" }.joined(separator: " ") }.joined(separator: " | ")), (1, (0..<16).map { _ in low[next(6)] + ":1" }.joined(separator: " | "))], title: "Piece \(seed)")
}

@MainActor func go() async {
    let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!).appending(path: UUID().uuidString)
    (Pieces.shared, Takes.shared, Repertoire.shared) = (Pieces(home.appending(path: "pieces")), Takes(home.appending(path: "performing")), Repertoire(home))
    let takes = Takes.shared, statistics = Statistics(home.appending(path: "statistics")), player = Player()
    var today = 10, settings = Settings()
    takes.today = { today }
    let course = Course(.performing, settings, home.appending(path: "course"))
    for number in 1...2 { Pieces.shared.save(Work(id: "p\(number)", sheet: music(number), source: .own)) }
    let first = Pieces.shared["p1"]!, second = Pieces.shared["p2"]!

    /// The clock goes on, and the take looks at it.
    func wait(_ seconds: Double) async { Clock.now += seconds; try? await Task.sleep(for: .seconds(0.25)) }
    func begin(_ step: Performing.Step?, _ list: [Performer.Music]) -> Performer {
        let own = Performer(step, list, settings.performing, course, statistics, player)
        own.open()
        return own
    }
    /// Plays chords, each half a second after the one before; `pauses`: more time before a chord. The app hears each key first, as on the iPad.
    func play(_ own: Performer, _ chords: some Sequence<Int>, pauses: [Int: Double] = [:], each: ((Int) async -> Void)? = nil) async {
        let ground = own.music.ground
        var before: Int?
        for chord in chords {
            if let before { Clock.now += 0.5 * (ground.chords[max(before + 1, min(chord, before + 1))].at - ground.chords[before].at) }
            Clock.now += pauses[chord] ?? 0
            before = chord < ground.chords.count - 1 ? chord : nil
            for key in ground.keys(chord) { own.key(key, true, at: Clock.now, velocity: 60); takes.struck() }
            for key in ground.keys(chord) { own.key(key, false, at: Clock.now + 0.3, velocity: 0) }
            await each?(chord)
        }
    }
    /// Until it has thought about what it heard.
    func over(_ own: Performer, _ phase: Performer.Phase = .over) async -> Bool {
        for _ in 0..<100 { if own.phase == phase { return true }; try? await Task.sleep(for: .seconds(0.05)) }
        return false
    }

    // MARK: The cold start
    expect("the cold start takes the piece in work", takes.isFresh && takes.piece(settings.performing) != nil)
    var own = begin(.cold, takes.music(.cold, settings.performing, own: "p1", level: 0, days: 0))
    let count = own.music.ground.chords.count, stopped = own.music.ground.chords.firstIndex { $0.at >= 25 }!
    await wait(60)
    expect("before the first key nothing happens, and the day stays fresh", own.phase == .ready && takes.isFresh && takes.all.isEmpty)
    own.leave()
    expect("to open and leave it is no take", takes.isFresh && takes.all.isEmpty)
    own = begin(.cold, takes.music(.cold, settings.performing, own: "p1", level: 0, days: 0))
    var isPlaying = true
    await play(own, 0..<count, pauses: [stopped: 4]) { chord in
        if chord % 10 == 3 { own.sustain(true, Clock.now); own.sustain(false, Clock.now + 0.2) }
        isPlaying = isPlaying && own.phase == .playing
    }
    expect("the pedal ends nothing", isPlaying)
    await wait(2)
    expect("two seconds after the last note it still listens", own.phase == .playing)
    await wait(1.5)
    let isOver = await over(own)
    let cold = own.entries.first
    expect("it ends by itself after three seconds", isOver && own.entries.count == 1)
    expect("one line, one stop", cold?.line == "To the end. One stop in bar 7, 4 seconds, then on.", cold?.line ?? "")
    expect("it is the cold one of the day", cold?.isCold == true && takes.cold?.id == cold?.id && !takes.isFresh && own.isRight && course["cold"].steps == 1)
    expect("the recording has all of it, with the pedal", takes.sound(cold?.id ?? "")?.count == own.music.ground.notes.count)
    own.leave()
    own = begin(.cold, takes.music(.cold, settings.performing, own: "p1", level: 0, days: 0))
    await play(own, 0..<20)
    own.close()
    _ = await over(own)
    expect("a second one that day is not cold; “Done” ends it", own.entries.first?.isCold == false && own.entries.first?.line == "To bar 5." && takes.all.filter(\.isCold).count == 1, own.entries.first?.line ?? "")
    own.leave()
    today += 1
    takes.struck()
    own = begin(.cold, takes.music(.cold, settings.performing, own: "p1", level: 0, days: 0))
    await play(own, 0..<count)
    await wait(3.5)
    _ = await over(own)
    expect("after a key on another page there is none that day", own.entries.first?.isCold == false && takes.cold == nil && own.entries.first?.line == "To the end, without a stop.")
    own.leave()
    today += 1
    own = begin(.cold, takes.music(.cold, settings.performing, own: "p2", level: 0, days: 0))
    await play(own, 0..<30)
    own.leave()
    for _ in 0..<40 where takes.cold == nil { try? await Task.sleep(for: .seconds(0.05)) }
    expect("who leaves in the middle has had it", takes.cold?.line == "To bar 8." && !takes.isFresh, takes.cold?.line ?? "none")

    // MARK: Going on
    for kind in ["plays on", "goes back"] {
        settings.performing.times = 2
        (settings.performing.darkens, settings.performing.coughs) = (true, false)
        own = begin(.on, [Performer.Music(first, isHeart: false)])
        var dark: [Double] = [], light: [Double] = [], back = false
        var chord = 0
        while chord < count {
            await play(own, [chord])
            if own.isDark, dark.count == light.count { dark.append(Clock.now) }
            Clock.now += 0.5 * ((chord + 1 < count ? own.music.ground.chords[chord + 1].at : own.music.ground.bars.last!) - own.music.ground.chords[chord].at)
            if own.isDark || dark.count > light.count { try? await Task.sleep(for: .seconds(0.13)); if !own.isDark { light.append(Clock.now) } }
            if kind == "goes back", dark.count == 1, !back { back = true; chord = max(0, chord - 8) }
            chord += 1
        }
        await wait(3.5)
        _ = await over(own)
        let long = zip(dark, light).map { $1 - $0 }
        expect("the page goes dark twice, for five seconds", dark.count == 2 && long.allSatisfy { (4.9...6.1).contains($0) }, "\(long.map { ($0 * 10).rounded() / 10 })")
        expect("who \(kind) \(kind == "plays on" ? "did well" : "did not")", own.isRight == (kind == "plays on"), own.entries.first?.more ?? "")
        own.leave()
    }
    settings.performing.coughs = true

    // MARK: Starting anywhere
    for late in [2.0, 9.0] {
        own = begin(.start, [Performer.Music(first, isHeart: false)])
        for turn in 0..<settings.performing.starts {
            guard await over(own, .ready), own.turn == turn, let place = own.place else { expect("place \(turn + 1) is named", false); break }
            Clock.now += late
            let ground = own.music.ground, end = min(ground.bars.count - 1, place.bar + settings.performing.bars + 1)
            await play(own, ground.chords.indices.filter { ground.bar($0) >= place.bar && ground.bar($0) < end })
            await wait(3.5)
        }
        _ = await over(own)
        expect("four places, each begun after \(Int(late)) seconds", own.isRight == (late < 5) && own.entries.first?.line == "\(late < 5 ? 4 : 0) of 4 places went well.", (own.entries.first?.line ?? "") + " " + (own.entries.first?.more ?? ""))
        own.leave()
    }

    // MARK: Several pieces, and a hall
    settings.performing.cough = 10
    player.sounds = []
    own = begin(.listeners, [Performer.Music(first, isHeart: false), Performer.Music(second, isHeart: true)])
    expect("a hall claps first", own.listener == .hall && player.sounds == ["Applause"])
    for number in 0..<2 {
        guard await over(own, .ready), own.number == number else { expect("piece \(number + 1) stands ready", false); break }
        await play(own, own.music.ground.chords.indices) { chord in if chord % 8 == 0 { try? await Task.sleep(for: .seconds(0.13)) } }
        await wait(3.5)
    }
    _ = await over(own)
    expect("two pieces, two lines", own.entries.map(\.title) == ["Piece 1", "Piece 2"] && own.entries.allSatisfy { $0.line == "To the end, without a stop." } && own.isRight)
    expect("coughs in between, applause at the end", player.sounds.last == "Applause" && player.sounds.filter { $0.hasPrefix("Cough") }.count >= 3, "\(player.sounds)")
    expect("next time a camera", takes.listener == .camera)
    own.leave()

    // MARK: Help, and the notes of the day
    own = begin(nil, [Performer.Music(first, isHeart: true)])
    await play(own, 0..<12)
    own.help()
    let named = own.landmark
    await play(own, 12..<count)
    await wait(3.5)
    _ = await over(own)
    expect("a tap names the next place, and that is told", named?.hasPrefix("Bar ") == true && own.entries.first?.more.hasSuffix("Help asked for 1 time.") == true, "\(named ?? "nothing"); \(own.entries.first?.more ?? "")")
    own.leave()
    takes.flush()
    print(bad == 0 ? "all checks passed" : "\(bad) BAD")
    exit(bad == 0 ? 0 : 1)
}
Task { @MainActor in await go() }
RunLoop.main.run()
