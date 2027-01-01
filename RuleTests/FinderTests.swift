import Testing

/// The search by letters alone: endings, letters wrong, and the beginning of a word, in a short list without the table of what words mean.
@MainActor struct FinderTests {
    init() { begin() }

    private func found(_ typed: String, in names: [String]) -> [String] {
        Finder(names.map { Findable(id: $0, name: $0, about: nil, place: [], also: []) }, meaning: nil, searches: [:]).find(typed).map(\.name)
    }

    /// A word is the same with another ending. What is left without one is a word still: "bass" is not "bas" with an s, and "lower" is not "low".
    @Test(arguments: [("bar", ["Bar"]), ("bars", ["Bar"]), ("bass", ["Bass"]), ("louder", ["Loud"]), ("loudest", ["Loud"]), ("loudness", ["Loud"]), ("fingering", ["Finger"]), ("fingerings", ["Finger"]), ("lower", ["Lower"]), ("low", ["Low", "Lower"])])
    func endings(_ typed: String, _ names: [String]) { #expect(found(typed, in: ["Bar", "Bass", "Loud", "Finger", "Low", "Lower"]) == names) }

    /// The longer the word, the more of its letters may be wrong: none of three, one of up to six, two of up to ten, three of more. Two letters that changed places are less than a wrong one.
    @Test(arguments: [("abr", ["Bar"]), ("bax", []), ("pedel", ["Pedal"]), ("podol", []), ("metronme", ["Metronome"]), ("mitronume", ["Metronome"]), ("matrunime", []),
                      ("acompanemint", ["Accompaniment"]), ("accompenemint", ["Accompaniment"]), ("ackompenemint", [])])
    func lettersThatAreWrong(_ typed: String, _ names: [String]) { #expect(found(typed, in: ["Bar", "Pedal", "Metronome", "Accompaniment"]) == names) }

    /// A word that is typed in part. A name that is nothing else stands first.
    @Test(arguments: [("metr", ["Metronome"]), ("ped", ["Pedal", "Pedal point"]), ("xylophone", []), ("", []), ("  ", [])])
    func partsOfAName(_ typed: String, _ names: [String]) { #expect(found(typed, in: ["Pedal point", "Metronome", "Pedal"]) == names) }

    @Test func aNameWithBothWordsStandsFirst() { #expect(found("pedal point", in: ["Pedal", "Metronome", "Pedal point"]).first == "Pedal point") }

    @Test func nothingIsFoundInAnEmptyList() { #expect(found("pedal", in: []).isEmpty) }
}
