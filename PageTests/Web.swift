import Network
import Testing
import WebKit
@testable import PianoTraining

/// Nothing of the app leaves the simulator: what a case gives is the answer, all else finds no connection. A page of the web is loaded from `Served`.
final class Web: URLProtocol {
    /// What is answered to a request whose address has this in it.
    nonisolated(unsafe) static var answers: [(part: String, data: Data)] = []
    /// The pages that the browser was to load, and the page that comes in their place.
    nonisolated(unsafe) static var asked: [URL] = []
    nonisolated(unsafe) static var page: URL?

    @MainActor static func begin() { _ = isOn; (answers, asked, page) = ([], [], nil) }
    private static let isOn: Bool = {
        method_exchangeImplementations(class_getClassMethod(URLSessionConfiguration.self, #selector(getter: URLSessionConfiguration.ephemeral))!, class_getClassMethod(URLSessionConfiguration.self, #selector(getter: URLSessionConfiguration.answered))!)
        method_exchangeImplementations(class_getInstanceMethod(WKWebView.self, #selector(WKWebView.load(_:) as (WKWebView) -> (URLRequest) -> WKNavigation?))!, class_getInstanceMethod(WKWebView.self, #selector(WKWebView.loadPlace(_:)))!)
        method_exchangeImplementations(class_getInstanceMethod(WKWebView.self, #selector(WKWebView.loadHTMLString(_:baseURL:)))!, class_getInstanceMethod(WKWebView.self, #selector(WKWebView.loadText(_:_:)))!)
        return true
    }()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, let data = Self.answers.first(where: { url.absoluteString.contains($0.part) })?.data else { return client!.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
        client!.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client!.urlProtocol(self, didLoad: data)
        client!.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

extension Visit {
    /// The page of the web is loaded and was drawn: before that it takes no touch, and on a full Mac the first one was lost.
    func site(_ seconds: Double, _ what: String, _ place: SourceLocation = #_sourceLocation, _ page: () -> WKWebView?) async throws {
        guard try await wait(seconds, what, place, until: { page().map { $0.estimatedProgress == 1 && !$0.isLoading && $0.url == Web.page } ?? false }) else { return }
        try await page()?.isDrawn()
    }
}

extension URLSessionConfiguration {
    /// Under this name lies the app's own one once they have changed places.
    @objc fileprivate class var answered: URLSessionConfiguration { let own = answered; own.protocolClasses = [Web.self]; return own }
}
extension WKWebView {
    /// Waits until what has loaded stands on the screen: before that no touch reaches it.
    func isDrawn() async throws { _ = try await callAsyncJavaScript("await new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done)))", contentWorld: .defaultClient) }
    @objc fileprivate func loadPlace(_ request: URLRequest) -> WKNavigation? {
        Web.asked.append(request.url!)
        return loadPlace(request.url!.host() == "localhost" ? request : URLRequest(url: Web.page ?? URL(string: "about:blank")!))
    }
    /// The page around a video asks YouTube for its player: here it stays white.
    @objc fileprivate func loadText(_ text: String, _ place: URL?) -> WKNavigation? { loadText("", nil) }
}

/// Pages and files at http://localhost, by their path.
final class Served {
    private let listener: NWListener
    /// `files`: the path, the kind of the file and what is in it.
    init(_ files: [String: (kind: String, data: Data)]) throws {
        listener = try NWListener(using: .tcp)
        listener.newConnectionHandler = { one in
            one.start(queue: .global())
            one.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
                let path = String(decoding: data ?? Data(), as: UTF8.self).split(separator: " ").dropFirst().first.map(String.init) ?? "", file = files[path]
                let head = "HTTP/1.1 \(file == nil ? "404 Not Found" : "200 OK")\r\nContent-Type: \(file?.kind ?? "text/plain")\r\nContent-Length: \(file?.data.count ?? 0)\r\nConnection: close\r\n\r\n"
                one.send(content: Data(head.utf8) + (file?.data ?? Data()), isComplete: true, completion: .contentProcessed { _ in one.cancel() })
            }
        }
        listener.start(queue: .global())
    }
    func address(_ path: String) async throws -> URL {
        try await Patience.wait(2) { listener.port?.rawValue ?? 0 > 0 }
        let port = try #require(listener.port).rawValue
        return try #require(URL(string: "http://localhost:\(port)\(path)"))
    }
    deinit { listener.cancel() }
}
