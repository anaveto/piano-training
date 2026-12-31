import Foundation
import Observation

/// Playings of one piece beside each other: the pianists' and the user's own. It shows and plays where they differ and marks nothing.
@MainActor @Observable
final class SideBySide {
    enum Who: Hashable { case own(Date), pianist(String) }
    struct Own: Codable { let date: Date, strokes: [[Double]] }

    let id: String, title: String, composer: String, ground: Ground
    /// The pianists of the file, and behind them the recordings that the user added.
    private(set) var performances: [Performance]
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
    /// Seconds without a key after which a playing is over.
    static let rest = 3.0
    static let kept = 10

    convenience init(_ piece: Work, _ store: Performances = .shared, folder: URL = SideBySide.folder) {
        self.init(piece.id, piece.title, piece.sheet.composer, piece.sheet, Ground(piece.sheet), (store.all[Self.name(piece)] ?? []) + Recordings.shared.of(Self.name(piece)), folder)
    }
    /// A recording for which there is no score.
    convenience init?(_ solo: Performance, _ store: Performances = .shared, folder: URL = SideBySide.folder) {
        guard let strokes = try? store.strokes(solo) else { return nil }
        let all = store.solos[Performances.tune(solo.style ?? "", solo.piece)] ?? [solo]
        self.init("solo-" + solo.id, solo.piece, "", nil, Ground(strokes), [solo] + all.filter { $0.ground == solo.id }, folder)
        tune = all
    }
    nonisolated static let folder = URL.applicationSupportDirectory.appending(path: "takes")

    private init(_ id: String, _ title: String, _ composer: String, _ sheet: Sheet?, _ ground: Ground, _ performances: [Performance], _ folder: URL) {
        (self.id, self.title, self.composer, self.sheet, self.ground, self.performances) = (id, title, composer, sheet, ground, performances)
        file = folder.appending(path: id + ".json")
        for take in (try? JSONDecoder().decode([Own].self, from: Data(contentsOf: file))) ?? [] {
            if let laid = Take(take.strokes.map { Stroke(key: Int($0[0]), on: $0[1], off: $0[2], velocity: Int($0[3])) }, on: ground) { takes[.own(take.date)] = laid; own.append(take.date) }
        }
        first = own.first.map(Who.own)
        second = performances.first.map { .pianist($0.id) }
    }

    /// A score of the app's shelf has its name behind that of the shelf.
    static func name(_ piece: Work) -> String { name(piece.id) }
    static func name(_ id: String) -> String { id.hasPrefix("repertoire-") ? String(id.dropFirst("repertoire-".count)) : id }
    static func has(_ piece: Work, _ store: Performances = .shared) -> Bool { store.all[name(piece)] != nil }

    /// A recording that the user added stands beside the others and is the one to compare with.
    func add(_ own: Recordings.Own) {
        performances.append(own.performance)
        second = .pianist(own.id)
    }
    func remove(_ id: String) {
        Recordings.shared.delete(id)
        performances.removeAll { $0.id == id }
        takes[.pianist(id)] = nil
        if first == .pianist(id) { first = own.first.map(Who.own) }
        if second == .pianist(id) { second = performances.first.map { .pianist($0.id) } }
    }

    func performance(_ who: Who?) -> Performance? { if case .pianist(let id) = who { performances.first { $0.id == id } } else { nil } }
    func title(_ who: Who?) -> String {
        switch who {
        case .pianist: performance(who).map(\.player) ?? ""
        case .own(let date): own.first == date || first == who ? "You" : "You, \(date.formatted(date: .abbreviated, time: .shortened))"
        case nil: ""
        }
    }

    /// The notes of those that are compared, laid on the piece away from the page.
    func load(_ store: Performances = .shared) async {
        for who in [second, first] {
            guard let who, takes[who] == nil, let performance = performance(who) else { continue }
            let ground = ground
            let take = await Task.detached(priority: .userInitiated) { (try? store.strokes(performance)).flatMap { Take($0, on: ground, lengths: performance.pedal != false) } }.value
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
        guard let a = first.flatMap({ takes[$0] }), let b = second.flatMap({ takes[$0] }), first != second else { differences = []; return }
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
        guard let take = Take(new, on: ground), take.laid.share > 0.5, take.laid.pairs.count > 7, Double(take.laid.pairs.count) > 0.4 * Double(new.count) else {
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
    /// What the app itself plays, and what was struck before it, is no playing.
    func drop() { (strokes, open, held, count) = ([], [:], [], 0) }

    private func save() {
        let all = own.compactMap { date in takes[.own(date)].map { Own(date: date, strokes: $0.strokes.map { [Double($0.key), ($0.on * 1000).rounded() / 1000, ($0.off * 1000).rounded() / 1000, Double($0.velocity)] }) } }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(all).write(to: file, options: .atomic)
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
    func nextTune(_ store: Performances = .shared) -> Performance? {
        guard sheet == nil, let style = performances[0].style, let all = store.tunes[style], let place = all.firstIndex(of: title), place + 1 < all.count else { return nil }
        return store.solos[Performances.tune(style, all[place + 1])]?.first
    }
    var following: Performance? { sheet == nil ? tune.firstIndex { .pianist($0.id) == second }.flatMap { $0 + 1 < tune.count ? tune[$0 + 1] : nil } : performance(second).flatMap { performances.firstIndex(of: $0) }.flatMap { $0 + 1 < performances.count ? performances[$0 + 1] : nil } }
}
