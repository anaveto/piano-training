import Foundation
import JavaScriptCore
import Testing

/// The sound of a site after a break, as WebKit gives it back: after the app was in the background "Start" on the page of Sight Reading Factory began nothing any more, until the app was closed (1 January 2027). The script runs as in the page, with a sound, timers and a clock made up here.
@MainActor struct SiteSoundTests {
    private let page = JSContext()!

    init() {
        begin()
        page.exceptionHandler = { _, error in Issue.record("\(error!)") }
        page.evaluateScript(Self.around)
        page.evaluateScript(SiteSound.script)
        page.evaluateScript("var sound = new AudioContext()")
    }

    /// As much of a page as the script needs. The sound keeps a mark that it was started, which only `suspend` takes away: with the mark a `resume` says "running" and starts nothing (https://github.com/pixijs/sound/pull/423).
    private static let around = #"""
    var window = globalThis, clock = 1000, said = [], asked = [], timers = [], listeners = {}, document = { hidden: false }, history = { pushState(a, b, to) { location.pathname = to; }, replaceState() {} };
    var location = { href: "https://site.test/play", pathname: "/play" }, webkit = { messageHandlers: { site: { postMessage(one) { said.push(one.join(": ")); } } } }, console = { error() {} };
    Date.now = () => clock;
    var addEventListener = (name, work) => listeners[name] = work;
    var setTimeout = (work, time) => timers.push({ at: clock + time, work }), setInterval = (work, time) => timers.push({ at: clock + time, work, time });
    var next = until => {
        const one = timers.filter(one => one.at <= until).sort((a, b) => a.at - b.at)[0];
        if (!one) { clock = until; return false; }
        clock = one.at;
        if (one.time) one.at += one.time; else timers.splice(timers.indexOf(one), 1);
        one.work();
        return true;
    };
    class URL { constructor(text, base) { const own = /^https:\/\/([^\/?]+)([^?]*)/.exec(text) ?? [0, "site.test", text.split("?")[0]]; [this.host, this.pathname] = [own[1], own[2]]; } }
    var fetch = address => address.includes("broken") ? Promise.reject("no connection") : Promise.resolve({ ok: !address.includes("missing"), status: address.includes("missing") ? 404 : 200 });
    class XMLHttpRequest { open() {} send() { this.work(); } addEventListener(name, work) { this.work = work; } status = 500 }
    class Sound {
        state = "running"; isMarked = true; goes = true; holds = false; began = clock; stood = 0;
        get currentTime() { return this.goes ? clock - this.began : this.stood; }
        addEventListener(name, work) { this.work = work; }
        turn(state, goes) { this.stood = this.currentTime; this.goes = goes; if (goes) this.began = clock - this.stood; if (state != this.state) { this.state = state; this.work?.(); } }
        suspend() { asked.push("suspend"); if (this.state == "interrupted") return new Promise(() => {}); this.isMarked = false; this.turn("suspended", false); return Promise.resolve(); }
        resume() {
            asked.push("resume");
            if (this.holds) return Promise.reject("the device does not start");
            if (this.state == "running" && this.goes) return Promise.resolve();
            const starts = !this.isMarked;
            this.isMarked = true; this.turn("running", starts);
            return Promise.resolve();
        }
    }
    var AudioContext = Sound;
    """#

    /// What the page does in so many seconds. Between two timers all that waits for an answer goes on, as in a browser.
    private func go(_ seconds: Double) {
        let end = page.evaluateScript("clock")!.toDouble() + seconds * 1000
        while page.evaluateScript("next(\(end))")!.toBool() {}
    }
    private func said(_ words: String) -> [String] { page.evaluateScript("said.splice(0)")!.toArray().map { "\($0)" }.filter { $0.hasPrefix(words) } }
    private var asked: [String] { page.evaluateScript("asked")!.toArray().map { "\($0)" } }
    private var sounds: Bool {
        let before = page.evaluateScript("sound.currentTime")!.toDouble()
        go(0.5)
        return page.evaluateScript("sound.state")!.toString() == "running" && page.evaluateScript("sound.currentTime")!.toDouble() > before
    }

    /// Nothing is done to a sound that goes: a music in the middle would have a gap.
    @Test func whatGoesIsLeftAlone() {
        page.evaluateScript("sound.resume()")
        go(60)
        #expect(asked == ["resume"] && sounds)
    }

    /// Each way in which it comes back from the background. It sounds again within a few seconds, without a touch.
    @Test(arguments: [
        ("it says that it runs", "sound.turn('running', false)"), ("suspended", "sound.turn('suspended', false)"), ("interrupted", "sound.turn('interrupted', false)"),
        ("interrupted, and a resume is enough", "sound.turn('interrupted', false); sound.isMarked = false"), ("the site asked for it meanwhile", "sound.turn('interrupted', false); sound.resume()"),
    ]) func itComesBack(_ how: String, _ breaks: String) {
        page.evaluateScript("sound.resume()")
        go(10)
        page.evaluateScript(breaks)
        go(6)
        #expect(sounds)
    }

    /// Opened while the system held all sounds, it never ran: it is brought up all the same.
    @Test func heldFromTheStart() {
        page.evaluateScript("sound.turn('interrupted', false)")
        go(6)
        #expect(sounds)
    }

    /// A call or an alarm holds the sound as long as it lasts. After it, it comes back.
    @Test func afterALongBreak() {
        page.evaluateScript("sound.resume(); sound.turn('interrupted', false); sound.holds = true")
        go(40)
        #expect(!sounds && said("silent") == ["silent: "])
        // WebKit would do it after the break, and stop what has just begun.
        #expect(!asked.contains("suspend"))
        page.evaluateScript("sound.holds = false")
        go(6)
        #expect(sounds && said("sounds") == ["sounds: "])
    }

    /// While the page is not in sight nothing is tried.
    @Test func inTheBackground() {
        page.evaluateScript("sound.resume(); document.hidden = true; sound.turn('interrupted', false)")
        go(30)
        #expect(asked == ["resume"])
    }

    /// What the site stopped itself, as with its button for a pause, stays so.
    @Test func whatTheSiteStoppedStaysSo() {
        page.evaluateScript("sound.resume(); sound.suspend()")
        go(30)
        page.evaluateScript("var isDone = false; pianoSound.wake().then(() => isDone = true)")
        go(0)
        #expect(asked == ["resume", "suspend"] && page.evaluateScript("isDone")!.toBool())
    }

    /// A pedal pressed right after the break: the sound is there before the button is pressed. Where it goes the press does not wait.
    @Test(arguments: [("", 0.0), ("sound.turn('suspended', false)", 0.5), ("sound.turn('interrupted', false)", 0.5)]) func beforeAPress(_ breaks: String, _ within: Double) {
        page.evaluateScript("sound.resume()")
        go(10.5)
        page.evaluateScript(breaks + "; var isDone = false; pianoSound.wake().then(() => isDone = true)")
        go(within)
        #expect(page.evaluateScript("isDone")!.toBool() && sounds)
    }

    /// The same fault a thousand times does not fill the log, and a minute later the next one is told.
    @Test func aFaultWithoutEnd() {
        page.evaluateScript("for (let count = 0; count < 1000; count++) console.error('again')")
        #expect(said("error").count == 60)
        go(60)
        page.evaluateScript("console.error('another')")
        #expect(said("error") == ["error: another"])
    }

    /// The log tells what the site does and what goes wrong, and nothing that stands behind the "?" of an address.
    @Test func whatGoesWrongIsTold() {
        page.evaluateScript("""
        fetch("https://site.test/missing?key=secret"); fetch("https://site.test/broken?key=secret").catch(() => {}); fetch("https://site.test/there");
        const one = new XMLHttpRequest(); one.open("GET", "https://site.test/exercise?key=secret"); one.send();
        console.error("no exercise"); history.pushState(0, 0, "/practice"); history.pushState(0, 0, "/practice");
        listeners.error({ message: "x is undefined", filename: "https://site.test/a.js?secret", lineno: 7 }); listeners.unhandledrejection({ reason: { message: "no answer" } });
        """)
        go(0)
        #expect(said("").sorted() == ["at: /practice", "error: in a promise: no answer", "error: no exercise", "error: x is undefined (site.test/a.js:7)", "load: 404 site.test/missing", "load: 500 site.test/exercise", "load: site.test/broken: no connection"])
    }
}
