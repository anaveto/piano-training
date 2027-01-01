import SwiftUI

/// The way from a page, or from a piece that is there, to an exercise from a few of its bars (FewBarsView.swift).
@MainActor @Observable final class FewBarsDesk {
    let from: BarSource
    /// What the editor shows.
    var draft: Draft?
    let seen = SeenPage()

    init(_ from: BarSource) {
        self.from = from
        if case .draft(let own) = from { draft = own }
    }

    /// The editor is left; true: with it the whole way. Without saving other bars can be chosen in the photo; the whole piece is given up with it.
    func leaves(_ saved: Work?) -> Bool {
        guard saved == nil, case .picture = from, draft?.work.isExercise == true else { return true }
        draft = nil
        return false
    }

    /// The whole page is to be a piece.
    func takeWhole(_ picture: UIImage) { draft = Draft(Work(id: Pieces.newID(), sheet: Sheet(), source: .picture), picture: picture, isNew: true) }

    /// The pieces among which one is chosen.
    static func pieces(_ search: String) -> [Work] { Pieces.shared.listed.filter { search.isEmpty || ($0.title + " " + $0.sheet.composer).localizedStandardContains(search) } }
    static func about(_ piece: Work) -> String { [piece.sheet.composer, counted(piece.sheet.bars.count, "bar")].filter { !$0.isEmpty }.joined(separator: " · ") }
}

/// What was found in the picture: who comes back from the editor sees it at once.
@MainActor @Observable final class SeenPage {
    /// The picture upright, as sharp as it is, and its words.
    var sharp: UIImage?
    var words: [KnownPiece.Line] = []
    /// The picture as it is shown, and in it the bars; nothing while they are looked for.
    var page: UIImage?
    var bars: PictureBars?
    /// The numbers of the pages without any.
    var empty: [Int] = []
}

/// A page in its picture: its bars are looked for, some are chosen, and these are read.
@MainActor @Observable final class PageDesk {
    let picture: UIImage, seen: SeenPage
    /// The whole page can become a piece instead.
    let hasWhole: Bool
    /// The bars are read, as the editor shows them.
    @ObservationIgnored private let done: (Draft) -> Void
    var page: UIImage? { seen.page }
    var bars: PictureBars? { seen.bars }
    var chosen: Range<Int>?
    /// How far the reading is, of the bars or, where the drawing does not tell them, of the page.
    private(set) var progress: Double?
    @ObservationIgnored private(set) var reading: (task: Task<Void, Never>, stop: Stop)?
    /// What was read of the bars that are chosen now: it begins as soon as the choice stands, and is shown when it is asked for.
    @ObservationIgnored private var draft: Draft?
    var isAsked = false
    var problem: String?
    /// "Only some bars" was tapped, or a bar.
    var isFew = false

    /// Tells the reader, which works beside this page, that nobody waits for it any more.
    final class Stop: @unchecked Sendable {
        private let lock = NSLock()
        private var own = false
        var isSet: Bool { lock.withLock { own } }
        func set() { lock.withLock { own = true } }
    }

    /// Where a page is wider than this, nothing more of its bar lines is seen; two pages one below the other have the same width.
    private nonisolated static let wide = 2000.0
    private nonisolated static func upright(_ picture: UIImage, _ wide: Double) -> UIImage { PhotoReader.upright(picture, most: wide * max(1, picture.size.height / max(1, picture.size.width))) }

    init(_ picture: UIImage, _ seen: SeenPage, hasWhole: Bool, done: @escaping (Draft) -> Void) { (self.picture, self.seen, self.hasWhole, self.done) = (picture, seen, hasWhole, done) }

    var title: String { !hasWhole || isFew ? "Choose the bars" : "The photo" }
    var empty: String? { seen.empty.isEmpty ? nil : "No notes were found on page \(seen.empty.map(String.init).joined(separator: ", "))." }

    /// What stands below the picture.
    enum Row: Equatable { case chosen(Int), looks, nothing, whole, tap }
    var row: Row {
        if let chosen { return .chosen(chosen.count) }
        guard let bars else { return .looks }
        return bars.count == 0 ? .nothing : hasWhole && !isFew ? .whole : .tap
    }

    /// The choice stands, and its notes are wanted.
    func ask() {
        isAsked = true
        show()
    }
    func writeByHand() { if case .draft(let own) = BarSource.hand { done(own) } }

    /// As the page opens.
    func look() async {
        guard seen.bars == nil else { return }
        let own = picture, (picture, shown) = await Task.detached(priority: .userInitiated) { () -> (UIImage, UIImage) in
            // The camera may hand over a page on its side, and several in one go.
            let pages = own.pageBoxes.isEmpty ? [own] : PhotoReader.pages(of: own), turned = pages.enumerated().map { number, page in
                guard let image = Self.upright(page, Self.wide).cgImage, case let turns = ScanTurn.needed(image).turns, turns > 0, let all = PhotoReader.upright(page, most: 6000).cgImage, let turned = ScanTurn.turned(all, turns) else { return page }
                log.notice("page \(number + 1) is turned by \(turns) quarters")
                return UIImage(cgImage: turned)
            }
            let all = PhotoReader.joined(turned)
            return (all, Self.upright(all, Self.wide))
        }.value
        (seen.sharp, seen.page) = (picture, shown)
        Task { seen.words = await PieceSearch.words(shown) }
        let pages = picture.pageBoxes.map { $0.applying(CGAffineTransform(scaleX: shown.size.width / picture.size.width, y: shown.size.height / picture.size.height)) }
        let began = SightReader.now, found = await Task.detached(priority: .userInitiated) { shown.cgImage.map { PictureBars($0, pages: pages) } ?? PictureBars() }.value
        log.notice("\(found.count) bars in \(found.lines.count) lines found in the picture in \(SightReader.now - began) s")
        if found.count > 0 {
            seen.empty = found.empty(of: pages)
            return seen.bars = found
        }
        // Once the page is left nobody waits for them, and the whole piece is read already.
        guard !Task.isCancelled else { return }
        // The lines alone do not tell them: the notes do, after some seconds.
        progress = 0
        let stop = Stop()
        do {
            let found = try await withTaskCancellationHandler {
                try await PhotoReader.read(1, from: "a page whose bars are looked for", knows: false, progress: { _, share in
                    Task { @MainActor in if self.progress != nil { self.progress = share } }
                    return !stop.isSet
                }, page: { _ in shown })
            } onCancel: { stop.set() }
            seen.bars = PictureBars(found.sheet, in: shown.size)
        } catch where stop.isSet {} catch {
            log.error("no bars: \(error, privacy: .public)")
            seen.bars = PictureBars()
        }
        progress = nil
    }

    func stop() {
        reading?.task.cancel()
        reading?.stop.set()
        (reading, draft, isAsked) = (nil, nil, false)
        if bars != nil { progress = nil }
    }

    /// Another choice: what was read of the last one goes, and a moment later these are read.
    func prepare() async {
        stop()
        guard let chosen else { return }
        isFew = true
        guard (try? await Clock.wait(0.6)) != nil, !Task.isCancelled, reading == nil else { return }
        read(chosen)
    }

    /// The editor, once it is asked for and there is something to show.
    private func show() {
        guard isAsked, let chosen else { return }
        if let own = draft { (draft, isAsked) = (nil, false); done(own) } else if reading == nil { read(chosen) }
    }

    /// Only the lines on which they stand are read, as sharp as the photo is, and of these only the chosen bars are kept.
    private func read(_ own: Range<Int>) {
        guard let bars, let page, let picture = seen.sharp else { return }
        progress = 0
        let stop = Stop()
        let cut = bars.cut(own, in: page.size), first = bars.head(for: own, in: page.size)
        reading = (Task {
            do {
                guard !cut.isEmpty else { throw Sheet.Unfit("these bars are beside the picture") }
                let (part, scale, head) = await Task.detached(priority: .userInitiated) { Self.part(cut, below: first, of: picture, shown: page.size) }.value
                let found = try await PhotoReader.read(1, from: "\(counted(own.count, "bar")) of a page", knows: false, progress: { _, share in
                    Task { @MainActor in if self.chosen == own, !stop.isSet { self.progress = share } }
                    return !stop.isSet
                }, page: { _ in part })
                let all = found.sheet
                guard !stop.isSet else { return }
                guard let few = bars.read(own, of: all, from: cut.origin, scale: scale, below: head) else { throw Sheet.Unfit("no notes in these bars") }
                log.notice("\(own.count) bars chosen, \(few.count) of \(all.bars.count) read are kept")
                var (sheet, fixes) = all.few(few, found.fixes), reading = found.kept
                reading.few = few
                // A title stands over the music, not in it.
                let names = KnownPiece.names([], seen.words.filter { $0.y * page.size.height < bars.lines[0].frame.minY }, .shared)
                (sheet.title, sheet.composer) = (names.first.map { BarSource.alone($0.title) } ?? BarSource.name("Photo of"), names.first?.composer ?? "")
                let kept = await Task.detached(priority: .userInitiated) { Self.covered(part, cut, bars, own, scale, head) }.value
                guard !stop.isSet else { return }
                draft = Draft(Work(id: Pieces.newID(), sheet: sheet, source: .picture, isExercise: true), picture: kept, fixes: fixes, names: names, photo: found.number, kept: reading, isNew: true)
                show()
            } catch {
                guard !stop.isSet else { return }
                log.error("bars not read: \(error, privacy: .public)")
                let wasAsked = isAsked
                self.stop()
                // Nobody has asked yet: it is tried again then.
                if wasAsked { problem = PhotoReader.nothingRead }
            }
        }, stop)
    }

    /// A part of the picture from its own points, at most as wide as the reader takes it; above it the first bar of the page, and how high that is.
    private nonisolated static func part(_ cut: CGRect, below first: CGRect?, of picture: UIImage, shown: CGSize) -> (picture: UIImage, scale: CGFloat, head: CGFloat) {
        let sharp = picture.size.width * picture.scale / shown.width, scale = min(sharp, max(1, 2600 / cut.width)), head = ((first?.height ?? 0) * scale).rounded(), size = CGSize(width: (cut.width * scale).rounded(), height: (cut.height * scale).rounded() + head)
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (1, true)
        return (UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (part, top) in [(first, 0), (cut, head)] {
                guard let part else { continue }
                context.cgContext.saveGState()
                context.clip(to: CGRect(x: 0, y: top, width: part.width * scale, height: part.height * scale))
                // Its left edge stands over that of the lines below.
                picture.draw(in: CGRect(x: -part.minX * scale, y: top - part.minY * scale, width: shown.width * scale, height: shown.height * scale))
                context.cgContext.restoreGState()
            }
        }, scale, head)
    }

    /// Paper over the bars that were not chosen.
    private nonisolated static func covered(_ part: UIImage, _ cut: CGRect, _ bars: PictureBars, _ own: Range<Int>, _ scale: CGFloat, _ head: CGFloat) -> UIImage {
        let others = (0..<bars.count).filter { !own.contains($0) }.map(bars.box).filter { $0.midY > cut.minY && $0.midY < cut.maxY }
        guard !others.isEmpty || head > 0 else { return part }
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (1, true)
        return UIGraphicsImageRenderer(size: part.size, format: format).image { context in
            part.draw(at: .zero)
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: part.size.width, height: head))
            for box in others { context.fill(CGRect(x: (box.minX - cut.minX) * scale, y: head + (box.minY - cut.minY) * scale, width: box.width * scale, height: box.height * scale)) }
        }
    }
}

// MARK: In Technique

/// What the page Technique has open of the exercises made from the user's own music.
@MainActor @Observable
final class OwnExercises {
    var source: BarSource?
    var showsCamera = false
    /// Its notes are changed, it is deleted, it is looked at, and it is practised.
    var changed: Draft?
    var leaving: String?
    var opened: String?
    var plays = false
    /// It had its turn today.
    var anyway = false
    var problem: String?
    var isCovered: Bool { source != nil || showsCamera || changed != nil || plays || opened != nil }

    /// From the photo library.
    func take(photo: () async throws -> Data?) async {
        do {
            guard let data = try await photo(), let picture = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
            source = .picture(picture)
        } catch { problem = "The picture was not opened: \(error.localizedDescription)" }
    }

    /// Of one that is there: how long it is, its key, and how far it is.
    static func about(_ excerpt: Excerpt, of work: Work, _ course: Course) -> String {
        let isOpen = course.hasWork(excerpt.id), clean = course.pace(of: excerpt.id)
        return [counted(excerpt.bars.count, "bar"), work.sheet.key(at: excerpt.bars.lowerBound).name, isOpen ? clean == 0 ? "not clean yet" : "clean at \(Int((clean * 100).rounded()))% of the tempo" : "rests until tomorrow"].joined(separator: " · ")
    }

    func change(_ work: Work) { changed = Draft(work, picture: UIImage(contentsOfFile: Pieces.shared.picture(work.id).path), isNew: false) }

    func delete(_ work: Work, _ course: Course, _ settings: Settings) {
        Pieces.shared.delete(work.id)
        course.forget(passages: [work.id + "/"])
        course.adopt(settings)
    }

    func begin(_ excerpt: String, _ course: Course, anyway: Bool) {
        course.focus(on: excerpt)
        (self.anyway, plays) = (anyway, true)
    }

    /// The page opens: an exercise that was not confirmed when the app was ended comes back.
    func appear(_ course: Course, _ settings: Settings) {
        course.adopt(settings)
        if source == nil, let left = Draft.kept, left.work.isExercise == true { source = .draft(left) }
    }

    /// A new one is kept; `starts`: it begins now.
    func keep(_ work: Work, _ starts: Bool, _ course: Course, _ settings: Settings) {
        course.adopt(settings)
        guard starts, let excerpt = work.excerpts.first else { return }
        course.focus(on: excerpt.id)
        // The page above has to be gone first.
        Task {
            try? await Clock.wait(0.6)
            (anyway, plays) = (false, true)
        }
    }
}
