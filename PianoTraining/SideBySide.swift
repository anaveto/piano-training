import Foundation
import Observation

/// Playings of one piece beside each other: the pianists' and the user's own. It shows and plays where they differ and marks nothing.
@MainActor @Observable
final class SideBySide {
    enum Who: Hashable { case own(Date), pianist(String) }
    struct Own: Codable { let date: Date, strokes: [[Double]] }

    let id: String, title: String, composer: String, ground: Ground
    /// What the user chose or added, and behind it the pianists of the file. Of a recording without a score: this one, and those that play its notes or have none yet.
    private(set) var performances: [Performance] = []
    /// The piece, or the tune where there is no score, under which the user's additions stand.
    let place: String
    /// Nothing for a recording without a score: its places are named by the time in it.
    let sheet: Sheet?
    /// Of a recording without a score: all pianists of its tune, this one among them.
    private(set) var tune: [Performance] = []
    /// The user's last playings of the piece, the newest first.
    private(set) var own: [Date] = []
    private(set) var takes: [Who: Take] = [:]
    /// Whom the first is compared with. The first: the newest own playing, unless another one is chosen.
    var first: Who?
    var second: Who?
    private(set) var differences: [Difference] = []
    /// How many of the bars that both have say nothing, because too few of their notes were found.
    private(set) var silent = 0
    /// Those whose playing has sounded here.
    private(set) var heard: Set<String> = []
    /// Keys struck in the playing that goes on now.
    private(set) var count = 0
    /// The last playing could not be found in the score.
    private(set) var isLost = false

    @ObservationIgnored private var strokes: [Stroke] = []
    @ObservationIgnored private var open: [Int: Int] = [:]
    @ObservationIgnored private var held: Set<Int> = []
    @ObservationIgnored private var pedal = false
    @ObservationIgnored private var last = 0.0
    @ObservationIgnored private let file: URL
    /// Those of the file, and the recording whose own notes take the place of a score.
    @ObservationIgnored private let given: [Performance]
    @ObservationIgnored private var base: Performance?
    @ObservationIgnored private let recordings: Recordings
    @ObservationIgnored private let store: Performances
    /// The keyboard in use.
    @ObservationIgnored var room: () -> Room = { Store.shared.settings.room }
    /// Seconds without a key after which a playing is over.
    static let rest = 3.0
    static let kept = 10

    convenience init(_ piece: Work, _ store: Performances = .shared, _ recordings: Recordings? = nil, folder: URL = SideBySide.folder) {
        self.init(piece.id, piece.title, piece.sheet.composer, piece.sheet, Ground(piece.sheet), Self.name(piece.id), store.all[Self.name(piece.id)] ?? [], nil, store, recordings ?? .shared, folder)
    }
    /// A recording for which there is no score. One without notes stands beside the first of its tune that has them.
    convenience init?(_ solo: Performance, _ store: Performances = .shared, _ recordings: Recordings? = nil, folder: URL = SideBySide.folder) {
        let recordings = recordings ?? .shared, place = Performances.tune(solo.style ?? "", solo.piece), given = store.solos[place] ?? []
        let all = Self.all(place, given, recordings), solo = solo.hasNotes ? solo : all.first { $0.video == solo.video } ?? solo
        guard let base = solo.hasNotes ? solo : all.first(where: \.hasNotes), let strokes = try? Self.strokes(base, store, recordings) else { return nil }
        self.init("solo-" + base.id, solo.piece, "", nil, Ground(strokes), place, given, base, store, recordings, folder)
        if performances.contains(solo) { second = .pianist(solo.id) }
    }
    nonisolated static let folder = URL.applicationSupportDirectory.appending(path: "takes")

    private init(_ id: String, _ title: String, _ composer: String, _ sheet: Sheet?, _ ground: Ground, _ place: String, _ given: [Performance], _ base: Performance?, _ store: Performances, _ recordings: Recordings, _ folder: URL) {
        (self.id, self.title, self.composer, self.sheet, self.ground, self.place, self.given, self.base, self.store, self.recordings) = (id, title, composer, sheet, ground, place, given, base, store, recordings)
        file = folder.appending(path: id + ".json")
        gather()
        for take in Kept.read([Own].self, file, "your playings of “\(title)”") ?? [] {
            if let laid = Take.own(take.strokes.map { Stroke(key: Int($0[0]), on: $0[1], off: $0[2], velocity: Int($0[3])) }, on: ground) { takes[.own(take.date)] = laid; own.append(take.date) }
        }
        first = own.first.map(Who.own)
        second = performances.first.map { .pianist($0.id) }
    }

    /// A score of the app's shelf has its name behind that of the shelf.
    static func name(_ id: String) -> String { id.hasPrefix("repertoire-") ? String(id.dropFirst("repertoire-".count)) : id }

    /// The user's own first. A chosen video that the file has too is the file's one, with its notes; one that the user had written down hides the file's.
    private static func all(_ place: String, _ given: [Performance], _ recordings: Recordings) -> [Performance] {
        let own = recordings.of(place).map { one in given.first { !one.hasNotes && one.video != nil && $0.video == one.video } ?? one.performance }
        return own + given.filter { one in !own.contains { $0.id == one.id || $0.video != nil && $0.video == one.video } }
    }
    private func gather() {
        let all = Self.all(place, given, recordings)
        guard let base else { return performances = all }
        let now = all.first { $0.id == base.id } ?? base
        self.base = now
        tune = all.isEmpty ? [now] : all
        performances = [now] + all.filter { $0.id != now.id && ($0.ground == now.id || !$0.hasNotes) }
    }
    /// After the user added, named, wrote down or took out one: that one is compared with, or whoever is left.
    func reload(_ new: String? = nil) {
        gather()
        for who in takes.keys { if case .pianist(let id) = who, !performances.contains(where: { $0.id == id }) { takes[who] = nil } }
        if case .pianist = first, performance(first) == nil { first = own.first.map(Who.own) }
        if let new, performances.contains(where: { $0.id == new }) { second = .pianist(new) }
        if case .own = second {} else if performance(second) == nil { second = performances.first.map { .pianist($0.id) } }
    }
    /// The file has the notes of this video.
    func knows(_ video: String) -> Bool { given.contains { $0.video == video } }
    /// What the user added or chose, behind one of the pianists.
    func entry(_ one: Performance) -> Recordings.Own? { recordings.of(place).first { $0.id == one.id || $0.video != nil && $0.video == one.video } }
    /// The one that stands for an addition.
    func performance(of entry: Recordings.Own) -> Performance? { (sheet == nil ? tune : performances).first { $0.id == entry.id || $0.video != nil && $0.video == entry.video } }

    nonisolated private static func strokes(_ one: Performance, _ store: Performances, _ recordings: Recordings) throws -> [Stroke] { try one.isAdded ? recordings.strokes(one.id) : store.strokes(one) }

    func performance(_ who: Who?) -> Performance? { if case .pianist(let id) = who { performances.first { $0.id == id } } else { nil } }
    func title(_ who: Who?) -> String {
        switch who {
        case .pianist: performance(who).map(\.player) ?? ""
        case .own(let date): own.first == date || first == who ? "You" : "You, \(date.formatted(date: .abbreviated, time: .shortened))"
        case nil: ""
        }
    }

    /// The notes of those that are compared, laid on the piece away from the page.
    func load() async {
        for who in [second, first] {
            guard let who, takes[who] == nil, let performance = performance(who), performance.hasNotes else { continue }
            let ground = ground, store = store, recordings = recordings
            let take = await Task.detached(priority: .userInitiated) { (try? Self.strokes(performance, store, recordings)).flatMap { Take($0, on: ground, lengths: performance.pedal != false) } }.value
            if let take { takes[who] = take } else { log.error("performance not laid: \(performance.id, privacy: .public)") }
        }
        compare()
    }

    /// The bars that both have.
    var bars: Range<Int> {
        let all = [first, second].compactMap { $0.flatMap { takes[$0] }?.bars(ground) }
        guard let one = all.first else { return 0..<ground.begins.count - 1 }
        return all.dropFirst().reduce(one) { $0.clamped(to: $1) }
    }

    /// "bars 5 to 8", or "0:16 to 0:32" of a recording.
    func name(_ bars: Range<Int>) -> String {
        if let sheet { return sheet.name(bars) }
        let times = [bars.lowerBound, bars.upperBound].map { Duration.seconds(ground.begins[$0]).formatted(.time(pattern: .minuteSecond)) }
        return "\(times[0]) to \(times[1])"
    }

    private func compare() {
        guard let a = first.flatMap({ takes[$0] }), let b = second.flatMap({ takes[$0] }), first != second else { (differences, silent) = ([], 0); return }
        silent = Difference.silent(a.shape(beside: b, on: ground), b.shape(beside: a, on: ground), bars: ground.bars).count { bars.contains($0) }
        differences = Difference.find(a, b, on: ground).filter { !$0.bars.clamped(to: bars).isEmpty }
        log.notice("side by side \(self.id, privacy: .public): \(self.title(self.first), privacy: .public) and \(self.title(self.second), privacy: .public), bars \(self.bars.lowerBound + 1) to \(self.bars.upperBound), \(self.differences.map { "\($0.bars.lowerBound + 1)-\($0.bars.upperBound) \($0.side) \(String(format: "%.2f", $0.amount))" }.joined(separator: "; "), privacy: .public)")
    }

    // MARK: The user plays

    func key(_ key: Int, _ down: Bool, _ time: Double, _ velocity: Int) {
        last = time
        if down {
            if let before = open.removeValue(forKey: key) { strokes[before].off = time }
            held.remove(key)
            open[key] = strokes.count
            strokes.append(Stroke(key: key, on: time, off: time, velocity: velocity))
            count = strokes.count
        } else if pedal { held.insert(key) } else if let index = open.removeValue(forKey: key) { strokes[index].off = time }
    }
    func sustain(_ down: Bool, _ time: Double) {
        pedal = down
        guard !down else { return }
        for key in held { if let index = open.removeValue(forKey: key) { strokes[index].off = time } }
        held = []
    }

    /// Asked again and again while the page is open: after a rest the playing is over.
    func look(at now: Double) { if !strokes.isEmpty, open.isEmpty, !pedal, now - last > Self.rest { end(at: now) } }

    func end(at now: Double) {
        for index in open.values { strokes[index].off = min(now, last + 1) }
        var new = strokes
        drop()
        guard new.count > 7, let begin = new.first?.on else { return }
        for index in new.indices { new[index].on -= begin; new[index].off -= begin }
        guard let take = found(new), take.laid.share > 0.5, take.laid.pairs.count > 7, Double(take.laid.pairs.count) > 0.4 * Double(new.count) else {
            log.notice("a playing of \(new.count) keys is not found in \(self.id, privacy: .public)")
            isLost = true
            return
        }
        isLost = false
        let date = Date.now, who = Who.own(date)
        takes[who] = take
        own.insert(date, at: 0)
        for old in own.dropFirst(Self.kept) { takes[.own(old)] = nil }
        own = Array(own.prefix(Self.kept))
        first = who
        if case .own = second { second = performances.first.map { .pianist($0.id) } }
        save()
        compare()
    }
    /// On fewer than 88 keys any octave is right, because buttons move them: the nearest one in which most of it is found.
    private func found(_ strokes: [Stroke]) -> Take? {
        let octaves = room().isWhole ? [0] : [0, -1, 1, -2, 2, -3, 3]
        return octaves.compactMap { octave in Take.own(strokes.map { Stroke(key: $0.key + 12 * octave, on: $0.on, off: $0.off, velocity: $0.velocity) }, on: ground) }.max { $0.laid.pairs.count < $1.laid.pairs.count }
    }
    /// What the app itself plays, and what was struck before it, is no playing.
    func drop() { (strokes, open, held, count) = ([], [:], [], 0) }

    private func save() {
        let all = own.compactMap { date in takes[.own(date)].map { Own(date: date, strokes: $0.strokes.map { [Double($0.key), ($0.on * 1000).rounded() / 1000, ($0.off * 1000).rounded() / 1000, Double($0.velocity)] }) } }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Kept.write(JSONEncoder().encode(all), to: file)
        } catch { log.error("playings not written: \(error, privacy: .public)") }
    }

    // MARK: The way from one to the next

    func hear(_ who: Who?) { if case .pianist(let id) = who { heard.insert(id) } }

    enum Step: Equatable { case playFirst, hear(String), imitate(String), look(String), ownWay }
    /// What comes next: first the user's own way, then one pianist after the other, at last the own way again.
    var step: Step {
        guard let now = performance(second) ?? performances.first else { return .ownWay }
        if own.isEmpty { return .playFirst }
        guard heard.contains(now.id) else { return .hear(now.player) }
        if let mine = own.first, let since = since[now.id], mine > since { return performances.firstIndex(of: now).map { $0 + 1 } == performances.count ? .ownWay : .look(now.player) }
        return .imitate(now.player)
    }
    /// When a pianist was heard for the first time here.
    @ObservationIgnored private(set) var since: [String: Date] = [:]
    func began(_ who: Who?) { if case .pianist(let id) = who, since[id] == nil { since[id] = .now }; hear(who) }
    /// The tune after this one, of a recording without a score.
    func nextTune() -> Performance? {
        guard sheet == nil, let style = performances[0].style, let all = store.tunes[style], let place = all.firstIndex(of: title), place + 1 < all.count else { return nil }
        return store.solos[Performances.tune(style, all[place + 1])]?.first
    }
    var following: Performance? { sheet == nil ? tune.firstIndex { .pianist($0.id) == second }.flatMap { $0 + 1 < tune.count ? tune[$0 + 1] : nil } : performance(second).flatMap { performances.firstIndex(of: $0) }.flatMap { $0 + 1 < performances.count ? performances[$0 + 1] : nil } }
}
