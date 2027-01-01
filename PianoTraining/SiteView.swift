import SwiftUI
import WebKit

/// A site with the piano: the pedals press its buttons, and it hears the keys.
struct SiteView: View {
    @Environment(Midi.self) private var midi
    @State private var showsSettings = false
    let own: Site
    private var site: SiteBrowser { .of(own) }

    init(_ own: Site) { self.own = own }

    var body: some View {
        SitePage(view: site.view)
            .overlay {
                if let fault = site.fault {
                    VStack(spacing: 16) {
                        Text(fault).font(.title3).multilineTextAlignment(.center)
                        Button("Try again") { site.open() }.buttonStyle(.main)
                    }
                    .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.paper)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    if midi.connected == nil { Text("Keyboard disconnected").font(.title3).foregroundStyle(.secondary).padding(8).frame(maxWidth: .infinity) }
                    if site.isSilent {
                        HStack(spacing: 16) {
                            Text("The page has lost its sound, and an exercise may not start.")
                            Button("Load it again") { site.open() }.buttonStyle(.tall)
                        }
                        .font(.title3).padding(8).frame(maxWidth: .infinity)
                    }
                }
                .background(Color.paper)
            }
            .toolbar {
                Button("Load the page again", systemImage: "arrow.clockwise") { site.open() }
                SettingsButton(shows: $showsSettings)
            }
            .sheet(isPresented: $showsSettings) { SettingsMenu(page: "Pedals") }
            .sheet(isPresented: Binding { site.second != nil } set: { if !$0 { site.closeSecond() } }) {
                NavigationStack {
                    if let second = site.second { SitePage(view: second).navigationTitle(site.owner).navigationBarTitleDisplayMode(.inline).toolbar { Button("Close") { site.closeSecond() } } }
                }
            }
            .onActs { acts in
                let all = own.acts.filter(acts.contains)
                if !all.isEmpty, !showsSettings, site.second == nil { site.press(all) }
                return !all.isEmpty
            }
            .onChange(of: midi.connected?.name, initial: true) { site.keyboard = midi.connected?.name }
            .onAppear {
                midi.onKey = { key, isDown, time, force in site.send([isDown ? 0x90 : 0x80, key, force], at: time) }
                midi.onSustain = { site.send([0xB0, 64, $0 ? 127 : 0], at: $1) }
                // Nobody touches the screen while playing.
                UIApplication.shared.isIdleTimerDisabled = true
            }
            .onDisappear {
                (midi.onKey, midi.onSustain) = (nil, nil)
                UIApplication.shared.isIdleTimerDisabled = false
            }
    }
}

private struct SitePage: UIViewRepresentable {
    let view: WKWebView
    func makeUIView(context: Context) -> WKWebView { view }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

/// The site stays open while the app runs: whoever comes back finds the exercise that was left.
@MainActor @Observable final class SiteBrowser: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    private static var all: [Site: SiteBrowser] = [:]
    static func of(_ site: Site) -> SiteBrowser {
        if let own = all[site] { return own }
        let new = SiteBrowser(site)
        all[site] = new
        return new
    }
    /// As after a new start of the app.
    static func close() { all = [:] }

    let site: Site
    private(set) var fault: String?
    /// Its sound did not come back by itself (SiteSound.swift): only loaded again it has one.
    private(set) var isSilent = false
    /// What the site opened as a window of its own. It lies over the page until one of them closes it.
    private(set) var second: WKWebView?
    /// Whose page is in it: nobody writes a password without seeing that.
    private(set) var owner = ""
    /// The name of the one that is connected.
    @ObservationIgnored var keyboard: String? { didSet { tellKeyboard() } }
    @ObservationIgnored private var presses = SitePress()
    @ObservationIgnored private(set) lazy var view: WKWebView = {
        let setup = WKWebViewConfiguration()
        setup.allowsInlineMediaPlayback = true
        if let browser = site.browser { setup.applicationNameForUserAgent = browser }
        // The pedal is no touch: without this the exercise that it starts would have no sound.
        setup.mediaTypesRequiringUserActionForPlayback = []
        setup.userContentController.addUserScript(WKUserScript(source: Self.midi, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
        setup.userContentController.addUserScript(WKUserScript(source: SiteSound.script, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
        setup.userContentController.add(self, contentWorld: .page, name: "site")
        setup.userContentController.addUserScript(WKUserScript(source: buttons, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
        let view = WKWebView(frame: .zero, configuration: setup)
        (view.navigationDelegate, view.uiDelegate, view.allowsBackForwardNavigationGestures) = (self, self, true)
        Task { open() }
        return view
    }()

    private init(_ site: Site) { self.site = site }

    func open() {
        log.notice("\(self.site.name, privacy: .public): loaded anew")
        (fault, isSilent, second) = (nil, false, nil)
        view.load(URLRequest(url: view.url ?? site.page))
    }

    /// Gone by hand: the page that opened it sees that it is closed.
    func closeSecond() { second = nil }

    // MARK: The pedals

    /// `acts`: those of this site that the pedal stands for.
    func press(_ acts: [Act], at now: Double = Clock.now) {
        guard presses.takes(acts, at: now) else { return log.notice("\(self.site.name, privacy: .public): pressed twice, counts once") }
        Task {
            // What the button begins waits for the sound.
            _ = try? await view.callAsyncJavaScript("await pianoSound.wake()", contentWorld: .page)
            let all = (try? await ask("piano.found()") as? String).flatMap { try? JSONDecoder().decode([SitePress.Found].self, from: Data($0.utf8)) } ?? [], place = SitePress.place(acts, all)
            if let place { _ = try? await ask("piano.press(\(place))") }
            log.notice("\(self.site.name, privacy: .public): \(all.map { "\($0.act.rawValue)\($0.isInSight ? "" : " out of sight")" }, privacy: .public) on the page, \(place.map { "pressed \(all[$0].act.rawValue)" } ?? "no \(acts.map(\.rawValue))", privacy: .public)")
            // What it is called there, should it be there under another name.
            if place == nil { await tellButtons("") }
            // What came of it.
            try? await Task.sleep(for: .seconds(3))
            await tellButtons(" after 3 s")
        }
    }

    private func tellButtons(_ when: String) async { if let names = try? await ask("piano.names()") as? String { log.notice("\(self.site.name, privacy: .public): its buttons\(when, privacy: .public) are \(names, privacy: .public)") } }

    /// In a world of its own, which the site does not see. What is asked from here counts as a touch, so that the site may begin its sound.
    private func ask(_ words: String) async throws -> Any? { try await view.evaluateJavaScript(words, in: nil, contentWorld: .defaultClient) }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) { tell(message.body as? [String] ?? []) }

    /// What its sound does and what goes wrong in it.
    private func tell(_ said: [String]) {
        guard said.count == 2 else { return }
        if said[0] == "silent" { isSilent = true } else if said[0] == "sounds" { isSilent = false }
        log.notice("\(self.site.name, privacy: .public), \(said[0], privacy: .public): \(said[1], privacy: .public)")
    }

    // MARK: The keys

    func send(_ message: [Int], at time: Double) { view.evaluateJavaScript("pianoTraining.play(\(message), \(max(0, Clock.now - time) * 1000))") }

    private func tellKeyboard() {
        let name = keyboard.flatMap { try? JSONEncoder().encode($0) }.map { String(decoding: $0, as: UTF8.self) } ?? "null"
        view.evaluateJavaScript("pianoTraining.connect(\(name))")
    }

    // MARK: The browser

    func webView(_ view: WKWebView, didCommit navigation: WKNavigation?) {
        guard view === self.view else {
            owner = view.url?.host() ?? ""
            return log.notice("\(self.site.name, privacy: .public): \(self.owner, privacy: .public) opens in a second window")
        }
        log.notice("\(self.site.name, privacy: .public): \(view.url?.path() ?? "?") opens")
        (fault, isSilent) = (nil, false)
        tellKeyboard()
    }
    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: Error) {
        log.error("\(self.site.name, privacy: .public): not reached, \(error)")
        // One that another page took the place of is none.
        if (error as? URLError)?.code != .cancelled, (error as NSError).domain == NSURLErrorDomain { (fault, second) = (error.localizedDescription, nil) }
    }
    func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
        log.error("\(self.site.name, privacy: .public): the browser stopped, the page is loaded again")
        view.reload()
    }
    /// A link that would open another window opens here. What a script opens gets a window of its own, which speaks with the page that it came from: so "Continue with Google", "Apple" and "Facebook" hand over who has signed in.
    func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard view === self.view, action.navigationType == .other else {
            if action.targetFrame == nil { view.load(action.request) }
            return nil
        }
        // Nothing that the app adds to the site reaches the page of another one, where a password is written. WebKit loads the address by itself.
        configuration.userContentController = WKUserContentController()
        let second = WKWebView(frame: .zero, configuration: configuration)
        (second.navigationDelegate, second.uiDelegate) = (self, self)
        (self.second, owner) = (second, "")
        return second
    }
    func webViewDidClose(_ view: WKWebView) { if view === second { second = nil } }
    func webView(_ view: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        type == .microphone && (origin.host == site.host || origin.host.hasSuffix(".\(site.host)")) ? .grant : .prompt
    }

    // MARK: What is added to the site

    /// Finds the buttons by what they are called or where they stand, each by its innermost part: one that is covered, grey or hidden cannot be pressed by hand either.
    private var buttons: String {
        let all = site.buttons.map { #"{ act: "\#($0.act.rawValue)", called: /^(\#($0.called))$/, at: "\#($0.at ?? "")", keyed: "\#($0.key?.at ?? "")", key: \#($0.key?.number ?? 0) }"# }
        return "const buttons = [\(all.joined(separator: ", "))];" + Self.finding
    }
    private static let finding = #"""
    var piano = (() => {
        const says = one => [one.value, one.textContent, one.getAttribute("aria-label"), one.title].map(text => String(text ?? "").replace(/\s+/g, " ").trim().toLowerCase());
        const is = (one, { called, at, keyed }) => at && one.matches(at) || keyed && one.matches(keyed) || says(one).some(text => called.test(text));
        const isFree = one => one.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true }) && !one.closest(":disabled, [aria-disabled=true], [inert]");
        // true or false: in sight or not; null: something lies over it.
        const sight = one => {
            const box = one.getBoundingClientRect(), x = box.x + box.width / 2, y = box.y + box.height / 2;
            if (!box.width || !box.height) return null;
            if (x < 0 || y < 0 || x >= innerWidth || y >= innerHeight) return false;
            const top = document.elementFromPoint(x, y);
            return top && (one.contains(top) || top.contains(one)) ? true : null;
        };
        let all = [];
        return {
            found() {
                const parts = [...document.querySelectorAll("body *")].filter(one => one instanceof HTMLElement && one.childElementCount < 6);
                all = buttons.flatMap(button => {
                    const named = parts.filter(one => is(one, button));
                    return named.filter(one => !named.some(other => other !== one && one.contains(other)) && isFree(one)).map(one => ({ ...button, one, isInSight: sight(one) }));
                }).filter(({ isInSight }) => isInSight !== null);
                return JSON.stringify(all.map(({ act, isInSight }) => ({ act, isInSight })));
            },
            press(place) {
                const { one, keyed, key } = all[place];
                if (!keyed || !one.matches(keyed)) return one.click();
                for (const type of ["keydown", "keyup"]) document.body.dispatchEvent(new KeyboardEvent(type, { key: String.fromCharCode(key), keyCode: key, which: key, bubbles: true, cancelable: true }));
            },
            names() { return [...document.querySelectorAll("button, a, [role=button], input[type=button], input[type=submit]")].filter(isFree).slice(0, 40).map(one => (says(one).find(text => text) ?? "." + one.className).slice(0, 30)).join(" | "); }
        };
    })();
    """#

    /// Web MIDI (https://www.w3.org/TR/webmidi/), which iPadOS does not have: one input, the keyboard that the app is connected to.
    private static let midi = #"""
    (() => {
        const port = (type, more) => {
            const own = Object.assign(new EventTarget(), more);
            for (const name of type) { own["on" + name] = null; own.addEventListener(name, event => own["on" + name]?.(event)); }
            return own;
        };
        const input = port(["midimessage", "statechange"], {
            id: "piano", type: "input", manufacturer: "", name: "", version: "", state: "disconnected", connection: "closed",
            open() { return turn("open"); }, close() { return turn("closed"); }
        });
        const access = port(["statechange"], { inputs: new Map(), outputs: new Map(), sysexEnabled: false });
        const tell = () => { for (const one of [input, access]) one.dispatchEvent(Object.assign(new Event("statechange"), { port: input })); };
        // That it was opened is told, too, before the promise is kept: Piano Marvel looks for the keyboard only then.
        const turn = connection => {
            if (input.connection != connection) { input.connection = connection; tell(); }
            return Promise.resolve(input);
        };
        let told, first = new Promise(done => told = done);
        // It waits for the app's first word: a site looks at the inputs once, and may not look again.
        navigator.requestMIDIAccess = () => first.then(() => access);
        window.pianoTraining = {
            connect(name) {
                const state = name === null ? "disconnected" : "connected", isNew = state != input.state || name !== null && name != input.name;
                input.state = state;
                if (name === null) access.inputs.delete(input.id); else { input.name = name; access.inputs.set(input.id, input); }
                told();
                if (isNew) tell();
            },
            play(bytes, ago) {
                const event = Object.assign(new Event("midimessage"), { data: new Uint8Array(bytes) });
                Object.defineProperty(event, "timeStamp", { value: performance.now() - ago });
                input.dispatchEvent(event);
            }
        };
    })();
    """#
}
