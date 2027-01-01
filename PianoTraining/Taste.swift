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
        // Only from its own title: the slow movement of a sonata in C minor is in another key.
        let modes = ["minor", "major"].filter { work.title.contains(" " + $0) }
        if modes.count == 1 { out.append(PieceTag(.mode, modes[0])) }
        return out + [PieceTag(.composer, composer(work))]
    }

    /// The kinds of pieces that the list knows, by name.
    var kinds: [String] { allTags.filter { $0.group == .kind }.map(\.value) }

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

/// What Next pieces can be set to beside the areas that are counted in the notes: reading at sight, a manner of playing, a style or a kind of piece.
enum PieceAim: Hashable, Identifiable {
    case sight, rubato, cantabile
    /// A kind of piece from the list's own words: jazz, blues, waltz, fugue.
    case kind(String)

    var id: String { switch self { case .sight: "sight"; case .rubato: "rubato"; case .cantabile: "cantabile"; case .kind(let word): "kind:" + word } }
    init?(id: String) {
        switch id {
        case "sight": self = .sight
        case "rubato": self = .rubato
        case "cantabile": self = .cantabile
        default:
            guard id.hasPrefix("kind:") else { return nil }
            self = .kind(String(id.dropFirst(5)))
        }
    }
    var name: String { switch self { case .sight: "Sight reading"; case .rubato: "Rubato"; case .cantabile: "Cantabile"; case .kind(let word): word.prefix(1).uppercased() + word.dropFirst() } }

    /// Styles first, then all other kinds.
    static let styles = ["jazz", "blues", "boogie", "rag", "latin", "tango"]

    /// Rubato and a singing tone stand in no score. They go by the kinds of piece that live from them, and by words of the title.
    func holds(_ work: ListedPiece) -> Bool {
        let kinds = Set(work.tags ?? []), title = (work.title + " " + (work.of ?? "")).lowercased(), words = Set(PieceList.split(title))
        switch self {
        case .sight: return false
        case .kind(let word): return kinds.contains(word)
        case .rubato:
            guard work.era == .romantic || work.era == .twentieth else { return false }
            return !kinds.isDisjoint(with: ["nocturne", "mazurka", "ballade", "romance", "impromptu", "intermezzo", "barcarolle", "rhapsody", "fantasy", "waltz"]) || !words.isDisjoint(with: ["rubato", "elegy", "elegie"])
        case .cantabile:
            return !kinds.isDisjoint(with: ["nocturne", "song", "romance", "barcarolle", "lullaby"]) || !words.isDisjoint(with: ["cantabile", "aria", "arias", "arietta", "melody", "melodies", "melodie", "melodien", "cantilena", "arioso", "sostenuto"]) || ["without words", "ohne worte"].contains(where: title.contains)
        }
    }
}
