import SwiftUI
import Testing

/// How notes and chords are spelled, which rows of notes are asked, and the staves of Notation.swift: every sign has its place on them.
struct StaffTests {
    init() { Chance.begin() }

    private func keys(_ row: [Int]) -> [[Written]] { row.map { [Written(key: $0)] } }
    private func room(_ notes: [Int], _ count: Int) -> StaffLayout.Room {
        let steps = notes.map { Written(key: $0).step }
        return .init(steps: steps.min()!...steps.max()!, count: count)
    }
    private func sheet(_ layout: StaffLayout) -> CGRect { CGRect(x: -0.01, y: -0.01, width: layout.width + 0.02, height: layout.height + 0.02) }
    private func holdsAll(_ layout: StaffLayout) -> Bool { sheet(layout).contains(layout.glyphs.boundingRect) && sheet(layout).contains(layout.lines.boundingRect) }

    /// Each chord has the letters of its intervals, and so has every inversion and doubling of it.
    @Test func chordsAreSpelled() {
        let spelled = ["Cm7": "C E♭ G B♭", "E♭m9": "E♭ G♭ B♭ D♭ F", "C♯m7♭5": "C♯ E G B", "F♯m": "F♯ A C♯", "B♭7": "B♭ D F A♭",
                       "Baug": "B D♯ F𝄪", "Bdim7": "B D F A♭", "A♭maj7": "A♭ C E♭ G", "Dsus2": "D E A", "Gsus4": "G C D", "Am6": "A C E F♯"]
        func name(_ note: Written) -> String { "CDEFGAB".map(String.init)[note.step % 7] + ["𝄫", "♭", "", "♯", "𝄪"][note.alter + 2] }
        #expect((21...108).allSatisfy { Written(key: $0).key == $0 } && Written(key: 60) == Written(step: 28, alter: 0))
        var found = 0
        for chord in (0..<12).flatMap({ root in ChordType.allCases.map { Chord(root: root, type: $0) } }) {
            let notes = chord.notes, low = notes[0].key
            #expect(notes.map { $0.key - low } == chord.type.intervals.map(\.semitones) && low % 12 == chord.root && notes.allSatisfy { abs($0.alter) <= 2 }, "\(chord.symbol)")
            if let right = spelled[chord.symbol] { found += 1; #expect(notes.map(name).joined(separator: " ") == right) }
            let doubled = Set(notes.map { $0.key - 12 } + [low + 24])
            #expect(chord.written(doubled).map(\.key) == doubled.sorted(), "\(chord.symbol)")
        }
        #expect(found == spelled.count)
    }

    /// A row has as many notes as are set and is never the one before. In a row a note may follow itself, as in a tune; between two rows it does not.
    @Test(arguments: [([60, 62, 64, 65, 67, 69, 71], 1), (Array(60...71), 3), ([60, 64], 1), ([60, 64, 67], 2), ([60], 1), ([60], 3), ([60, 64], 2), ([60, 64], 5)])
    func rowsThatAreAsked(_ notes: [Int], _ count: Int) {
        var before: [Int] = [], bad: [[Int]] = []
        for _ in 0..<3000 {
            let row = nextQuestion(from: notes, count: count, after: before)
            let isNew = notes.count == 1 || row != before, moves = notes.count < 3 && count > 1 || notes.count == 1 || row.first != before.last && (count < 3 || Set(row).count > 1)
            if row.count != count || !isNew || !moves { bad.append(row) }
            before = row
        }
        #expect(bad.isEmpty, "\(bad.prefix(3))")
    }

    /// The staves stand still, whatever is asked, and every note has its place inside.
    @Test(arguments: [(60...71, 1), (60...71, 3), (48...72, 2), (21...108, 4), (36...50, 1), (40...80, 11), (61...61, 1)]) func stavesStandStill(_ range: ClosedRange<Int>, _ count: Int) {
        func parts(_ path: Path) -> Set<String> { Set(path.description.components(separatedBy: " h").map { $0.trimmingCharacters(in: .whitespaces) }) }
        let notes = Array(range), empty = StaffLayout(moments: [], room: room(notes, count)), lines = parts(empty.lines), clefs = parts(empty.glyphs)
        var row: [Int] = []
        for _ in 0..<100 {
            row = nextQuestion(from: notes, count: count, after: row)
            let full = StaffLayout(moments: keys(row), room: room(notes, count))
            #expect(full.width == empty.width && full.height == empty.height && holdsAll(full), "\(row)")
            #expect(parts(full.lines).isSuperset(of: lines) && parts(full.glyphs).isSuperset(of: clefs), "\(row)")
        }
    }

    /// What the staves were not made for still stands on them whole, on an iPad upright and across, in one row where there is room.
    @Test func whatTheStavesWereNotMadeFor() {
        func chord(_ keys: [Int]) -> [Written] { keys.map(Written.init) }
        var all: [([[Written]], StaffLayout.Room?)] = [
            (keys([48]), room(Array(60...78), 1)), (keys([60, 67, 60, 67, 60, 67, 64, 67]), room(Array(60...78), 3)), (keys([61, 62, 64, 65, 67, 68, 70, 71, 73]), .init(steps: 28...38, count: 9)),
            (keys(Array(60...73)), nil), (keys([84, 103, 105, 107, 86]), nil), (keys([21, 24, 60, 23]), nil), (keys([22, 108, 60, 30, 100]), room(Array(60...71), 1)), (keys([105, 96, 108]), nil),
            ([chord([36, 48, 64, 103]), chord([21, 33, 72, 76]), chord([84, 88, 103])], nil)]
        for _ in 0..<400 {
            all.append((keys((0..<Int.random(in: 1...14)).map { _ in Int.random(in: 21...108) }), Bool.random() ? nil : room([Int.random(in: 40...60), Int.random(in: 60...80)], Int.random(in: 1...9))))
        }
        for (moments, room) in all {
            for area in [CGSize(width: 1100, height: 420), CGSize(width: 760, height: 640)] {
                let full = StaffLayout.fitting(moments, room, 0, nil, in: area), what = "\(moments.map { $0.map(\.key) }) in \(area.width)"
                #expect(holdsAll(full) && full.glyphs.boundingRect.maxX <= full.lines.boundingRect.maxX, "\(what)")
                #expect(full.scale(in: area) >= 8, "\(what): \(full.scale(in: area)) points a space")
                if area.width > 1000 { #expect(full.width == StaffLayout(moments: moments, room: room).width, "\(what): broken into rows") }
            }
        }
    }

    /// The signs of a key stand where print has them, counted from the lowest line: F C G D A E B, and the flats the other way round.
    @Test(arguments: [
        (Clef.treble, [8, 5, 9, 6, 3, 7, 4], [4, 7, 3, 6, 2, 5, 1]),
        (.bass, [6, 3, 7, 4, 1, 5, 2], [2, 5, 1, 4, 0, 3, -1]),
        (.alto, [7, 4, 8, 5, 2, 6, 3], [3, 6, 2, 5, 1, 4, 0]),
        (.tenor, [2, 6, 3, 7, 4, 8, 5], [5, 8, 4, 7, 3, 6, 2]),
        (.soprano, [3, 7, 4, 8, 5, 9, 6], [6, 2, 5, 1, 4, 0, 3])
    ] as [(Clef, [Int], [Int])]) func theSignsOfAKeyHaveTheirPlaces(_ clef: Clef, _ sharps: [Int], _ flats: [Int]) {
        #expect(clef.signs(7) == sharps && clef.signs(-7) == flats)
        #expect(clef.signs(1) == [sharps[0]] && clef.signs(-1) == [flats[0]] && clef.signs(3) == Array(sharps[..<3]) && clef.signs(-3) == Array(flats[..<3]))
        #expect(clef.signs(0).isEmpty)
    }

    /// Settings of the first version: what they hold stays, the rest is as it is by itself.
    @Test func settingsOfTheFirstVersion() throws {
        let kept = try Settings(saved: Data(#"{"duration":0.2,"low":60,"high":71,"keys":[0,2,4,5,7,9,11],"count":1}"#.utf8))
        #expect(kept.duration == 0.2 && kept.spacing == Settings().spacing && kept.keys == [0, 2, 4, 5, 7, 9, 11] && kept.rowBars == Settings().rowBars && kept.chords.count == ChordType.allCases.count)
        #expect(try Settings(saved: JSONEncoder().encode(kept)) == kept)
    }
}
