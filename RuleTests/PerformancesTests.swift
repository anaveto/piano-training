import Foundation
import Testing

/// Great pianists beside one's own playing: whose recordings stand at a piece, what a chosen video becomes, and which places differ. All music and all names are made up.
@MainActor struct PerformancesTests {
    init() { begin() }

    /// Twelve bars, each on other notes than its neighbours.
    private static let bars = ["C5:4 D5:4 E5:4 G5:4", "A5:4 G5:4 F5:4 D5:4", "E5:4 C5:4 G4:4 E5:4", "D5:4 F5:4 A5:4 B5:4", "C6:4 A5:4 E5:4 F5:4", "G5:4 E5:4 D5:4 B4:4"]
    private static let low = ["C3:2 G3:2", "F3:2 B3:2", "C3:2 E3:2", "D3:2 G3:2", "A3:2 F3:2", "G3:2 G2:2"]
    private let work: Work = {
        let own = Work(id: "repertoire-7", sheet: sheet([(0, (bars + bars.reversed()).joined(separator: " | ")), (1, (low + low.reversed()).joined(separator: " | "))], title: "Little tune"), source: .hand)
        return own
    }()

    /// A playing of the whole piece, a quarter note in half a second. `louder`: bars that are struck harder; `without`: bars of which most notes are missing.
    private func strokes(_ louder: Range<Int> = 0..<0, without: Range<Int> = 0..<0, from: Double = 0) -> [Stroke] {
        Ground(work.sheet).notes.compactMap { note in
            let bar = Int(note.on / 4)
            if without.contains(bar), Int(note.on) % 4 != 0 { return nil }
            return Stroke(key: note.key, on: from + note.on / 2, off: from + note.off / 2 - 0.05, velocity: louder.contains(bar) ? 95 : 60)
        }
    }

    private struct One { var id: String, piece = "7", player: String, video: String? = nil, style: String? = nil, ground: String? = nil, strokes: [Stroke] }
    /// A file as tools/performances makes it, its notes in a second one.
    private func store(_ all: [One], tunes: [String: [String]] = [:]) throws -> Performances {
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let file = scratch.appending(path: "Made.data")
        var notes = Data(), rows: [[String: Any]] = []
        for one in all {
            var columns: [[UInt16]] = [[], []], before = 0
            for stroke in one.strokes { let on = Int((stroke.on * 1000).rounded()); columns[0].append(UInt16(on - before)); before = on; columns[1].append(UInt16(((stroke.off - stroke.on) * 250).rounded())) }
            let plain = columns.reduce(Data()) { out, column in column.reduce(out) { $0 + withUnsafeBytes(of: $1.littleEndian) { Data($0) } } } + Data(one.strokes.map { UInt8($0.key) }) + Data(one.strokes.map { UInt8($0.velocity) })
            let packed = try (plain as NSData).compressed(using: .lzma) as Data
            var row: [String: Any] = ["piece": one.piece, "id": one.id, "player": one.player, "seconds": one.strokes.last?.off ?? 0, "part": 2, "offset": notes.count, "length": packed.count, "start": 10]
            for (name, value) in [("video", one.video), ("style", one.style), ("ground", one.ground)] { if let value { row[name] = value } }
            rows.append(row); notes += packed
        }
        let head = try JSONSerialization.data(withJSONObject: ["performances": rows, "order": ["7", "9"], "levels": ["7": 2.5], "tunes": tunes] as [String: Any])
        try (Data("PRF1".utf8) + withUnsafeBytes(of: UInt32(head.count).littleEndian) { Data($0) } + head).write(to: file)
        try notes.write(to: scratch.appending(path: "Made-2.data"))
        return Performances(file)
    }
    private var recordings: Recordings { Recordings(scratch.appending(path: "recordings-" + UUID().uuidString)) }
    private var folder: URL { scratch.appending(path: "takes-" + UUID().uuidString) }
    private func three() throws -> Performances {
        try store([One(id: "a", player: "Ada", video: "aaaaaaaaaaa", strokes: strokes()), One(id: "b", player: "Ben", video: "bbbbbbbbbbb", strokes: strokes(2..<4)), One(id: "c", player: "Cleo", strokes: strokes())])
    }

    // MARK: Whose recordings are there

    @Test func theFileGivesItsNotesBack() throws {
        let store = try three(), all = try #require(store.all["7"]), own = strokes(2..<4), read = try store.strokes(all[1])
        #expect(all.map(\.player) == ["Ada", "Ben", "Cleo"] && store.next(after: "7") == "9" && store.next(after: "9") == nil)
        #expect(read.map(\.key) == own.map(\.key) && read.map(\.velocity) == own.map(\.velocity))
        #expect(zip(read, own).allSatisfy { abs($0.on - $1.on) < 0.002 && abs($0.off - $1.off) < 0.005 })
    }

    /// Chosen videos stand first, in the order in which they were chosen. One that the file has too has its notes at once and does not stand there twice.
    @Test func chosenVideosComeFirst() throws {
        let mine = recordings, page = SideBySide(work, try three(), mine, folder: folder)
        #expect(page.performances.map(\.id) == ["a", "b", "c"] && page.second == .pianist("a"))
        try mine.choose("xxxxxxxxxxx", player: "Dora", title: "Recital", place: page.place, hasScore: true, start: 751)
        let ben = try mine.choose("bbbbbbbbbbb", player: "A channel", title: "Little tune", place: page.place, hasScore: true, start: 0)
        try mine.choose("yyyyyyyyyyy", player: "Emil", title: "Another", place: "8", hasScore: true, start: 0)
        page.reload(mine.all[0].id)
        #expect(page.performances.map(\.player) == ["Dora", "Ben", "Ada", "Cleo"] && page.performances.map(\.hasNotes) == [false, true, true, true])
        #expect(page.second == .pianist(mine.all[0].id) && page.knows("bbbbbbbbbbb") && !page.knows("xxxxxxxxxxx"))
        #expect(page.performance(of: ben)?.id == "b" && page.entry(page.performances[1])?.id == ben.id && page.entry(page.performances[2]) == nil)
        // Taken out again: the file's own stays, whoever was compared with gives way.
        mine.delete(mine.all[0].id); mine.delete(ben.id)
        page.reload()
        #expect(page.performances.map(\.id) == ["a", "b", "c"] && page.second == .pianist("a"))
    }

    /// A piece of which the app has nothing.
    @Test func nobodyIsThere() async throws {
        let mine = recordings, page = SideBySide(work, Performances(nil), mine, folder: folder)
        #expect(page.performances.isEmpty && page.second == nil && page.following == nil)
        await page.load()
        let one = try mine.choose("xxxxxxxxxxx", player: "Dora", title: "Recital", place: page.place, hasScore: true, start: 0)
        page.reload(one.id)
        #expect(page.second == .pianist(one.id) && page.step == .playFirst)
    }

    /// Without notes a video is only watched. Written down while it played, its notes stand in the same entry, from the second of the video at which they begin.
    @Test func notesOfAChosenVideo() async throws {
        let place = scratch.appending(path: "recordings-" + UUID().uuidString), mine = Recordings(place), page = SideBySide(work, Performances(nil), mine, folder: folder)
        let one = try mine.choose("xxxxxxxxxxx", player: "Dora", title: "Recital", place: page.place, hasScore: true, start: 700)
        mine.change(one.id, player: "Dora Doe", start: 740)
        #expect(mine.all[0].player == "Dora Doe" && mine.all[0].start == 740)
        page.reload(one.id)
        play(page, strokes())
        await page.load()
        #expect(page.takes.count == 1 && page.differences.isEmpty && page.step == .hear("Dora Doe"))
        try mine.write(strokes(4..<6, from: 751.5), into: one.id)
        mine.change(one.id, start: 3)
        page.reload(one.id)
        await page.load()
        #expect(mine.all[0].start == 751.5 && mine.all[0].hasNotes, "the notes tell where it begins")
        #expect(page.differences.first?.side == .loudness && page.differences.first?.bars == 4..<6 && page.differences.first!.amount < 0)
        // At the next start of the app all of it is there.
        let again = Recordings(place)
        #expect(again.all == mine.all && again.of("7").count == 1)
        #expect(try again.strokes(one.id).count == strokes().count)
    }

    /// The list of a version that knew no chosen videos.
    @Test func olderListIsRead() throws {
        let place = scratch.appending(path: "older"); try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        try Data(#"[{"id":"own-1","player":"My teacher","piece":"7","title":"Little tune","date":0,"seconds":24},{"id":"own-2","player":"Someone","title":"A solo","date":0,"seconds":40,"video":"xxxxxxxxxxx","start":3}]"#.utf8).write(to: place.appending(path: "list.json"))
        let mine = Recordings(place)
        #expect(mine.all.map(\.place) == ["7", "own/A solo"] && mine.all.allSatisfy(\.hasNotes))
        #expect(mine.all[1].performance.style == "own" && mine.all[1].performance.piece == "A solo" && mine.all[0].performance.style == nil)
    }

    /// A tune without a score: a video without notes stands beside the first recording that has them; with notes it is a ground of its own.
    @Test func videosOfATune() async throws {
        let store = try store([One(id: "s", piece: "Blue song", player: "Sam", style: "jazz", strokes: strokes()), One(id: "t", piece: "Blue song", player: "Tess", style: "jazz", strokes: strokes(0..<2)), One(id: "u", piece: "Red song", player: "Uma", style: "jazz", strokes: strokes())], tunes: ["jazz": ["Blue song", "Red song"]])
        let mine = recordings, one = try mine.choose("xxxxxxxxxxx", player: "Dora", title: "Blue song live", place: "jazz/Blue song", hasScore: false, start: 5)
        let page = try #require(SideBySide(one.performance, store, mine, folder: folder))
        #expect(page.id == "solo-s" && page.second == .pianist(one.id) && page.tune.map(\.player) == ["Dora", "Sam", "Tess"] && page.performances.map(\.player) == ["Sam", "Dora"])
        #expect(page.nextTune()?.player == "Uma")
        try mine.write(strokes(from: 5), into: one.id)
        let own = try #require(SideBySide(mine.all[0].performance, store, mine, folder: folder))
        #expect(own.id == "solo-" + one.id && own.title == "Blue song" && own.tune.count == 3 && own.performances.count == 1)
    }

    @Test(arguments: [("https://m.youtube.com/watch?v=AbC_dEf-123&pp=ygUF", "AbC_dEf-123"), ("https://www.youtube.com/watch?list=PL1&v=AbC_dEf-123", "AbC_dEf-123"), ("https://youtu.be/AbC_dEf-123?t=75", "AbC_dEf-123"), ("https://m.youtube.com/shorts/AbC_dEf-123", "AbC_dEf-123"),
                      ("https://www.youtube.com/live/AbC_dEf-123", "AbC_dEf-123"), ("https://m.youtube.com/results?search_query=watch", nil), ("https://m.youtube.com/@AbC_dEf-123", nil), ("https://m.youtube.com/watch?v=AbC_dEf-1234", nil)])
    func videoOfAnAddress(_ address: String, _ id: String?) { #expect(Recordings.video(at: address) == id) }

    // MARK: What differs

    private func play(_ page: SideBySide, _ all: [Stroke], on room: Room = .whole) {
        let begin = Clock.now
        let events = all.flatMap { [(time: begin + $0.on, down: true, stroke: $0), (time: begin + $0.off, down: false, stroke: $0)] }.sorted { ($0.time, $0.down ? 1 : 0) < ($1.time, $1.down ? 1 : 0) }
        for one in events { page.key(one.stroke.key, one.down, one.time, one.stroke.velocity) }
        let end = events.last?.time ?? begin
        page.look(at: end + SideBySide.rest - 0.1, on: room)
        #expect(page.count == all.count, "the playing goes on until three seconds are quiet")
        page.look(at: end + SideBySide.rest + 0.1, on: room)
        #expect(page.count == 0)
    }

    /// A passage is found in the piece, and only what the other one does otherwise is named: the user is softer in bars 3 and 4.
    @Test func ownPlayingIsLaidBesideThePianist() async throws {
        let place = folder, page = SideBySide(work, try three(), recordings, folder: place)
        page.second = .pianist("b")
        await page.load()
        play(page, Array(strokes().filter { $0.on < 16 }))
        #expect(!page.isLost && page.bars == 0..<8 && page.silent == 0)
        #expect(page.differences.map(\.bars) == [2..<4] && page.differences.first?.side == .loudness && page.differences.first!.amount < 0)
        page.second = .pianist("a")
        await page.load()
        #expect(page.differences.isEmpty)
        // Kept for the next time.
        #expect(SideBySide(work, try three(), recordings, folder: place).own.count == 1)
    }

    /// The right hand of a piece whose left hand has twice as many notes: laid beside the pianist's right hand, and no bar is silent because the left one is missing. So it is kept, too.
    @Test func oneHandAloneIsCompared() async throws {
        let eighths = Array(repeating: "C3:8 G3:8 E3:8 G3:8 C3:8 G3:8 E3:8 G3:8", count: 12).joined(separator: " | ")
        let work = Work(id: "repertoire-7", sheet: sheet([(0, (Self.bars + Self.bars.reversed()).joined(separator: " | ")), (1, eighths)], title: "Little tune"), source: .hand)
        let all = Ground(work.sheet).notes.map { Stroke(key: $0.key, on: $0.on / 2, off: $0.off / 2 - 0.05, velocity: 8..<16 ~= $0.on ? 95 : 60) }
        let place = folder, store = try store([One(id: "b", player: "Ben", strokes: all)])
        let page = SideBySide(work, store, recordings, folder: place)
        await page.load()
        play(page, all.filter { $0.key >= 67 && $0.on < 16 }.map { Stroke(key: $0.key, on: $0.on, off: $0.off, velocity: 60) })
        for page in [page, SideBySide(work, store, recordings, folder: place)] {
            await page.load()
            #expect(!page.isLost && page.bars == 0..<8 && page.silent == 0)
            #expect(page.differences.first?.bars == 2..<4 && page.differences.first?.side == .loudness && page.differences.first!.amount < 0, "\(page.differences)")
        }
    }

    /// The buttons of a small keyboard move its keys: a tune an octave lower is the same passage. On 88 keys it is other music.
    @Test(arguments: [(25, true), (61, true), (88, false)]) func anotherOctave(_ keys: Int, isFound: Bool) throws {
        let page = SideBySide(work, try three(), recordings, folder: folder), written = strokes().filter { $0.key >= 67 && $0.on < 16 }
        play(page, written.map { Stroke(key: $0.key - 12, on: $0.on, off: $0.off, velocity: 60) }, on: Room(keys: keys))
        #expect(page.isLost != isFound && page.own.count == (isFound ? 1 : 0))
        if isFound { #expect(page.takes[.own(page.own[0])]?.strokes.map(\.key) == written.map(\.key)) }
    }

    @Test func otherNotesAreNotFound() throws {
        let page = SideBySide(work, try three(), recordings, folder: folder)
        play(page, (0..<30).map { Stroke(key: 61 + 5 * ($0 % 3), on: Double($0) / 4, off: Double($0) / 4 + 0.2, velocity: 70) })
        #expect(page.isLost && page.own.isEmpty)
    }

    /// Bars of which most notes are missing are counted and say nothing.
    @Test func barsThatWereNotHeard() async throws {
        let page = SideBySide(work, try store([One(id: "a", player: "Ada", strokes: strokes(5..<7, without: 5..<7))]), recordings, folder: folder)
        await page.load()
        play(page, strokes())
        #expect(page.silent == 2 && page.differences.allSatisfy { !$0.bars.overlaps(5..<7) }, "\(page.silent), \(page.differences)")
    }

    // MARK: Notes that the app writes down

    /// Out of a whole concert only the piece is kept.
    @Test func pieceInAConcert() throws {
        let other = (0..<200).map { Stroke(key: 40 + 7 * $0 % 31, on: Double($0) / 3, off: Double($0) / 3 + 0.3, velocity: 70) }, after = other.map { Stroke(key: $0.key, on: $0.on + 110, off: $0.off + 110, velocity: 70) }
        let concert = other + strokes(from: 75) + after, laid = try #require(Laid(concert, on: Ground(work.sheet).notes))
        #expect(laid.cut(concert) == strokes(from: 75) && laid.share == 1)
    }

    /// The video waits for the internet, and an advertisement comes first: only what sounded while it ran is kept, in its own seconds.
    @Test func secondsOfTheVideo() {
        var reel = Reel()
        for step in 0..<40 { reel.mark(5 + Double(step) / 4, 100 + Double(step) / 4) }
        for step in 0..<20 { reel.mark(15 + Double(step) / 4, 110) }
        for step in 0..<40 { reel.mark(20 + Double(step) / 4, 110 + Double(step) / 4) }
        let heard = [2.0, 6, 14, 17, 21, 29].map { Stroke(key: 60, on: $0, off: $0 + 0.1, velocity: 70) }
        #expect(reel.laid(heard).map(\.on) == [101, 109, 111, 119])
    }
}
