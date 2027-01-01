import SwiftUI
import WebKit

/// The way to a score that is not in the app yet: every place that may have it, the words that are looked for, and the file that the user takes there.
struct ScoreFinder: View {
    let player: Player
    /// The piece with the notes that came in, ready in Pieces.
    let done: (Work) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var desk: FinderDesk
    @State private var web: Web

    init(_ piece: ScorePiece, at place: ScorePlace, player: Player, done: @escaping (Work) -> Void) {
        (self.player, self.done) = (player, done)
        let web = Web()
        _web = State(initialValue: web)
        _desk = State(initialValue: FinderDesk(piece, at: place) { web.view.load(URLRequest(url: $0)) })
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                bar
                Divider()
                if desk.address != nil { Browser(web: web) { if let work = desk.take($0) { finish(work) } } failed: { desk.problem = $0 } seen: { desk.seen($0, at: web.view.url) } } else if desk.place == .archive { archived } else { listed }
            }
            .onPaper()
            .navigationTitle(desk.piece.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                if desk.address != nil {
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("Page before", systemImage: "chevron.backward") { web.view.goBack() }.disabled(!web.goesBack)
                        Button("Page after", systemImage: "chevron.forward") { web.view.goForward() }.disabled(!web.goesOn)
                        Spacer()
                        Button("Load again", systemImage: "arrow.clockwise") { web.view.reload() }
                    }
                }
            }
            .alert("Not taken", isPresented: Binding { desk.problem != nil } set: { if !$0 { desk.problem = nil } }) {} message: { Text(desk.problem ?? "") }
            .navigationDestination(item: $desk.pages) { Same(ScorePages(taken: $0, player: player, close: { dismiss() }) { finish($0) }) }
        }
        .onAppear { desk.appear() }
        .onChange(of: desk.place) { desk.begin() }
    }

    // MARK: Place and words

    private var bar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Picker("Place", nil, selection: $desk.place) { ForEach(ScorePlace.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.menu).labelsHidden().fixedSize()
                TextField("Words", text: $desk.text).textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.search).onSubmit { desk.search(desk.text) }
                    .overlay(alignment: .trailing) { if !desk.text.isEmpty { Button("Empty the field", systemImage: "xmark.circle.fill") { desk.text = "" }.labelStyle(.iconOnly).foregroundStyle(.secondary).frame(width: 44, height: 44) } }
                Menu("Other words", systemImage: "text.magnifyingglass") { ForEach(desk.words.ways, id: \.self) { way in Button(way) { desk.search(way) } } }.labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                Button("Search") { desk.search(desk.text) }.buttonStyle(.tall)
            }
            .font(.title3)
            if let failed = desk.failed { Text(failed).foregroundStyle(.fairText) }
            Text(desk.place.about).foregroundStyle(.secondary)
        }
        .font(.body)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(Color.card)
    }

    // MARK: IMSLP

    private var listed: some View {
        PaperList {
            if !desk.known.isEmpty {
                Section { ForEach(desk.known, id: \.page) { one in Button { desk.show(FinderDesk.address(one.page)) } label: { Named(Words(one.title, one.composer), stacked: true) } } } header: { Text("Pages with such a name") }
            }
            Section { Button("Search at IMSLP for “\(desk.text)”", systemImage: "magnifyingglass") { desk.search(desk.text) } } footer: { Text("IMSLP asks first whether a person is there: tap “Start Verification”.") }
        }
        .font(.title3)
    }

    // MARK: Internet Archive

    private var archived: some View {
        let archive = desk.archive
        return PaperList {
            switch archive.state {
            case .asking: HStack(spacing: 12) { ProgressView(); Text("Searching") }
            case .failed(let why): Text(why).foregroundStyle(.secondary); Button("Search again") { desk.search(desk.text) }
            case .found(let all):
                if all.isEmpty { Text("Nothing was found. Try other words above, or another place.").foregroundStyle(.secondary) }
                ForEach(all) { one in
                    Button { archive.open(one) { desk.load($0, of: one) } } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(one.title)
                                Text([one.composer, one.year, one.pages.map { counted($0, "page") } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                                if let other = one.other { Text("Its file is named “\(other)”: it may be another piece. Look at the pages before you print.").font(.body).foregroundStyle(.fairText) }
                            }
                            Spacer()
                            if archive.loading == one.id { ProgressView() }
                        }
                    }
                    if archive.opened?.id == one.id, archive.files.count != 1 {
                        if archive.files.isEmpty { Text("It has no PDF.").foregroundStyle(.secondary).padding(.leading, 24) }
                        ForEach(archive.files) { file in Button { desk.load(file, of: one) } label: { Named(Words(file.name, file.size.map { Int64($0).formatted(.byteCount(style: .file)) }), stacked: true) }.padding(.leading, 24) }
                    }
                }
            }
        }
        .font(.title3)
        .disabled(archive.loading != nil)
    }

    // MARK: The file

    private func finish(_ work: Work) {
        done(work)
        dismiss()
    }
}

/// The page of the browser, and whether there is one before and after it.
@MainActor @Observable private final class Web {
    private(set) var goesBack = false
    private(set) var goesOn = false
    @ObservationIgnored private var watched: [NSKeyValueObservation] = []
    /// The title of a page, as soon as it has one.
    @ObservationIgnored var titled: (String) -> Void = { _ in }
    /// Made once it is seen.
    @ObservationIgnored private(set) lazy var view: WKWebView = {
        let view = WKWebView()
        watched = [view.observe(\.canGoBack) { [weak self] view, _ in MainActor.assumeIsolated { self?.goesBack = view.canGoBack } }, view.observe(\.canGoForward) { [weak self] view, _ in MainActor.assumeIsolated { self?.goesOn = view.canGoForward } },
                   view.observe(\.title) { [weak self] view, _ in MainActor.assumeIsolated { if let title = view.title, !title.isEmpty { self?.titled(title) } } }]
        return view
    }()
}

/// A web page whose downloads come to the app.
private struct Browser: UIViewRepresentable {
    let web: Web
    let take: (URL) -> Void
    let failed: (String) -> Void
    /// The title and the text of each page.
    let seen: (String) -> Void

    func makeUIView(context: Context) -> WKWebView {
        let view = web.view
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        web.titled = seen
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) { (context.coordinator.owner, web.titled) = (self, seen) }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
        var owner: Browser
        private var files: [ObjectIdentifier: URL] = [:]
        init(_ owner: Browser) { self.owner = owner }

        // A link that would open another window opens here.
        func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if action.targetFrame == nil { view.load(action.request) }
            return nil
        }
        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy { action.shouldPerformDownload ? .download : .allow }
        /// A score is taken, not shown.
        func webView(_ view: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
            let type = response.response.mimeType ?? "", name = response.response.suggestedFilename ?? ""
            let isTaken = FinderDesk.takes(type, name, isMain: response.isForMainFrame, canShow: response.canShowMIMEType)
            if isTaken { log.notice("\(name), \(type), \(response.response.expectedContentLength) bytes, from \(response.response.url?.host() ?? "?"): is taken") }
            return isTaken ? .download : .allow
        }
        func webView(_ view: WKWebView, didFinish navigation: WKNavigation?) {
            Task { if let text = try? await view.evaluateJavaScript("document.body.innerText.slice(0, 20000)") as? String { owner.seen(text) } }
        }
        func webView(_ view: WKWebView, didCommit navigation: WKNavigation?) { log.notice("page of \(view.url?.host() ?? "?") opens") }
        /// A page that is not reached is told, except where another one or a file took its place.
        func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: Error) {
            let (kind, code) = ((error as NSError).domain, (error as NSError).code)
            log.error("page not reached: \(kind) \(code), \(error.localizedDescription)")
            if FinderDesk.isFault(error as NSError) { owner.failed(error.localizedDescription) }
        }
        func webViewWebContentProcessDidTerminate(_ view: WKWebView) { log.error("the browser stopped, the page is loaded again"); view.reload() }
        func webView(_ view: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
        func webView(_ view: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }

        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename name: String) async -> URL? {
            let folder = URL.temporaryDirectory.appending(path: UUID().uuidString), file = folder.appending(path: name)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            files[ObjectIdentifier(download)] = file
            log.notice("\(name): loading")
            return file
        }
        func downloadDidFinish(_ download: WKDownload) { if let file = files.removeValue(forKey: ObjectIdentifier(download)) { owner.take(file) } }
        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            log.error("download failed: \(error)")
            owner.failed(error.localizedDescription)
        }
    }
}
