import Foundation
import Testing

/// The pile from which the book's exercises for Sight reading are taken: what lies on the keys there are, in the keys that are chosen, each as often as the others.
@MainActor @Suite(.enabled("this copy of the app has no exercises of the book") { await Bank.isThere }) struct BookPileTests {
    init() { begin() }

    private let c = MusicKey(rawValue: 7), g = MusicKey(rawValue: 8)
    /// Exercises of grade 2 in one metre, and one in another.
    private func exercises() throws -> (bank: Bank, one: [Int], metre: String, other: Int) {
        let bank = try Bank(#require(Bank.file(2))), all = Dictionary(grouping: bank.entries.filter { $0.key == c }, by: \.metre).mapValues { $0.map(\.exercise).sorted() }
        let (metre, one) = try #require(all.max { ($0.value.count, $0.key) < ($1.value.count, $1.key) }), other = try #require(all.filter { $0.key != metre }.values.joined().min())
        try #require(one.count > 2)
        return (bank, Array(one.prefix(3)), metre, other)
    }
    private func pairs(_ taken: [Bank.Entry]) -> Set<String> { Set(taken.map { "\($0.exercise) \($0.key.rawValue)" }) }

    /// Three exercises in two keys make six, and each of them comes before one comes again. None comes twice in a row.
    @Test func eachComesInEachKeyBeforeOneComesAgain() throws {
        let (bank, one, _, _) = try exercises()
        var pile = Stack(bank, keys: [c, g], perKey: 1) { one.contains($0.exercise) }
        for round in 0..<20 {
            let taken = (0..<6).compactMap { pile.pop(in: $0 % 2 == 0 ? c : g) }
            #expect(pairs(taken).count == 6 && taken.allSatisfy { one.contains($0.exercise) }, "round \(round): \(taken.map(\.exercise))")
            #expect(!zip(taken, taken.dropFirst()).contains { $0.exercise == $1.exercise }, "round \(round)")
        }
    }

    /// Nothing else changes where those in a row are to have one metre: one of it comes as long as there is one that was not in the key yet.
    @Test func thoseOfOneMetreComeInEachKeyToo() throws {
        let (bank, one, metre, other) = try exercises()
        for round in 0..<20 {
            var pile = Stack(bank, keys: [c, g], perKey: 1) { (one + [other]).contains($0.exercise) }, taken: [Bank.Entry] = [], asked = 0
            for number in 0..<8 {
                let key = number % 2 == 0 ? c : g, own = pile.pop(in: key, metre: metre)
                if let own { asked += 1; #expect(own.metre == metre && own.key == key) }
                taken.append(try #require(own ?? pile.pop(in: key)))
            }
            #expect(pairs(taken).count == 8 && asked > 2, "round \(round): \(taken.map(\.exercise)), \(asked) asked for")
        }
    }

    /// Two in a row have one metre and one key. Where the pile begins anew between them, the same does not come again at once.
    @Test func twoInARowAreNotTheSame() throws {
        let (bank, one, _, _) = try exercises()
        var pile = Stack(bank, keys: [c], perKey: 2) { one.contains($0.exercise) }
        let taken = (0..<60).compactMap { _ in pile.pop() }
        #expect(taken.count == 60 && !zip(taken, taken.dropFirst()).contains { $0.exercise == $1.exercise }, "\(taken.map(\.exercise))")
    }

    /// On few keys an exercise lies in one key and not in the other. In the other one it never comes, however often that is asked for, and none comes twice in a row.
    @Test func whatDoesNotLieInAKeyNeverComesInIt() throws {
        let (bank, one, _, other) = try exercises()
        var pile = Stack(bank, keys: [c, g], perKey: 1) { $0.exercise == other ? $0.key == g : one.contains($0.exercise) }
        let taken = (0..<60).compactMap { _ in pile.pop(in: c) }
        #expect(taken.count == 60 && Set(taken.map(\.exercise)) == Set(one) && taken.allSatisfy { $0.key == c })
        #expect(!zip(taken, taken.dropFirst()).contains { $0.exercise == $1.exercise })
    }
    @Test func theOnlyOneComesAgainAndAgain() throws {
        let (bank, one, _, _) = try exercises()
        var pile = Stack(bank, keys: [c, g], perKey: 1) { $0.exercise == one[0] && $0.key == c }
        #expect((0..<5).compactMap { _ in pile.pop(in: c)?.exercise } == Array(repeating: one[0], count: 5) && pile.pop(in: g) == nil)
    }

    // MARK: What lies on the keys

    /// Two octaves from C, of which the piece has E to G in the right hand, with rests, and A an octave and a half below in the left one.
    @Test(arguments: [(2, 0, false), (0, 0, true), (1, 0, true)]) func onlyTheHandThatPlaysHasToHaveRoom(_ hands: Int, _ by: Int, _ lies: Bool) throws {
        let piece = try sheet([(0, "r:4 E5:4 F5:4 G5:4"), (1, "A2:2 B2:2")]).engraved(theEngraver).piece
        var options = Options()
        options.hands = hands
        #expect(piece.lies(on: Room(keys: 25), options) == lies)
    }
    /// A tenth from C to E lies on seventeen keys that begin with C; one key higher it does not, and two lower neither.
    @Test(arguments: [(false, 0, true), (false, 1, true), (true, 1, false), (true, -2, false), (true, 0, false)]) func itLiesThereWhereItIsMovedTo(_ transposes: Bool, _ shift: Int, _ lies: Bool) throws {
        let piece = try sheet([(0, "C4:4 G4:4 C5:4 E5:4")]).engraved(theEngraver).piece
        var options = Options(), settings = Settings()
        (options.hands, options.transposes, options.shift) = (0, transposes, shift)
        (settings.keyCount, settings.keyRange) = (17, 60...76)
        #expect(piece.lies(on: settings.room, options) == lies)
        options.rhythmOnly = true
        #expect(piece.lies(on: settings.room, options), "any key counts there")
    }
    /// By chance: one of the distances is enough.
    @Test func whereTheDistanceIsDrawnOneIsEnough() throws {
        let piece = try sheet([(0, "D4:4 A4:4 D5:4 F♯5:4")]).engraved(theEngraver).piece
        var options = Options(), settings = Settings()
        (options.hands, settings.keyCount, settings.keyRange) = (0, 17, 60...76)
        #expect(!piece.lies(on: settings.room, options))
        options.transposes = true
        #expect(piece.lies(on: settings.room, options))
    }
}
