import SwiftUI
import Testing
import WebKit
@testable import PianoTraining

/// The page of Piano Marvel. A page made up here stands in the place of the site, with the marks of its player (read in its public scripts, 1 January 2027), and writes down what reaches it.
@MainActor @Suite(.serialized, .shown) struct MarvelTests {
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

    /// "Continue with Google", "Apple" and "Facebook" each open a window of their own, which hands the sign-in over to the page and closes. What the app adds to the site is not in it.
    @Test func aWindowOfItsOwn() async throws {
        let app = try await open(Self.opens("window.open('/second', 'sign-in', 'width=500,height=600')"), and: Self.seeing + #"<button style="position:fixed;inset:0" onclick="opener.postMessage('signed in, ' + typeof pianoTraining + ' ' + typeof webkit?.messageHandlers?.site, '*'); close()">Sign in</button>"#)
        try await press(app)
        try await app.wait(long, "the second window") { pages(app).contains { $0.url?.path() == "/second" && !$0.isLoading } }
        try await app.see("Close")
        // Whose page it is stands over it.
        try await app.see("localhost")
        // Over it the pedals press nothing on the page below.
        Drawn.step("pedal")
        try await app.wait(long, "the second window has its place") { pages(app).last.map { $0.bounds.width > 300 && !$0.isLoading } ?? false }
        let second = try #require(pages(app).last)
        try await second.isDrawn()
        try await app.drawn.settle()
        try await app.touch(middle(app, second))
        try await wait(app, "the sign-in") { $0.last?.hasPrefix("signed in") == true }
        // What came of the touch there, for whoever looks for the cause.
        if try await said(app).count < 2 { Issue.record("in the second window: \(try await second.evaluateJavaScript("[opener ? 'knows the first' : 'knows no other', ...seen].join(', ')"))") }
        #expect(try await said(app) == ["pressed", "signed in, undefined undefined"])
        try await app.gone("Close")
        try await app.close()
    }

    /// Closed by hand, the page knows it and is as it was.
    @Test func theWindowIsClosedByHand() async throws {
        let app = try await open(Self.opens("const own = window.open('/second'), look = setInterval(() => { if (own.closed) { clearInterval(look); tell('closed') } }, 50)"), and: "<p>second</p>")
        try await press(app)
        try await app.tap("Close")
        try await wait(app, "it is closed") { $0 == ["pressed", "closed"] }
        #expect(Web.asked.count == 1)
        try await app.close()
    }

    /// A link that would open another window opens on the page, as before.
    @Test func aLinkToAnotherWindow() async throws {
        let app = try await open(#"<meta name="viewport" content="width=device-width"><a target="_blank" href="/second" style="position:fixed;inset:0;background:#fff">there</a>"#, and: "<p>second</p>")
        try await app.touch(middle(app, try #require(page(app))))
        try await app.wait(long, "the link") { Web.asked.last?.path() == "/second" }
        #expect(pages(app).count == 1 && app.one("Close") == nil)
        try await app.close()
    }

    /// From the page of any site to that of any other by the names at the top, and back: each time the chosen one is on the screen and hears the piano, and the one that was left neither hears nor is pressed. It is as it was left.
    /// "switching between sight reading factory and piano marvel using the top tab bar doesn't work" (the user, 1 January 2027).
    @Test(arguments: Site.allCases.flatMap { from in Site.allCases.filter { $0 != from }.map { (from, $0) } }) func fromOneSiteToAnother(_ from: Site, _ to: Site) async throws {
        func html(_ site: Site) -> (String, Data) {
            ("text/html; charset=utf-8", Data((Self.head + #"""
            <p>\#(site.name)</p><button onclick="tell('start')">Start</button><img class="stop-img" style="background:#ccc" onclick="tell('start')"><script>
            navigator.requestMIDIAccess().then(access => { for (const input of access.inputs.values()) input.onmidimessage = event => tell([...event.data]); tell('ready'); });
            </script>
            """#).utf8))
        }
        Web.begin()
        Self.served = try Served(Dictionary(uniqueKeysWithValues: Site.allCases.map { ("/" + $0.rawValue, html($0)) }))
        SiteBrowser.close()
        Web.page = try await Self.served!.address("/" + from.rawValue)
        let app = try await Visit()
        var told: [Site: [String]] = [:]
        for (count, site) in [from, to, from, to].enumerated() {
            Web.page = try await Self.served!.address("/" + site.rawValue)
            try await app.tap(site.name)
            guard try await app.wait(long, "\(site.name), change \(count)", until: { pages(app).count == 1 && pages(app)[0].url?.path() == "/" + site.rawValue && !pages(app)[0].isLoading }) else { return try await app.close() }
            if count < 2 { told[site] = ["ready"] }
            try await wait(app, "it is as it was left") { $0 == told[site] }
            Drawn.step("keys 60")
            told[site]! += ["144,60,80", "128,60,0"]
            try await wait(app, "the piano, change \(count)") { $0 == told[site] }
            Drawn.step("pedal")
            told[site]! += ["start"]
            try await wait(app, "the middle pedal, change \(count)") { $0 == told[site] }
            for (other, said) in told { #expect(try await SiteBrowser.of(other).view.evaluateJavaScript("told") as? [String] == said, "\(other.name) after change \(count)") }
        }
        #expect(Web.asked.map { $0.host() } == [from, to].map { $0.page.host() })
        try await app.close()
    }

    // MARK: The stand-in

    /// A page that notes what reaches it.
    private static let seeing = "<script>var seen = []; for (const kind of ['touchstart', 'touchend', 'touchcancel', 'click', 'error']) addEventListener(kind, event => seen.push(kind + (event.message ? ': ' + event.message : '')), true)</script>"
    private static func opens(_ script: String) -> String { head + "<script>addEventListener('message', event => tell(event.data))</script><button style=\"position:fixed;inset:0 0 100px 0\" onclick=\"tell('pressed'); \(script)\">Continue</button><script>show('played')</script>" }
    private func press(_ app: Visit) async throws {
        try await app.touch(middle(app, try #require(page(app))))
        try await wait(app, "the button") { $0 == ["pressed"] }
    }
    private func middle(_ app: Visit, _ page: WKWebView) -> CGPoint { let frame = page.convert(page.bounds, to: app.drawn.window); return CGPoint(x: frame.midX, y: frame.midY) }
    private func pages(_ app: Visit) -> [WKWebView] { app.drawn.views(WKWebView.self, in: app.drawn.window) }

    private func open(_ html: String, and second: String = "") async throws -> Visit {
        Web.begin()
        Self.served = try Served(["/": ("text/html; charset=utf-8", Data(html.utf8)), "/second": ("text/html; charset=utf-8", Data(second.utf8))])
        Web.page = try await Self.served!.address("/")
        SiteBrowser.close()
        let app = try await Visit()
        try await app.tap("Piano Marvel")
        try await app.site(long, "the site") { page(app) }
        #expect(Web.asked == [URL(string: "https://pianomarvel.com/en/nextgen/dashboard")!])
        return app
    }
    private static var served: Served?
    /// The page of the site, also while a second window lies over it.
    private func page(_ app: Visit) -> WKWebView? { pages(app).first }
    private func said(_ app: Visit) async throws -> [String] { try await #require(page(app)).evaluateJavaScript("told") as? [String] ?? [] }
    private func wait(_ app: Visit, _ what: String, _ place: SourceLocation = #_sourceLocation, until isSo: ([String]) -> Bool) async throws {
        var last: [String] = []
        let end = Patience.now + 30
        repeat {
            last = try await said(app)
            if isSo(last) { return }
            try await Patience.wait(0.05)   // fixed wait: between two looks at the page
        } while Patience.now < end
        Issue.record("\(what): \(last)", sourceLocation: place)
    }
}
