import SwiftUI
import Testing
import WebKit
@testable import PianoTraining

/// The page of Sight Reading Factory. A page made up here stands in the place of the site and writes down what reaches it; the pedal and the keys are those of the test piano.
@MainActor @Suite(.serialized) struct FactoryTests {
    private let long = 40.0
    nonisolated private static let head = #"""
    <!doctype html><html><head><meta name="viewport" content="width=device-width"><script>
    const told = [], tell = word => told.push(String(word)), $ = name => document.getElementById(name);
    </script></head><body style="margin:0">
    """#

    /// What was pressed on a page, one press of the pedal after the other.
    nonisolated private static let pages: [(name: String, body: String, told: [String])] = [
        // A box with "Start" lies over the music until it is pressed, and comes back with the next exercise. Other buttons have these words in their names, too.
        ("a box over the page", #"""
         <button onclick="tell('menu')">Start Practicing</button><button aria-label="Next" onclick="tell('next'); $('box').hidden = false"><svg width="20" height="20"></svg></button><button onclick="tell('month')">Go to next month</button>
         <div id="box" style="position:fixed;inset:0;background:#fff"><button onclick="tell('start'); $('box').hidden = true"><b> Start </b></button></div><style>[hidden] { display: none }</style>
         """#, ["start", "next", "start", "next"]),
        ("both all the time", #"<button onclick="tell('next')">Next</button><a onclick="tell('start')">START</a>"#, ["start", "next", "start"]),
        ("one button that changes its name", #"<input type="button" value="Start" onclick="tell(value); value = value == 'Start' ? 'Next' : 'Start'">"#, ["Start", "Next", "Start"]),
        ("grey and hidden ones", #"<button disabled onclick="tell('start')">Start</button><button style="visibility:hidden" onclick="tell('hidden')">Start</button><div style="display:none"><button onclick="tell('none')">Next</button></div><button onclick="tell('next')">Next</button>"#, ["next", "next"]),
        ("below the music", #"<div style="height:3000px"></div><button onclick="tell('next')">Next</button>"#, ["next", "next"]),
        ("a list in words", #"<p>Press Start, then Next.</p><div role="button" title="Next exercise" onclick="tell('next')">→</div>"#, ["next"]),
        ("an arrow without a name", #"<div onclick="tell('arrow')">→</div><script>for (const type of ['keydown', 'keypress', 'keyup']) document.addEventListener(type, event => tell(type + event.key + event.keyCode + event.which))</script>"#, ["keydownn7878", "keypressn110110", "keyupn7878"]),
    ]
    @Test(arguments: pages) func thePedal(_ name: String, _ body: String, _ told: [String]) async throws {
        let app = try await open(Self.head + body)
        for count in 1...(name.contains("arrow") ? 1 : told.count) {
            Drawn.step("pedal")
            try await wait(app, "press \(count)") { $0.count >= (name.contains("arrow") ? told.count : count) }
            try await Task.sleep(for: .seconds(FactoryPress.rest))   // fixed wait: two presses closer together are one
        }
        #expect(try await said(app) == told)
        try await app.close()
    }

    /// Begun by hand, the pedal leaves the exercise and does not begin it again.
    @Test func afterAFinger() async throws {
        let app = try await open(Self.head + #"<button onclick="tell('next')">Next</button><button style="position:fixed;inset:200px 0" onclick="tell('start')">Start</button>"#), frame = try #require(page(app)).convert(#require(page(app)).bounds, to: app.drawn.window)
        try await app.touch(CGPoint(x: frame.midX, y: frame.midY))
        try await wait(app, "the finger") { $0 == ["start"] }
        Drawn.step("pedal")
        try await wait(app, "the pedal") { $0 == ["start", "next"] }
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
    /// The site hears the keys and the right pedal. The left one and the one that presses "Start" are none of its business, and they and the keys press nothing. The keyboard goes and comes back.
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
        try await app.see("Starts, pauses and confirms", begins: true)
        #expect(Drawn.midi.pedalActions.last?.action(.confirm) == true)
        try await app.tap("Done")
        try await app.back()
        try await app.see("Automatic practice")
        #expect(Drawn.midi.pedalActions.isEmpty && Drawn.midi.onKey == nil)
        #expect(try await said(app, FactorySite.shared.view) == ["start"])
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
        Web.page = URL(string: "http://localhost:1/")
        FactorySite.shared = FactorySite()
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
        FactorySite.shared = FactorySite()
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
        for _ in 0..<600 {
            last = try await said(app)
            if isSo(last) { return }
            try await Task.sleep(for: .milliseconds(50))   // fixed wait: between two looks at the page
        }
        Issue.record("\(what): \(last)", sourceLocation: place)
    }
}
