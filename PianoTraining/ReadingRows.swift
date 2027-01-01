import Foundation

/// The rows of "What to read" (ReadingView.swift): the styles with their composers and collections, which of them are on, and how much of each is left to read.
struct ReadingRows {
    struct Row: Identifiable, Equatable {
        let id: String, title: String, depth: Int
        /// The collections under it, and its extracts not read yet: all, and near the level now.
        var places: Set<String> = [], unread = 0, near = 0, all = 0
        var opens: Bool { depth < 2 && id != "Exercises" }
        var left: String? { all > 0 ? "\(unread) unread, \(near) near your level" : nil }
    }
    enum State: String { case off, partly = "partly on", on }

    private(set) var all: [Row] = []
    /// Unfolded.
    var open: Set<String> = []

    var shown: [Row] {
        all.filter { row in row.depth == 0 || open.contains(row.id.split(separator: "/").dropLast().joined(separator: "/")) && (row.depth == 1 || open.contains(String(row.id.split(separator: "/")[0]))) }
    }
    /// What a search leads to is not folded away.
    mutating func unfold(_ sought: String?) {
        for row in all where row.title == sought { for depth in 0..<row.depth { open.insert(row.id.split(separator: "/").prefix(depth + 1).joined(separator: "/")) } }
    }

    func state(_ row: Row, _ reading: Reading) -> State {
        let on = reading.chosen.map { row.places.intersection($0).count } ?? row.places.count
        return on == 0 ? .off : on < row.places.count ? .partly : .on
    }
    /// What is chosen once it is tapped: one that is partly on goes on whole. With all of them on, later ones come too.
    func turned(_ row: Row, _ reading: Reading) -> Set<String>? {
        let every = all.filter { $0.depth == 0 }.reduce(into: Set<String>()) { $0.formUnion($1.places) }
        let now = reading.chosen ?? every, next = state(row, reading) == .on ? now.subtracting(row.places) : now.union(row.places)
        return next.isSuperset(of: every) ? nil : next
    }

    /// The rows with what is left to read under the filters, whatever is chosen.
    @MainActor mutating func count(_ settings: Settings, _ course: Course, _ library: Library, hasBook: Bool) {
        var filters = settings.reading
        filters.chosen = nil
        let fitting = filters.extracts(of: library), seen = course.seen
        var found: [String: Row] = [:]
        for work in library.works {
            let parts = [work.style, work.composer, work.collection]
            for depth in 0..<3 {
                let id = parts[0...depth].joined(separator: "/")
                found[id, default: Row(id: id, title: parts[depth], depth: depth)].places.insert(work.place)
            }
        }
        for (style, extracts) in fitting {
            let level = settings.autoKeys ? course.range(style) : Double(settings.levelLow) / 10...max(Double(settings.levelLow), Double(settings.levelHigh)) / 10
            for index in extracts {
                let work = library.work(index), unread = !seen.contains(library.id(index)), near = unread && level.contains(library.level(index, sharps: 0))
                for id in [style, "\(style)/\(work.composer)", work.place] {
                    found[id]!.all += 1
                    if unread { found[id]!.unread += 1 }
                    if near { found[id]!.near += 1 }
                }
            }
        }
        if hasBook { found["Exercises"] = Row(id: "Exercises", title: "Bach: BachScholar’s “Sight-Reading & Harmony”", depth: 0, places: [Reading.book]) }
        let order = ["Exercises", "Renaissance", "Baroque", "Classical", "Romantic", "Early modern", "Minimalist and new music", "Ragtime", "Jazz and blues", "Latin", "Gospel", "Soul and funk",
                     "Country", "Pop and rock", "Musicals", "Film and TV", "Games", "Electronic", "New age", "Hymns", "Four parts", "Folk"]
        func place(_ row: Row) -> (Int, String) { (order.firstIndex(of: String(row.id.prefix { $0 != "/" })) ?? order.count, row.id) }
        all = found.values.sorted { place($0) < place($1) }
    }
}

extension Reading {
    /// Below each list of what the music has to have.
    static func foot(_ about: String?, _ chosen: Set<String>) -> String { [about, chosen.isEmpty ? "None chosen: all of them." : nil].compactMap { $0 }.joined(separator: " ") }
}

extension Settings {
    /// Under a name, in the place of what had it before.
    mutating func keepReading(as name: String) { if !name.isEmpty { readings[name] = reading } }
}
