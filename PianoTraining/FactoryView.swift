import SwiftUI
import WebKit

/// Sight Reading Factory, the site, with the piano: the pedal that starts and pauses elsewhere presses "Start" and "Next" on it, and the site hears the keys.
struct FactoryView: View {
    @Environment(Midi.self) private var midi
    @State private var showsSettings = false
    private var site: FactorySite { .shared }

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
            .onPedal { if !showsSettings { site.press() } }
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
@MainActor @Observable final class FactorySite: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    static var shared = FactorySite()
    private(set) var fault: String?
    /// Its sound did not come back by itself (SiteSound.swift): only loaded again it has one.
    private(set) var isSilent = false
    /// The name of the one that is connected.
    @ObservationIgnored var keyboard: String? { didSet { tellKeyboard() } }
    @ObservationIgnored private var press = FactoryPress()
    @ObservationIgnored private(set) lazy var view: WKWebView = {
        let setup = WKWebViewConfiguration()
        setup.allowsInlineMediaPlayback = true
        // The pedal is no touch: without this the exercise that it starts would have no sound.
        setup.mediaTypesRequiringUserActionForPlayback = []
        setup.userContentController.addUserScript(WKUserScript(source: Self.midi, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
        setup.userContentController.addUserScript(WKUserScript(source: SiteSound.script, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
        setup.userContentController.add(self, contentWorld: .page, name: "site")
        setup.userContentController.addUserScript(WKUserScript(source: Self.buttons, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
        setup.userContentController.add(self, contentWorld: .defaultClient, name: "pressed")
        let view = WKWebView(frame: .zero, configuration: setup)
        (view.navigationDelegate, view.uiDelegate, view.allowsBackForwardNavigationGestures) = (self, self, true)
        Task { open() }
        return view
    }()

    func open() {
        log.notice("Sight Reading Factory: loaded anew")
        (fault, isSilent) = (nil, false)
        view.load(URLRequest(url: view.url ?? URL(string: "https://www.sightreadingfactory.com/sight-reading")!))
    }

    // MARK: The pedal

    func press(at now: Double = Clock.now) {
        guard press.takes(at: now) else { return log.notice("Sight Reading Factory: pressed twice, counts once") }
        Task {
            // What the button begins waits for the sound.
            _ = try? await view.callAsyncJavaScript("await pianoSound.wake()", contentWorld: .page)
            let all = (try? await ask("factory.found()") as? String).flatMap { try? JSONDecoder().decode([FactoryPress.Found].self, from: Data($0.utf8)) } ?? []
            let way = press.way(all)
            switch way {
            case .button(let place): _ = try? await ask("factory.press(\(place))")
            case .key:
                press.last = .next
                _ = try? await ask("factory.next()")
            }
            log.notice("Sight Reading Factory: \(all.map { "\($0.button)\($0.isInSight ? "" : " out of sight")" }) on the page, pressed \(way)")
            if way == .key { await tellButtons("") }
            // What came of it.
            try? await Task.sleep(for: .seconds(3))
            await tellButtons(" after 3 s")
        }
    }

    private func tellButtons(_ when: String) async { if let names = try? await ask("factory.names()") as? String { log.notice("Sight Reading Factory: its buttons\(when, privacy: .public) are \(names, privacy: .public)") } }

    /// In a world of its own, which the site does not see. What is asked from here counts as a touch, so that the site may begin its sound.
    private func ask(_ words: String) async throws -> Any? { try await view.evaluateJavaScript(words, in: nil, contentWorld: .defaultClient) }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "site" { return tell(message.body as? [String] ?? []) }
        press.last = (message.body as? String).flatMap(FactoryPress.Button.init) ?? press.last
    }

    /// What its sound does and what goes wrong in it.
    private func tell(_ said: [String]) {
        guard said.count == 2 else { return }
        if said[0] == "silent" { isSilent = true } else if said[0] == "sounds" { isSilent = false }
        log.notice("Sight Reading Factory, \(said[0], privacy: .public): \(said[1], privacy: .public)")
    }

    // MARK: The keys

    func send(_ message: [Int], at time: Double) { view.evaluateJavaScript("pianoTraining.play(\(message), \(max(0, Clock.now - time) * 1000))") }

    private func tellKeyboard() {
        let name = keyboard.flatMap { try? JSONEncoder().encode($0) }.map { String(decoding: $0, as: UTF8.self) } ?? "null"
        view.evaluateJavaScript("pianoTraining.connect(\(name))")
    }

    // MARK: The browser

    func webView(_ view: WKWebView, didCommit navigation: WKNavigation?) {
        log.notice("Sight Reading Factory: \(view.url?.path() ?? "?") opens")
        (fault, isSilent, press.last) = (nil, false, nil)
        tellKeyboard()
    }
    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: Error) {
        log.error("Sight Reading Factory: not reached, \(error)")
        // One that another page took the place of is none.
        if (error as? URLError)?.code != .cancelled, (error as NSError).domain == NSURLErrorDomain { fault = error.localizedDescription }
    }
    func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
        log.error("Sight Reading Factory: the browser stopped, the page is loaded again")
        view.reload()
    }
    // A link that would open another window opens here.
    func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil { view.load(action.request) }
        return nil
    }
    func webView(_ view: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        type == .microphone && (origin.host == "sightreadingfactory.com" || origin.host.hasSuffix(".sightreadingfactory.com")) ? .grant : .prompt
    }

    // MARK: What is added to the site

    /// Finds the two buttons by what they are called, each by its innermost part: a button that is covered, grey or hidden cannot be pressed by hand either.
    private static let buttons = #"""
    var factory = (() => {
        const words = { start: /^start( (now|exercise|recording|assessment))?$/, next: /^next( (exercise|example|piece))?$/ };
        const says = one => [one.value, one.textContent, one.getAttribute("aria-label"), one.title].map(text => String(text ?? "").replace(/\s+/g, " ").trim().toLowerCase());
        const kind = one => Object.keys(words).find(name => says(one).some(text => words[name].test(text)));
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
        addEventListener("click", event => {
            for (let one = event.target; one instanceof HTMLElement && one.childElementCount < 6; one = one.parentElement) {
                const name = kind(one);
                if (name) return webkit.messageHandlers.pressed.postMessage(name);
            }
        }, true);
        return {
            found() {
                const named = [...document.querySelectorAll("body *")].filter(one => one instanceof HTMLElement && one.childElementCount < 6 && kind(one));
                const seen = named.filter(one => !named.some(other => other !== one && one.contains(other)) && isFree(one)).map(one => [one, sight(one)]).filter(([, isInSight]) => isInSight !== null);
                all = seen.map(([one]) => one);
                return JSON.stringify(seen.map(([one, isInSight]) => ({ button: kind(one), isInSight })));
            },
            press(place) { all[place].click(); },
            // The site's own shortcut for the next exercise.
            next() {
                const key = { key: "n", code: "KeyN", bubbles: true, cancelable: true };
                for (const [type, number] of [["keydown", 78], ["keypress", 110], ["keyup", 78]]) (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent(type, { ...key, keyCode: number, which: number, charCode: type == "keypress" ? number : 0 }));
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
            open() { this.connection = "open"; return Promise.resolve(this); }, close() { this.connection = "closed"; return Promise.resolve(this); }
        });
        const access = port(["statechange"], { inputs: new Map(), outputs: new Map(), sysexEnabled: false });
        let told, first = new Promise(done => told = done);
        // It waits for the app's first word: a site looks at the inputs once, and may not look again.
        navigator.requestMIDIAccess = () => first.then(() => access);
        window.pianoTraining = {
            connect(name) {
                const state = name === null ? "disconnected" : "connected", isNew = state != input.state || name !== null && name != input.name;
                input.state = state;
                if (name === null) access.inputs.delete(input.id); else { input.name = name; access.inputs.set(input.id, input); }
                told();
                if (isNew) for (const one of [input, access]) one.dispatchEvent(Object.assign(new Event("statechange"), { port: input }));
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
