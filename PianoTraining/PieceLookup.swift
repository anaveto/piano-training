import Foundation

/// A piece that the list does not hold, as the catalogue of a library names it.
struct FoundPiece: Identifiable, Hashable, Sendable {
    let title: String, composer: String
    /// The book or the recording that it stands in; empty where the record is of the piece alone.
    let book: String
    let library: String
    var id: String { PieceList.split("\(composer) \(title)").joined(separator: " ") }
}

/// Looks online for a piece that the list does not hold: in the contents of printed piano music, as open library catalogues have them.
/// A request holds the words of the search, nothing else.
struct PieceLookup: Sendable {
    struct Library: Sendable {
        let name: String
        let address: @Sendable ([String]) -> URL
        let records: @Sendable (Data) -> [Record]
    }
    /// What a catalogue says of one book or sheet.
    struct Record: Sendable { var title = "", composer = "", names: [String] = [], lines: [String] = [], about = "" }
    /// `silent`: the libraries that gave no answer.
    struct Answer: Sendable { var pieces: [FoundPiece] = [], silent: [String] = [] }

    /// The checks give answers of their own.
    var load: @Sendable (URL) async throws -> Data = Catalogues().load
    var libraries = Self.open

    static let open = [
        Library(name: "Harvard Library", address: { Catalogues.url("https://api.lib.harvard.edu/v2/items", ["resourceType": "notated music", "limit": "20", "q": $0.joined(separator: " ")]) }, records: mods),
        Library(name: "swisscovery", address: { alma("https://swisscovery.slsp.ch/view/sru/41SLSP_NETWORK", $0) }, records: marc),
        Library(name: "Austrian Library Network", address: { alma("https://obv-at-obvsg.alma.exlibrisgroup.com/view/sru/43ACC_NETWORK", $0) }, records: marc)
    ]

    static let shared = PieceLookup()
    static var names: String { open.map(\.name).formatted(.list(type: .and).locale(Locale(identifier: "en"))) }

    /// The words worth asking for: two at least, one of them longer than two letters.
    static func words(_ text: String) -> [String] {
        let words = PieceList.split(text).filter { $0.count > 1 || $0.first!.isNumber }
        return words.count > 1 && words.contains { $0.count > 2 && $0.first!.isLetter } ? words : []
    }

    /// All libraries side by side. The same piece from several of them comes once, those with a composer and the shortest titles first.
    func pieces(_ text: String, most: Int = 12) async -> Answer {
        let words = Self.words(text)
        guard !words.isEmpty else { return Answer() }
        return await withTaskGroup(of: (Int, [FoundPiece]?).self) { group in
            for (place, library) in libraries.enumerated() {
                group.addTask {
                    do { return (place, library.records(try await load(library.address(words))).flatMap { Self.pieces(in: $0, words, library.name) }) } catch {
                        log.notice("\(library.name, privacy: .public) did not answer: \(error, privacy: .public)")
                        return (place, nil)
                    }
                }
            }
            var found: [(Int, [FoundPiece]?)] = []
            for await one in group { found.append(one) }
            found.sort { $0.0 < $1.0 }
            var seen: Set<String> = []
            let all = found.flatMap { $0.1 ?? [] }.sorted { ($0.composer.isEmpty ? 1 : 0, $0.title.count) < ($1.composer.isEmpty ? 1 : 0, $1.title.count) }
            return Answer(pieces: Array(all.filter { seen.insert($0.id).inserted }.prefix(most)), silent: found.filter { $0.1 == nil }.map { libraries[$0.0].name })
        }
    }

    // MARK: A record

    private static let others = #/(?i)\b(?:violin|violine|viola|cello|violoncello|flute|flöte|clarinet|klarinette|oboe|trumpet|trompete|horn|trombone|saxophone?|guitar|gitarre|voice|gesang|singstimme|chorus|choir|chor|orchestra|orchester|quartet|quintet|trio|four hands|4 hands|vierhändig|zu vier händen|quatre mains|2 pianos|two pianos)\b/#

    /// The lines of the contents, or the title, in which the words stand. The composer may stand beside the piece, or belong to the whole book.
    static func pieces(in record: Record, _ words: [String], _ library: String) -> [FoundPiece] {
        guard record.about.firstMatch(of: #/(?i)piano|klavier|clavier/#) != nil, record.title.firstMatch(of: others) == nil else { return [] }
        let names = Set((record.names + [record.composer]).flatMap(PieceList.split))
        func piece(_ line: String, _ book: String) -> FoundPiece? {
            guard line.firstMatch(of: others) == nil else { return nil }
            let (title, by) = parted(line), own = PieceList.split(title), beside = PieceList.split(by)
            // Every word stands in the title or in the composer's name, and one at least in the title. A name beside the piece counts before those of the book.
            let who = by.isEmpty ? names : Set(beside)
            func stands(_ word: String, _ all: some Sequence<String>) -> Bool { all.contains { $0 == word || word.count > 3 && $0.hasPrefix(word) } }
            guard words.allSatisfy({ stands($0, own) || stands($0, who) || stands($0, names) && isShort(by, $0, record.names) }), words.contains(where: { stands($0, own) }), own.count <= words.count * 3 + 4 else { return nil }
            let composer = by.isEmpty ? record.composer : record.names.first { full($0, by) } ?? by
            return FoundPiece(title: title, composer: turned(composer), book: PieceList.split(book) == own ? "" : book, library: library)
        }
        let inside = record.lines.compactMap { piece($0, record.title) }
        return inside.isEmpty ? [piece(record.title, "")].compactMap { $0 } : inside
    }

    /// "The small sad sparrow / V. Fine", "Sonatina (Bartók)".
    private static func parted(_ line: String) -> (String, String) {
        // Without its number in the book, and without the time that a recording takes.
        let line = line.replacing(#/^\s*(?:(?:No|Nr)\. ?\d+\.?|\d+\.|[IVX]+\.)\s+/#, with: "").replacing(#/\s*\[[^\]]*\]|\s*\(\s*(?:\d+:\d+|\d+ (?:min|sec)\.[^)]*)\)/#, with: "")
        let parts = line.components(separatedBy: " / ").map(clean).filter { !$0.isEmpty }
        if parts.count > 1 {
            // "Hook, James / Gavotta": the composer first.
            if parts[0].wholeMatch(of: #/\p{Lu}[\p{L}.'’-]+, \p{Lu}[\p{L}. '’-]*/#) != nil, parts.last!.firstMatch(of: #/, /#) == nil { return (parts.last!, parts[0]) }
            return (parts.dropLast().joined(separator: " / "), parts.last!.replacing(#/^(?:by|von|de|par)\s+/#, with: ""))
        }
        if let bracket = line.wholeMatch(of: #/(.{3,}?)\s*\(((?:\p{Lu}[\p{L}.'’-]*\s?){1,4})\)\.?/#) { return (clean(String(bracket.1)), clean(String(bracket.2))) }
        return (clean(line), "")
    }
    private static func clean(_ text: String) -> String { text.trimmingCharacters(in: CharacterSet(charactersIn: " /:;,.=-–—")) }

    /// "V. Fine" is "Fine, Vivian".
    private static func full(_ name: String, _ short: String) -> Bool {
        let name = PieceList.split(name), short = PieceList.split(short)
        guard let last = short.last, name.contains(last) else { return false }
        return short.dropLast().allSatisfy { part in name.contains { $0 != last && $0.hasPrefix(part) } }
    }
    /// The word is the given name that the line shortens.
    private static func isShort(_ by: String, _ word: String, _ names: [String]) -> Bool { names.contains { full($0, by) && PieceList.split($0).contains(word) } }

    /// "Fine, Vivian, 1913-2000" as "Vivian Fine".
    private static func turned(_ name: String) -> String {
        let parts = name.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0.firstMatch(of: #/\d{3}/#) == nil }
        return clean(parts.count > 1 ? "\(parts[1]) \(parts[0])" : parts.first ?? "").replacing(#/(\p{L}{3,})\.(?=\s|$)/#) { String($0.1) }
    }

    // MARK: Answers

    private static func alma(_ base: String, _ words: [String]) -> URL {
        Catalogues.url(base, ["version": "1.2", "operation": "searchRetrieve", "recordSchema": "marcxml", "maximumRecords": "20", "query": words.map { "alma.all_for_ui=\($0)" }.joined(separator: " and ")])
    }

    /// Contents as catalogues write them: pieces apart by two lines, and pieces of one composer by semicolons.
    private static func lines(_ contents: String) -> [String] {
        contents.replacing(" - ", with: " -- ").components(separatedBy: " -- ").flatMap { line -> [String] in
            guard line.contains(" ; ") else { return [line] }
            guard let slash = line.range(of: " / ", options: .backwards), !line[slash.upperBound...].contains(" ; ") else { return line.components(separatedBy: " ; ") }
            return line[..<slash.lowerBound].components(separatedBy: " ; ").map { $0.contains(" / ") ? $0 : $0 + line[slash.lowerBound...] }
        }
    }

    @Sendable static func mods(_ data: Data) -> [Record] {
        String(decoding: data, as: UTF8.self).components(separatedBy: "<mods:mods").dropFirst().map { record in
            func all(_ pattern: String) -> [String] { Catalogues.matches(pattern, record).map { Catalogues.plain($0[1]) } }
            let title = all("<mods:titleInfo>(?:(?!</mods:titleInfo>).)*?<mods:title>([^<]*)").first ?? ""
            return Record(title: title, composer: all("<mods:name[^>]*usage=\"primary\"[^>]*>.*?<mods:namePart>([^<]*)").first ?? "", names: all("<mods:name[ >].*?<mods:namePart>([^<]*)"),
                          lines: all("<mods:tableOfContents[^>]*>([^<]*)").flatMap(lines), about: (all("<mods:topic>([^<]*)") + all("<mods:genre[^>]*>([^<]*)") + all("<mods:subTitle>([^<]*)") + [title]).joined(separator: " "))
        }
    }

    @Sendable static func marc(_ data: Data) -> [Record] {
        String(decoding: data, as: UTF8.self).components(separatedBy: "<recordData>").dropFirst().map { record in
            var fields: [String: [[(code: String, text: String)]]] = [:]
            for field in Catalogues.matches("<datafield[^>]*tag=\"(\\d+)\"[^>]*>(.*?)</datafield>", record) { fields[field[1], default: []].append(Catalogues.matches("<subfield code=\"(.)\">([^<]*)", field[2]).map { ($0[1], Catalogues.plain($0[2])) }) }
            func all(_ tag: String, _ codes: String) -> [String] { (fields[tag] ?? []).flatMap { $0.filter { codes.contains($0.code) }.map(\.text) } }
            var inside: [String] = []
            for field in fields["505"] ?? [] {
                // Title and composer in fields of their own, or all in one.
                if field.contains(where: { $0.code == "t" }) {
                    for part in field { if part.code == "t" { inside.append(part.text) } else if part.code == "r", !inside.isEmpty { inside[inside.count - 1] += " / " + part.text } }
                    inside = inside.flatMap(lines)
                } else { inside += field.filter { "ag".contains($0.code) }.flatMap { lines($0.text) } }
            }
            return Record(title: clean((all("245", "a") + all("245", "np")).joined(separator: " ")), composer: all("100", "a").first ?? "", names: all("100", "a") + all("700", "a"), lines: inside,
                          about: record)
        }
    }
}
