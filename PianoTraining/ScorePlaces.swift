import Foundation

/// Where scores are looked for.
enum ScorePlace: String, CaseIterable, Identifiable {
    case imslp = "IMSLP", museScore = "MuseScore", archive = "Internet Archive", mutopia = "Mutopia", musopen = "Musopen", freeScores = "free-scores.com", bavarian = "Bavarian State Library", web = "The web"
    var id: Self { self }

    /// What is there, and what each kind of file is good for.
    var about: String {
        switch self {
        case .imslp: "Scans of printed editions, free and without an account. Tap the arrow beside an edition; an urtext edition aims to print what the composer wrote, without additions by an editor. Some files take 15 seconds to come. A PDF is printed as it is, and the app can read the notes from it."
        case .museScore: "Scores that users wrote. Choose a version for piano, tap Download, then MusicXML to play and practise in the app, or PDF to print. Downloads need a MuseScore subscription."
        case .archive: "Scans of old prints from libraries, free and without an account. The app loads them by itself. A PDF is printed as it is, and the app can read the notes from it."
        case .mutopia: "Free scores, newly set from old prints. A PDF (A4) is printed as it is, and the app can read the notes from it."
        case .musopen: "Free scores of old music, as PDF. The site may ask whether a person is there."
        case .freeScores: "Free scores and arrangements by users, as PDF. The site may ask whether a person is there."
        case .bavarian: "Scans of old prints from the library in Munich, as PDF."
        case .web: "Any page of the web: write words or an address above. The app takes every PDF and MusicXML file that is loaded there."
        }
    }

    /// Whether a page, by its title or its text, says that nothing was found.
    func isVain(_ page: String) -> Bool {
        switch self {
        case .museScore: page.lowercased().hasPrefix("no results")
        case .mutopia: page.contains("no matches were found")
        case .imslp: page.contains("There were no results matching the query")
        default: false
        }
    }

    /// The page that looks for these words.
    func search(_ words: String) -> URL? {
        func page(_ address: String, _ fields: KeyValuePairs<String, String>) -> URL? {
            var parts = URLComponents(string: address)
            parts?.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
            return parts?.url
        }
        switch self {
        case .imslp: return page("https://imslp.org/index.php", ["title": "Special:Search", "search": words, "fulltext": "Search"])
        // Piano alone, what is rated most first.
        case .museScore: return page("https://musescore.com/sheetmusic", ["instrument": "2", "instrumentation": "114", "sort": "rating", "text": words])
        case .archive: return page("https://archive.org/search", ["query": words])
        case .mutopia: return page("https://www.mutopiaproject.org/cgibin/make-table.cgi", ["searchingfor": words, "Instrument": "Piano"])
        case .musopen: return page("https://musopen.org/music/", ["q": words])
        case .freeScores: return page("https://www.free-scores.com/search-uk.php", ["search": words])
        case .bavarian: return page("https://www.digitale-sammlungen.de/en/search", ["query": "(\(words))"])
        case .web:
            if !words.contains(" "), words.contains("."), let address = URL(string: words.contains("://") ? words : "https://" + words), address.host() != nil { return address }
            return page("https://duckduckgo.com/", ["q": words + " piano sheet music pdf"])
        }
    }
}

/// The words that a score is looked for with: those that say most, then fewer.
struct ScoreWords {
    let title: String, composer: String

    private static let idle = #"\b(pour (le )?piano( seul)?|for (the )?piano( solo)?|für (das )?(klavier|pianoforte)|per (il )?(pianoforte|piano)|para piano|piano solo)\b"#
    private static let number = #"\b((Op(us|\.)?|No\.?|Nr\.?|K(V|\.|k\.)?|BWV|BuxWV|WoO|D\.?|S\.?|L\.?|HWV|RV|BB|Sz\.?|Wq|B\.?|Anh\.?|Hob\.?) ?([XVI]+[:/])?\d+[a-z]?(/\d+[a-z]?)?|Op\. ?posth\.?)(?=\W|$)"#
    private static let key = #"\bin [A-H]([- ](sharp|flat)|♯|♭)?([- ](major|minor))?\b"#

    private static func without(_ text: String, _ patterns: String...) -> String {
        patterns.reduce(text) { $0.replacingOccurrences(of: $1, with: " ", options: [.regularExpression, .caseInsensitive]) }
            .replacingOccurrences(of: #"[,;:()“”"]"#, with: " ", options: .regularExpression)
            .split(separator: " ").joined(separator: " ")
    }

    /// "Hahn" of "Reynaldo Hahn", "Strauss" of "Johann Strauss II".
    var surname: String { composer.split(separator: " ").map(String.init).last { !$0.hasSuffix(".") && $0.range(of: "^[IVX]+$", options: .regularExpression) == nil } ?? composer }

    /// The title without numbers, keys and "pour piano"; all of it where nothing else would be left.
    var plain: String { let own = Self.without(title, Self.idle, Self.number, Self.key); return own.isEmpty ? Self.without(title) : own }

    /// All ways, the ones that say most first, and the names as they stand in the list last.
    var ways: [String] {
        let own = [Self.without(title, Self.idle), Self.without(title, Self.idle, Self.key), Self.without(title, Self.idle, Self.number), plain].filter { !$0.isEmpty }
        return (own.map { "\(surname) \($0)" } + [plain, surname, "\(composer) \(title)"]).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    /// What is asked for after these words found nothing: fewer, and at last the title alone.
    func next(after words: String) -> String? {
        let order: [String] = [ways.first ?? "", "\(surname) \(plain)", plain]
        guard let place = order.lastIndex(of: words) else { return nil }
        return order[(place + 1)...].first { $0 != words && !$0.isEmpty }
    }

    /// "op.48" of a title.
    var opus: String? {
        title.range(of: #"\bOp(us|\.)? ?\d+"#, options: [.regularExpression, .caseInsensitive]).map { String(title[$0].filter(\.isNumber)) }
    }
}

/// The Internet Archive, which takes requests of programs (https://archive.org/developers/bots.html): scans that libraries put there.
struct InternetArchive: Sendable {
    struct Entry: Identifiable, Hashable, Sendable {
        let id: String, title: String, composer: String, year: String, pages: Int?
        /// Its PDF files, once they were asked for.
        var files: [File]?
        /// A file that is named after another composer: "Nocturnes, Op.27" holds one of Mendelssohn (28 December 2026).
        var other: String?
    }
    struct File: Identifiable, Hashable, Sendable { let name: String, size: Int?; var id: String { name } }

    /// The checks give answers of their own.
    var load: @Sendable (URL) async throws -> Data = { url in
        let (data, answer) = try await session.data(from: url)
        guard (answer as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
    private static let session: URLSession = {
        let own = URLSessionConfiguration.ephemeral
        (own.timeoutIntervalForRequest, own.timeoutIntervalForResource, own.httpShouldSetCookies) = (20, 600, false)
        own.httpAdditionalHeaders = ["User-Agent": "score-lookup/1.0"]
        return URLSession(configuration: own)
    }()

    /// Either a word or a list of words, as the Archive has it.
    private struct Words: Decodable {
        let text: String
        init(from decoder: Decoder) throws {
            let one = try decoder.singleValueContainer()
            if let list = try? one.decode([String].self) { text = list.first ?? "" } else if let number = try? one.decode(Int.self) { text = "\(number)" } else { text = try one.decode(String.self) }
        }
    }
    private struct Answer: Decodable {
        struct Response: Decodable { let docs: [Row] }
        struct Row: Decodable { let identifier: String, title: Words?, creator: Words?, year: Words?, imagecount: Words? }
        let response: Response
    }

    /// The scores that fit, the likeliest first.
    func scores(_ words: ScoreWords) async throws -> [Entry] {
        let all = PieceList.split(words.plain).filter { $0.count > 1 }, name = PieceList.split(words.surname).joined(separator: " ")
        guard !all.isEmpty else { return [] }
        var found = try await ask(all, name)
        // The word that says most.
        if found.isEmpty, all.count > 1, let long = all.max(by: { $0.count < $1.count }), long.count > 3 { found = try await ask([long], name) }
        let opus = words.opus, wanted = Set(all.map(Self.stem))
        func worth(_ one: Entry) -> Double {
            let stems = Set(PieceList.split(one.title).map(Self.stem)), number = ScoreWords(title: one.title, composer: "").opus
            return 3 * Double(wanted.intersection(stems).count) / Double(max(1, wanted.count)) - 0.1 * Double(stems.subtracting(wanted).count) + (opus == nil || number == nil ? 0 : opus == number ? 4 : -4) + (one.id.hasPrefix("imslp-") ? 0.5 : 0)
        }
        return found.map { ($0, worth($0)) }.enumerated().sorted { ($1.element.1, $0.offset) < ($0.element.1, $1.offset) }.map(\.element.0)
    }

    private static func stem(_ word: String) -> String { word.count > 3 && word.hasSuffix("s") ? String(word.dropLast()) : word }

    private func ask(_ words: [String], _ composer: String) async throws -> [Entry] {
        let title = words.map { word in word.count > 3 ? "(\(Self.stem(word)) OR \(Self.stem(word))s)" : word }.joined(separator: " AND ")
        var parts = URLComponents(string: "https://archive.org/advancedsearch.php")!
        parts.queryItems = [URLQueryItem(name: "q", value: "title:(\(title))" + (composer.isEmpty ? "" : " AND (creator:(\(composer)) OR title:(\(composer)))") + " AND mediatype:texts AND NOT access-restricted-item:true")]
            + ["identifier", "title", "creator", "year", "imagecount"].map { URLQueryItem(name: "fl[]", value: $0) } + [URLQueryItem(name: "rows", value: "80"), URLQueryItem(name: "output", value: "json")]
        return try JSONDecoder().decode(Answer.self, from: await load(parts.url!)).response.docs.map { Entry(id: $0.identifier, title: $0.title?.text ?? $0.identifier, composer: $0.creator?.text ?? "", year: $0.year?.text ?? "", pages: ($0.imagecount?.text).flatMap { Int($0) }) }
    }

    /// The PDF files of an entry, without the ones that hold only the letters.
    func files(of entry: Entry) async throws -> [File] {
        struct Answer: Decodable { struct Row: Decodable { let name: String, size: String? }; let result: [Row] }
        let all = try JSONDecoder().decode(Answer.self, from: await load(URL(string: "https://archive.org/metadata")!.appending(path: entry.id).appending(path: "files"))).result
        return all.filter { $0.name.lowercased().hasSuffix(".pdf") && !$0.name.lowercased().hasSuffix("_text.pdf") }.map { File(name: $0.name, size: $0.size.flatMap { Int($0) }) }
    }

    /// The name of another composer in the name of a file, and none of the piece's own one.
    static func other(_ file: File, _ words: ScoreWords, _ composers: Set<String>) -> Bool {
        let own = Set(PieceList.split(words.surname) + PieceList.split(words.title)), name = PieceList.split(file.name).filter { $0.count > 3 }
        return own.isDisjoint(with: name) && !composers.isDisjoint(with: name)
    }

    func pages(_ file: File, of entry: Entry) async throws -> Data { try await load(URL(string: "https://archive.org/download")!.appending(path: entry.id).appending(path: file.name)) }
}
