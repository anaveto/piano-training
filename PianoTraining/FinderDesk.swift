import SwiftUI

/// The way to a score that is not in the app yet (RepertoireScore.swift): the place that is open, the words that are looked for, and what comes of it.
@MainActor @Observable
final class FinderDesk {
    let piece: ScorePiece, words: ScoreWords
    var place: ScorePlace
    var text = ""
    /// What the web view shows; nothing: the app's own list stands there.
    private(set) var address: URL?
    /// The words that were looked for last, and those that found nothing before them.
    private(set) var asked = ""
    private(set) var vain: [String] = []
    var problem: String?
    var pages: Taken?
    /// The pages at IMSLP whose names fit.
    private(set) var known: [(title: String, composer: String, page: String)] = []
    let archive = ArchiveSearch()
    /// Opens a page of the web.
    @ObservationIgnored private let loads: (URL) -> Void

    init(_ piece: ScorePiece, at place: ScorePlace, loads: @escaping (URL) -> Void) { (self.piece, self.place, self.loads, words) = (piece, place, loads, ScoreWords(title: piece.title, composer: piece.composer)) }

    static func address(_ page: String) -> URL { URL(string: "https://imslp.org/wiki/" + (page.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "")) ?? URL(string: "https://imslp.org")! }

    func appear() { if text.isEmpty { text = words.ways.first ?? ""; begin() } }

    // MARK: Place and words

    /// The page of the piece where it is known, else the search.
    func begin() {
        (vain, asked, address) = ([], "", nil)
        switch place {
        case .imslp:
            if let page = piece.page { return show(Self.address(page)) }
            look(text)
        case .museScore:
            if let page = piece.museScore, let url = URL(string: page), !page.isEmpty { return show(url) }
            search(text)
        case .web where text.isEmpty: break
        default: search(text)
        }
    }

    func search(_ new: String) {
        text = new.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        (vain, asked) = ([], text)
        if place == .archive { return archive.look(text == words.ways.first ? words : ScoreWords(title: text, composer: "")) }
        log.notice("\(place.rawValue): search for “\(text)”, \(piece.id ?? piece.title)")
        if let url = place.search(text) { show(url) }
    }

    func show(_ url: URL) { address = url; loads(url) }

    /// A place says on its page that nothing was found: then fewer words are looked for. Not after a search that the user made on the page itself. `address`: of that page.
    func seen(_ page: String, at address: URL?) {
        guard !asked.isEmpty,   // no fault: an empty text is in no address
              place.isVain(page), address?.absoluteString.replacingOccurrences(of: "+", with: " ").removingPercentEncoding?.contains(asked) == true else { return }
        log.notice("\(place.rawValue): nothing found for “\(asked)”")
        vain.append(asked)
        guard let next = words.next(after: asked), let url = place.search(next) else { return asked = "" }
        (asked, text) = (next, next)
        show(url)
    }

    /// What is said of the words that found nothing.
    var failed: String? { vain.isEmpty ? nil : "Nothing was found for “\(vain.joined(separator: "”, “"))”. " + (asked.isEmpty ? "Write other words, or choose another place." : "These words are looked for now: “\(asked)”.") }

    // MARK: IMSLP

    private func look(_ words: String) {
        Task {
            let list = Repertoire.shared.list, own = self.words
            let found = await Task.detached(priority: .userInitiated) { () -> [(title: String, composer: String, page: String)] in
                var all: [(title: String, composer: String, page: String)] = []
                if let page = list.page(title: own.title, composer: own.composer) { all.append((own.title, own.composer, page)) }
                for way in Array(own.ways.prefix(4)) + [words] {
                    let some = list.search(way, most: 30)
                    all += some.works.compactMap { work in work.page.map { (work.title, list.composer(work), $0) } }
                    all += some.bare.compactMap { one in list.page(title: one.title, composer: list.name(one.c)).map { (one.title, list.name(one.c), $0) } }
                    if all.count >= 12 { break }
                }
                return all.reduce(into: []) { out, one in if !out.contains(where: { $0.page == one.page }) { out.append(one) } }
            }.value
            known = Array(found.prefix(20))
            log.notice("IMSLP: \(known.count) pages by name for \(piece.id ?? piece.title)")
        }
    }

    // MARK: The file

    func load(_ file: InternetArchive.File, of entry: InternetArchive.Entry) {
        archive.load(file, of: entry) { [self] result in
            do { pages = try Originals.shared.take(pages: try result.get(), file.name, from: ScorePlace.archive.rawValue, for: piece) } catch {
                log.error("Internet Archive: \(entry.id), \(file.name) not taken in: \(error)")
                problem = (error as? Sheet.Unfit)?.description ?? error.localizedDescription
            }
        }
    }

    /// A file that the browser loaded. Notes are a piece at once; of pages the page opens.
    func take(_ file: URL) -> Work? {
        var data = Data()
        do {
            data = try Data(contentsOf: file)
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
            if data.prefix(1024).range(of: Data("%PDF-".utf8)) != nil {
                pages = try Originals.shared.take(pages: data, file.lastPathComponent, from: place.rawValue, for: piece)
                return nil
            }
            return try Originals.shared.take(notes: data, file.lastPathComponent, from: place.rawValue, for: piece)
        } catch {
            log.error("score of \(piece.title) not taken in: \(file.lastPathComponent), \(data.count) bytes\(data.isEmpty ? "" : ", kept as " + log.keep(data, file.lastPathComponent)): \(error)")
            problem = ["mscz", "mid", "midi", "mp3"].contains(file.pathExtension.lowercased()) ? "This is a file for \(file.pathExtension == "mscz" ? "the program MuseScore" : "listening"). Choose MusicXML to play and practise, or PDF to print." : (error as? Sheet.Unfit)?.description ?? error.localizedDescription
            return nil
        }
    }

    /// A score is taken, not shown.
    static func takes(_ type: String, _ name: String, isMain: Bool, canShow: Bool) -> Bool {
        let isScore = type == "application/pdf" || type.contains("musicxml") || ["pdf", "mxl", "musicxml", "mscz", "mid"].contains((name as NSString).pathExtension.lowercased())
        return isMain && (isScore || !canShow)
    }
    /// A page that is not reached is told, except where another one or a file took its place.
    static func isFault(_ error: NSError) -> Bool { error.domain == NSURLErrorDomain && error.code != NSURLErrorCancelled }
}

/// What the Internet Archive has of a piece, and the file that is loaded from it.
@MainActor @Observable
final class ArchiveSearch {
    enum State { case asking, found([InternetArchive.Entry]), failed(String) }
    private(set) var state = State.asking
    private(set) var opened: InternetArchive.Entry?
    private(set) var files: [InternetArchive.File] = []
    private(set) var loading: String?
    @ObservationIgnored private var asking: Task<Void, Never>?
    /// The checks give answers of their own.
    @ObservationIgnored var library = InternetArchive()
    /// Without those whose file is named after another composer.
    var count: Int? { if case .found(let all) = state { all.count { $0.other == nil } } else { nil } }

    func look(_ words: ScoreWords) {
        asking?.cancel()
        (state, opened, files, loading) = (.asking, nil, [], nil)
        asking = Task {
            do {
                let all = try await library.scores(words)
                guard !Task.isCancelled else { return }
                log.notice("Internet Archive: \(all.count) for “\(words.composer) \(words.title)”: \(all.prefix(5).map(\.id))")
                state = .found(all)
                await check(words)
            } catch {
                guard !Task.isCancelled else { return }
                log.error("Internet Archive: “\(words.title)” not asked: \(error)")
                state = .failed("The Internet Archive did not answer: \(error.localizedDescription)")
            }
        }
    }

    /// The names of the files behind the first ones: one that names another composer goes last, with a word on it.
    private func check(_ words: ScoreWords) async {
        guard case .found(let all) = state else { return }
        let list = Repertoire.shared.list, composers = await Task.detached { Set(list.composers.compactMap { PieceList.split($0.name).last }.filter { $0.count > 4 }) }.value
        for one in all.prefix(8) {
            guard let files = try? await library.files(of: one), !Task.isCancelled, case .found(var now) = state, let place = now.firstIndex(where: { $0.id == one.id }) else { continue }
            now[place].files = files
            if !words.composer.isEmpty, let file = files.first(where: { InternetArchive.other($0, words, composers) }) {
                now[place].other = file.name
                now.append(now.remove(at: place))
                log.notice("Internet Archive: \(one.id) holds \(file.name)")
            }
            state = .found(now)
        }
    }

    /// The only file of an entry comes at once, of several one is chosen.
    func open(_ entry: InternetArchive.Entry, _ only: @escaping (InternetArchive.File) -> Void) {
        loading = entry.id
        asking = Task {
            do {
                let all = if let known = entry.files { known } else { try await library.files(of: entry) }
                // Other words may be looked for by now.
                guard !Task.isCancelled else { return }
                (files, opened, loading) = (all, entry, nil)
                if files.count == 1 { only(files[0]) }
            } catch {
                guard !Task.isCancelled else { return }
                log.error("Internet Archive: files of \(entry.id): \(error)")
                (state, loading) = (.failed("The Internet Archive did not answer: \(error.localizedDescription)"), nil)
            }
        }
    }

    func load(_ file: InternetArchive.File, of entry: InternetArchive.Entry, _ take: @escaping (Result<Data, Error>) -> Void) {
        loading = entry.id
        asking = Task {
            let result: Result<Data, Error>
            do { result = .success(try await library.pages(file, of: entry)) } catch { result = .failure(error) }
            guard !Task.isCancelled else { return }
            loading = nil
            take(result)
        }
    }
}
