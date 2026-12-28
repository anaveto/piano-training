import PDFKit
import SwiftUI
import WebKit

/// The way to a score that is not in the app yet: every place that may have it, the words that are looked for, and the file that the user takes there.
struct ScoreFinder: View {
    let piece: ScorePiece, words: ScoreWords
    let player: Player
    /// The piece with the notes that came in, ready in Pieces.
    let done: (Work) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var place: ScorePlace
    @State private var text = ""
    /// What the web view shows; nothing: the app's own list stands there.
    @State private var address: URL?
    /// The words that were looked for last, and those that found nothing before them.
    @State private var asked = ""
    @State private var vain: [String] = []
    @State private var web = Web()
    @State private var problem: String?
    @State private var pages: Taken?
    /// The pages at IMSLP whose names fit.
    @State private var known: [(title: String, composer: String, page: String)] = []
    @State private var archive = ArchiveSearch()

    static func address(_ page: String) -> URL { URL(string: "https://imslp.org/wiki/" + (page.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "")) ?? URL(string: "https://imslp.org")! }

    init(_ piece: ScorePiece, at place: ScorePlace, player: Player, done: @escaping (Work) -> Void) {
        (self.piece, self.player, self.done, words) = (piece, player, done, ScoreWords(title: piece.title, composer: piece.composer))
        _place = State(initialValue: place)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                bar
                Divider()
                if address != nil { Browser(web: web) { take($0) } failed: { problem = $0 } seen: { seen($0) } } else if place == .archive { archived } else { listed }
            }
            .background(Color.paper)
            .navigationTitle(piece.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                if address != nil {
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("Page before", systemImage: "chevron.backward") { web.view.goBack() }.disabled(!web.goesBack)
                        Button("Page after", systemImage: "chevron.forward") { web.view.goForward() }.disabled(!web.goesOn)
                        Spacer()
                        Button("Load again", systemImage: "arrow.clockwise") { web.view.reload() }
                    }
                }
            }
            .alert("Not taken", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {} message: { Text(problem ?? "") }
            .navigationDestination(item: $pages) { ScorePages(taken: $0, player: player, close: { dismiss() }) { finish($0) } }
        }
        .onAppear { if text.isEmpty { text = words.ways.first ?? ""; begin() } }
        .onChange(of: place) { begin() }
    }

    // MARK: Place and words

    private var bar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Picker("Place", nil, selection: $place) { ForEach(ScorePlace.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.menu).labelsHidden().fixedSize()
                TextField("Words", text: $text).textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.search).onSubmit { search(text) }
                    .overlay(alignment: .trailing) { if !text.isEmpty { Button("Empty the field", systemImage: "xmark.circle.fill") { text = "" }.labelStyle(.iconOnly).foregroundStyle(.secondary).frame(width: 44, height: 44) } }
                Menu("Other words", systemImage: "text.magnifyingglass") { ForEach(words.ways, id: \.self) { way in Button(way) { search(way) } } }.labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                Button("Search") { search(text) }.buttonStyle(.tall)
            }
            .font(.title3)
            if !vain.isEmpty { Text("Nothing was found for “\(vain.joined(separator: "”, “"))”. " + (asked.isEmpty ? "Write other words, or choose another place." : "These words are looked for now: “\(asked)”.")).foregroundStyle(.fairText) }
            Text(place.about).foregroundStyle(.secondary)
        }
        .font(.body)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(Color.card)
    }

    /// The page of the piece where it is known, else the search.
    private func begin() {
        (vain, asked, address) = ([], "", nil)
        switch place {
        case .imslp:
            if let page = piece.page { return show(Self.address(page)) }
            look(text)
        case .museScore:
            if let page = piece.museScore, let url = URL(string: page), !page.isEmpty { return show(url) }
            search(text)
        case .web where text.isEmpty: break
        default: search(text)
        }
    }

    private func search(_ new: String) {
        text = new.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        (vain, asked) = ([], text)
        if place == .archive { return archive.look(text == words.ways.first ? words : ScoreWords(title: text, composer: "")) }
        log.notice("\(place.rawValue): search for “\(text)”, \(piece.id ?? piece.title)")
        if let url = place.search(text) { show(url) }
    }

    private func show(_ url: URL) { address = url; web.view.load(URLRequest(url: url)) }

    /// A place says on its page that nothing was found: then fewer words are looked for. Not after a search that the user made on the page itself.
    private func seen(_ page: String) {
        guard !asked.isEmpty, place.isVain(page), web.view.url?.absoluteString.replacingOccurrences(of: "+", with: " ").removingPercentEncoding?.contains(asked) == true else { return }
        log.notice("\(place.rawValue): nothing found for “\(asked)”")
        vain.append(asked)
        guard let next = words.next(after: asked), let url = place.search(next) else { return asked = "" }
        (asked, text) = (next, next)
        show(url)
    }

    // MARK: IMSLP

    private func look(_ words: String) {
        Task {
            let list = PieceList.shared, own = self.words
            let found = await Task.detached(priority: .userInitiated) { () -> [(title: String, composer: String, page: String)] in
                var all: [(title: String, composer: String, page: String)] = []
                if let page = list.page(title: own.title, composer: own.composer) { all.append((own.title, own.composer, page)) }
                for way in Array(own.ways.prefix(4)) + [words] {
                    let some = list.search(way, most: 30)
                    all += some.works.compactMap { work in work.page.map { (work.title, list.composer(work), $0) } }
                    all += some.bare.compactMap { one in list.page(title: one.title, composer: list.name(one.c)).map { (one.title, list.name(one.c), $0) } }
                    if all.count >= 12 { break }
                }
                return all.reduce(into: []) { out, one in if !out.contains(where: { $0.page == one.page }) { out.append(one) } }
            }.value
            known = Array(found.prefix(20))
            log.notice("IMSLP: \(known.count) pages by name for \(piece.id ?? piece.title)")
        }
    }

    private var listed: some View {
        PaperList {
            if !known.isEmpty {
                Section { ForEach(known, id: \.page) { one in Button { show(Self.address(one.page)) } label: { Named(Words(one.title, one.composer), stacked: true) } } } header: { Text("Pages with such a name") }
            }
            Section { Button("Search at IMSLP for “\(text)”", systemImage: "magnifyingglass") { search(text) } } footer: { Text("IMSLP asks first whether a person is there: tap “Start Verification”.") }
        }
        .font(.title3)
    }

    // MARK: Internet Archive

    private var archived: some View {
        PaperList {
            switch archive.state {
            case .asking: HStack(spacing: 12) { ProgressView(); Text("Searching") }
            case .failed(let why): Text(why).foregroundStyle(.secondary); Button("Search again") { search(text) }
            case .found(let all):
                if all.isEmpty { Text("Nothing was found. Try other words above, or another place.").foregroundStyle(.secondary) }
                ForEach(all) { one in
                    Button { archive.open(one) { load($0, of: one) } } label: {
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
                        ForEach(archive.files) { file in Button { load(file, of: one) } label: { Named(Words(file.name, file.size.map { Int64($0).formatted(.byteCount(style: .file)) }), stacked: true) }.padding(.leading, 24) }
                    }
                }
            }
        }
        .font(.title3)
        .disabled(archive.loading != nil)
    }

    private func load(_ file: InternetArchive.File, of entry: InternetArchive.Entry) {
        archive.load(file, of: entry) { result in
            do { pages = try Originals.shared.take(pages: try result.get(), file.name, from: ScorePlace.archive.rawValue, for: piece) } catch {
                log.error("Internet Archive: \(entry.id), \(file.name) not taken in: \(error)")
                problem = (error as? Sheet.Unfit)?.description ?? error.localizedDescription
            }
        }
    }

    // MARK: The file

    private func take(_ file: URL) {
        var data = Data()
        do {
            data = try Data(contentsOf: file)
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
            if data.prefix(1024).range(of: Data("%PDF-".utf8)) != nil { return pages = try Originals.shared.take(pages: data, file.lastPathComponent, from: place.rawValue, for: piece) }
            finish(try Originals.shared.take(notes: data, file.lastPathComponent, from: place.rawValue, for: piece))
        } catch {
            log.error("score of \(piece.title) not taken in: \(file.lastPathComponent), \(data.count) bytes\(data.isEmpty ? "" : ", kept as " + log.keep(data, file.lastPathComponent)): \(error)")
            problem = ["mscz", "mid", "midi", "mp3"].contains(file.pathExtension.lowercased()) ? "This is a file for \(file.pathExtension == "mscz" ? "the program MuseScore" : "listening"). Choose MusicXML to play and practise, or PDF to print." : (error as? Sheet.Unfit)?.description ?? error.localizedDescription
        }
    }

    private func finish(_ work: Work) {
        done(work)
        dismiss()
    }
}

/// What the Internet Archive has of a piece, and the file that is loaded from it.
@MainActor @Observable
final class ArchiveSearch {
    enum State { case asking, found([InternetArchive.Entry]), failed(String) }
    private(set) var state = State.asking
    private(set) var opened: InternetArchive.Entry?
    private(set) var files: [InternetArchive.File] = []
    private(set) var loading: String?
    @ObservationIgnored private var asking: Task<Void, Never>?
    /// Without those whose file is named after another composer.
    var count: Int? { if case .found(let all) = state { all.count { $0.other == nil } } else { nil } }

    func look(_ words: ScoreWords) {
        asking?.cancel()
        (state, opened, files, loading) = (.asking, nil, [], nil)
        asking = Task {
            do {
                let all = try await InternetArchive().scores(words)
                guard !Task.isCancelled else { return }
                log.notice("Internet Archive: \(all.count) for “\(words.composer) \(words.title)”: \(all.prefix(5).map(\.id))")
                state = .found(all)
                await check(words)
            } catch {
                guard !Task.isCancelled else { return }
                log.error("Internet Archive: “\(words.title)” not asked: \(error)")
                state = .failed("The Internet Archive did not answer: \(error.localizedDescription)")
            }
        }
    }

    /// The names of the files behind the first ones: one that names another composer goes last, with a word on it.
    private func check(_ words: ScoreWords) async {
        guard case .found(let all) = state else { return }
        let composers = await Task.detached { Set(PieceList.shared.composers.compactMap { PieceList.split($0.name).last }.filter { $0.count > 4 }) }.value
        for one in all.prefix(8) {
            guard let files = try? await InternetArchive().files(of: one), !Task.isCancelled, case .found(var now) = state, let place = now.firstIndex(where: { $0.id == one.id }) else { continue }
            now[place].files = files
            if !words.composer.isEmpty, let file = files.first(where: { InternetArchive.other($0, words, composers) }) {
                now[place].other = file.name
                now.append(now.remove(at: place))
                log.notice("Internet Archive: \(one.id) holds \(file.name)")
            }
            state = .found(now)
        }
    }

    /// The only file of an entry comes at once, of several one is chosen.
    func open(_ entry: InternetArchive.Entry, _ only: @escaping (InternetArchive.File) -> Void) {
        loading = entry.id
        asking = Task {
            do {
                files = if let known = entry.files { known } else { try await InternetArchive().files(of: entry) }
                (opened, loading) = (entry, nil)
                if files.count == 1 { only(files[0]) }
            } catch {
                log.error("Internet Archive: files of \(entry.id): \(error)")
                (state, loading) = (.failed("The Internet Archive did not answer: \(error.localizedDescription)"), nil)
            }
        }
    }

    func load(_ file: InternetArchive.File, of entry: InternetArchive.Entry, _ take: @escaping (Result<Data, Error>) -> Void) {
        loading = entry.id
        Task {
            do { let data = try await InternetArchive().pages(file, of: entry); loading = nil; take(.success(data)) } catch { loading = nil; take(.failure(error)) }
        }
    }
}

extension Sheet {
    /// The places in the picture so much further down.
    func moved(down: CGFloat) -> Sheet {
        var own = self
        for bar in own.bars.indices { for voice in own.bars[bar].voices.indices { for event in own.bars[bar].voices[voice].events.indices { own.bars[bar].voices[voice].events[event].spot?.y += down } } }
        return own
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
            let isScore = type == "application/pdf" || type.contains("musicxml") || ["pdf", "mxl", "musicxml", "mscz", "mid"].contains((name as NSString).pathExtension.lowercased())
            let isTaken = response.isForMainFrame && (isScore || !response.canShowMIMEType)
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
            if kind == NSURLErrorDomain, code != NSURLErrorCancelled { owner.failed(error.localizedDescription) }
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
