import PDFKit
import SwiftUI

/// The pages of a score as they lie open (ScorePages.swift): which of them are the piece, how they are printed, and how their notes become a piece.
@MainActor @Observable
final class PagesDesk {
    let taken: Taken
    /// A scan with a dark edge or yellow paper, and its pages without them, once the user wants that.
    private(set) var isStained = false
    private(set) var clean: PDFDocument?
    private(set) var document: PDFDocument?
    private(set) var chosen: [Int] = []
    var written = ""
    var isChoosing = false
    private(set) var isMaking = false
    var problem: String?
    private(set) var progress: (page: Int, of: Int, share: Double)?
    @ObservationIgnored private(set) var reading: Task<Void, Never>?
    /// The pieces on the chosen pages, where the file holds their notes (EngravedPage.swift).
    private(set) var engraved: [EngravedPiece] = []
    /// What was read from the pages, beside them, before it is confirmed.
    var draft: Draft?
    @ObservationIgnored private var read = ""
    /// The pages of it, where they are not all.
    @ObservationIgnored private var source: Taken?
    @ObservationIgnored private let opened = Date()
    /// The notes were taken or read without a tap.
    @ObservationIgnored private var hasBegun = false

    init(_ taken: Taken) { self.taken = taken }

    private var count: Int { document?.pageCount ?? 0 }
    var isWhole: Bool { chosen.count == document?.pageCount }
    /// Of a book the page of the book deletes them.
    var canDelete: Bool { taken.isBook != true && Originals.shared.all.contains { $0.id == taken.id } }
    /// The notes can be read, or are in the file.
    var hasNotes: Bool { PhotoReader.isThere || !engraved.isEmpty }

    func open() {
        guard document == nil else { return }
        guard let own = Originals.shared.url(of: taken).flatMap(PDFDocument.init) else {
            log.error("pages of \(taken.id) not opened")
            return problem = "The pages cannot be opened."
        }
        // A volume holds more than the piece: there the choice comes first.
        isChoosing = taken.chosen == nil && own.pageCount > 16
        chosen = (taken.chosen ?? (isChoosing ? [] : Array(0..<own.pageCount))).filter { $0 < own.pageCount }
        (document, written) = (own, PageNumbers.name(chosen))
    }

    /// The pages as they are printed, where that is not as they came.
    func prepare(cleans: Bool) async {
        (clean, engraved) = (nil, [])
        guard let url = Originals.shared.url(of: taken), !chosen.isEmpty else { return }
        // Not at each tap while pages are chosen.
        try? await Clock.wait(0.2)   // no fault: without it the pages are the same, only made at each tap
        guard !Task.isCancelled else { return }
        let (chosen, title) = (chosen, taken.title)
        // Of a whole book the pages of a piece are chosen first.
        async let pieces = Task.detached(priority: .userInitiated) { chosen.count > 40 ? [] : CGPDFDocument(url as CFURL).map { EngravedPiece.all($0, chosen) } ?? [] }.value
        let made = await Task.detached(priority: .userInitiated) { () -> (isStained: Bool, pages: Data?) in
            guard let own = PDFDocument(url: url) else { return (false, nil) }
            // A cover and a last page look otherwise than the music.
            let some = Set([0, chosen.count / 2, chosen.count - 1]).compactMap { own.page(at: chosen[$0]) }
            let isStained = some.contains { PagesOnPaper.look(at: $0, PagesOnPaper.size(of: $0)).isStained }
            return (isStained, isStained && cleans && chosen.count <= 40 ? try? PagesOnPaper.pdf(own, chosen, .a4, title: title, cleans: true) : nil)
        }.value
        let found = await pieces
        guard !Task.isCancelled else { return }
        (isStained, clean, engraved) = (made.isStained, made.pages.flatMap(PDFDocument.init), found)
    }

    /// As they came, until the clean ones are there.
    func shown(cleans: Bool) -> PDFDocument? { isStained && cleans ? clean : nil }
    func isCleaning(_ cleans: Bool) -> Bool { isStained && cleans && clean == nil && chosen.count <= 40 }

    // MARK: Paper and pages

    /// What comes out on this paper.
    func note(_ paper: PrintedScore.Paper) -> String {
        if isChoosing { return "Tap the first and the last page of the piece, or write the numbers, such as 3-7, 9." }
        guard document != nil, !chosen.isEmpty else { return " " }
        let pages = "The pages as they were published: " + counted(chosen.count, "page"), sides = paper.sides(chosen.count).count
        guard paper == .booklet else { return pages }
        return sides == 1 ? "\(pages) on one side of A3" : "\(pages) on \(counted((sides + 1) / 2, "sheet")) of A3: print on both sides, turn on the short edge, fold in the middle"
    }

    func take(_ pages: [Int]) {
        if !pages.isEmpty || isChoosing { chosen = pages }
        // A reading that began by itself begins anew with the pages that are wanted.
        if hasBegun, progress != nil {
            stop()
            (reading, hasBegun) = (nil, false)
        }
        written = PageNumbers.name(chosen)
        if !chosen.isEmpty, taken.isBook != true { Originals.shared.choose(chosen, of: taken) }
    }
    /// As the numbers are written.
    func submit() { take(PageNumbers.pages(written, of: count)) }
    func takeAll() { take(Array(0..<count)) }
    /// The first tap begins, a later page ends.
    func tap(_ number: Int) { take(chosen.count == 1 && number > chosen[0] ? Array(chosen[0]...number) : [number]) }
    var canChoose: Bool { count > 1 }
    /// Nothing is chosen that could be looked at.
    var mustChoose: Bool { isChoosing && chosen.isEmpty }

    // MARK: Print

    /// `print`: the system's dialogue with the file, its title and how many sides it has; nil, or what went wrong.
    @discardableResult func printOut(_ paper: PrintedScore.Paper, cleans: Bool, _ print: @escaping (Data, String, Int) -> String?) -> Task<Void, Never>? {
        guard let url = Originals.shared.url(of: taken) else { return nil }
        isMaking = true
        let (chosen, cleans, title) = (chosen, cleans && isStained, taken.title)
        return Task {
            let made = await Task.detached(priority: .userInitiated) { Result { () throws -> Data in
                guard let own = PDFDocument(url: url) else { throw PrintedScore.Unprintable(description: "not opened") }
                return try PagesOnPaper.pdf(own, chosen, paper, title: title, cleans: cleans)
            } }.value
            isMaking = false
            switch made {
            case .success(let data):
                log.notice("print of the pages \(PageNumbers.name(chosen)) of \(taken.id), \(taken.place): \(paper.rawValue)\(cleans ? ", cleaned" : ""), \(data.count) bytes")
                if let wrong = print(data, title, paper.sides(chosen.count).count) { problem = wrong }
            case .failure(let error):
                log.error("pages of \(taken.id) not printed: \(error)")
                problem = "These pages cannot be printed."
            }
        }
    }

    // MARK: The notes

    /// They came in a moment before the page opened, and the piece has no notes, neither in the app nor from another file.
    private var isAwaited: Bool {
        guard taken.isBook != true, taken.added.timeIntervalSince(opened) > -60 else { return false }
        let own = taken.piece.flatMap { Repertoire.shared[$0]?.work }, listed = taken.piece.flatMap { Repertoire.shared.list[$0] }
        return Originals.shared.use(of: ScorePiece(id: taken.piece, title: taken.title, composer: taken.composer), own) == nil && listed.flatMap(Pieces.shared.score) == nil
    }

    /// Their notes without a tap, once the pages are chosen: out of the file, or read. It happens once: what the user stopped or left does not begin again. Whether it began.
    @discardableResult func begin(_ isPrinting: @escaping () -> Bool, done: (Work) -> Void) -> Bool {
        guard !Task.isCancelled, isAwaited, !hasBegun, !isChoosing, reading == nil, !chosen.isEmpty, engraved.count < 2 else { return false }
        if let own = engraved.first { use(own, done: done) } else if PhotoReader.isThere { start(isPrinting) } else { return false }
        hasBegun = true
        return true
    }

    /// What is said of the notes that the file holds.
    var engravedNote: String { "The notes are in the file: notes, rests, ties, slurs and fingers come as they are printed. Loudness, words, chord symbols, endings and some ornaments are not read" + (engraved.count == 1 ? "." : ". These pages hold \(counted(engraved[0].parts, "piece")).") + (engraved.contains { !$0.doubts.isEmpty } ? " Some bars are not certain: they are compared with the page first." : "") }

    /// The notes that the file holds, as a piece; the same one again if it was opened before.
    @discardableResult func use(_ one: EngravedPiece, done: (Work) -> Void) -> Task<Void, Never>? {
        var pages = taken
        // The pages that are its own.
        let next = one.parts > 1 ? nil : engraved.first { $0.page > one.page }?.page
        let end = next ?? chosen.max().map { $0 + 1 } ?? one.page + 1
        (pages.name, pages.chosen) = ("\(one.name.prefix(1).lowercased() + one.name.dropFirst()) of \(taken.name)", chosen.filter { $0 >= one.page && $0 < end })
        if let there = Originals.shared.reading(of: pages, pages.name) { done(there); return nil }
        var sheet = one.sheet
        (sheet.title, sheet.composer) = (engraved.count == 1 || one.parts > 1 ? taken.title : "\(taken.title), \(one.name.prefix(1).lowercased() + one.name.dropFirst())", taken.composer)
        let work = Work(id: Pieces.newID(), sheet: sheet, source: .file)
        guard let first = one.doubts.first else {
            Pieces.shared.save(work)
            Originals.shared.read(work, from: pages)
            done(work)
            return nil
        }
        // What is not certain is compared with the page before it is a piece.
        guard let own = document else { return nil }
        return Task {
            var pictures: [UIImage] = []
            var work = work, top = 0.0
            for number in pages.chosen ?? [] {
                guard let page = own.page(at: number), let picture = await Self.picture(of: page) else { continue }
                // Places on the page become places in the picture.
                let box = page.bounds(for: .cropBox), scale = picture.size.width / (page.rotation % 180 == 0 ? box.width : box.height)
                for bar in work.sheet.bars.indices where one.pages[bar] == number {
                    for voice in work.sheet.bars[bar].voices.indices {
                        for event in work.sheet.bars[bar].voices[voice].events.indices {
                            work.sheet.bars[bar].voices[voice].events[event].spot = work.sheet.bars[bar].voices[voice].events[event].spot.map { CGPoint(x: $0.x * scale, y: $0.y * scale + top) }
                        }
                    }
                }
                top += picture.size.height
                pictures.append(picture)
            }
            guard !pictures.isEmpty else { return }
            (read, source) = (work.id, pages)
            draft = Draft(work, picture: PhotoReader.joined(pictures), bars: first..<first + 1, isNew: true)
        }
    }

    /// As high as a page is read. The checks take smaller ones: to look at each point of them takes seconds there.
    static var height: CGFloat = 2600
    static func picture(of page: PDFPage) async -> UIImage? {
        let box = page.bounds(for: .cropBox), most = height, scale = most / max(box.width, box.height)
        return await Drawer.shared.picture(page, CGSize(width: box.width * scale, height: box.height * scale)).map { PhotoReader.upright($0, most: most) }
    }

    /// Page after page, each as large as the reader takes it.
    /// `isPrinting`: the print dialogue is open.
    func start(_ isPrinting: @escaping () -> Bool) {
        guard let own = document else { return }
        let numbers = chosen
        progress = (0, numbers.count, 0)
        reading = Task {
            let found = try? await PhotoReader.read(numbers.count, from: "pages \(PageNumbers.name(numbers)) of a file") { place, share in
                Task { @MainActor in if let page = self.progress?.page, page <= place { self.progress = (place, numbers.count, share) } }
                return !Task.isCancelled
            } page: { place in
                guard let page = own.page(at: numbers[place]) else { return nil }
                return await Self.picture(of: page)
            }
            guard !Task.isCancelled else { return }
            progress = nil
            guard let found else { return problem = "No notes were found on these pages." }
            var sheet = found.sheet
            // The name of a file counts only where the pages say none.
            if taken.piece != nil || !taken.composer.isEmpty || sheet.title.isEmpty { (sheet.title, sheet.composer) = (taken.title, taken.composer) }
            let work = Work(id: Pieces.newID(), sheet: sheet, source: .picture)
            var kept = found.kept
            for page in kept.pages.indices { kept.pages[page].number = kept.pages[page].number.map { numbers[$0] } }
            (read, source) = (work.id, nil)
            // Not over the print dialogue.
            while isPrinting() { try? await Clock.wait(0.3) }
            draft = Draft(work, picture: PhotoReader.joined(found.pages), fixes: found.fixes, names: found.names, photo: found.number, kept: kept, isNew: true)
        }
    }

    func stop() { reading?.cancel(); progress = nil }
    /// The page is left: what is read for a page that waits for it goes on.
    func leave() { if draft == nil { reading?.cancel() } }
    /// The page beside which the notes were corrected has gone: the piece, if they were taken.
    func confirm() -> Work? {
        guard let work = Pieces.shared[read] else { return nil }
        Originals.shared.read(work, from: source ?? taken)
        return work
    }
}

/// Draws the pages of a file, one after the other, beside the main thread: a page of a scan takes up to a second. Those that nobody waits for any more are left out.
actor Drawer {
    static let shared = Drawer()
    func picture(_ page: PDFPage, _ size: CGSize) -> UIImage? { Task.isCancelled ? nil : page.thumbnail(of: size, for: .cropBox) }
}
