import Foundation
import Observation

extension Repertoire {
    /// The same star again takes the rating away.
    func rate(_ work: ListedPiece, stars: Int) {
        guard var rating = ratings[work.id] else { return rate(work.id, Rating(stars: stars)) }
        guard rating.stars != stars else { return rate(work.id, nil) }
        (rating.stars, rating.day) = (stars, .now)
        rate(work.id, rating)
    }

    /// The first tap goes with the stars: below three it is what was not liked.
    func turn(_ tag: PieceTag, of work: ListedPiece) {
        guard var rating = ratings[work.id] else { return }
        let first = rating.stars < 3 ? -1 : 1
        rating.reasons[tag.id] = rating.reasons[tag.id] == nil ? first : rating.reasons[tag.id] == first ? -first : nil
        rating.day = .now
        rate(work.id, rating)
    }
}

/// The page "Your taste" (TasteView.swift): the words that are liked or not, by the ratings or by hand, and the pieces that were rated.
@MainActor @Observable
final class TasteDesk {
    private let mine: Repertoire
    /// What the ratings say, as the page was opened: a word that was set by hand and is set back stays in its place.
    private var learned: [PieceTag: Double] = [:]

    init(_ mine: Repertoire? = nil) { self.mine = mine ?? .shared }

    func learn() { learned = Taste.learned(mine.ratings, mine.list) }

    /// Those that the ratings are clear about, and those that were set by hand.
    var words: [PieceTag] { Set(learned.filter { abs($0.value) >= Taste.clear }.keys).union(mine.taste.choices.keys.compactMap(PieceTag.init(id:))).sorted { ($0.group.rawValue, $0.name) < ($1.group.rawValue, $1.name) } }

    /// What was set by hand counts before the ratings; what is left out is neither.
    func likes(_ tag: PieceTag) -> Bool? {
        let choice = mine.taste.choices[tag.id]
        return choice == .like ? true : choice == .dislike ? false : choice?.hides ?? false ? nil : learned[tag].flatMap { abs($0) >= Taste.clear ? $0 > 0 : nil }
    }
    func said(_ tag: PieceTag) -> String { mine.taste.choices[tag.id]?.rawValue ?? "By your ratings" }
    /// Nothing: by the ratings again.
    func set(_ tag: PieceTag, _ choice: Taste.Choice?) { mine.taste.choices[tag.id] = choice }

    /// The last one first.
    var rated: [(id: String, title: String, stars: Int)] { mine.ratings.sorted { $0.value.day > $1.value.day }.map { id, rating in (id, mine.list[id]?.title ?? mine[id]?.title ?? id, rating.stars) } }
    func forget(_ id: String) { mine.rate(id, nil); learn() }

    /// Every word, and the composers of the user's pieces.
    var all: [(group: PieceTag.Group, tags: [PieceTag])] {
        let all = Dictionary(grouping: mine.list.allTags, by: \.group), composers = Set(mine.all.map(\.composer) + mine.ratings.keys.compactMap { mine.list[$0].map(mine.list.composer) }).filter { !$0.isEmpty }.sorted().map { PieceTag(.composer, $0) }
        return PieceTag.Group.allCases.map { ($0, $0 == .composer ? composers : all[$0] ?? []) }.filter { !$0.1.isEmpty }
    }

    /// The colour of a word, for who cannot see it.
    static func spoken(_ name: String, _ likes: Bool?) -> String { name + (likes.map { $0 ? ", liked" : ", not liked" } ?? "") }
}
