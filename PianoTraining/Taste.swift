import Foundation

/// A word that stands for many pieces: their kind, period, composer, what they train, how long they are, major or minor. Ratings are given their reason with them.
struct PieceTag: Hashable, Identifiable {
    enum Group: String, CaseIterable { case kind = "Kind", trains = "What it trains", era = "Period", length = "Length", mode = "Key", composer = "Composer" }
    let group: Group, value: String

    var id: String { "\(group.rawValue):\(value)" }
    init(_ group: Group, _ value: String) { (self.group, self.value) = (group, value) }
    init?(id: String) {
        guard let colon = id.firstIndex(of: ":"), let group = Group(rawValue: String(id[..<colon])) else { return nil }
        self.init(group, String(id[id.index(after: colon)...]))
    }

    var name: String { group == .trains ? Trained(rawValue: value)?.name ?? value : value.prefix(1).uppercased() + value.dropFirst() }
}

extension PieceList {
    func tags(of work: ListedPiece) -> [PieceTag] {
        var out = (work.tags ?? []).filter { !["set", "arrangement", "runs", "octaves", "chords", "arpeggios", "double notes"].contains($0) }.map { PieceTag(.kind, $0) }
        out += Trained.allCases.filter { work.strength($0) >= 75 }.sorted { work.strength($0) > work.strength($1) }.prefix(5).map { PieceTag(.trains, $0.rawValue) }
        if let era = work.era { out.append(PieceTag(.era, era.name)) }
        if let bars = work.bars { if bars <= 40 { out.append(PieceTag(.length, "short")) } else if bars >= 150 { out.append(PieceTag(.length, "long")) } }
        let title = work.title + " " + (work.of ?? "")
        if title.contains(" minor") { out.append(PieceTag(.mode, "minor")) } else if title.contains(" major") { out.append(PieceTag(.mode, "major")) }
        return out + [PieceTag(.composer, composer(work))]
    }

    /// Every one that can be chosen, but the composers.
    var allTags: [PieceTag] {
        Set(works.flatMap { $0.tags ?? [] }).subtracting(["set", "arrangement", "runs", "octaves", "chords", "arpeggios", "double notes"]).sorted().map { PieceTag(.kind, $0) }
            + Trained.allCases.map { PieceTag(.trains, $0.rawValue) } + ListedPiece.Era.allCases.map { PieceTag(.era, $0.name) }
            + ["short", "long"].map { PieceTag(.length, $0) } + ["major", "minor"].map { PieceTag(.mode, $0) }
    }
}

/// How a piece was liked, one to five stars, and why: tags that spoke for it (1) and against it (-1).
struct Rating: Codable, Equatable {
    var stars: Int
    var reasons: [String: Int] = [:]
    var day = Date()
}

/// What the ratings say of each tag, and what the user set by hand.
struct Taste: Codable, Equatable {
    /// `paused`: until the user brings it back, and that is offered beside the suggestions; `never` is quiet.
    enum Choice: String, Codable { case like = "Like", dislike = "Dislike", paused = "Not for now", never = "Never"
        /// Such pieces are not suggested.
        var hides: Bool { self == .never || self == .paused }
    }
    enum Weight: String, Codable, CaseIterable { case little = "A little", normal = "Normally", much = "Much"
        var points: Double { switch self { case .little: 5; case .normal: 10; case .much: 25 } }
    }
    /// The suggestions follow the ratings. Without a rating nothing changes.
    var isOn = true
    var weight = Weight.normal
    var choices: [String: Choice] = [:]

    /// From -1, disliked, to 1, liked. One rating alone does not go to the end.
    static func learned(_ ratings: [String: Rating], _ list: PieceList) -> [PieceTag: Double] {
        var sum: [PieceTag: Double] = [:], count: [PieceTag: Double] = [:]
        for (id, rating) in ratings {
            let value = Double(rating.stars - 3) / 2
            for (id, sign) in rating.reasons { if let tag = PieceTag(id: id) { sum[tag, default: 0] += Double(sign) * max(0.5, abs(value)); count[tag, default: 0] += 1 } }
            // Without a reason all its tags count a little.
            if rating.reasons.isEmpty, value != 0, let work = list[id] { for tag in list.tags(of: work) { sum[tag, default: 0] += value / 3; count[tag, default: 0] += 1 } }
        }
        return Dictionary(uniqueKeysWithValues: sum.map { ($0.key, $0.value / (count[$0.key]! + 1)) })
    }

    /// The ratings, and over them what was set by hand.
    func values(_ learned: [PieceTag: Double]) -> [PieceTag: Double] {
        guard isOn else { return [:] }
        var out = learned
        for (id, choice) in choices { if let tag = PieceTag(id: id) { if choice == .like { out[tag] = 1 } else if choice == .dislike { out[tag] = -1 } } }
        return out
    }
    /// Left out for good or for now; that counts also when the ratings do not.
    var hidden: Set<PieceTag> { Set(choices.compactMap { $0.value.hides ? PieceTag(id: $0.key) : nil }) }

    /// From here on a tag counts as liked or disliked and gets its colour.
    static let clear = 0.24
}

/// The taste as the suggestions use it.
struct Liking {
    var values: [PieceTag: Double] = [:], hidden: Set<PieceTag> = [], weight = Taste.Weight.normal.points
    func hides(_ work: ListedPiece, _ list: PieceList) -> Bool { !hidden.isEmpty && list.tags(of: work).contains(where: hidden.contains) }
    /// Points for a piece: what it trains stays what counts most.
    func points(_ work: ListedPiece, _ list: PieceList) -> Double {
        values.isEmpty ? 0 : weight * min(1.5, max(-1.5, list.tags(of: work).reduce(0) { $0 + (values[$1] ?? 0) }))
    }
    /// The tags of a piece that are liked or disliked, the clearest first.
    func marks(_ work: ListedPiece, _ list: PieceList) -> [(tag: PieceTag, likes: Bool)] {
        list.tags(of: work).compactMap { tag in values[tag].flatMap { abs($0) >= Taste.clear ? (tag, $0) : nil } }.sorted { abs($0.1) > abs($1.1) }.map { ($0.0, $0.1 > 0) }
    }
}
