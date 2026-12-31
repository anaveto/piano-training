import SwiftUI
import WebKit

/// YouTube's own player, as its rules ask: seen while it plays, with its own signs and controls. The app starts, stops and seeks it and takes nothing out of it.
@MainActor @Observable
final class Video: NSObject, WKScriptMessageHandler {
    private(set) var isReady = false
    private(set) var isPlaying = false
    private(set) var problem: String?
    @ObservationIgnored let web: WKWebView
    @ObservationIgnored private var shown: String?
    @ObservationIgnored private var wanted: (from: Double, to: Double?)?
    @ObservationIgnored private var pace = 1.0
    @ObservationIgnored var onEnd: (() -> Void)?

    /// In the simulator the Mac's speakers would play it.
    #if targetEnvironment(simulator)
    private static let isMute = true
    #else
    private static let isMute = false
    #endif

    override init() {
        let settings = WKWebViewConfiguration()
        settings.allowsInlineMediaPlayback = true
        settings.mediaTypesRequiringUserActionForPlayback = []
        web = WKWebView(frame: .zero, configuration: settings)
        super.init()
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        settings.userContentController.add(Weak(self), name: "video")
    }

    /// Shows a video, not yet playing, from a second on.
    func show(_ id: String, at start: Double) {
        guard shown != id else { return }
        (shown, isReady, isPlaying, problem) = (id, false, false, nil)
        let page = """
        <!doctype html><meta name="viewport" content="width=device-width, initial-scale=1"><style>html,body,#v{margin:0;width:100%;height:100%;background:transparent}</style><div id="v"></div>
        <script>
        let p, end = null, say = (what, more) => webkit.messageHandlers.video.postMessage({what: what, more: more ?? null});
        function onYouTubeIframeAPIReady() { p = new YT.Player('v', {videoId: '\(id)', width: '100%', height: '100%', playerVars: {playsinline: 1, rel: 0, mute: \(Self.isMute ? 1 : 0), start: \(Int(start))},
          events: {onReady: () => say('ready', p.getDuration()), onStateChange: e => say('state', e.data), onError: e => say('error', e.data)}}); }
        setInterval(() => { if (end !== null && p && p.getCurrentTime && p.getCurrentTime() >= end) { end = null; p.pauseVideo(); say('end', p.getCurrentTime()); } }, 40);
        function pace(r) { const all = p.getAvailablePlaybackRates(); p.setPlaybackRate(all.reduce((a, b) => Math.abs(b - r) < Math.abs(a - r) ? b : a)); }
        function passage(a, b) { end = null; p.seekTo(a, true); p.playVideo(); setTimeout(() => { end = b; say('at', p.getCurrentTime()); }, 400); }
        </script><script src="https://www.youtube.com/iframe_api" onerror="say('error', 0)"></script>
        """
        web.loadHTMLString(page, baseURL: URL(string: "https://\((Bundle.main.bundleIdentifier ?? "app.piano").lowercased())"))
    }

    /// Plays from a second to another; without an end, on.
    func play(from: Double, to: Double? = nil) {
        guard isReady else { wanted = (from, to); return }
        web.evaluateJavaScript("passage(\(from), \(to.map { "\($0)" } ?? "null"))")
    }
    /// The second it stands at.
    func now() async -> Double? { (try? await web.evaluateJavaScript("p && p.getCurrentTime ? p.getCurrentTime() : null") as? NSNumber)?.doubleValue }
    /// Whose channel shows it, and what it is called there.
    func names() async -> (channel: String, title: String)? {
        guard let own = try? await web.evaluateJavaScript("p && p.getVideoData ? [p.getVideoData().author || '', p.getVideoData().title || ''] : null") as? [String], own.count == 2 else { return nil }
        return (own[0].replacingOccurrences(of: " - Topic", with: ""), own[1])
    }
    /// The video that an address names: "https://www.youtube.com/watch?v=…", "https://youtu.be/…".
    nonisolated static func id(_ address: String) -> String? {
        guard let own = address.firstMatch(of: #/(?:youtu\.be\/|youtube(?:-nocookie)?\.com\/(?:watch\?(?:[^ ]*&)?v=|shorts\/|live\/|embed\/))([A-Za-z0-9_-]{11})(?![A-Za-z0-9_-])/#) else { return nil }
        return String(own.1)
    }
    /// Of its own tempo; YouTube has steps of its own, and the nearest is taken.
    func pace(_ share: Double) {
        pace = share
        if isReady { web.evaluateJavaScript("pace(\(share))") }
    }
    func pause() { wanted = nil; web.evaluateJavaScript("if (p && p.pauseVideo) { end = null; p.pauseVideo(); }") }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let what = body["what"] as? String else { return }
        let more = (body["more"] as? NSNumber)?.doubleValue
        log.notice("video \(self.shown ?? "-", privacy: .public) \(what, privacy: .public) \(more ?? -1)")
        switch what {
        case "ready":
            isReady = true
            if pace != 1 { pace(pace) }
            if let own = wanted { wanted = nil; play(from: own.from, to: own.to) }
        case "state":
            let was = isPlaying
            isPlaying = more == 1
            if was, !isPlaying, more == 0 { onEnd?() }
        case "end": isPlaying = false; onEnd?()
        case "error":
            isPlaying = false
            problem = switch Int(more ?? 0) {
            case 100: "This video is no longer on YouTube."
            case 101, 150: "YouTube does not show this video here."
            default: "The video needs the internet."
            }
        default: break
        }
    }

    /// The web view keeps what it tells; this one lets go of the page.
    private final class Weak: NSObject, WKScriptMessageHandler {
        weak var target: Video?
        init(_ target: Video) { self.target = target }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) { target?.userContentController(controller, didReceive: message) }
    }
}

struct VideoView: UIViewRepresentable {
    let video: Video
    func makeUIView(context: Context) -> WKWebView { video.web }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
