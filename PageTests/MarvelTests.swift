import SwiftUI
import Testing
import WebKit
@testable import PianoTraining

/// The page of Piano Marvel. A page made up here stands in the place of the site, with the marks of its player (read in its public scripts, 1 January 2027), and writes down what reaches it.
@MainActor @Suite(.serialized) struct MarvelTests {
    private let long = 40.0
    nonisolated private static let head = #"""
    <!doctype html><html><head><meta name="viewport" content="width=device-width"><style>
    img, i { display: inline-block; width: 40px; height: 40px } .row { display: flex; position: fixed; bottom: 0; width: 100%; height: 80px } .end { position: fixed; inset: 0; background: #fff }
    </style><script>
    const told = [], tell = word => told.push(String(word));
    document.addEventListener("keydown", event => tell("key " + event.keyCode));
    const side = (name, off) => `<div class="btn- btn-${name} ${off}"><div onclick="tell('${name}')"><img alt="${name}"></div></div>`;
    const plays = off => `<div class="btn- btn-prepare ${off}"><div onclick="tell('practice')"><img alt="practice"><div>Practice</div></div></div><div class="btn- btn-assess"><div class="${off}" onclick="tell('assess')"><img alt="play"><div>Play</div></div></div>`;
    const test = (inner, off, name) => `<div class="btn- btn-assess"><div class="playing-sasr ${off}" onclick="tell('${name}')">${inner}</div></div>`;
    const moments = {
        waits: side("previous", "") + plays("") + side("next", ""),
        last: side("previous", "") + plays("") + side("next", "disabled"),
        played: side("previous", "disabled") + `<div class="btn-stop"><img alt="stop" class="stop-img" onclick="tell('stop')"></div>` + side("next", "disabled"),
        end: plays("disabled") + side("next", "disabled") + `<div class="end"><button class="play-again" onclick="tell('again')">Play again <i class="fa fa-undo"></i></button><button class="next-song" onclick="tell('next song')">Next song <i class="fa fa-forward"></i></button></div>`,
        look: test("<img><div>Play</div>", "", "test"),
        tested: test("<img><div></div>", "disabled", "test"),
        score: test(`<i class="fa-2x fa fa-arrow-right"></i><div>Next</div>`, "", "test next"),
    };
    const show = name => document.getElementById("page").innerHTML = moments[name];
    </script></head><body style="margin:0"><div id="page" class="row"></div>
    """#

    /// What the middle, the right and the left pedal press, one after the other. A piece is played with the right and the left pedal: they leave it alone. In the sight reading test no pedal means two things.
    @Test(arguments: [("waits", ["key 32", "next", "key 32"]), ("last", ["key 32", "key 32"]), ("played", ["stop"]), ("end", ["again", "next song", "again"]), ("look", ["test"]), ("tested", []), ("score", ["test next"])])
    func thePedals(_ moment: String, _ pressed: [String]) async throws {
        let app = try await open(Self.head + "<script>show('\(moment)')</script>")
        for pedal in ["pedal", "pedal right", "pedal left"] {
            Drawn.step(pedal)
            try await Task.sleep(for: .seconds(SitePress.rest))   // fixed wait: the next press is one of its own, and one that presses nothing says nothing
        }
        try await wait(app, "the three pedals") { $0.count >= pressed.count }
        // What comes after them shows that nothing more came of them.
        _ = try await page(app)?.evaluateJavaScript("show('waits')")
        Drawn.step("pedal")
        try await wait(app, "one more") { $0.count > pressed.count }
        #expect(try await said(app) == pressed + ["key 32"])
        try await app.close()
    }

    /// It looks for a piano only in some browsers, and only once it is told that one was opened. The keyboard was there before the page.
    @Test func theKeyboardIsFound() async throws {
        let app = try await open(Self.head + #"""
        <script>
        tell(/Chrome\/\d+/.test(navigator.userAgent));
        navigator.requestMIDIAccess({ sysex: undefined }).then(access => {
            access.onstatechange = ({ port }) => { tell(port.name + " " + port.state); port.onmidimessage = event => tell([...event.data]); };
            for (const input of access.inputs.values()) input.open();
        });
        </script>
        """#)
        try await wait(app, "the keyboard") { $0 == ["true", "Piano-A connected"] }
        Drawn.step("keys 60")
        try await wait(app, "a key") { $0.dropFirst(2) == ["144,60,80", "128,60,0"] }
        try await app.close()
    }

    /// Whoever has signed in once is known there again after the app was closed.
    @Test func theSignInStays() async throws {
        let app = try await open(Self.head + #"<script>tell(document.cookie.includes("marvel=1")); document.cookie = "marvel=1; max-age=600"</script>"#)
        #expect(try #require(page(app)).configuration.websiteDataStore.isPersistent)
        try await app.close()
        let again = try await open(Self.head + #"<script>tell(document.cookie.includes("marvel=1")); document.cookie = "marvel=; max-age=0"</script>"#)
        #expect(try await said(again) == ["true"])
        try await again.close()
    }

    // MARK: The stand-in

    private func open(_ html: String) async throws -> Visit {
        Web.begin()
        Self.served = try Served(["/": ("text/html; charset=utf-8", Data(html.utf8))])
        Web.page = try await Self.served!.address("/")
        SiteBrowser.close()
        let app = try await Visit()
        try await app.tap("Piano Marvel")
        try await app.wait(long, "the site") { page(app).map { $0.estimatedProgress == 1 && !$0.isLoading && $0.url == Web.page } ?? false }
        #expect(Web.asked == [URL(string: "https://pianomarvel.com/en/nextgen/dashboard")!])
        return app
    }
    private static var served: Served?
    private func page(_ app: Visit) -> WKWebView? { app.drawn.views(WKWebView.self).first }
    private func said(_ app: Visit) async throws -> [String] { try await #require(page(app)).evaluateJavaScript("told") as? [String] ?? [] }
    private func wait(_ app: Visit, _ what: String, _ place: SourceLocation = #_sourceLocation, until isSo: ([String]) -> Bool) async throws {
        var last: [String] = []
        for _ in 0..<600 {
            last = try await said(app)
            if isSo(last) { return }
            try await Task.sleep(for: .milliseconds(50))   // fixed wait: between two looks at the page
        }
        Issue.record("\(what): \(last)", sourceLocation: place)
    }
}
