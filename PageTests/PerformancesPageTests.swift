import Hammer
import SwiftUI
import Testing
import WebKit
@testable import PianoTraining

/// Great pianists beside one's own playing: who is there, videos chosen on YouTube's page, and what is said of two playings. The pianists, the piece and the page of YouTube are made up.
@MainActor @Suite(.serialized) struct PerformancesPageTests {
    private static let pianists = ["Ada Aller", "Ben Bauer", "Cleo Carver", "Dora Dahl", "Emil Eriksen", "Fay Flores", "Gus Grant", "Hal Hidalgo", "Ida Ivanova", "Jon Jansen", "Kay Klein", "Lou Lindqvist"]
    private static let video = "AbC_dEf-123"

    private func page(_ piece: Work, _ store: Performances) -> SideBySide { SideBySide(piece, store, folder: Made.folder) }
    private func shown(_ page: SideBySide) -> some View { NavigationStack { SideBySideView(page, player: Drawn.player) } }

    /// Nobody, twelve pianists, and a video without notes as the one that is chosen.
    @Test(arguments: ["nobody", "twelve", "video"], [Drawn.upright, Drawn.across]) func nothingIsCovered(_ state: String, _ size: CGSize) async throws {
        Made.begin()
        let piece = Made.piece(6), page = page(piece, state == "nobody" ? Performances(nil) : try Made.performances(piece, Self.pianists))
        if state == "video" {
            let one = try Recordings.shared.choose(Self.video, player: "A channel with quite a long name for a pianist", title: "Little tune, played live at a very long concert in a very large hall", place: page.place, hasScore: true, start: 754)
            page.reload(one.id)
        }
        let drawn = Drawn(shown(page), size); defer { drawn.close() }
        try await drawn.through { screen in
            if screen == 1 { #expect(drawn.controls.contains { $0.name == "Find on YouTube" }) }
            #expect(drawn.faults.isEmpty, "screen \(screen)")
        }
    }

    @Test(arguments: [Drawn.upright, Drawn.across]) func wayOfARecording(_ size: CGSize) async throws {
        Made.begin()
        let drawn = Drawn(Color.paper.sheet(isPresented: .constant(true)) { RecordingView(piece: nil, title: "", ground: nil, player: Drawn.player) { _ in } }, size); defer { drawn.close() }
        try await drawn.through { screen in
            if screen == 1 { #expect(["Sound file", "Video on YouTube", "Music in the room", "Cancel"].allSatisfy { name in drawn.controls.contains { $0.name == name } }) }
            #expect(drawn.faults.isEmpty, "screen \(screen)")
        }
    }

    /// The way from the first page with the app's own recordings: a piece is found, its pianists stand there, and one sounds from the notes.
    @Test(.enabled(if: Performances.isThere, "this copy of the app has no recordings")) func fromTheFirstPage() async throws {
        Made.begin()
        let app = try await Visit()
        try await app.scroll(to: "Great performances")
        try await app.tap("Great performances")
        try await app.search("Elise")
        try await app.tap("Für Elise", begins: true)
        try await app.see("Find on YouTube", within: 10)
        try await app.see("All ", begins: true)
        try await app.scroll(to: "Hear ", .button, begins: true)
        try await app.tap("Hear ", begins: true)
        try await app.see("Stop")
        try await app.tap("Stop")
        try await app.see("Hear ", begins: true)
        try await app.close()
    }

    /// The rest of the pianists is one tap away, and one that is chosen there stands on the page.
    @Test func everybodyIsReached() async throws {
        Made.begin()
        let piece = Made.piece(6), page = page(piece, try Made.performances(piece, Self.pianists)), app = try await Visit(on: shown(page))
        #expect(app.one("Lou Lindqvist", begins: true) == nil)
        try await app.tap("All 12 recordings")
        try await app.see("Close")
        try await app.search("lind")
        try await app.tap("Lou Lindqvist", begins: true)
        try await app.wait(5, "the page again") { page.second == .pianist("Lou Lindqvist") && app.one("Close") == nil }
        try await app.see("Hear Lou Lindqvist from the notes")
        try await app.close()
    }

    /// YouTube's page, as far as the app knows it: a result, and a video that has run for a minute and a quarter.
    private func youTube() throws -> Served {
        let look = "position:fixed;inset:0;background:#fff;font-size:40px"
        return try Served(["/": ("text/html", Data(#"<html><body><a href="/m.youtube.com/watch?v=\#(Self.video)" style="\#(look)">A result</a></body></html>"#.utf8)),
                           "/m.youtube.com/watch?v=\(Self.video)": ("text/html", Data(#"<html><title>Recital - YouTube</title><body style="\#(look)">The video<script>const own = document.querySelector.bind(document); document.querySelector = what => what === 'video' ? {readyState: 4, currentTime: 75.4} : what === '.ad-showing' ? null : own(what)</script></body></html>"#.utf8))])
    }

    /// The user searches and chooses: the video stands at the piece, first of all, from where the piece begins in it, and can be named and taken out.
    @Test func videoIsChosenOnYouTube() async throws {
        Made.begin()
        Web.answers = [("oembed", Data(#"{"title":"Recital in the old hall","author_name":"Mona Moreau - Topic"}"#.utf8))]
        let served = try youTube(), piece = Made.piece(6), page = page(piece, try Made.performances(piece, Self.pianists))
        Web.page = try await served.address("/")
        let app = try await Visit(on: shown(page))
        try await app.tap("Find on YouTube")
        try await app.see("Tap a video to watch it.")
        try await app.wait(10, "YouTube's page") { app.drawn.views(WKWebView.self).last.map { !$0.isLoading && $0.url == Web.page } ?? false }
        let asked = try #require(Web.asked.last)
        #expect(asked.host() == "m.youtube.com" && asked.query()?.contains("Little%20tune") == true, "\(asked)")
        let web = try #require(app.drawn.views(WKWebView.self).last)
        // A page that is loaded and not drawn yet takes no touch: two pictures of it have to have been made.
        _ = try await web.callAsyncJavaScript("return new Promise(drawn => requestAnimationFrame(() => requestAnimationFrame(() => drawn(true))))", contentWorld: .defaultClient)
        try await app.touch(app.drawn.window.convert(CGPoint(x: web.bounds.midX, y: web.bounds.midY), from: web))
        try await app.see("The piece begins here (1:15)", within: 10)
        try await app.tap("Add to this piece")
        try await app.see("Added, from 0:00")
        try await app.tap("The piece begins here (1:15)")
        try await app.see("Added, from 1:15")
        try await app.tap("Done")
        try await app.see("Mona Moreau, no notes yet")
        #expect(page.performances.first?.player == "Mona Moreau" && page.second == page.performances.first.map { .pianist($0.id) } && Recordings.shared.all.first?.start == 75.4)
        #expect(app.says("Recital in the old hall"))
        try await app.tap("Who plays")
        try await app.see("Save")
        try await app.type(" II")
        try await app.tap("Save")
        try await app.see("Mona Moreau II, no notes yet")
        let button = try #require(app.one("Take out", .button)?.frame)
        try await app.tap("Take out")
        func question() -> ElementSnapshot? { app.all.first { $0.label == "Take out" && $0.isHittable && !$0.frame.intersects(button) } }
        try await app.wait(5, "the question") { question() != nil }
        let sure = try #require(question())
        try await app.touch(CGPoint(x: sure.frame.midX, y: sure.frame.midY))
        try await app.wait(5, "the page without it") { page.performances.count == 12 && app.one("Mona Moreau II, no notes yet") == nil }
        #expect(Recordings.shared.all.isEmpty)
        try await app.close()
    }

    /// A video that the app's file has too: its notes are there at once.
    @Test func videoWithNotesInTheApp() async throws {
        Made.begin()
        let served = try youTube(), piece = Made.piece(6), page = page(piece, try Made.performances(piece, ["Ada Aller"], video: Self.video))
        Web.page = try await served.address("/m.youtube.com/watch?v=" + Self.video)
        let app = try await Visit(on: shown(page))
        try await app.tap("Find on YouTube")
        try await app.tap("Add to this piece")
        try await app.see("Added, its notes are there")
        try await app.tap("Done")
        try await app.see("Hear Ada Aller from the notes")
        #expect(page.performances.map(\.id) == ["Ada Aller"] && page.entry(page.performances[0]) != nil)
        try await app.close()
    }

    /// The user plays the piece on the keys after a pianist who is louder in bars 2 and 3: that place is named, and both can be heard there.
    @Test func ownPlayingBesideAPianist() async throws {
        Made.begin()
        let piece = Made.piece(4, hasLeft: false), page = page(piece, try Made.performances(piece, ["Ada Aller"], louder: 1..<3)), app = try await Visit(on: shown(page))
        try await app.see("Play the piece or a passage in your own way first, before you hear anybody.")
        Drawn.step("keys 60 64 67 64 62 65 69 65 64 67 71 67 65 69 72 69")
        try await app.see("Playing: ", begins: true)
        try await app.wait(20, "the places that differ") { app.says("You are softer here than Ada Aller") }
        #expect(page.differences.map(\.bars) == [1..<3], "\(page.differences)")
        #expect(app.one("Bars 2 to 3", begins: true) != nil)
        try await app.scroll(to: "One after the other")
        try await app.tap("One after the other")
        try await app.tap("Stop")
        try await app.close()
    }
}
