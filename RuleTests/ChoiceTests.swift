import Foundation
import Testing

/// What is chosen for the questions by ear holds: the step and the keys of a whole tune, the keys and the distance of a transposition, the way after a mistake, rows with several notes at once, and every chord that is ticked.
@MainActor struct ChoiceTests {
    init() { begin() }

    private let folder = scratch.appending(path: UUID().uuidString)

    /// Quick questions, by hand.
    private func settings(_ subject: Subject) -> Settings {
        var own = Settings(); (own.firstWait, own.duration, own.spacing) = (0.02, 0.02, 0.05)
        (own[quiz: subject].spacing, own[quiz: subject].tempo, own[autoQuiz: subject]) = (0.05, 240, false)
        return own
    }
    private func asker(_ subject: Subject, _ settings: Settings) -> Asker {
        let own = Asker(Player(), Statistics(scratch.appending(path: UUID().uuidString)), Course(subject, settings, folder))
        own.course.settled([]); own.enter(); own.start(settings)
        return own
    }

    // MARK: Whole tunes

    nonisolated static let whole: [(subject: Subject, kind: Quiz.Kind)] = [(.byEar, .whole), (.byEar, .roots), (.shift, .memory), (.shift, .bassed)]

    /// It begins with the step that is chosen, goes on from there, and leaves where it was built up to as it was.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: whole, Quiz.Begin.allCases) func theFirstStep(_ own: (subject: Subject, kind: Quiz.Kind), _ begin: Quiz.Begin) async throws {
        guard begin != .listen || own.kind != .roots else { return }
        var settings = settings(own.subject)
        let item = try #require(settings[quiz: own.subject].all.first { Quiz.kind($0) == own.kind }), key = MusicKey(rawValue: (Shift.tune(item)?.minor == true ? 22 : 7) + (Shift.song(item)?.sharps == 1 ? 3 : 1))
        (settings[quiz: own.subject].kinds, settings[quiz: own.subject].chosen, settings[quiz: own.subject].begins) = ([own.kind], [item], [own.kind.rawValue: begin])
        let before = Course(own.subject, settings, folder)
        before.walk(item, .init(key: key.rawValue, step: 2)); before.flush()
        let asker = asker(own.subject, settings)
        await go(120) { asker.question?.part != nil }
        let part = try #require(asker.question?.part), isAll = part.phrases.count == part.count
        let fits = switch begin {
        case .left: part.form != .listen
        case .listen: part.form == .listen
        case .phrase: part.form != .listen && part.phrases == 0..<1
        case .more: part.form == .free && part.phrases.count > 1
        case .all: part.form == .free && isAll
        }
        #expect(fits, "\(part.form) \(part.phrases) of \(part.count)")
        // What was not found comes again, after the phrases that were lost; at the third time it goes on.
        func isNext() -> Bool { begin == .left ? asker.course.walk(item)?.step != 2 : asker.question?.part.map { $0.phrases != part.phrases || $0.form != part.form } != false }
        var count = 0
        repeat {
            asker.pass()
            await go(240) { asker.canPass }
            count += 1
        } while !isAll && !isNext() && count < 9
        #expect(isAll || isNext() && count >= 1, "it does not go on after \(count)")
        #expect(asker.course.walk(item) == Course.Walk(key: key.rawValue, step: begin == .left ? 3 : 2))
        asker.stop()
    }

    /// The key in which it was begun goes once it is not among the chosen ones, and stays as long as it is.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: [(Subject.byEar, Quiz.Kind.whole), (.byEar, .backed), (.shift, .memory)]) func theKeysOfATune(_ subject: Subject, _ kind: Quiz.Kind) async throws {
        var settings = settings(subject)
        let item = try #require(settings[quiz: subject].all.first { Quiz.kind($0) == kind }), first = Shift.tune(item)?.minor == true ? 15 : 0, song = MusicKey(rawValue: first + 7 + (Shift.song(item)?.sharps ?? 0))
        // A tune is not played in the key in which it is heard.
        let others = (first..<first + 15).filter { !Shift.isSame(MusicKey(rawValue: $0), song) }
        (settings[quiz: subject].kinds, settings[quiz: subject].chosen) = ([kind], [item])
        let asker = asker(subject, settings)
        for keys in [[others[9], others[4]], [others[5]], Array(0..<30), [others[8]]] {
            let before = asker.question?.key
            settings[quiz: subject].keys = Set(keys.map { MusicKey(rawValue: $0) })
            asker.start(settings)
            await go(120) { asker.canPass && asker.question.map { settings[quiz: subject].keys.contains($0.key) } == true }
            let key = try #require(asker.question?.key)
            #expect(settings[quiz: subject].keys.contains(key), "\(key.name)")
            if keys.count == 30 { #expect(key == before, "\(before?.name ?? "-") went to \(key.name)") }
        }
        asker.stop()
    }

    // MARK: Transposing by ear

    /// The first note stands there, or not.
    @Test(arguments: [Quiz.Kind.phrase, .row], [true, false]) func theFirstNote(_ kind: Quiz.Kind, _ isGiven: Bool) async throws {
        var settings = settings(.shift); (settings.shifted.first, settings.shifted.kinds) = (isGiven ? .always : .never, [kind])
        let asker = asker(.shift, settings)
        await go(120) { asker.phase == .answering }
        #expect(try #require(asker.question).given.joined().isEmpty != isGiven)
        asker.stop()
    }

    /// Heard in the chosen keys, so many half steps away, of every kind and in both modes. With keys in which nothing fits it goes on as without that choice.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: Quiz.Kind.all(in: .shift), [false, true]) func whereItIsHeardAndPlayed(_ kind: Quiz.Kind, _ isAutomatic: Bool) throws {
        let item = try #require(Shift.items.first { Quiz.kind($0) == kind }), first = (kind == .row ? Progression.named[Quiz.rest(item)]?.isMinor : Shift.tune(item)?.minor) == true ? 15 : 0
        for far in [[], [1], [2], [3], [4], [5], [6], [2, 5]] as [Set<Int>] {
            for heard in [[], [first + 7], [first + 8, first + 3]].map({ $0.map { MusicKey(rawValue: $0) } }) {
                for keys in [Array(0..<30), [first + 7], [first + 7, first + 9]] {
                    var settings = settings(.shift)
                    (settings.autoShift, settings.shifted.limited, settings.shifted.far, settings.shifted.heardKeys, settings.shifted.keys) = (isAutomatic, true, far, Set(heard), Set(keys.map { MusicKey(rawValue: $0) }))
                    let course = Course(.shift, settings, scratch.appending(path: UUID().uuidString)), open = settings.shifted.keys(for: item, all: false)
                    let isPossible = heard.isEmpty || !Shift.pairs(heard, open, far).isEmpty, hasHeard = heard.isEmpty || !Shift.pairs(heard, open, []).isEmpty
                    var deck = KeyDeck()
                    for _ in 0..<4 {
                        let (key, from) = try #require(course.keys(shifted: item, among: open, &deck, isAutomatic: isAutomatic)), name: Comment = "heard in \(from.name), played in \(key.name); far \(far.sorted()), heard \(heard.map(\.name)), \(keys.count) keys"
                        #expect(!Shift.isSame(from, key), name)
                        #expect(far.isEmpty || !isPossible || far.contains(abs(Shift.distance(from, key))), name)
                        #expect(heard.isEmpty || !hasHeard || heard.contains(from), name)
                        #expect(!hasHeard || far.isEmpty && heard.isEmpty || open.contains(key), name)
                    }
                }
            }
        }
    }

    /// After a mistake it is asked where it was heard, or in the new key at once.
    @Test(arguments: [true, false]) func afterAMistake(_ goesBack: Bool) async throws {
        var settings = settings(.shift); (settings.shifted.goesBack, settings.shifted.kinds, settings.shifted.chosen) = (goesBack, [.phrase], ["phrase:3"])
        let asker = asker(.shift, settings)
        await go(120) { asker.phase == .answering }
        let question = try #require(asker.question), wrong = question.answer[0][0].key + 1
        asker.key(wrong, true); asker.key(wrong, false)
        #expect((asker.score.right, asker.score.answers) == (0, 1))
        await go(1)
        await go(120) { asker.phase == .answering }
        #expect((asker.question?.key != question.key) == goesBack && asker.question?.item == question.item, "asked in \(asker.question?.key.name ?? "-") after \(question.key.name)")
        for key in question.notes where !goesBack { asker.key(key, true); await go(0.3); asker.key(key, false) }
        #expect((asker.phase == .shown) == !goesBack && (asker.score.right, asker.score.answers) == (0, 1), "\(asker.phase), \(asker.done) of \(question.notes), played \(asker.tried), given \(question.given)")
        asker.stop()
    }

    // MARK: Several notes at once, and chords

    /// Rows by hand, from one moment to twenty: each has the chosen kind, as many moments, and no note out of the range, wherever that has room for it.
    @Test(arguments: [(60, 71), (48, 71), (36, 84), (21, 108)], ["p", "m", "b"]) func rows(_ range: (low: Int, high: Int), _ kind: String) {
        guard range.high - range.low >= (kind == "b" ? 23 : 11) else { return }
        for count in [1, 2, 3, 4, 5, 6, 8, 12, 20] {
            var settings = Settings(); (settings.autoNotes, settings.low, settings.high, settings.rowKinds, settings.count) = (false, range.low, range.high, [kind], count)
            let course = Course(.notes, settings, scratch.appending(path: UUID().uuidString))
            for _ in 0..<10 {
                let row = course.row(after: [])
                #expect(row.item.hasPrefix(kind) && row.moments.count == count && row.notes.allSatisfy(settings.notes.contains), "\(count): \(row.item), \(row.moments.map { $0.map(\.key) })")
            }
        }
    }

    /// Every chord that is ticked comes, however rare it is, and nothing else; without that choice the most frequent ones.
    @Test(arguments: [([ChordType.allCases.last!], Array(0..<12)), ([ChordType(rawValue: "13♯11")!], [6]), (ChordType.allCases, Array(0..<12))]) func tickedChords(_ types: [ChordType], _ roots: [Int]) {
        var settings = Settings(); (settings.autoChords, settings.autoChosen, settings.autoFrequent, settings.chords, settings.roots) = (true, true, 5, Set(types), Set(roots))
        let path = Course(.chords, settings, scratch.appending(path: UUID().uuidString)).path, missing = types.flatMap { type in roots.map { Chord(root: $0, type: type).id } }.filter { !path.contains($0) }
        let others = path.filter { id in Chord(id: id).map { types.contains($0.type) && roots.contains($0.root) } != true }
        #expect(missing.isEmpty && others.isEmpty && Set(path).count == path.count, "missing \(missing.prefix(5)), others \(others.prefix(5))")
        settings.autoChosen = false
        #expect(Course(.chords, settings, scratch.appending(path: UUID().uuidString)).path.count == 5)
    }
}
