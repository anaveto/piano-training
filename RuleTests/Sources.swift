/// Where each thing that the app teaches was looked up (SourcesTests.swift). A line: its place, the mark of what the app says, its sources by name, several with a semicolon between them.
enum Sources {
    static let lines: [(place: String, mark: String, sources: [String])] = table.split(separator: "\n").map { line in
        let parts = line.components(separatedBy: " | ")
        return (parts[0], parts.count > 1 ? parts[1] : "", parts.count > 2 ? parts[2].components(separatedBy: "; ") : [])
    }

    static let named = [
        "OMT chord symbols": "https://viva.pressbooks.pub/openmusictheory/chapter/chord-symbols/",
    ]

    private static let table = """
    """
}
