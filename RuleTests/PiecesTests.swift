import Foundation
import Testing

/// Pieces and the passages of them: what comes in the training, how a part is played by itself, what is kept and how it is printed. All music is made up.
@MainActor struct PiecesTests {
    init() { begin() }

    private let twoBars = "C4:4 D4:4 E4:4 F4+A4:4 | G4:8 F4:8 E4:8 D4:8 C4:8 D4:8 E4:8 F4:8"

    private func piece(_ right: String, _ left: String? = nil, title: String = "Little tune") -> Work {
        let own = Work(id: Pieces.newID(), sheet: sheet([(0, right)] + (left.map { [(1, $0)] } ?? []), title: title), source: .hand)
        Pieces.shared.save(own)
        return own
    }

    // MARK: What comes

    /// Hands that divide a beat differently are found with who plays which part, so that the exercise is the same.
    @Test(arguments: [("C5:8t D5:8t E5:8t C5:4 C5:2", "C3:8 G3:8 C3:4 C3:2", 3, 2), ("C5:8 D5:8 C5:4 C5:2", "C3:8t E3:8t G3:8t C3:4 C3:2", 2, 3),
                      ("C5:8t D5:8t E5:8t C5:4 C5:2", "C3:16 E3:16 G3:16 E3:16 C3:4 C3:2", 3, 4), ("C5:16 D5:16 E5:16 D5:16 C5:4 C5:2", "C3:8t E3:8t G3:8t C3:4 C3:2", 4, 3)])
    func handsAgainstEachOther(_ right: String, _ left: String, _ above: Int, _ below: Int) {
        let found = sheet([(0, right), (1, left)]).finds(0..<1).compactMap(\.ratio)
        #expect(found == [Ratio(right: above, left: below)], "\(found)")
    }

    /// All of a short piece: in its own key, from memory, then in the other 14. Bars of a longer one come within it as well, at the end.
    @Test func keysOfAPassage() throws {
        let short = piece(twoBars), whole = try #require(Pieces.shared.add(0..<2, of: short.id))
        #expect(Pieces.shared.items.count == 16 && Set(Pieces.shared.items).count == 16)
        #expect(Pieces.shared.items.prefix(2) == ["\(whole.id):7", "\(whole.id):heart"])
        let long = piece(Array(repeating: twoBars, count: 3).joined(separator: " | "), title: "Longer tune"), some = try #require(Pieces.shared.add(1..<5, of: long.id))
        let own = Pieces.shared.items(of: some, long)
        #expect(own.count == 17 && own.last == "\(some.id):in")
        #expect(Pieces.shared.name(own[0]) == "Longer tune, bars 2 to 5 in C", "\(Pieces.shared.name(own[0]) ?? "")")
        // The same bars again are the same passage.
        #expect(Pieces.shared.add(1..<5, of: long.id)?.id == some.id && Pieces.shared[long.id]?.excerpts.count == 1)
    }

    /// The theme in both hands is a passage of its own beside the one as it is written; what is switched off does not come.
    @Test func bothHandsOneOctaveApart() throws {
        let own = piece(twoBars), plain = try #require(Pieces.shared.add(0..<2, of: own.id)), both = try #require(Pieces.shared.add(0..<2, of: own.id, apart: 1))
        #expect(plain.id != both.id)
        #expect(Pieces.shared[own.id]?.name(both) == "Little tune, both hands one octave apart")
        let sheet = try Pieces.shared.sheet("\(both.id):7")
        for bar in sheet.bars {
            let keys = [0, 1].map { staff in bar.voices.filter { $0.staff == staff }.flatMap { $0.events.map { $0.pitches.map(\.key) } } }
            #expect(!keys[0].isEmpty && keys[0] == keys[1].map { $0.map { $0 + 12 } }, "\(keys)")
        }
        #expect(Pieces.shared.items.count == 32)
        var changed = try #require(Pieces.shared[own.id])
        changed.excerpts[0].isOn = false
        Pieces.shared.save(changed)
        #expect(Pieces.shared.items.count == 16 && Pieces.shared.items.allSatisfy { $0.hasPrefix(both.id + ":") })
        let session = Sitting(.passages, with: Settings())
        #expect(session.reader.passages.allSatisfy { $0.caption?.hasPrefix("Little tune, both hands one octave apart") == true }, "\(session.reader.passages.map { $0.caption ?? "" })")
        session.hand.go(Clock.now + 20)
        #expect(try #require(session.reader.accuracy) > 0.8)
        session.reader.stop()
    }

    /// A passage with notes for two hands begins with both; with the right one by itself only where the player wants the hands apart.
    @Test(arguments: [false, true]) func handsTogetherAtFirst(isApart: Bool) throws {
        var settings = Settings()
        settings.pieces.apart = isApart
        let own = piece("E4:4 F4:4 G4:4 E4:4 | D4:4 E4:4 F4:4 D4:4 | C4:4 E4:4 G4:4 E4:4 | D4:4 F4:4 C4:2", "C3:2 E3:2 | G2:2 B2:2 | C3:2 E3:2 | G2:2 C3:2")
        try #require(Pieces.shared.add(1..<4, of: own.id))
        let session = Sitting(.passages, with: settings), first = try #require(session.reader.passages.first)
        #expect(first.caption?.contains("right hand alone") == isApart && first.hand == (isApart ? 0 : nil), "\(first.caption ?? "")")
        #expect(Set(first.piece.notes.indices.filter { first.isPlayed($0) && first.piece.notes[$0].key > 0 }.map { first.piece.notes[$0].staff }) == (isApart ? [0] : [0, 1]))
        session.hand.go(Clock.now + 30)
        #expect(try #require(session.reader.accuracy) > 0.8)
        session.reader.stop()
    }

    // MARK: A part by itself

    private func play(_ own: Work, isFree: Bool = false, pushes: Bool = false, _ seconds: Double, until isDone: (SightReader) -> Bool) -> Sitting {
        let session = Sitting(.passages, with: Settings(), .init(id: own.id, bars: own.sheet.bars.indices, tempo: 80, isFree: isFree, pushes: pushes))
        session.hand.go(Clock.now + seconds) { isDone(session.reader) }
        return session
    }

    /// Once with the metronome: it ends by itself and says how it went.
    @Test func onceWithTheMetronome() throws {
        let own = piece(twoBars), session = play(own, 40) { $0.phase == .stopped }
        #expect(session.reader.phase == .stopped)
        #expect(try #require(session.reader.accuracy) > 0.9)
        #expect(Pieces.shared[own.id]?.plays.keys.sorted() == [0, 1])
        #expect(session.reader.report?.isEmpty == false && session.reader.report?.hasPrefix("Free tempo") == false, "\(session.reader.report ?? "nothing")")
    }

    /// Pushed: after a clean one it goes on faster, and the fastest clean tempo is kept.
    @Test func fasterWhenItWasClean() throws {
        let own = piece(twoBars), session = play(own, pushes: true, 60) { $0.report?.contains("clean at 80, now 100") == true }
        #expect(session.reader.report?.contains("clean at 80, now 100") == true, "\(session.reader.report ?? "nothing")")
        session.reader.stop()
        let part = SightReader.Part(id: own.id, bars: 0..<2, tempo: 80, pushes: true)
        #expect(Speeds.shared.best[part.speed + ":0"]?.tempo == 80, "\(Speeds.shared.best)")
    }

    // MARK: Drawn beside

    private func sitting(_ own: Work, isFree: Bool = false, repeats: Bool = false, pushes: Bool = false, with settings: Settings = Settings()) -> Sitting {
        Sitting(.passages, with: settings, .init(id: own.id, bars: own.sheet.bars.indices, tempo: 80, isFree: isFree, repeats: repeats, pushes: pushes))
    }

    /// The app answers while the piece is drawn: nothing has ended meanwhile, and then it begins.
    @Test(arguments: [false, true]) func itBeginsOnceItIsDrawn(_ isFree: Bool) {
        let held = HeldPages(), reader = sitting(piece(twoBars), isFree: isFree).reader
        #expect(reader.passages.isEmpty && !reader.isAtEnd && held.all.count == 1)
        held.draw()
        #expect(reader.passages.count == 1 && reader.phase == .playing && reader.report == nil)
        reader.stop()
    }

    /// Again and again, or faster and faster: the page is drawn once, and no round waits for it.
    @Test(arguments: [(true, false), (false, true)]) func eachRoundHasThePageOfTheFirst(_ repeats: Bool, _ pushes: Bool) {
        let held = HeldPages(), own = sitting(piece(twoBars), repeats: repeats, pushes: pushes)
        held.draw()
        own.hand.go(Clock.now + 90) { own.reader.playing == 2 }
        #expect(own.reader.playing == 2 && own.reader.phase == .playing && held.count == 1)
        own.reader.stop()
    }

    /// Another piece after it has its own page, and the first one that was changed meanwhile, too.
    @Test func whatWasChangedIsDrawnAnew() throws {
        var own = piece(twoBars)
        let held = HeldPages(), reader = sitting(own).reader
        held.draw()
        reader.stop()
        own.sheet.bars.removeLast()
        Pieces.shared.save(own)
        reader.start(Settings(), waiting: true, part: .init(id: own.id, bars: own.sheet.bars.indices, tempo: 80))
        #expect(reader.passages.isEmpty && held.count == 2)
        held.draw()
        let notes = try #require(reader.passages.first).piece.notes
        #expect(reader.phase == .ready && Set(notes.map(\.key).filter { $0 > 0 }) == [60, 62, 64, 65, 69])
    }

    /// Left before it is drawn, nothing begins; opened again, it comes.
    @Test func leftWhileItIsDrawnNothingBegins() {
        let own = piece(twoBars), held = HeldPages(), reader = sitting(own).reader
        reader.stop()
        held.draw()
        #expect(reader.passages.isEmpty && reader.isAtEnd)
        reader.start(Settings(), waiting: false, part: .init(id: own.id, bars: own.sheet.bars.indices, tempo: 80))
        held.draw()
        #expect(reader.passages.count == 1 && reader.phase == .playing)
        reader.stop()
    }

    /// On a keyboard with too few keys the app says so once it is drawn, and it is over.
    @Test func whatTheKeyboardLacksIsSaidOnceItIsDrawn() throws {
        let held = HeldPages(), own = sitting(piece("C6:1 | C6:1", "C2:1 | C2:1"), with: try Settings(saved: Data(#"{"keyCount":25}"#.utf8)))
        var ends = 0
        own.reader.onEnd = { ends += 1 }
        held.draw()
        #expect(own.reader.report == "This music needs 49 keys, and the keyboard in use has 25")
        #expect(own.reader.isAtEnd && own.reader.passages.isEmpty && ends == 1 && held.count == 1)
    }

    // MARK: Exercises of a few bars

    /// Some bars of a piece are an exercise of their own: it stands in Technique, its minutes count there, and what happens to one changes nothing in the other.
    @Test func exerciseOfAFewBars() throws {
        let own = piece(Array(repeating: twoBars, count: 3).joined(separator: " | ")), few = own.exercise(1..<4), other = own.exercise(0..<1)
        [few, other].forEach(Pieces.shared.save)
        #expect(few.title == "Bars 2 to 4 of Little tune" && other.title == "Bar 1 of Little tune", "\(few.title), \(other.title)")
        #expect(few.sheet.bars.map(\.notes) == own.sheet.bars[1..<4].map(\.notes) && few.excerpts.map(\.bars) == [0..<3])
        #expect(Pieces.shared.listed.map(\.id) == [own.id] && Set(Pieces.shared.exercises.map(\.id)) == [few.id, other.id])

        let passage = try #require(few.excerpts.first).id, whole = try #require(Pieces.shared.add(1..<4, of: own.id)).id
        #expect(Area(subject: .passages, part: passage).home == .technique && Area(subject: .passages, part: whole).home == .passages)

        Pieces.shared.delete(few.id)
        #expect(Pieces.shared.exercises.map(\.id) == [other.id] && Pieces.shared[own.id]?.sheet == own.sheet)
    }

    /// Pieces, passages and exercises are there after a new start.
    @Test func readAgain() throws {
        let folder = scratch.appending(path: UUID().uuidString)
        Pieces.shared = Pieces(folder)
        let own = piece(twoBars)
        Pieces.shared.add(0..<1, of: own.id, apart: 2)
        Pieces.shared.save(own.exercise(1..<2))
        Pieces.shared.keep(Data("4".utf8), "fingers", of: own.id)
        Pieces.shared.flush()
        let again = Pieces(folder)
        #expect(Set(again.all.map(\.id)) == Set(Pieces.shared.all.map(\.id)) && again.all.count == 2)
        #expect(again[own.id] == Pieces.shared[own.id] && again.items == Pieces.shared.items)
        #expect(again.kept(own.id, "fingers") == Data("4".utf8))
        again.delete(own.id); again.flush()
        #expect(Pieces(folder).listed.isEmpty && Pieces(folder).kept(own.id, "fingers") == nil)
    }

    /// One that was saved while the hairpins of both hands had the same number has them apart after a new start.
    @Test func hairpinsOfBothHandsAreToldApart() throws {
        let folder = scratch.appending(path: UUID().uuidString)
        Pieces.shared = Pieces(folder)
        var own = piece(twoBars)
        own.sheet.bars[0].signs = [("crescendo", 0, 0), ("diminuendo", 1, 0), ("stop", 0, 480), ("stop", 1, 960)].map { Sheet.Sign(name: $0.0, staff: $0.1, tick: $0.2) }
        Pieces.shared.save(own); Pieces.shared.flush()
        #expect(Pieces(folder)[own.id]?.sheet.bars[0].signs?.map(\.number) == [1, 2, 1, 2])
    }

    /// The user has turned the swing of a piece off, and then bars come or go. Turned on again, it is swung from the bar on where the score says it, and even from the one on where the score says that; with such a bar its word is gone.
    @Test(arguments: [("as it was", "A B C D", [nil, 8, nil, 0]), ("the first bar gone", "B C D", [8, nil, 0]), ("one more in front", "E A B C D", [nil, nil, 8, nil, 0]), ("one more inside", "A B E C D", [nil, 8, nil, nil, 0]),
                      ("the swung one gone", "A C D", [nil, nil, 0]), ("the last one gone", "A B C", [nil, 8, nil]), ("only the last one left", "D", [0])] as [(String, String, [Int?])])
    func swingThatWasTurnedOffGoesAlongWithItsBar(_ what: String, _ bars: String, _ swing: [Int?]) {
        let notes = ["A": "C4:4 D4:4 E4:4 F4:4", "B": "G4:4 F4:4 E4:4 D4:4", "C": "E4:2 G4:2", "D": "C4:1", "E": "B4:2 A4:2"]
        // The metre stands before whatever bar is the first one.
        func music(_ names: String) -> Sheet { sheet([(0, names.split(separator: " ").map { notes[String($0)]! }.joined(separator: " | "))]) }
        var own = Work(id: "swing", sheet: music("A B C D"), source: .hand)
        (own.sheet.bars[1].swing, own.sheet.bars[3].swing) = (8, 0)
        own.turnSwing()
        #expect(!own.isSwung)
        own.take(music(bars))
        #expect(!own.isSwung)
        own.turnSwing()
        #expect(own.sheet.bars.map(\.swing) == swing)
    }

    /// A ready score that was opened before the app read where the page asks for swing has it from the shelf at the next start. Where the user put a bar in or took one out it stays as it is: the word would stand at another bar.
    @Test(arguments: [("as it was opened", "", [nil, 8]), ("with one more bar", " | C4:1", [nil, nil, nil]), ("with one bar less", nil, [nil])] as [(String, String?, [Int?])])
    func swingOfAScoreThatWasOpenedBefore(_ what: String, _ more: String?, _ swing: [Int?]) throws {
        var file = sheet([(0, twoBars)], title: "Evening song")
        file.bars[1].swing = 8
        let shelf = try Scores.shelf("Own", "My scores", [.init(id: "evening", title: "Evening song", text: try file.written(over: nil))]), folder = scratch.appending(path: UUID().uuidString)
        Pieces.shared = Pieces(folder)
        var own = Work(id: "own-evening", sheet: sheet([(0, more.map { twoBars + $0 } ?? "C4:4 D4:4 E4:4 F4:4")], title: "Evening song"), source: .own)
        own.readsSwing = nil
        Pieces.shared.save(own); Pieces.shared.flush()
        let again = try #require(Pieces(folder, shelves: [shelf])["own-evening"])
        #expect(again.sheet.bars.map(\.swing) == swing && again.sheet.bars.map(\.notes) == own.sheet.bars.map(\.notes))
        #expect(again.readsSwing == true, "it is not looked for at each start")
    }

    /// A ready score that a later version has right reaches the copy that was opened before, with its passages and what was played of it; swing that the user turned stays turned. One that the user changed stays, and so does one with other bars.
    @Test func mendedScores() throws {
        let folder = scratch.appending(path: UUID().uuidString), pieces = Pieces(folder)
        func file(_ right: String) throws -> Data { try sheet([(0, right), (1, "C3:2 G3:2 | E3:2 C3:2")], title: "In the file").written(over: nil) }
        let old = try file("C4:1 D4:1 E4:1 F4:1 | G4:2 C5:2"), new = try file("C4:1 D4:1 E4:1 F#4:1 | G4:2 C5:2"), other = try file("C4:1 D4:1 E4:1 F4:1 | G4:2 C5:2 | C4:4")
        for id in ["repertoire-same", "repertoire-swung", "repertoire-changed", "repertoire-longer", "repertoire-gone"] {
            var own = Work(id: id, sheet: try Sheet(file: old), source: .own)
            own.sheet.title = "On the shelf"
            if id.hasSuffix("changed") { own.sheet.bars[1].voices[0].events[0].pitches[0].finger = "5" }
            if id.hasSuffix("swung") { own.turnSwing() }
            own.plays = [0: [.init(share: 1)]]
            pieces.save(own)
            pieces.keep(old, "musicxml", of: id)
        }
        let before = pieces.all
        pieces.renew { ["repertoire-same": new, "repertoire-swung": new, "repertoire-changed": new, "repertoire-longer": other][$0] }
        let same = try #require(pieces["repertoire-same"])
        #expect(try same.sheet.bars == Sheet(file: new).bars && same.sheet.title == "On the shelf" && same.plays == [0: [.init(share: 1)]] && pieces.kept("repertoire-same", "musicxml") == new)
        var swung = try #require(pieces["repertoire-swung"])
        #expect(swung.isSwung)
        swung.turnSwing()
        #expect(try swung.sheet.bars == Sheet(file: new).bars)
        let others = ["repertoire-changed", "repertoire-longer", "repertoire-gone"]
        #expect(others.allSatisfy { id in pieces[id] == before.first { $0.id == id } && pieces.kept(id, "musicxml") == old })
    }

    // MARK: Print

    private func printed(_ paper: PrintedScore.Paper = .a4, _ size: Double = PrintedScore.size, fingers: [String: String] = [:], numbers: BarNumbers = .lines, times: Int = 48) throws -> PrintedScore {
        let right = Array(repeating: twoBars, count: times).joined(separator: " | "), left = Array(repeating: "C3:2 G3:2 | E3:2 C3:2", count: times).joined(separator: " | ")
        return try PrintedScore(sheet([(0, right), (1, left)], title: "Little tune").written(over: nil), title: "Little tune", composer: "", paper: paper, size: size, fingers: fingers, numbers: numbers)
    }

    /// So many quarter notes up the scale in each bar, by its own key, with one foreign note and a small one before the bar line. `keys`: from which bar on.
    private func scales(_ bars: Int, _ keys: [Int: Int]) -> Sheet {
        var out = sheet([(0, Array(repeating: "C4:4 D4:4 E4:4 F4:4 G4:16g", count: bars).joined(separator: " | ")), (1, Array(repeating: "C3:2 B2:2", count: bars).joined(separator: " | "))], sharps: keys[0]!)
        for (bar, sharps) in keys { out.bars[bar].sharps = sharps }
        for bar in out.bars.indices {
            let key = out.key(at: bar)
            for voice in 0...1 { for event in out.bars[bar].voices[voice].events.indices { for index in out.bars[bar].voices[voice].events[event].pitches.indices {
                let step = out.bars[bar].voices[voice].events[event].pitches[index].step + bar % 3, sign = key.sign(ofStep: step)
                out.bars[bar].voices[voice].events[event].pitches[index] = Sheet.Pitch(step: step, alter: event == 2 && voice == 0 ? (sign > 0 ? 0 : sign + 1) : sign)
            } } }
        }
        return out
    }

    /// A new key stands within a line, as a new metre does: its signs are written at its bar line, each note is read by the key of its own bar, and no bar stands alone before it.
    @Test(arguments: [(0, 3), (2, -3), (-5, 5), (7, 0), (0, -7), (-4, -1), (4, 2)]) func aNewKeyWithinALine(_ from: Int, _ to: Int) throws {
        for bar in [1, 5, 7] {
            let own = scales(11, [0: from, bar: to]), made = try own.engraved(theEngraver, flows: true), room = Double(Engraver.width * Engraver.space)
            #expect(made.unread.isEmpty && made.missing.isEmpty)
            #expect(made.lines.dropLast().allSatisfy { $0.count > 1 }, "\(made.lines)")
            for line in made.piece.lines.dropLast() { #expect(Double(line.strokes.filter { $0.y1 == $0.y2 && $0.y1 == line.staves[0] }.map { max($0.x1, $0.x2) }.max() ?? 0) > 0.97 * room) }
            let asked = own.bars.flatMap { $0.voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } }
            #expect(made.piece.notes.map(\.key).filter { $0 > 0 }.sorted() == asked.sorted())
            // The signs that belong to no note: at the beginning of each line and at the change.
            let number = try #require(made.lines.firstIndex { $0.contains(bar) }), line = made.piece.lines[number], inside = made.lines[number].lowerBound < bar
            let signs = line.glyphs.filter { $0.note == -1 && [0xE260, 0xE261, 0xE262].contains($0.code) }, edge = inside ? line.edges[bar - made.lines[number].lowerBound - 1] : 0
            let new = signs.filter { Double($0.x) > Double(edge) }
            #expect(new.count { $0.code == (to > 0 ? 0xE262 : 0xE260) } == 2 * abs(to), "\(from) to \(to) at bar \(bar + 1): \(new.count) signs")
            if inside, to == 0 { #expect(new.count { $0.code == 0xE261 } == 2 * abs(from), "what no longer holds is taken back") }
        }
    }

    /// A note that is tied over several lines is struck once and held to its end, in whatever bar of a line it begins, alone and with the same key in another voice.
    @Test(arguments: 0..<4) func tiedOverSeveralLines(_ begins: Int) throws {
        var own = sheet([(0, (0..<14).map { $0 < begins ? "r:1" : "C5:1" }.joined(separator: " | ")), (1, Array(repeating: "C3:4 D3:4 E3:4 F3:4", count: 14).joined(separator: " | "))])
        for voice in 0..<2 {
            // The other voice comes in two bars later.
            if voice == 1 { for bar in own.bars.indices { var more = own.bars[bar].voices[0]; if bar < begins + 2 { more.events = [Sheet.Event(length: Sheet.Length(type: 1))] }; own.bars[bar].voices.append(more) } }
            for bar in own.bars.indices.dropLast() { for one in own.bars[bar].voices.indices where own.bars[bar].voices[one].staff == 0 && !own.bars[bar].voices[one].events[0].pitches.isEmpty { own.bars[bar].voices[one].events[0].pitches[0].isTied = true } }
            let made = try own.engraved(theEngraver, flows: true)
            #expect(made.lines.count > 2 && made.missing.isEmpty)
            let struck = made.piece.notes.filter { $0.key == 72 && $0.end > $0.start }
            #expect(struck.map(\.start) == (0...voice).map { 1920 * (begins + 2 * $0) } && struck.allSatisfy { $0.end == 14 * 1920 }, "\(struck.map { ($0.start, $0.end) })")
        }
    }

    /// A tie from one voice into another one of the staff holds the key on, whichever of them is written first, there and back too.
    @Test(arguments: [0, 1]) func tiedIntoAnotherVoice(_ first: Int) throws {
        let voices = ["C5:4 r:4 C5:2", "r:4 C5:4 r:2"]
        var own = sheet([(0, voices[first]), (0, voices[1 - first]), (1, "C3:1")])
        own.bars[0].voices[first].events[0].pitches[0].isTied = true
        own.bars[0].voices[1 - first].events[1].pitches[0].isTied = true
        let made = try own.engraved(theEngraver, flows: true), struck = made.piece.notes.filter { $0.key == 72 && $0.end > $0.start }
        #expect(made.missing.isEmpty && struck.map(\.start) == [0] && struck.map(\.end) == [1920], "\(struck.map { ($0.start, $0.end) })")
    }

    /// Bars that have to begin a line, as those of a picture: five before one are three and two, both as wide as the page.
    @Test func barsBeforeALineThatHasToBegin() throws {
        let made = try sheet([(0, Array(repeating: "C4:4 D4:4 E4:4 F4:4", count: 9).joined(separator: " | "))]).engraved(theEngraver, tolerant: true, flows: true, stops: [5])
        #expect(made.lines == [0..<3, 3..<5, 5..<9])
    }

    /// Every bar is on the pages of each paper; a small staff needs fewer of them than a large one, and the booklet lays them two on a side.
    @Test func papersAndSizes() throws {
        for paper in PrintedScore.Paper.allCases {
            let own = try printed(paper)
            #expect(own.missing.isEmpty && own.lines.reduce(0) { $0 + $1.bars.count } == 96 && own.pages.joined().count == own.lines.count, "\(paper)")
            #expect(own.sides.allSatisfy { $0.count == (paper == .booklet ? 2 : 1) } && Set(own.sides.joined().compactMap { $0 }) == Set(own.pages.indices), "\(paper): \(own.sides)")
            #expect(try own.pdf().prefix(5) == Data("%PDF-".utf8))
        }
        func staves(_ size: Double) throws -> Set<Double> { Set(try printed(.a4, size).lines.flatMap { line in line.rows.map { (Double(($0.upperBound - $0.lowerBound) * line.scale) * 10).rounded() / 10 } }) }
        #expect(try printed(.a4, 5).pages.count < printed(.a4, 10).pages.count)
    }

    /// Each size that can be chosen is printed as high as it says, whatever was printed before it, and no line is wider than the page.
    @Test func everyStaffSize() throws {
        let sizes = Array(stride(from: PrintedScore.sizes.lowerBound, through: PrintedScore.sizes.upperBound, by: 0.5)), width = PrintedScore.Paper.a4.page.width - 2 * PrintedScore.side
        #expect(sizes.count == 11)
        for size in sizes + sizes.reversed() {
            let own = try printed(.a4, size, times: 12), staves = Set(own.lines.flatMap { line in line.rows.map { (Double(($0.upperBound - $0.lowerBound) * line.scale) * 10).rounded() / 10 } })
            #expect(staves == [size] && own.missing.isEmpty)
            #expect(own.lines.allSatisfy { $0.staves[1] > $0.staves[0] && $0.bars.last!.upperBound * $0.scale < 1.01 * width && $0.bars.last!.upperBound * $0.scale > 0.95 * width }, "\(size) mm: \(own.lines.map { $0.bars.last!.upperBound * $0.scale }) of \(width)")
        }
    }

    /// A finger that is written to a note stands in print, at that note.
    @Test func fingeringInPrint() throws {
        func count(_ score: PrintedScore) -> Int { score.lines.reduce(0) { $0 + $1.groups.count { $0.kind == "fing" } } }
        let plain = try printed(), line = try #require(plain.pages[0].first), box = try #require(plain.lines[line.line].marks.first { plain.lines[line.line].groups[$0.group].kind == "notehead" }?.box), scale = plain.lines[line.line].scale
        let at = CGPoint(x: PrintedScore.side + box.midX * scale, y: line.y + box.midY * scale), note = try #require(plain.note(at: at, on: 0))
        #expect(note.place.hasPrefix("0:0:"), "\(note.place)")
        #expect(plain.note(at: CGPoint(x: 5, y: 5), on: 0) == nil)
        #expect(count(plain) == 0)
        #expect(try count(printed(fingers: [note.place: "4"])) == 1)
    }

    /// The numbers of the bars in print: of each line but the first, of every bar, none.
    @Test func numbersInPrint() throws {
        func numbers(_ kind: BarNumbers) throws -> [Int] { try printed(numbers: kind).lines.flatMap { $0.groups.filter { $0.kind == "mNum" && !$0.words.isEmpty } }.compactMap { Int($0.words) } }
        let lines = try printed().lines, begins = lines.dropLast().reduce(into: [1]) { $0.append($0.last! + $1.bars.count) }
        #expect(lines.count > 2)
        #expect(try numbers(.lines) == Array(begins.dropFirst()))
        #expect(try numbers(.bars).count > 75)
        #expect(try numbers(.none).isEmpty)
    }

    /// The second time through nobody is at the piano: the share stays that of what was played, also once the next ones are over.
    @Test func whatWasLeftAloneCountsNothing() throws {
        let own = Sitting(.passages, with: Settings(), .init(id: Scores.piece(Scores.twoBars).id, bars: 0..<2, tempo: 60, repeats: true)), reader = own.reader
        own.hand.change = { number, _, _, hit in number == 1 ? [] : [hit] }
        try own.until { $0.reader.answered > 3 }
        #expect(!reader.passages[1].isPlayed && reader.passages[0].isPlayed && reader.passages[2].isPlayed)
        #expect(reader.accuracy == 1)
        reader.stop()
    }
}
