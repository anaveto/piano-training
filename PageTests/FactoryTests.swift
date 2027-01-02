import SwiftUI
import Testing
import WebKit
@testable import PianoTraining

/// The page of Sight Reading Factory. A page made up here stands in the place of the site and writes down what reaches it; the pedals and the keys are those of the test piano.
@MainActor @Suite(.serialized) struct FactoryTests {
    private let long = 40.0
    nonisolated private static let head = #"""
    <!doctype html><html><head><meta name="viewport" content="width=device-width"><script>
    const told = [], tell = word => told.push(String(word)), $ = name => document.getElementById(name);
    </script></head><body style="margin:0">
    """#

    /// Presses of the pedals on a page, one after the other, and what each of them presses there. `nil`: nothing.
    nonisolated private static let pages: [(name: String, body: String, presses: [(pedal: String, told: String?)])] = [
        // A box with "Start" lies over the music until it is pressed, and comes back with the next exercise. Other buttons have these words in their names, too.
        ("a box over the page", #"""
         <button onclick="tell('menu')">Start Practicing</button><button aria-label="Next" onclick="tell('next'); $('box').hidden = false"><svg width="20" height="20"></svg></button><button onclick="tell('month')">Go to next month</button>
         <div id="box" style="position:fixed;inset:0;background:#fff"><button onclick="tell('start'); $('box').hidden = true"><b> Start </b></button></div><style>[hidden] { display: none }</style>
         """#, [("right", nil), ("middle", "start"), ("middle", nil), ("right", "next"), ("middle", "start")]),
        ("both all the time", #"<button onclick="tell('next')">Next</button><a onclick="tell('start')">START</a>"#, [("middle", "start"), ("right", "next"), ("left", nil), ("middle", "start")]),
        ("after an exercise", #"<button onclick="tell('next')">Next</button><div><button onclick="tell('retry')">Retry</button></div>"#, [("middle", nil), ("left", "retry"), ("right", "next")]),
        ("one button that changes its name", #"<input type="button" value="Start" onclick="tell(value); value = value == 'Start' ? 'Next' : 'Start'">"#, [("middle", "Start"), ("middle", nil), ("right", "Next"), ("middle", "Start")]),
        ("grey and hidden ones", #"<button disabled onclick="tell('start')">Start</button><button style="visibility:hidden" onclick="tell('hidden')">Start</button><div style="display:none"><button onclick="tell('none')">Next</button></div><button onclick="tell('next')">Next</button>"#, [("middle", nil), ("right", "next")]),
        ("below the music", #"<div style="height:3000px"></div><button onclick="tell('next')">Next</button>"#, [("right", "next"), ("right", "next")]),
        ("a list in words", #"<p>Press Start, then Next.</p><div role="button" title="Next exercise" onclick="tell('next')">→</div>"#, [("middle", nil), ("right", "next")]),
    ]
    @Test(arguments: pages) func thePedals(_ name: String, _ body: String, _ presses: [(pedal: String, told: String?)]) async throws {
        let app = try await open(Self.head + body)
        for count in 1...presses.count {
            Drawn.step(presses[count - 1].pedal == "middle" ? "pedal" : "pedal " + presses[count - 1].pedal)
            let told = presses.prefix(count).compactMap(\.told)
            try await Task.sleep(for: .seconds(SitePress.rest))   // fixed wait: two presses closer together are one, and one that presses nothing leaves no trace
            try await wait(app, "press \(count)") { $0 == told }
        }
        try await app.close()
    }

    /// The page tells that its sound does not come back: the app says so, and loads it again. The page stays where it was.
    @Test func withoutSound() async throws {
        let app = try await open(Self.head + #"<button onclick="webkit.messageHandlers.site.postMessage(['silent', 'a try'])">Start</button>"#)
        #expect(app.one("Load it again") == nil)
        Drawn.step("pedal")
        try await app.see("The page has lost its sound, and an exercise may not start.")
        try await app.tap("Load it again")
        try await app.gone("The page has lost its sound, and an exercise may not start.")
        try await app.wait(long, "the page") { page(app).map { $0.estimatedProgress == 1 && !$0.isLoading && $0.url == Web.page } ?? false }
        try await app.close()
    }

    nonisolated private static let hears = #"""
    <button onclick="tell('start')">Start</button><script>
    navigator.requestMIDIAccess().then(access => {
        const hear = () => { for (const input of access.inputs.values()) { tell(input.name); input.onmidimessage = event => tell([...event.data] + (Math.abs(performance.now() - event.timeStamp) < 2000 ? "" : " late")); } };
        access.onstatechange = event => { tell(event.port.state); hear(); };
        hear();
    });
    </script>
    """#
    /// The site hears the keys and the right pedal. The two others are none of its business, and the keys press nothing. The keyboard goes and comes back.
    @Test func theKeys() async throws {
        let app = try await open(Self.head + Self.hears)
        try await wait(app, "the keyboard") { $0 == ["Piano-A"] }
        Drawn.step("keys 60")
        try await wait(app, "a key") { $0.dropFirst() == ["144,60,80", "128,60,0"] }
        Drawn.step("pedal right")
        try await wait(app, "the right pedal") { $0.dropFirst(3) == ["176,64,127", "176,64,0"] }
        Drawn.step("pedal left")
        Drawn.step("pedal")
        try await wait(app, "the middle pedal") { $0.dropFirst(5) == ["start"] }
        Drawn.step("remove A")
        try await app.see("Keyboard disconnected", within: long)
        try await wait(app, "the keyboard goes") { $0.dropFirst(6) == ["disconnected"] }
        Drawn.step("add A")
        try await wait(app, "the keyboard comes") { $0.dropFirst(7) == ["connected", "Piano-A"] }
        try await app.gone("Keyboard disconnected")
        Drawn.step("keys 62")
        try await wait(app, "a key after it") { $0.dropFirst(9) == ["144,62,80", "128,62,0"] }
        try await app.close()
    }

    /// Whoever leaves the page and comes back finds the exercise, and the pedal presses there again. Under the settings it presses nothing.
    @Test func leftAndOpenedAgain() async throws {
        let app = try await open(Self.head + #"<button onclick="tell('start')">Start</button>"#)
        Drawn.step("pedal")
        try await wait(app, "the pedal") { $0 == ["start"] }
        try await app.tap("Settings")
        try await app.see("Start and go on", begins: true)
        #expect(Drawn.midi.pedalActions.last?.action(.middle) == true)
        try await app.tap("Done")
        try await app.back()
        try await app.see("Automatic practice")
        #expect(Drawn.midi.pedalActions.isEmpty && Drawn.midi.onKey == nil)
        #expect(try await said(app, SiteBrowser.of(.factory).view) == ["start"])
        try await app.tap("Sight Reading Factory")
        try await app.wait(10, "the site") { page(app) != nil }
        Drawn.step("pedal")
        try await wait(app, "the pedal again") { $0 == ["start", "start"] }
        #expect(Web.asked.count == 1)
        try await app.close()
    }

    /// Without a connection it says so, and a tap tries again.
    @Test func notReached() async throws {
        Web.begin()
        // Nobody answers there. Port 1 is no page for WebKit: it refuses it by itself, with a fault of its own.
        Web.page = URL(string: "http://localhost:2/")
        SiteBrowser.close()
        let app = try await Visit()
        try await app.tap("Sight Reading Factory")
        try await app.see("Try again", within: long)
        let served = try Served(["/": ("text/html", Data((Self.head + "<p>there</p>").utf8))])
        Web.page = try await served.address("/")
        try await app.tap("Try again")
        try await app.gone("Try again")
        try await app.wait(long, "the page") { page(app)?.url == Web.page }
        try await app.close()
    }

    // MARK: The stand-in

    private func open(_ html: String) async throws -> Visit {
        Web.begin()
        Self.served = try Served(["/": ("text/html; charset=utf-8", Data(html.utf8))])
        Web.page = try await Self.served!.address("/")
        SiteBrowser.close()
        let app = try await Visit()
        try await app.tap("Sight Reading Factory")
        try await app.wait(long, "the site") { page(app).map { $0.estimatedProgress == 1 && !$0.isLoading && $0.url == Web.page } ?? false }
        #expect(Web.asked == [URL(string: "https://www.sightreadingfactory.com/sight-reading")!])
        return app
    }
    private static var served: Served?
    private func page(_ app: Visit) -> WKWebView? { app.drawn.views(WKWebView.self).first }
    private func said(_ app: Visit, _ view: WKWebView? = nil) async throws -> [String] { try await #require(view ?? page(app)).evaluateJavaScript("told") as? [String] ?? [] }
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
