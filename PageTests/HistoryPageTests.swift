import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// The history as it is used: from the first page to an entry, and from there back to the piano. The record is made up.
@MainActor @Suite(.serialized, .shown) struct HistoryPageTests {
    private let folder = emptyFolder()
    init() throws {
        Made.begin()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        HistoryReader.home = folder
    }

    /// Today: a waltz that went wrong at first and well in the end, a question by ear that was missed and one that was left.
    private func record(_ more: [String] = []) throws {
        func waltz(_ minute: Double, _ share: Double, _ points: Int) -> String {
            #"{"kind":"reading","at":\#(Date.now.timeIntervalSince1970 - 600 + 60 * minute),"exercise":"gone:1-2","key":8,"tempo":72,"share":\#(share),"notes":[[0,67,0,2,0,1,60],[960,69,0,\#(points),0,1,60],[0,43,1,2,0,1,60],[1440,71,0,2,0,1,60]],"ends":[960,1440,1440,2880],"metre":[3,4,0],"title":"A small waltz","wrong":[]}"#
        }
        func asked(_ minute: Double, _ rest: String) -> String { #"{"at":\#(Date.now.timeIntervalSince1970 - 300 + 60 * minute),"symbol":"7",\#(rest)}"# }
        let lines = [waltz(0, 0.62, 0), waltz(1, 0.94, 2), asked(0, #""kind":"byear","chord":"interval:u7","notes":[60,67],"played":[65],"right":false"#),
                     asked(1, #""kind":"left","training":"notes","how":"not answered","chord":"interval:u4","notes":[60,64]"#)] + more
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: folder.appending(path: Statistics.name(.practice) + ".jsonl"))
    }
    private func open(_ size: CGSize = Drawn.upright, type: DynamicTypeSize = .large) async throws -> Visit {
        let app = try await Visit("{}", size, type: type)
        try await app.press("History")
        try await app.wait(5, "History") { app.bar == "History" }
        return app
    }
    /// A row tells all of itself in one piece.
    private func row(_ name: String, _ app: Visit) -> String? { app.everything.compactMap(\.label).first { $0.hasPrefix(name + ",") } }
    private func enter(_ name: String, _ app: Visit) async throws { try await app.press(try #require(row(name, app), "\(app.everything.compactMap(\.label))")) }

    /// "which I failed the first time and eventually got over 90% but I'd like to practice it some more".
    @Test(arguments: [Drawn.upright, Drawn.across]) func whatWentWrongFirstIsPractisedAgain(_ size: CGSize) async throws {
        try record()
        let app = try await open(size)
        try await app.see("Today")
        #expect(row("A small waltz", app)?.contains("62% → 94%, 2 times") == true, "\(row("A small waltz", app) ?? "-")")
        app.isClear()
        try await enter("A small waltz", app)
        try await app.see("Line 1, bars 1 to 2", within: 20)
        #expect(app.says("94% right") && app.says("62% right"))
        app.isClear()
        try await app.press("Practise it")
        try await app.wait(20, "the piece") { app.bar?.hasPrefix("A small waltz") == true && app.one("Side by side", .button) != nil }
        try await app.close()
    }

    /// By ear nothing says what it was until that is asked for.
    @Test func aQuestionThatWasLeftIsToldOnlyWhenItIsAskedFor() async throws {
        try record()
        let app = try await open()
        try await enter("A question by ear, not answered yet", app)
        try await app.see("Show what it was")
        #expect(!app.everything.contains { $0.label!.contains("hird") })
        app.isClear()
        try await app.tap("Show what it was")
        try await app.wait(5, "its name") { app.says("Major third") || app.says("hird up") }
        #expect(app.one("Show what it was") == nil)
        try await app.close()
    }

    /// The training begins with the one question that was missed.
    @Test func aQuestionThatWasMissedIsAskedAgain() async throws {
        try record()
        let app = try await open()
        try await enter("Perfect fifth up", app)
        try await app.tap("Ask me again")
        try await app.wait(10, "its training") { app.bar == Subject.notes.title }
        try await app.back()
        try await app.see("Ask me again")
        try await app.close()
    }

    /// From the page where a question by ear stands open the history opens, too, and the way back leads to the question.
    @Test func theHistoryOpensBesideAnOpenQuestion() async throws {
        try record()
        let app = try await Visit.at(.notes, #"{"autoNotes":false,"asksNotes":false,"waitForPedal":false,"heard":{"kinds":["interval"],"chosen":["interval:u7"],"keys":[7]}}"#)
        app.isClear()
        try await app.tap("History")
        try await app.wait(5, "History") { app.bar == "History" }
        try await app.back()
        try await app.wait(5, "the question") { app.bar == Subject.notes.title }
        try await app.close()
    }

    @Test(arguments: [Drawn.upright, Drawn.across]) func withNothingPlayedItSaysSo(_ size: CGSize) async throws {
        let app = try await open(size)
        try await app.see("Nothing was played yet.", begins: true)
        app.isClear()
        try await app.close()
    }

    /// From the page of a training its own entries are shown, and the others after one choice.
    @Test func fromATrainingItsOwnEntriesStandThere() async throws {
        try record()
        let app = try await Visit()
        try await app.scroll(to: Subject.keys.title, .button)
        try await app.tap(Subject.keys.title)
        try await app.tap("History")
        try await app.wait(5, "the waltz alone") { row("A small waltz", app) != nil && row("Perfect fifth up", app) == nil }
        try await app.close()
    }

    /// Every word is whole, beside another app and with large text, too.
    @Test(arguments: [(Drawn.upright, DynamicTypeSize.accessibility2), (CGSize(width: 400, height: 1180), .large), (CGSize(width: 400, height: 1180), .accessibility2), (CGSize(width: 585, height: 820), .xxxLarge)])
    func everyWordIsWhole(_ size: CGSize, _ type: DynamicTypeSize) async throws {
        try record()
        // By itself: in a small window the first page's bar may fold its buttons.
        let list = try await Visit(on: NavigationStack { HistoryPage(Drawn.player, Drawn.statistics) }, size)
        list.drawn.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(type)
        if size.width < 600 { list.drawn.window.traitOverrides.horizontalSizeClass = .compact }
        try await list.drawn.settle()
        try await list.see("Today")
        try await list.drawn.through { screen in #expect(list.drawn.faults.isEmpty, "the list, screen \(screen)") }
        try await list.close()
        let entry = try #require({ let all = HistoryReader(folder); all.readNow(); return all.days.first?.entries.first { $0.subject == .keys } }())
        let page = try await Visit(on: NavigationStack { HistoryEntryPage(entry, Drawn.player, Drawn.statistics) }, size)
        page.drawn.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(type)
        if size.width < 600 { page.drawn.window.traitOverrides.horizontalSizeClass = .compact }
        try await page.wait(20, "its notes") { page.everything.contains { $0.label!.hasPrefix("Line 1") } }
        try await page.drawn.through { screen in #expect(page.drawn.faults.isEmpty, "the entry, screen \(screen)") }
        try await page.close()
    }
}
