import Foundation

/// What the user says of a piece in place of the list; nothing where the list's word stands.
struct Correction: Codable, Equatable {
    var title: String?, composer: String?, play: Double?, read: Double?
    /// All that it trains, by the names in the file of the list.
    var trains: Set<String>?
}

extension ListedPiece {
    /// What its page says that it trains.
    var trained: Set<Trained> { Set(Trained.allCases.filter { strength($0) >= 75 }) }

    func corrected(_ by: Correction?) -> ListedPiece {
        guard let by else { return self }
        var trains = trains
        if let all = by.trains {
            trains = trains ?? [:]
            for area in Trained.allCases where all.contains(area.rawValue) != trained.contains(area) { trains?[area.rawValue] = all.contains(area.rawValue) ? 100 : 0 }
        }
        return ListedPiece(id: id, c: c, t: by.title ?? t, n: by.title == nil ? n : nil, of: of, also: also, era: era, play: by.play ?? play, sure: by.play == nil ? sure : 0, read: by.read ?? read, rank: rank, lists: lists, bars: bars, trains: trains, tags: tags, scores: scores)
    }
}

extension Repertoire {
    /// A piece of the list as the user has it.
    func work(_ id: String) -> ListedPiece? { list[id].map(shown) }
    func shown(_ work: ListedPiece) -> ListedPiece { work.corrected(corrections[work.id]) }
    func composer(_ work: ListedPiece) -> String { corrections[work.id]?.composer ?? list.composer(work) }

    private func correction(_ own: OwnPiece) -> Correction? { corrections[list[own.id]?.id ?? own.id] }
    func title(_ own: OwnPiece) -> String { correction(own)?.title ?? own.title }
    func composer(_ own: OwnPiece) -> String { correction(own)?.composer ?? own.composer }
    func level(_ own: OwnPiece) -> Double? { work(own.id)?.play ?? own.level }

    /// The search of the list does not know the user's titles.
    func corrected(matching text: String) -> [ListedPiece] {
        let asked = PieceList.split(text)
        guard !asked.isEmpty else { return [] }
        return corrections.filter { $0.value.title != nil || $0.value.composer != nil }.keys.sorted().compactMap(work).filter { work in
            let words = PieceList.split(composer(work) + " " + work.title)
            return asked.allSatisfy { word in words.contains { $0.hasPrefix(word) } }
        }
    }
}
