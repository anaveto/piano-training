import PDFKit
import SwiftUI
#if canImport(PhotoScore)
import PhotoScore
#endif

/// Reads sheet music from a picture with homr (tools/photo-reader). Without its library and models the app has no such reader.
enum PhotoReader {
    private static let models = ["segnet", "staff_pieces", "staff_relations", "encoder", "decoder"].map { Bundle.main.url(forResource: $0, withExtension: "onnx") }

    static var isThere: Bool { reader != nil }
    static let nothingRead = "No notes were found in it. Take each page by itself, from straight above and so close that it fills the picture, and wait until its lines are sharp."
    typealias Reader = @Sendable (UIImage, Int, PhotoNote, _ progress: @escaping @Sendable (Double) -> Bool) async throws -> (sheet: Sheet, fixes: ScanFixes, unclear: [Sheet.Place], words: String)
    /// Reads one picture; `words`: what it wrote itself. A test puts its own here: the Mac has none.
    #if canImport(PhotoScore)
    nonisolated(unsafe) static var reader: Reader? = {
        guard models.allSatisfy({ $0 != nil }) else { return nil }
        let own: Reader = { try await read($0, $1, $2, progress: $3) }
        return own
    }()
    #else
    nonisolated(unsafe) static var reader: Reader?
    #endif

    /// The picture upright, and no larger than a page needs.
    static func upright(_ picture: UIImage, most: CGFloat = 3000) -> UIImage {
        let size = CGSize(width: picture.size.width * picture.scale, height: picture.size.height * picture.scale), scale = min(1, most / max(size.width, size.height))
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (1, true)
        let own = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        return UIGraphicsImageRenderer(size: own, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: own))
            picture.draw(in: CGRect(origin: .zero, size: own))
        }
    }

    // MARK: Pages

    /// What was read from the pages of one go, which stand one below the other; `empty`: the numbers of those without notes.
    struct Reading {
        var sheet = Sheet(), fixes = ScanFixes(), pages: [UIImage] = [], empty: [Int] = []
        /// The reading's number in the log.
        var number = 0
        /// Small notes at which the picture does not show whether they have the stroke: they are written as most are, and found scores may know better.
        var unclear: [Sheet.Place] = []
        /// Which piece it may be, the likeliest first (KnownPiece.swift).
        var names: [KnownPiece.Name] = []
        /// What is kept beside the piece that it becomes: what was written for each of `pages`.
        var kept = ScanKept(pages: [])
    }

    /// Each page is read by itself, as large as the reader takes it, repaired, and put below the ones before. `page` is asked for each when its turn comes.
    /// `texts`: what the reader wrote for each page before; it is not asked again, and the pages are as they were prepared then. `source`: where the pictures come from, for the log. `knows`: which piece it is, is looked for. `keepsEmpty`: a page without notes stays in the picture. `blurred`: a page is not sharp; false ends the reading.
    @MainActor static func read(_ count: Int, from source: String, texts: [String?]? = nil, keepsEmpty: Bool = false, knows: Bool = true, blurred: ((Int) async -> Bool)? = nil, progress: @escaping @Sendable (Int, Double) -> Bool,
                                page: (Int) async -> UIImage?) async throws -> Reading {
        let note = PhotoNote("\(source), \(count) page\(count == 1 ? "" : "s")")
        var out = Reading(), top: CGFloat = 0, failure: Error?
        out.number = note.number
        do {
            for number in 0..<count {
                guard progress(number, 0) else { throw CancellationError() }
                guard let own = await page(number) else {
                    note.say("page \(number + 1): no picture")
                    // Else its bars would be gone from the piece.
                    guard texts == nil else { throw Sheet.Unfit("a page is gone") }
                    continue
                }
                let (picture, isBlurred) = texts != nil ? (own, false) : await prepared(own, number + 1, note)
                var text: String?
                if isBlurred, let blurred {
                    note.say("page \(number + 1): asks, as it is blurred")
                    guard await blurred(number + 1) else { throw CancellationError() }
                    note.say("page \(number + 1): is read as it is")
                }
                do {
                    var sheet: Sheet, own: ScanFixes
                    let unclear: [Sheet.Place]
                    if let texts {
                        guard let words = texts[number] else { throw Sheet.Unfit("no notes") }
                        text = words
                        (sheet, own, unclear) = try await corrected(words, picture, number + 1, note)
                    } else {
                        guard let reader else { throw Sheet.Unfit("no reader of pictures") }
                        let found = try await reader(picture, number + 1, note) { progress(number, $0) }
                        (sheet, own, unclear, text) = (found.sheet, found.fixes, found.unclear, found.words)
                    }
                    if !out.sheet.bars.isEmpty {
                        let before = out.sheet.time(at: out.sheet.bars.count - 1), isTold = sheet.goOn(after: out.sheet)
                        // What the page before says, too, needs no comparing.
                        if sheet.bars.first?.time == before { own.items.removeAll { $0.change.kind == .metre && $0.change.bars.lowerBound == 0 } }
                        if isTold { own.add(doubts: [ScanRepair.metre(before, at: 0, from: "page before")]) }
                        for place in own.items.indices { own.items[place].id = place }
                    }
                    out.unclear += unclear.map { $0.moved(out.sheet.bars.count) }
                    out.fixes.add(own, bars: out.sheet.bars.count, down: top)
                    if out.sheet.bars.isEmpty { out.sheet = sheet.moved(down: top) } else { out.sheet.append(sheet.moved(down: top)) }
                } catch {
                    note.say("page \(number + 1): ended, \(error)")
                    if let texts, texts[number] != nil { throw error }
                    guard progress(number, 1) else { throw CancellationError() }
                    (failure, out.empty) = (error, out.empty + [number + 1])
                    guard keepsEmpty else { continue }
                }
                out.pages.append(picture)
                out.kept.pages.append(.init(text: text, height: picture.size.height, number: number))
                top += picture.size.height
            }
            guard !out.sheet.bars.isEmpty else { throw failure ?? Sheet.Unfit("no notes") }
        } catch {
            note.say(error is CancellationError ? "given up" : "failed, \(error)")
            throw error
        }
        // Once for all pages: the piece that it is, and what is known of it where they leave something open.
        if knows {
            let found = await KnownPiece.look(out.sheet, out.fixes, out.unclear, out.pages, isQuiet: texts != nil)
            (out.sheet, out.fixes, out.names) = (found.sheet, found.fixes, found.names)
        }
        // The end of the piece tells the key, and that is on its last page.
        out.sheet.isMinor = out.sheet.looksMinor
        // A bar that does not add up, or was made to.
        let bars = out.sheet.bars, wrong = bars.indices.filter { bars[$0].isRepaired || out.sheet.excess($0) != 0 }
        note.say("done: \(bars.count) bars, \(wrong.count) that did not add up\(wrong.isEmpty ? "" : " (\(wrong.prefix(40).map { String($0 + 1) }.joined(separator: " ")))"), \(out.empty.count) pages without notes\(4 * wrong.count > bars.count ? ": a poor reading" : "")")
        return out
    }

    // MARK: Pieces that were read before

    /// Once for each version of the corrections: every piece that was read from a picture. While somebody plays the first notes after the start it waits.
    @MainActor static func correctAgain() async {
        try? await Clock.wait(10)
        await Pieces.shared.correctAgain(corrects: Store.shared.settings.correctsScans, found: logged) { piece, kept in try await again(piece, kept) }
    }

    /// What the app's corrections make now of the reading that is kept with a piece. The reader is not asked again: it takes some seconds a page.
    @MainActor private static func again(_ piece: Work, _ kept: ScanKept) async throws -> Sheet {
        let picture = UIImage(contentsOfFile: Pieces.shared.picture(piece.id).path)?.cgImage, tops = kept.pages.reduce(into: [0.0]) { $0.append($0.last! + $1.height) }
        // Of a book that is too long for one picture (JPEG ends at 65,535 points) the pages are drawn again out of its file.
        let file = picture == nil ? Originals.shared.pages(of: piece).flatMap(Originals.shared.url).flatMap { PDFDocument(url: $0) } : nil
        guard picture.map({ abs(Double($0.height) - tops.last!) < 2 }) ?? (file != nil) else { throw Sheet.Unfit("its picture is gone, or another one") }
        var found = try await read(kept.pages.count, from: "the kept reading of \(piece.id)", texts: kept.pages.map(\.text), keepsEmpty: true, knows: piece.isExercise != true, progress: { _, _ in true }) { page in
            if let picture { return picture.cropping(to: CGRect(x: 0, y: tops[page], width: Double(picture.width), height: kept.pages[page].height)).map { UIImage(cgImage: $0) } }
            guard let own = kept.pages[page].number.flatMap({ file?.page(at: $0) }), let drawn = await PagesDesk.picture(of: own), let image = drawn.cgImage else { return nil }
            let turned = await Task.detached(priority: .utility) {
                let turns = ScanTurn.needed(image).turns
                return turns == 0 ? drawn : ScanTurn.turned(image, turns).map { UIImage(cgImage: $0) } ?? drawn
            }.value
            return abs(turned.size.height - kept.pages[page].height) < 2 ? turned : nil
        }
        if kept.bars == nil ? !Store.shared.settings.correctsScans : kept.isPlain == true { found.fixes.set(false, in: &found.sheet) }
        return found.sheet
    }

    /// The reading of a piece from before it was kept, where the log still has it.
    @MainActor static func logged(_ piece: Work) -> ScanKept? {
        guard let photo = piece.photo, let picture = UIImage(contentsOfFile: Pieces.shared.picture(piece.id).path) else { return nil }
        let texts = (1...).lazy.map { log.kept("-photo\(photo)-page\($0).musicxml") }.prefix { $0 != nil }.compactMap { $0.map { String(decoding: $0, as: UTF8.self) } }
        return ScanKept(texts: Array(texts), of: piece.sheet, height: picture.size.height * picture.scale)
    }

    /// Whether the app would have to read the picture of a piece anew to know what it reads better by now.
    @MainActor static func isOld(_ piece: Work) async -> Bool {
        guard isThere, piece.source == .picture, piece.corrected == nil, FileManager.default.fileExists(atPath: Pieces.shared.picture(piece.id).path) else { return false }
        return await Pieces.shared.reading(piece.id) == nil && logged(piece) == nil
    }

    /// The picture of such a piece is read again. Nobody knows which of its bars the user changed: all that is read otherwise now is only offered.
    @MainActor static func readAgain(_ id: String, progress: @escaping @Sendable (Double) -> Bool) async throws {
        guard let piece = Pieces.shared[id], let picture = UIImage(contentsOfFile: Pieces.shared.picture(id).path)?.cgImage else { throw Sheet.Unfit("its picture is gone") }
        let cuts = piece.sheet.cuts(in: CGSize(width: picture.width, height: picture.height)), count = cuts.count - 1
        var found = try await read(count, from: "the picture of \(id)", keepsEmpty: true, knows: piece.isExercise != true, progress: { progress((Double($0) + $1) / Double(count)) }) { page in
            picture.cropping(to: CGRect(x: 0, y: cuts[page], width: Double(picture.width), height: cuts[page + 1] - cuts[page])).map { UIImage(cgImage: $0) }
        }
        if !Store.shared.settings.correctsScans { found.fixes.set(false, in: &found.sheet) }
        found.kept.number = 0
        Pieces.shared.take(found.sheet, found.kept, of: id, corrects: Store.shared.settings.correctsScans)
    }

    /// What the app's corrections make of what the reader wrote, beside whatever the user does.
    private static func corrected(_ words: String, _ picture: UIImage, _ page: Int, _ note: PhotoNote) async throws -> (sheet: Sheet, fixes: ScanFixes, unclear: [Sheet.Place]) {
        try await Task.detached(priority: .utility) {
            guard let image = picture.cgImage else { throw CocoaError(.fileReadCorruptFile) }
            return try ScanRepair.corrected(Data(words.utf8), image) { note.say("page \(page): \($0)") }
        }.value
    }

    /// One picture alone, for a part of a page.
    static func read(_ picture: UIImage, progress: @escaping @Sendable (Double) -> Bool) async throws -> (sheet: Sheet, fixes: ScanFixes) {
        let out = try await read(1, from: "a part of a page", knows: false, progress: { progress($1) }, page: { _ in picture })
        return (out.sheet, out.fixes)
    }

    /// Upright, as the camera may hand over a page on its side; and whether its lines are too pale to be sharp.
    private static func prepared(_ picture: UIImage, _ page: Int, _ note: PhotoNote) async -> (picture: UIImage, isBlurred: Bool) {
        await Task.detached(priority: .userInitiated) {
            let kept = note.keep(picture.jpegData(compressionQuality: 0.9), "page\(page).jpg")
            guard let image = picture.cgImage else { return (picture, false) }
            let (turns, look) = ScanTurn.needed(image)
            note.say("page \(page): \(image.width) x \(image.height), turned by \(turns) quarters, \(look); kept as \(kept)")
            return (turns == 0 ? picture : ScanTurn.turned(image, turns).map { UIImage(cgImage: $0) } ?? picture, look.isBlurred)
        }.value
    }

    /// How high a page is kept: the reader takes no more than 1920 points of width, and no screen shows a picture higher than 16,000.
    static func height(of count: Int) -> CGFloat { max(1600, min(3000, 16_000 / CGFloat(max(1, count)))) }

    /// One below the other. The picture knows where each begins.
    static func joined(_ pages: [UIImage]) -> UIImage {
        guard pages.count > 1 else { return pages[0] }
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (1, true)
        var boxes: [CGRect] = [], top: CGFloat = 0
        for page in pages {
            boxes.append(CGRect(origin: CGPoint(x: 0, y: top), size: page.size))
            top += page.size.height
        }
        let out = UIGraphicsImageRenderer(size: CGSize(width: pages.map(\.size.width).max()!, height: top), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: context.format.bounds.size))
            for (page, box) in zip(pages, boxes) { page.draw(at: box.origin) }
        }
        out.pageBoxes = boxes
        return out
    }

    /// The pages of a picture, upright.
    static func pages(of picture: UIImage) -> [UIImage] {
        let own = picture.pageBoxes.compactMap { picture.cgImage?.cropping(to: $0) }.map { UIImage(cgImage: $0) }
        return own.isEmpty ? [upright(picture)] : own
    }

    #if canImport(PhotoScore)
    /// Takes some seconds. `progress`: 0 to 1; false ends it. With what the app sees otherwise than the reader (ScanRepair.swift, ScanSigns.swift).
    private static func read(_ picture: UIImage, _ page: Int, _ note: PhotoNote, progress: @escaping @Sendable (Double) -> Bool) async throws -> (sheet: Sheet, fixes: ScanFixes, unclear: [Sheet.Place], words: String) {
        try await Task.detached(priority: .userInitiated) {
            let began = SystemClock.now()
            guard let image = picture.cgImage else { throw CocoaError(.fileReadCorruptFile) }
            let width = image.width, height = image.height
            var pixels = [UInt8](repeating: 255, count: 4 * width * height)
            guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 4 * width, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { throw CocoaError(.fileReadCorruptFile) }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            // Blue, green, red, and nothing.
            let bgr = [UInt8](unsafeUninitializedCapacity: 3 * width * height) { out, count in
                for index in 0..<width * height { for part in 0..<3 { out[3 * index + part] = pixels[4 * index + part] } }
                count = 3 * width * height
            }
            let files = try models.map { try Data(contentsOf: $0!, options: .mappedIfSafe) }
            guard let reader = withBytes(files, { photo_reader($0, Int32(min(4, ProcessInfo.processInfo.activeProcessorCount))) }) else { throw Sheet.Unfit("the reader did not start") }
            defer { photo_reader_free(reader) }
            note.say("page \(page): the reader is ready after \(String(format: "%.1f", SystemClock.now() - began)) s")
            final class Box { let call: @Sendable (Double) -> Bool; init(_ call: @escaping @Sendable (Double) -> Bool) { self.call = call } }
            let box = Unmanaged.passRetained(Box(progress))
            defer { box.release() }
            var failed: Int32 = 0
            guard let text = photo_read(reader, bgr, width, height, { Unmanaged<Box>.fromOpaque($0!).takeUnretainedValue().call($1) }, box.toOpaque(), &failed) else { throw Sheet.Unfit("nothing was read") }
            defer { photo_text_free(text) }
            let words = String(cString: text)
            let kept = note.keep(Data(words.utf8), "page\(page).musicxml")
            note.say("page \(page): read in \(String(format: "%.1f", SystemClock.now() - began)) s\(failed == 0 ? "" : ", failed \(failed)"), \(words.components(separatedBy: "<measure").count - 1) bars, \(words.components(separatedBy: "<pitch>").count - 1) notes, \(words.components(separatedBy: "<rest").count - 1) rests; kept as \(kept)")
            guard failed == 0 else { throw Sheet.Unfit(words) }
            let own = try ScanRepair.corrected(Data(words.utf8), image) { note.say("page \(page): \($0)") }
            return (own.sheet, own.fixes, own.unclear, words)
        }.value
    }

    private static func withBytes<Out>(_ files: [Data], _ body: (UnsafePointer<PhotoBytes>) -> Out) -> Out {
        func go(_ index: Int, _ all: [PhotoBytes]) -> Out {
            guard index < files.count else { return all.withUnsafeBufferPointer { body($0.baseAddress!) } }
            return files[index].withUnsafeBytes { go(index + 1, all + [PhotoBytes(data: $0.bindMemory(to: UInt8.self).baseAddress, length: files[index].count)]) }
        }
        return go(0, [])
    }
    #endif
}

/// One reading of a photo from its start to its end, for the time when something in it was wrong: each step is a line in the log with the number of the reading,
/// and the pictures and what the reader wrote are kept beside the log, by the names that the lines give.
final class PhotoNote: Sendable {
    let number: Int
    private let began = Date()

    /// `source`: where the pictures come from.
    init(_ source: String) {
        number = UserDefaults.standard.integer(forKey: "photoNumber") + 1
        UserDefaults.standard.set(number, forKey: "photoNumber")
        say("from \(source)")
    }

    func say(_ text: String) { log.notice("photo \(self.number): \(text, privacy: .public), after \(String(format: "%.1f", -self.began.timeIntervalSinceNow), privacy: .public) s") }

    /// Its name beside the log.
    func keep(_ data: Data?, _ name: String) -> String { data.map { log.keep($0, "photo\(number)-\(name)") } ?? "nothing: \(name) could not be written" }
}

extension UIImage {
    private static let boxes = malloc(1)!
    /// Where the pages of one go stand in it, one below the other; none for a single page.
    fileprivate(set) var pageBoxes: [CGRect] {
        get { objc_getAssociatedObject(self, Self.boxes) as? [CGRect] ?? [] }
        set { objc_setAssociatedObject(self, Self.boxes, newValue, .OBJC_ASSOCIATION_RETAIN) }
    }
}

private enum SystemClock { static func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 } }
