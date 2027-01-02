import Foundation

/// The rows of "What to read" (ReadingView.swift), in Sight reading and in Leaving notes out: the styles with their composers and collections, which of them are on, and how much of each is left to read.
struct ReadingRows {
    struct Row: Identifiable, Equatable {
        /// Style, composer, collection, as far as it goes. A name may have a stroke in it: "AC/DC".
        let path: [String], title: String
        var id: String { ReadingRows.id(path) }
        var depth: Int { path.count - 1 }
        /// The collections under it, and its extracts not read yet: all, and near the level now.
        var places: Set<String> = [], unread = 0, near = 0, all = 0
        var opens: Bool { depth < 2 && id != "Exercises" }
        var left: String? { all > 0 ? "\(unread) unread, \(near) near your level" : nil }
        /// The rows it is folded under.
        fileprivate var above: [String] { path.indices.dropFirst().map { ReadingRows.id(path[..<$0]) } }
    }
    enum State: String { case off, partly = "partly on", on }

    private static func id(_ path: some Sequence<String>) -> String { path.joined(separator: "/") }

    private(set) var all: [Row] = []
    /// Unfolded.
    var open: Set<String> = []

    var shown: [Row] { all.filter { $0.above.allSatisfy(open.contains) } }
    /// What a search leads to is not folded away.
    mutating func unfold(_ sought: String?) {
        for row in all where row.title == sought { open.formUnion(row.above) }
    }

    func state(_ row: Row, _ reading: Reading) -> State {
        let on = row.places.filter(reading.takes).count
        return on == 0 ? .off : on < row.places.count ? .partly : .on
    }
    /// What is chosen once it is tapped: one that is partly on goes on whole. With all of them on, later ones come too.
    func turned(_ row: Row, _ reading: Reading) -> Reading {
        let every = all.filter { $0.depth == 0 }.reduce(into: Set<String>()) { $0.formUnion($1.places) }
        let now = every.filter(reading.takes), next = state(row, reading) == .on ? now.subtracting(row.places) : now.union(row.places)
        var own = reading
        (own.chosen, own.others) = (nil, next.isSuperset(of: every) ? true : nil)
        // All but “Other pieces” is what comes at the first start.
        if next != every.filter(own.takes) { own.chosen = next }
        return own
    }

    /// The levels that are read now, in this style.
    @MainActor private static func near(_ style: String, _ settings: Settings, _ course: Course, _ isWhole: Bool) -> ClosedRange<Double> {
        let isSpare = course.subject == .spare
        if isSpare ? settings.autoSpare : settings.autoKeys {
            guard isSpare else { return course.range(style, whole: isWhole) }
            let level = course.pageLevel(step(settings, course))
            return level - 0.5...level + 0.5
        }
        let (low, high) = isSpare ? (settings.spare.levelLow, settings.spare.levelHigh) : (settings.levelLow, settings.levelHigh)
        return Double(low) / 10...Double(max(low, high)) / 10
    }

    /// What Leaving notes out asks for now.
    @MainActor private static func step(_ settings: Settings, _ course: Course) -> SpareStep {
        settings.autoSpare ? SpareStep.allCases.first { !course.isFirm($0.rawValue) } ?? .stage : settings.spare.step
    }

    /// The rows with what is left to read under the filters, whatever is chosen. `wholes`: whole pieces, which are counted where they are what is read.
    @MainActor mutating func count(_ settings: Settings, _ course: Course, _ extracts: Library, _ wholes: Library? = nil, hasBook: Bool) {
        let isSpare = course.subject == .spare, isWhole = wholes != nil && !isSpare && settings.readsWhole, library = isWhole ? wholes! : extracts
        // The bass alone is always of the left hand, whichever is chosen.
        let hand = settings.options.hands < 2 && (!isSpare || Self.step(settings, course).hasTune) ? settings.options.hands : nil
        library.reach = settings.handReach
        var filters = isSpare ? settings.spare.reading : settings.reading
        (filters.chosen, filters.others) = (nil, true)
        let fitting = filters.extracts(of: library), seen = course.seen.union(isSpare ? course.reading?.seen ?? [] : [])
        var found: [String: Row] = [:]
        for work in isSpare ? extracts.works : extracts.works + (wholes?.works ?? []) {
            let parts = [work.style, work.composer, work.collection]
            for depth in 0..<3 {
                let path = Array(parts[0...depth])
                found[Self.id(path), default: Row(path: path, title: depth == 0 ? Reading.title(work.style) : parts[depth])].places.insert(work.place)
            }
        }
        for (style, extracts) in fitting {
            let level = Self.near(style, settings, course, isWhole)
            for index in extracts where !isWhole || library.lengths[index].seconds(asPrinted: settings.playing.asPrinted) <= Double(settings.wholeMost) {
                let work = library.work(index), unread = !seen.contains(library.id(index)), near = unread && level.contains(library.level(index, sharps: 0, hand: hand))
                for id in [style, "\(style)/\(work.composer)", work.place] {
                    found[id]!.all += 1
                    if unread { found[id]!.unread += 1 }
                    if near { found[id]!.near += 1 }
                }
            }
        }
        if hasBook, !isSpare { found["Exercises"] = Row(path: ["Exercises"], title: "Bach: BachScholar’s “Sight-Reading & Harmony”", places: [Reading.book]) }
        let order = ["Exercises", "Renaissance", "Baroque", "Classical", "Romantic", "Early modern", "Minimalist and new music", "Ragtime", "Jazz and blues", "Latin", "Gospel", "Soul and funk",
                     "Country", "Pop and rock", "Opera", "Musicals", "Film and TV", "Games", "Electronic", "New age", "Hymns", "Four parts", "Folk"]
        func place(_ row: Row) -> Int { order.firstIndex(of: row.path[0]) ?? order.count }
        all = found.values.sorted { place($0) == place($1) ? $0.path.lexicographicallyPrecedes($1.path) : place($0) < place($1) }
    }
}

extension Reading {
    /// The name of a style on the page. “Early modern” is in books the time from about 1500 to 1800; here it is Satie, Debussy and Ravel to Bartók. What was chosen and the levels keep the name that they have.
    static func title(_ style: String) -> String { style == "Early modern" ? "Early 20th century" : style }

    /// Below each list of what the music has to have.
    static func foot(_ about: String?, _ chosen: Set<String>) -> String { [about, chosen.isEmpty ? "None chosen: all of them." : nil].compactMap { $0 }.joined(separator: " ") }
}

extension Settings {
    /// Under a name, in the place of what had it before.
    mutating func keep(_ reading: Reading, as name: String) { if !name.isEmpty { readings[name] = reading } }
}
