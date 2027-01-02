import Foundation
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

    /// A silent e goes with its ending, "voice" and "voicing" are one word; not so in a word of four letters, whose rest would begin others: "tune" is not "tuning", and "note" is no notation.
    @Test(arguments: [("voice", ["Voicing"]), ("voices", ["Voicing"]), ("voicing", ["Voicing"]), ("note", ["Note"]), ("notes", ["Note"]), ("tune", ["Tune"]), ("tunes", ["Tune"])])
    func anEAtTheEnd(_ typed: String, _ names: [String]) { #expect(found(typed, in: ["Voicing", "Notation", "Note", "Tuning", "Tune"]) == names) }

    /// Nor is a word of four letters with an e the same as one without it.
    @Test func aBareFifthIsNoBar() { #expect(found("bare", in: ["Bar", "Bare"]) == ["Bare"]) }

    /// The longer the word, the more of its letters may be wrong: none of three, one of up to six, two of up to ten, three of more. Two letters that changed places are less than a wrong one.
    @Test(arguments: [("abr", ["Bar"]), ("bax", []), ("pedel", ["Pedal"]), ("podol", []), ("metronme", ["Metronome"]), ("mitronume", ["Metronome"]), ("matrunime", []),
                      ("acompanemint", ["Accompaniment"]), ("accompenemint", ["Accompaniment"]), ("ackompenemint", [])])
    func lettersThatAreWrong(_ typed: String, _ names: [String]) { #expect(found(typed, in: ["Bar", "Pedal", "Metronome", "Accompaniment"]) == names) }

    /// A word that is typed in part. A name that is nothing else stands first.
    @Test(arguments: [("metr", ["Metronome"]), ("ped", ["Pedal", "Pedal point"]), ("xylophone", []), ("", []), ("  ", [])])
    func partsOfAName(_ typed: String, _ names: [String]) { #expect(found(typed, in: ["Pedal point", "Metronome", "Pedal"]) == names) }

    @Test func aNameWithBothWordsStandsFirst() { #expect(found("pedal point", in: ["Pedal", "Metronome", "Pedal point"]).first == "Pedal point") }

    /// A table of what words mean with two meanings, that of "loudness" and "muffled" and that of "metronome": made up, in the form of PianoTraining/Meaning.vectors.
    private func meaning() throws -> Meaning {
        let words: [(String, [Int8])] = [("loudness", [100, 0]), ("metronome", [0, 100]), ("muffled", [100, 0])]
        func number(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(value).littleEndian) { Data($0) } }
        var text = Data(words.map { $0.0 + "\n" }.joined().utf8)
        while text.count % 4 > 0 { text.append(0) }
        let ranks = Data([1, 0, 2, 0, 3, 0, 0, 0]), scales = Data(words.flatMap { _ in withUnsafeBytes(of: Float(0.01)) { Array($0) } }), numbers = Data(words.flatMap { ($0.1 + Array(repeating: 0, count: 6)).map { UInt8(bitPattern: $0) } })
        return try #require(Meaning(number(words.count) + number(8) + number(text.count) + text + ranks + scales + numbers))
    }
    /// A word that stands neither in the app nor among its words for the same is found by what it means, mistyped too, although the app has longer words.
    @Test(arguments: ["muffled", "mufled", "mufffled"]) func aMistypedWordIsFoundByItsMeaning(_ typed: String) throws {
        let finder = Finder(["Loudness", "Metronome"].map { Findable(id: $0, name: $0, about: nil, place: [], also: []) }, meaning: try meaning(), searches: [:])
        #expect(finder.find(typed).map(\.name) == ["Loudness"])
    }

    @Test func nothingIsFoundInAnEmptyList() { #expect(found("pedal", in: []).isEmpty) }
}
