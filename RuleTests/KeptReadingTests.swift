import CoreGraphics
import Foundation
import Testing

/// What a later version of the app makes of a piece that it read from a picture before: what the user changed stays, the rest is read better. All pages are made up.
@MainActor struct KeptReadingTests {
    init() { begin() }

    // MARK: Pages

    /// A page of so many bars, four in a line, each note with its place in the picture. No bar is like another one.
    private func page(_ count: Int, _ changes: [Int: (String, String)] = [:]) -> Sheet {
        func name(_ step: Int) -> String { "\(["C", "D", "E", "F", "G", "A", "B"][step % 7])\(step / 7)" }
        let bars = (0..<count).map { bar in changes[bar] ?? ((0..<4).map { "\(name(28 + (bar / 7 + $0 * (bar % 7)) % 12)):4" }.joined(separator: " "), "\(name(18 + bar % 5)):2 \(name(16 + bar % 3)):2") }
        var out = sheet([(0, bars.map(\.0).joined(separator: " | ")), (1, bars.map(\.1).joined(separator: " | "))], title: "Read from a photo")
        for bar in out.bars.indices { for voice in out.bars[bar].voices.indices { for event in out.bars[bar].voices[voice].events.indices {
            out.bars[bar].voices[voice].events[event].spot = CGPoint(x: 100 + 400 * (bar % 4) + 80 * event, y: 100 + 300 * (bar / 4) + 100 * out.bars[bar].voices[voice].staff + 5 * ((3 * bar + event * event) % 7))
        } } }
        return out
    }
    private func kept(_ page: Sheet) -> ScanKept {
        var own = ScanKept(pages: [.init(text: "as the reader wrote it", height: 2600)])
        (own.bars, own.again, own.number) = (page.alike, page.alike, 0)
        return own
    }
    /// The note with this number in the right hand becomes one that no page has.
    private func change(_ sheet: inout Sheet, _ bar: Int, note: Int = 0, to key: String, staff: Int = 0) {
        let voice = sheet.bars[bar].voices.firstIndex { $0.staff == staff }!
        sheet.bars[bar].voices[voice].events[note].pitches = [pitch(key)]
    }
    private func made(_ kept: ScanKept) -> [Int] { (kept.changes ?? []).filter(\.isMade).map(\.bar) }
    private func offered(_ kept: ScanKept) -> [Int] { (kept.changes ?? []).filter { !$0.isMade }.map(\.bar) }
    private func turned(_ sheet: Sheet, _ changes: [ScanKept.Change], _ isOn: (ScanFixes.Item) -> Bool) -> Sheet {
        var out = sheet, fixes = ScanFixes(changes, in: sheet)
        for index in fixes.items.indices.reversed() where fixes.items[index].isMade != isOn(fixes.items[index]) { fixes.toggle(index, in: &out) }
        return out
    }

    // MARK: Whose bar it is

    struct Case: CustomTestStringConvertible {
        let bars: Int, users: Set<Int>, newer: Set<Int>
        var testDescription: String { "\(bars) bars, \(users.count) by the user, \(newer.count) read otherwise, \(users.intersection(newer).count) both" }
    }
    /// From one bar up to a book of 400: one bar of the user, all, none.
    @Test(arguments: [Case(bars: 1, users: [], newer: [0]), Case(bars: 1, users: [0], newer: [0]), Case(bars: 1, users: [0], newer: []), Case(bars: 12, users: [], newer: []), Case(bars: 12, users: [], newer: Set(0..<12)),
                      Case(bars: 12, users: Set(0..<12), newer: Set(0..<12)), Case(bars: 12, users: [3], newer: [2, 3, 4]), Case(bars: 45, users: [0, 3, 4, 5, 7, 10], newer: [1, 4, 40, 44]), Case(bars: 400, users: [7, 150, 399], newer: Set(140..<160).union([399]))])
    func barsOfTheUserStayAndOthersAreReadBetter(_ own: Case) throws {
        let first = page(own.bars)
        var mine = first, newer = first, kept = kept(first)
        for bar in own.users { change(&mine, bar, note: 1, to: "C8") }
        for bar in own.newer { change(&newer, bar, note: 2, to: "D8") }
        let out = kept.take(newer, into: mine)
        for bar in 0..<own.bars { #expect(out.bars[bar] == (own.users.contains(bar) ? mine : newer).bars[bar], "bar \(bar + 1)") }
        #expect(made(kept) == own.newer.subtracting(own.users).sorted() && offered(kept) == own.newer.intersection(own.users).sorted())
        #expect(kept.number == ScanKept.now && kept.bars == newer.alike)
        // Taken back it is as it was; with all that is offered both have their notes in it.
        let changes = kept.changes ?? []
        #expect(turned(out, changes) { _ in false } == mine)
        let all = turned(out, changes) { _ in true }
        for bar in own.users.intersection(own.newer) { #expect(all.bars[bar].voices[0].events[1].pitches == [pitch("C8")] && all.bars[bar].voices[0].events[2].pitches == [pitch("D8")], "bar \(bar + 1)") }
        // The same version a second time finds nothing.
        var again = kept
        #expect(again.take(newer, into: out) == out && again.changes == kept.changes)
    }

    /// Bars that the user added, took out, moved or copied: the others have other numbers now and are found all the same.
    @Test(arguments: ["added", "taken out", "moved", "copied", "added at the front", "another title page"])
    func barsAreFoundByTheirPlaceInThePicture(_ what: String) throws {
        let first = page(12)
        var mine = first, newer = first, kept = kept(first), place = Array(0..<12).map(Optional.init)
        change(&newer, 2, to: "D8"); change(&newer, 9, to: "E8")
        switch what {
        case "added": mine.insertBar(after: 4); mine.bars[5] = sheet([(0, "C8:1")]).bars[0]; place = place.map { $0! > 4 ? $0! + 1 : $0 }
        case "added at the front": mine.bars.insert(sheet([(0, "C8:1")]).bars[0], at: 0); place = place.map { $0! + 1 }
        case "taken out": mine.bars.remove(at: 2); place = place.map { $0! == 2 ? nil : $0! > 2 ? $0! - 1 : $0 }
        case "moved": let bar = mine.bars.remove(at: 2); mine.bars.append(bar); place = place.map { $0! == 2 ? 11 : $0! > 2 ? $0! - 1 : $0 }
        case "copied": mine.bars.append(mine.bars[2])
        default: mine.title = "My own title"
        }
        let own = mine, out = kept.take(newer, into: mine)
        #expect(out.bars.count == own.bars.count && out.title == own.title)
        for (bar, now) in place.enumerated() { if let now { #expect(out.bars[now].voices == newer.bars[bar].voices, "\(what): bar \(bar + 1) is now \(now + 1)") } }
        for bar in own.bars.indices where !place.contains(bar) { #expect(out.bars[bar] == own.bars[bar], "\(what): bar \(bar + 1) is the user's") }
        #expect(made(kept) == [2, 9].compactMap { place[$0] }.sorted() && offered(kept).isEmpty)
        #expect(turned(out, kept.changes ?? []) { _ in false } == own)
    }

    /// The other hand or another voice of a bar of the user: nothing is done by itself, and what is offered has the user's notes in it.
    @Test(arguments: ["left hand", "second voice", "sign", "finger"])
    func oneBarOfBoth(_ what: String) throws {
        let first = page(6)
        var mine = first, newer = first, kept = kept(first)
        change(&newer, 3, note: 3, to: "D8")
        switch what {
        case "left hand": change(&mine, 3, to: "C2", staff: 1)
        case "second voice": mine.bars[3].voices.insert(Sheet.Voice(staff: 0, events: events("C4:1")), at: 1); change(&newer, 3, to: "D1", staff: 1)
        case "sign": mine.bars[3].signs = [Sheet.Sign(name: "p", staff: 0, tick: 0)]
        default: mine.bars[3].voices[0].events[0].pitches[0].finger = "2-1"
        }
        let own = mine, out = kept.take(newer, into: mine)
        #expect(out == own && made(kept).isEmpty && offered(kept) == [3])
        let both = turned(out, kept.changes ?? []) { _ in true }.bars[3]
        switch what {
        case "left hand": #expect(both.voices == [newer.bars[3].voices[0], own.bars[3].voices[1]])
        // Where the hand has other voices now, all of it is the user's.
        case "second voice": #expect(both.voices == [own.bars[3].voices[0], own.bars[3].voices[1], newer.bars[3].voices[1]])
        case "sign": #expect(both.voices == newer.bars[3].voices && both.signs == own.bars[3].signs)
        default: #expect(both.voices[0].events[0] == own.bars[3].voices[0].events[0] && both.voices[0].events[3] == newer.bars[3].voices[0].events[3])
        }
    }

    /// The same note, or a hand in which the user has other notes by now: the reading is offered in place of the user's, and what else the user changed in the bar stays with it.
    @Test(arguments: [false, true]) func theSameNotes(_ hasMore: Bool) throws {
        let first = page(6)
        var mine = first, newer = first, kept = kept(first)
        change(&mine, 3, note: 2, to: "C8"); change(&mine, 3, to: "C2", staff: 1); change(&newer, 3, note: 2, to: "D8")
        if hasMore { mine.bars[3].voices[0].events.replaceSubrange(3...3, with: events("C5:8 D5:8")) }
        let own = mine, out = kept.take(newer, into: mine)
        #expect(out == own && made(kept).isEmpty && offered(kept) == [3])
        #expect(turned(out, kept.changes ?? []) { _ in true }.bars[3].voices == [newer.bars[3].voices[0], own.bars[3].voices[1]])
        // Another note of the user in the same hand is no news.
        var same = self.kept(first), both = newer
        change(&both, 3, to: "E8")
        #expect(same.take(newer, into: both) == both && same.changes == nil)
    }

    /// Taken back, a bar has its signs in the order in which they stood.
    @Test func signsStayInTheirOrder() throws {
        var first = page(6), newer = first
        first.bars[2].signs = [Sheet.Sign(name: "f", staff: 0, tick: 1440), Sheet.Sign(name: "words", staff: 0, tick: 0, text: "cresc.")]
        newer.bars[2].signs = first.bars[2].signs
        change(&newer, 2, to: "D8")
        var kept = kept(first)
        let out = kept.take(newer, into: first)
        #expect(made(kept) == [2] && turned(out, kept.changes ?? []) { _ in false } == first)
    }

    /// What the user has corrected already just as the app does now is no news.
    @Test func correctedByBoth() throws {
        let first = page(6)
        var mine = first, kept = kept(first)
        change(&mine, 3, to: "D8")
        #expect(kept.take(mine, into: mine) == mine && kept.changes == nil)
    }

    /// Slurs go from bar to bar: one that is read now comes, one of the user stays, and one that would end in a bar of the user is offered there.
    @Test func slurs() throws {
        func slur(_ sheet: inout Sheet, _ from: Int, _ to: Int) { sheet.set(slurs: sheet.slurs + [Sheet.Slur(from: .init(bar: from, voice: 0, event: 1), to: .init(bar: to, voice: 0, event: 2))]) }
        let first = page(12)
        var mine = first, newer = first, kept = kept(first)
        slur(&mine, 0, 1); change(&mine, 7, to: "C8")
        slur(&newer, 3, 4); slur(&newer, 6, 7); change(&newer, 10, to: "D8")
        let own = mine, out = kept.take(newer, into: mine)
        #expect(Set(out.arcs) == Set(own.arcs + newer.arcs.filter { $0.from.bar == 3 }), "\(out.arcs)")
        #expect(made(kept) == [3, 10] && offered(kept) == [7], "\(kept.changes ?? [])")
        #expect(Set(turned(out, kept.changes ?? []) { _ in true }.arcs) == Set(own.arcs + newer.arcs))
        let back = turned(out, kept.changes ?? []) { _ in false }
        #expect(back.arcs == own.arcs && back.unslurred == own.unslurred)
    }

    /// What it is not sure of, it only offers: a metre by which a bar of the user would not add up any more, a bar that does not add up itself, all where the switch is off, and all of a piece
    /// whose first reading nobody knows.
    @Test func onlyOffered() throws {
        let first = page(6)
        var mine = first, newer = first, metre = kept(first)
        change(&mine, 4, to: "C8")
        for bar in 0..<6 { newer.bars[bar].voices[0].events.removeLast(); newer.bars[bar].voices[1].events[1].length = .init(type: 4) }
        newer.bars[0].time = Sheet.Time(beats: 3, unit: 4)
        #expect(metre.take(newer, into: mine) == mine && offered(metre) == Array(0..<6) && made(metre).isEmpty)
        metre = kept(first)
        #expect(metre.take(newer, into: first).bars == newer.bars && made(metre) == Array(0..<6))

        (newer, metre) = (first, kept(first))
        newer.bars[2].voices[0].events.removeLast()
        #expect(metre.take(newer, into: mine) == mine && offered(metre) == [2])

        (newer, metre) = (first, kept(first))
        change(&newer, 2, to: "D8")
        #expect(metre.take(newer, into: mine, corrects: false) == mine && offered(metre) == [2])

        var unknown = kept(first)
        (unknown.bars, unknown.again) = (nil, nil)
        #expect(unknown.take(newer, into: mine) == mine && offered(unknown) == [2, 4] && made(unknown).isEmpty)
        #expect(turned(mine, unknown.changes ?? []) { $0.change.bars.lowerBound == 2 }.bars[2] == newer.bars[2])
        // Several bars that would go.
        (newer, metre) = (first, kept(first))
        newer.bars.removeSubrange(2...3)
        #expect(metre.take(newer, into: mine) == mine && made(metre).isEmpty && !offered(metre).isEmpty)
        // Another page altogether says nothing about it.
        var other = kept(first), far = page(6)
        for bar in far.bars.indices { for voice in far.bars[bar].voices.indices { for event in far.bars[bar].voices[voice].events.indices { far.bars[bar].voices[voice].events[event].spot!.y += 5000 } } }
        #expect(other.take(far, into: mine) == mine && other.changes == nil)
    }

    /// A bar line that was not seen before, or one that was none.
    @Test func otherNumberOfBars() throws {
        let first = page(8)
        var newer = first, kept = kept(first)
        let one = newer.bars[2], (left, right) = (one.voices.map { Sheet.Voice(staff: $0.staff, events: Array($0.events.prefix($0.events.count / 2))) }, one.voices.map { Sheet.Voice(staff: $0.staff, events: Array($0.events.suffix($0.events.count / 2))) })
        newer.bars.replaceSubrange(2..<3, with: [left, right].map { voices in var bar = one; (bar.voices, bar.ticks) = (voices, first.ticks(of: 2) / 2); return bar })
        change(&newer, 7, to: "D8")
        var mine = first
        change(&mine, 5, to: "C8")
        let own = mine, out = kept.take(newer, into: mine)
        #expect(out.bars.count == 9 && out.bars[6] == own.bars[5] && out.bars[7] == newer.bars[7] && made(kept) == [2, 7])
        #expect(turned(out, kept.changes ?? []) { _ in false } == own)
        // The other way round.
        var back = self.kept(newer)
        #expect(back.take(first, into: newer).bars.count == 8)
    }

    /// Two versions one after the other: what is open stays open, and taken back it is as the user left it.
    @Test func twoVersions() throws {
        let first = page(8)
        var mine = first, second = first, kept = kept(first)
        change(&mine, 1, to: "C8")
        change(&second, 1, note: 1, to: "D8"); change(&second, 3, to: "D8"); change(&second, 5, to: "D8")
        let own = mine, one = kept.take(second, into: mine)
        kept.number = 0; kept.again = second.alike
        var third = second
        change(&third, 3, to: "E8"); change(&third, 6, to: "E8")
        let two = kept.take(third, into: one)
        #expect(made(kept) == [3, 5, 6] && offered(kept) == [1])
        #expect([3, 5, 6].allSatisfy { two.bars[$0] == third.bars[$0] } && two.bars[1] == own.bars[1])
        #expect(turned(two, kept.changes ?? []) { _ in false } == own)
    }

    // MARK: With the pieces

    private func saved(_ page: Sheet, _ mine: Sheet) -> Work {
        let own = Work(id: Pieces.newID(), sheet: mine, source: .picture)
        Pieces.shared.save(own)
        Pieces.shared.keep(kept(page), of: own.id)
        return own
    }

    private func fingers(of id: String) throws -> [String: String] { try JSONDecoder().decode([String: String].self, from: #require(Pieces.shared.kept(id, "fingers"))) }

    /// Once for each version, and what the piece is in use for stays: its passage, what was played, its fingers.
    @Test func onceAndNothingOfThePieceIsLost() async throws {
        let first = page(12)
        var mine = first, newer = first
        mine.insertBar(after: 0)
        change(&newer, 2, to: "D8"); change(&newer, 9, to: "D8")
        let id = saved(first, mine).id, excerpt = try #require(Pieces.shared.add(2..<6, of: id))
        var work = try #require(Pieces.shared[id])
        work.plays = [3: [.init(share: 0.5)], 4: [.init(share: 1)]]
        Pieces.shared.save(work)
        let old = mine.bars[3].voices[0].events[0].pitches[0].key, now = pitch("D8").key
        Pieces.shared.keep(try JSONEncoder().encode(["3:0:\(old)": "4", "4:0:60": "1"]), "fingers", of: id)
        var reads = 0
        for _ in 0..<2 { await Pieces.shared.correctAgain(corrects: true, found: { _ in nil }, read: { _, _ in reads += 1; return newer }) }
        let own = try #require(Pieces.shared[id]), kept = try #require(await Pieces.shared.reading(id))
        #expect(reads == 1 && own.corrected == ScanKept.now && kept.number == ScanKept.now)
        #expect(made(kept) == [3, 10] && own.sheet.bars[3] == newer.bars[2] && own.sheet.names(kept.changes ?? []) == "bars 4 and 11")
        #expect(own.excerpts == [excerpt] && own.plays == work.plays && own.added == work.added)
        var fingers = try self.fingers(of: id)
        #expect(fingers == ["3:0:\(now)": "4", "4:0:60": "1"])
        // All taken back, or left: it is asked only once.
        await Pieces.shared.settle(id, takesBack: true)
        #expect(Pieces.shared[id]?.sheet == mine && Pieces.shared[id]?.plays == work.plays)
        fingers = try self.fingers(of: id)
        #expect(fingers["3:0:\(old)"] == "4")
        #expect(await Pieces.shared.reading(id)?.changes == nil)
        Pieces.shared.delete(id)
        #expect(Pieces.shared.kept(id, "read") == nil)
    }

    /// A piece without its picture stays as it is; others come all the same. One that is open in the editor comes when it is closed.
    @Test func whatCannotBeReadAgain() async throws {
        let first = page(4)
        var newer = first
        change(&newer, 2, to: "D8")
        let gone = saved(first, first).id, open = saved(first, first).id
        var hand = Work(id: Pieces.newID(), sheet: first, source: .hand)
        Pieces.shared.save(hand)
        Pieces.shared.edited = open
        let work = Task { await Pieces.shared.correctAgain(corrects: true, found: { _ in nil }) { piece, _ in if piece.id == gone { throw Sheet.Unfit("its picture is gone") }; return newer } }
        await go(20)
        #expect(Pieces.shared[open]?.sheet == first && Pieces.shared[gone]?.sheet == first && Pieces.shared[gone]?.corrected == nil)
        Pieces.shared.edited = nil
        await go(10) { Pieces.shared[open]?.corrected != nil }
        await work.value
        #expect(Pieces.shared[open]?.sheet.bars[2] == newer.bars[2] && Pieces.shared[gone]?.sheet == first)
        hand = try #require(Pieces.shared[hand.id])
        #expect(hand.corrected == nil && hand.sheet == first)
    }

    /// Of a piece from before its reading was kept, the log may still have it. What the app made of it then is not known: a difference is offered, once. By a later version the piece is as any other.
    @Test func fromTheLog() async throws {
        let first = page(8)
        var mine = first, newer = first
        change(&mine, 4, to: "C8"); change(&newer, 5, to: "D8")
        let own = Work(id: Pieces.newID(), sheet: mine, source: .picture)
        Pieces.shared.save(own)
        func text(_ bars: Range<Int>, up: Double) -> String {
            let notes = bars.map { bar in "<measure number=\"\(bar + 1)\"><attributes><divisions>1</divisions></attributes>" + first.bars[bar].voices[0].events.map { "<note><!-- imgpos: (\(Int($0.spot!.x)), \(Int($0.spot!.y - up))) --><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type></note>" }.joined() + "</measure>" }
            return "<score-partwise><part-list><score-part id=\"P1\"/></part-list><part id=\"P1\">\(notes.joined())</part></score-partwise>"
        }
        let texts = [text(0..<4, up: 0), text(4..<8, up: 320)], found = try #require(ScanKept(texts: texts, of: mine, height: 1000))
        #expect(found.pages.map(\.height) == [320, 680] && found.pages.map(\.text) == texts && found.bars == nil)
        // Another photo with the same number has its notes elsewhere.
        #expect(ScanKept(texts: [text(0..<4, up: 0), text(4..<8, up: 320).replacingOccurrences(of: "imgpos: (", with: "imgpos: (7")], of: page(4), height: 1000) == nil)

        await Pieces.shared.correctAgain(corrects: true, found: { _ in found }) { _, _ in first }
        var kept = try #require(await Pieces.shared.reading(own.id))
        #expect(Pieces.shared[own.id]?.sheet == mine && kept.bars == first.alike && offered(kept) == [4] && made(kept).isEmpty)
        #expect(kept.take(newer, into: mine).bars[5] == newer.bars[5] && made(kept) == [5] && offered(kept) == [4])
    }

    /// A small sign that is seen in the picture otherwise since it was packed is no correction.
    @Test func onlyWhatTheCorrectionsChanged() throws {
        let first = page(8)
        var packed = first, kept = kept(first)
        change(&packed, 6, to: "C8")
        kept.again = packed.alike
        var newer = packed
        change(&newer, 2, to: "D8")
        let out = kept.take(newer, into: first)
        #expect(made(kept) == [2] && offered(kept).isEmpty && out.bars[6] == first.bars[6])
    }

    /// Some bars of a page as an exercise: the rest of the page is no news.
    @Test func someBarsOfAPage() throws {
        let first = page(12), few = first.few(3..<7, ScanFixes()).sheet
        var newer = first, own = Work(id: Pieces.newID(), sheet: few, source: .picture), kept = kept(few)
        (own.isExercise, kept.few) = (true, 3..<7)
        Pieces.shared.save(own)
        change(&newer, 1, to: "D8"); change(&newer, 5, to: "D8")
        Pieces.shared.take(newer, kept, of: own.id, corrects: true)
        let now = try #require(Pieces.shared[own.id])
        #expect(now.sheet.bars.count == few.bars.count && now.sheet.bars[2].voices == newer.bars[5].voices && now.sheet.bars[1] == few.bars[1])
    }

    /// The page names the bars by the numbers that they have in print.
    @Test func namesOfTheBars() {
        func names(_ bars: [Int], upbeat: Bool = false) -> String {
            var own = page(100)
            if upbeat { own.bars[0] = sheet([(0, "C4:4")], pickup: 480).bars[0] }
            return own.names(bars.map { .init(bar: $0, swap: .init(was: [own.bars[$0]], now: [own.bars[$0]]), isMade: true, isOffer: false) })
        }
        #expect(names([2]) == "bar 3" && names([2, 3]) == "bars 3 and 4" && names([2, 6, 7, 8, 11]) == "bars 3, 7 to 9 and 12")
        #expect(names([0], upbeat: true) == "the upbeat" && names([0, 4], upbeat: true) == "the upbeat and bar 4", "\(names([0, 4], upbeat: true))")
        #expect(names(Array(stride(from: 1, to: 99, by: 2))) == "49 bars between 2 and 98", "\(names(Array(stride(from: 1, to: 99, by: 2))))")
    }

    // MARK: What is kept

    /// It is small, comes back as it was, and what is no reading is none. A piece from before has none, and opens.
    @Test func packed() throws {
        let first = page(45)
        var own = kept(first), newer = first, mine = first
        change(&newer, 3, to: "D8"); change(&mine, 5, to: "C8"); change(&newer, 5, note: 1, to: "D8")
        _ = own.take(newer, into: mine)
        let data = try own.packed(), again = try #require(ScanKept(packed: data))
        #expect(again.bars == own.bars && again.again == own.again && again.changes == own.changes && again.pages == own.pages && again.number == own.number)
        #expect(data.count < 8000, "\(data.count) bytes for 45 bars")
        #expect(ScanKept(packed: Data("nothing".utf8)) == nil)
        var piece = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Work(id: "a", sheet: first, source: .picture))) as? [String: Any])
        piece["corrected"] = nil
        let old = try JSONDecoder().decode(Work.self, from: JSONSerialization.data(withJSONObject: piece))
        #expect(old.corrected == nil && old.sheet == first)
    }

    /// Where a picture of several pages is cut to be read again: between two lines of music, never through one.
    @Test(arguments: [1, 2, 3, 10]) func cuts(_ pages: Int) throws {
        // Eight lines a page.
        let own = page(32 * pages), height = 2400.0 * Double(pages), cuts = own.cuts(in: CGSize(width: 1700, height: height))
        #expect(cuts.count == pages + 1 && cuts.first == 0 && cuts.last == height && cuts == cuts.sorted())
        for cut in cuts { #expect(own.bars.allSatisfy { bar in Set(bar.spots.map { $0.y < cut }).count == 1 }, "\(cut)") }
    }
}
