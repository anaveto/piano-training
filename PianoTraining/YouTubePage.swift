import SwiftUI
import WebKit

/// YouTube's own page in the app, where the user searches and chooses. Its address tells which video is open, and its player the second it stands at; nothing else of it is read.
@MainActor @Observable
final class YouTube: NSObject, WKNavigationDelegate, WKUIDelegate {
    /// The video whose page is open.
    private(set) var video: String?
    /// Nothing while an advertisement runs.
    private(set) var second: Double?
    private(set) var goesBack = false
    private(set) var goesOn = false
    private(set) var problem: String?
    @ObservationIgnored let web: WKWebView
    @ObservationIgnored private var watched: [NSKeyValueObservation] = []

    override init() {
        let settings = WKWebViewConfiguration()
        settings.allowsInlineMediaPlayback = true
        settings.mediaTypesRequiringUserActionForPlayback = []
        settings.defaultWebpagePreferences.preferredContentMode = .mobile
        #if targetEnvironment(simulator)
        // The Mac's speakers would play it.
        settings.userContentController.addUserScript(WKUserScript(source: "for (const what of ['loadstart', 'play', 'volumechange']) document.addEventListener(what, e => { if (!e.target.muted) e.target.muted = true; }, true)", injectionTime: .atDocumentStart, forMainFrameOnly: false))
        #endif
        web = WKWebView(frame: .zero, configuration: settings)
        super.init()
        web.allowsBackForwardNavigationGestures = true
        (web.navigationDelegate, web.uiDelegate) = (self, self)
        watched = [web.observe(\.canGoBack) { [weak self] web, _ in MainActor.assumeIsolated { self?.goesBack = web.canGoBack } }, web.observe(\.canGoForward) { [weak self] web, _ in MainActor.assumeIsolated { self?.goesOn = web.canGoForward } },
                   web.observe(\.url) { [weak self] web, _ in MainActor.assumeIsolated { self?.went(to: web.url) } }]
    }

    static func results(_ words: String) -> URL { URL(string: "https://m.youtube.com/results")!.appending(queryItems: [URLQueryItem(name: "search_query", value: words)]) }
    static func watch(_ id: String, at start: Double) -> URL { URL(string: "https://m.youtube.com/watch")!.appending(queryItems: [URLQueryItem(name: "v", value: id), URLQueryItem(name: "t", value: "\(Int(start))s")]) }

    private func went(to url: URL?) {
        // The page that asks about cookies has the address of the next one in its own.
        let new = url.flatMap { $0.host()?.hasPrefix("consent.") == true ? nil : Recordings.video(at: $0.absoluteString) }
        guard new != video else { return }
        (video, second) = (new, nil)
        if let new { log.notice("YouTube: video \(new, privacy: .public) is open") }
    }

    /// Asked again and again while the page is open.
    func look() async {
        guard let id = video else { return }
        let now = (try? await web.evaluateJavaScript("(() => { const v = document.querySelector('video'); return v && v.readyState > 0 && !document.querySelector('.ad-showing') ? v.currentTime : null })()") as? NSNumber)?.doubleValue
        if id == video, second.map({ Int($0) }) != now.map({ Int($0) }) { second = now }
    }
    func pause() { web.evaluateJavaScript("document.querySelectorAll('video').forEach(v => v.pause())") }

    // MARK: Whose video it is

    private static let session: URLSession = {
        let own = URLSessionConfiguration.ephemeral
        (own.timeoutIntervalForRequest, own.httpShouldSetCookies) = (10, false)
        own.httpAdditionalHeaders = ["User-Agent": "video-lookup/1.0"]
        return URLSession(configuration: own)
    }()
    /// From the address that YouTube has for programs that show a video (https://oembed.com, "YouTube"); it needs no key. Nothing for a video that YouTube shows only on its own page.
    static func names(_ id: String) async -> (channel: String, title: String)? {
        struct Answer: Decodable { let title: String, author_name: String }
        let address = URL(string: "https://www.youtube.com/oembed")!.appending(queryItems: [URLQueryItem(name: "url", value: "https://www.youtube.com/watch?v=" + id), URLQueryItem(name: "format", value: "json")])
        do {
            let (data, answer) = try await session.data(from: address)
            guard let code = (answer as? HTTPURLResponse)?.statusCode, code == 200 else { log.notice("YouTube: no names for \(id, privacy: .public), \((answer as? HTTPURLResponse)?.statusCode ?? 0)"); return nil }
            let own = try JSONDecoder().decode(Answer.self, from: data)
            return (own.author_name.replacingOccurrences(of: " - Topic", with: ""), own.title)
        } catch { log.error("YouTube: no names for \(id, privacy: .public): \(error, privacy: .public)"); return nil }
    }

    // MARK: The browser

    func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil { view.load(action.request) }
        return nil
    }
    /// Its buttons "Open app" would leave this one.
    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy { ["https", "http", "about", "blob", "data"].contains(action.request.url?.scheme ?? "") ? .allow : .cancel }
    func webView(_ view: WKWebView, didCommit navigation: WKNavigation?) { problem = nil }
    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: Error) {
        log.error("YouTube not reached: \(error, privacy: .public)")
        if (error as NSError).domain == NSURLErrorDomain, (error as NSError).code != NSURLErrorCancelled { problem = error.localizedDescription }
    }
    func webViewWebContentProcessDidTerminate(_ view: WKWebView) { log.error("the browser stopped, the page is loaded again"); view.reload() }
}

/// A search on YouTube, and above it what can be done with the video that is open.
struct YouTubePage<Actions: View>: View {
    let title: String, words: String
    /// The page of a video, in place of the search.
    var opens: URL?
    /// Each choice is kept at once, or one video is taken and the page closes.
    var keeps = true
    @ViewBuilder let actions: (YouTube, String) -> Actions

    @State private var youtube = YouTube()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    if let problem = youtube.problem {
                        Text("YouTube is not reached. \(problem)").fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Try again") { open() }.buttonStyle(.tall)
                    } else if let video = youtube.video { actions(youtube, video) } else { Text("Tap a video to watch it."); Spacer() }
                }
                .font(.title3).lineLimit(2).minimumScaleFactor(0.7)
                .frame(minHeight: 48)
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(Color.card)
                Divider()
                Page(web: youtube.web)
            }
            .onPaper()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if keeps { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } } else { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("Page before", systemImage: "chevron.backward") { youtube.web.goBack() }.disabled(!youtube.goesBack)
                    Button("Page after", systemImage: "chevron.forward") { youtube.web.goForward() }.disabled(!youtube.goesOn)
                    Spacer()
                    Button("Load again", systemImage: "arrow.clockwise") { youtube.web.reload() }
                }
            }
        }
        .presentationSizing(.page)
        .task {
            open()
            while !Task.isCancelled {
                await youtube.look()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        .onDisappear { youtube.pause() }
    }

    private func open() { youtube.web.load(URLRequest(url: opens ?? YouTube.results(words))) }

    private struct Page: UIViewRepresentable {
        let web: WKWebView
        func makeUIView(context: Context) -> WKWebView { web }
        func updateUIView(_ view: WKWebView, context: Context) {}
    }
}

/// Keeps the open video at a piece or a tune, from the second at which the piece begins.
struct VideoChoice: View {
    let page: SideBySide, youtube: YouTube, video: String
    /// The one that was added last.
    let added: (Recordings.Own) -> Void
    @State private var recordings = Recordings.shared
    @State private var isAsking = false
    @State private var leaves = false
    @State private var problem: String?

    private var what: String { page.sheet == nil ? "tune" : "piece" }

    var body: some View {
        let entry = recordings.of(page.place).first { $0.video == video }, hasNotes = entry?.hasNotes == true || page.knows(video)
        if let problem { Text(problem) } else if let entry {
            Label(hasNotes ? "Added, its notes are there" : "Added, from \(YouTube.clock(entry.start ?? 0))", systemImage: "checkmark")
        }
        if entry == nil { Button("Add to this \(what)", systemImage: "plus") { add(at: 0) }.buttonStyle(.main).disabled(isAsking) }
        if !hasNotes, let second = youtube.second, second >= 1 {
            Button("The \(what) begins here (\(YouTube.clock(second)))", systemImage: "flag") { if let entry { recordings.change(entry.id, start: second) } else { add(at: second) } }.buttonStyle(.bordered).monospacedDigit().disabled(isAsking)
        }
        Spacer()
        if let entry {
            Button("Take out", systemImage: "trash", role: .destructive) { if entry.hasNotes { leaves = true } else { recordings.delete(entry.id) } }.buttonStyle(.bordered)
                .confirmationDialog("Take out “\(entry.player)”?", isPresented: $leaves, titleVisibility: .visible) { Button("Take out", role: .destructive) { recordings.delete(entry.id) } } message: { Text("The app keeps no other copy of its notes.") }
        }
    }

    private func add(at start: Double) {
        (isAsking, problem) = (true, nil)
        Task {
            let names = await YouTube.names(video), shown = (youtube.web.title ?? "").replacingOccurrences(of: " - YouTube", with: "")
            do { added(try recordings.choose(video, player: names?.channel ?? (shown.isEmpty ? "YouTube" : shown), title: names?.title ?? shown, place: page.place, hasScore: page.sheet != nil, start: start)) } catch { problem = "The video was not kept: \(error.localizedDescription)" }
            isAsking = false
        }
    }
}

extension YouTube {
    static func clock(_ seconds: Double) -> String { Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: seconds < 3600 ? .minuteSecond : .hourMinuteSecond)) }
}
