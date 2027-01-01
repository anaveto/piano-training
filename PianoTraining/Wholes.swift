import Foundation

// Whole pieces to read, a movement at a time: what Sight reading has beside the extracts. Their file is made by tools/sight-reading/make-wholes.py.

extension Library {
    /// The pieces that the extracts come from, and the ready scores, each with its whole score; of each movement that may come there is one "extract".
    static var wholes: Library { given ?? own }
    private static let files = (Bundle.main.urls(forResourcesWithExtension: "wholes", subdirectory: nil) ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent }, own = Library(files, halves: nil)
    /// There are some, found without reading them.
    static var hasWholes: Bool { given != nil || !files.isEmpty }
    /// In their place, for the tests.
    nonisolated(unsafe) static var given: Library?

    /// The whole score of an extract's piece, by `Work.id`, whatever its length; nothing where the app has none.
    static func whole(of work: String) -> Sheet? {
        guard let number = wholes.number(of: work) else { return nil }
        do { return try wholes.score(number) } catch {
            log.error("whole score of \(work, privacy: .public): \(error, privacy: .public)")
            return nil
        }
    }

    /// The bar in the whole score of its piece with which an extract begins, from 0: by its number, and by its line where several bars have that one. Files count an upbeat as 0 or as 1, and some give the second half of a bar
    /// no number, so the score alone does not tell it.
    func bar(_ number: Int, line: Int = -1, of work: String) -> Int? {
        guard let own = self.number(of: work) else { return nil }
        if let place = works[own].places?["\(line)"] { return place }
        let last = works[own].numbers?.last { $0.count == 2 && $0[0] <= number } ?? [1, 0]
        return last[1] + number - last[0]
    }

    /// The names of the extracts of a whole piece: once it was read, none of them is new. Not of one movement of several: an extract does not say which one it is from.
    func parts(of id: String, _ extracts: Library = .shared) -> [String] {
        guard let index = index(of: id), case let work = self.extracts[index].work, self.extracts.count(where: { $0.work == work }) == 1, let other = extracts.number(of: works[work].id) else { return [] }
        return extracts.extracts.indices.filter { extracts.extracts[$0].work == other }.map(extracts.id)
    }

    /// How long a movement takes at its full tempo, in seconds: as its page is played, and with each bar once.
    struct Length: Equatable {
        let printed: Double, once: Double
        func seconds(asPrinted: Bool) -> Double { asPrinted ? printed : once }
    }

    /// A movement as it stands there to be read: what the page repeats is written out.
    struct Page {
        let sheet: Sheet, ways: [Sheet.Way], sung: [(key: Int, start: Int, end: Int)]
        /// The movement's own name, where the piece has several.
        let name: String?
    }

    /// `asPrinted`: with its repeats, its endings, D.C. and D.S.; otherwise each bar once.
    func page(_ index: Int, in key: MusicKey, asPrinted: Bool) throws -> Page {
        let own = extracts[index], all = try score(own.work), bars = own.bar..<own.bar + own.bars
        guard bars.upperBound <= all.bars.count else { throw Music.Unfit("bars \(bars) of \(all.bars.count)") }
        let written = asPrinted && all.hasRepeats(bars) ? all.writtenOut(bars) : nil, plain = written?.sheet ?? all.excerpt(bars), pages = written?.bars ?? Array(bars)
        var sheet = try plain.transposed(to: key.sharps)
        sheet.isMinor = key.isMinor
        let begins = all.begins, now = sheet.begins, shift = (sheet.lowest ?? 0) - (plain.lowest ?? 0), voice = sung[own.work] ?? []
        let tune = voice.isEmpty ? [] : pages.enumerated().flatMap { place, bar in
            voice.filter { begins[bar] <= $0.start && $0.start < begins[bar + 1] }.map { (key: $0.key + shift, start: $0.start - begins[bar] + now[place], end: $0.end - begins[bar] + now[place]) }
        }
        return Page(sheet: sheet, ways: written?.ways ?? [], sung: tune, name: all.name(ofMovement: bars))
    }
}

extension Passage {
    /// A whole piece of Sight reading, also one of the little ones for beginners.
    var isWholePiece: Bool { id.contains(":whole") }
}

extension Sheet {
    fileprivate var lowest: Int? { range?.lowerBound }
}

extension Settings {
    /// From what fits two lines to the longest movements that somebody would read at sight.
    static let wholeRange = 30...1800
    /// There is something to read by hand.
    @MainActor var hasReading: Bool {
        guard readsWhole else { return !reading.isEmpty }
        let own = (reading, wholeMost, playing.asPrinted)
        if let found = Self.found, found.for == own { return found.isThere }
        let isThere = !Shelf(wholes: self, seen: []).isEmpty
        Self.found = (own, isThere)
        return isThere
    }
    @MainActor private static var found: (for: (Reading, Int, Bool), isThere: Bool)?
    /// Said above the button that does not begin then.
    @MainActor var lacksWhole: String? { readsWhole && reading.chosen?.isEmpty != true && !hasReading ? "No whole piece of up to \(Self.said(seconds: wholeMost)) is among what you chose to read." : nil }
    /// "3 minutes", "1 minute 30 seconds".
    static func said(seconds: Int) -> String {
        let (minutes, rest) = (seconds / 60, seconds % 60)
        return [minutes == 0 ? nil : "\(minutes) minute\(minutes == 1 ? "" : "s")", rest == 0 ? nil : "\(rest) seconds"].compactMap { $0 }.joined(separator: " ")
    }
}

extension Shelf {
    /// Whole pieces of what was chosen that are no longer than is set.
    init(wholes settings: Settings, seen: Set<String>, _ library: Library = .wholes) {
        self.init(settings.reading, library, hasBook: false, seen: seen) { library.lengths[$0].seconds(asPrinted: settings.playing.asPrinted) <= Double(settings.wholeMost) }
    }
}
