import Observation
import PDFKit
import UIKit

/// A piece whose scores are looked for and kept: of the list, of the user's own list, or one that is only in Learn a piece.
struct ScorePiece: Hashable {
    /// Its number on the page Repertoire, nothing where it has none.
    var id: String?
    var title: String, composer: String
    /// Its page at IMSLP, and the version at MuseScore that fits.
    var page: String?, museScore: String?
}

/// A score that came in: pages as they were published, a file with notes, or the notes that the app read from pages. None takes the place of another.
struct Taken: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case pages, file, reading }
    var id = String(UUID().uuidString.prefix(8)).lowercased()
    var kind: Kind
    var piece: String?, title: String, composer: String
    /// Where it is from, and what the file was called there.
    var place: String, name: String
    var added = Date()
    /// Of pages: how many there are, and those that are the piece; nothing as long as nobody chose.
    var count: Int?, chosen: [Int]?
    /// The piece in Pieces that has the notes.
    var work: String?
    /// The pages that the notes were read from.
    var from: String?
}

/// All scores that came in, one file each beside a list of them.
@MainActor @Observable
final class Originals {
    /// The checks set another folder.
    static var shared = Originals()

    private(set) var all: [Taken] = []
    /// The notes that a piece is worked on with, by its number, where the user's own list does not say it.
    private var uses: [String: String] = [:]
    @ObservationIgnored private let folder: URL
    private var file: URL { folder.appending(path: "originals.json") }
    private struct Saved: Codable { var version = 1, all: [Taken], uses: [String: String] }

    init(_ folder: URL = .applicationSupportDirectory.appending(path: "originals")) {
        self.folder = folder
        guard let saved = Kept.read(Saved.self, folder.appending(path: "originals.json"), "Your scores") else { return }
        (all, uses) = (saved.all, saved.uses)
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Kept.write(JSONEncoder().encode(Saved(all: all, uses: uses)), to: file)
        } catch { log.error("list of scores not written: \(error)") }
    }

    // MARK: What comes in

    /// Pages stay as they came, to the byte.
    func take(pages data: Data, _ name: String, from place: String, for piece: ScorePiece) throws -> Taken {
        guard let own = PDFDocument(data: data), own.pageCount > 0, !own.isLocked else { throw Sheet.Unfit("the pages cannot be opened") }
        // The same file again is the one that is there.
        if let same = of(piece).first(where: { $0.kind == .pages && $0.count == own.pageCount && url(of: $0).flatMap { try? Data(contentsOf: $0) } == data }) { return same }
        let new = Taken(kind: .pages, piece: piece.id, title: piece.title, composer: piece.composer, place: place, name: name, count: own.pageCount)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appending(path: new.id + ".pdf"), options: .atomic)
        log.notice("score of \(piece.id ?? piece.title): \(own.pageCount) pages from \(place), \(name), \(data.count) bytes, kept as \(new.id)")
        all.insert(new, at: 0)
        save()
        return new
    }

    /// Pictures become pages, each as large as a sheet of paper.
    func take(pictures: [UIImage], from place: String, for piece: ScorePiece) throws -> Taken {
        guard let data = Self.pages(pictures).dataRepresentation() else { throw Sheet.Unfit("the pictures cannot be opened") }
        return try take(pages: data, counted(pictures.count, "picture"), from: place, for: piece)
    }

    /// A file with notes becomes a piece, and stays beside it.
    func take(notes data: Data, _ name: String, from place: String, for piece: ScorePiece) throws -> Work {
        var sheet = try Sheet(file: data)
        if piece.id != nil || sheet.title.isEmpty { (sheet.title, sheet.composer) = (piece.title, piece.composer) }
        let work = Work(id: Pieces.newID(), sheet: sheet, source: .file)
        Pieces.shared.save(work)
        Pieces.shared.keep(data, "musicxml", of: work.id)
        log.notice("score of \(piece.id ?? piece.title): notes from \(place), \(name), \(data.count) bytes, \(sheet.bars.count) bars, as \(work.id)")
        add(work, Taken(kind: .file, piece: piece.id, title: piece.title, composer: piece.composer, place: place, name: name, work: work.id))
        return work
    }

    /// The app read these notes from pages.
    func read(_ work: Work, from pages: Taken) {
        add(work, Taken(kind: .reading, piece: pages.piece, title: pages.title, composer: pages.composer, place: pages.place, name: pages.name, work: work.id, from: pages.id))
    }

    private func add(_ work: Work, _ new: Taken) {
        all.removeAll { $0.work == work.id }
        all.insert(new, at: 0)
        if let piece = new.piece { uses[piece] = work.id }
        save()
    }

    func choose(_ pages: [Int]?, of taken: Taken) {
        guard let place = all.firstIndex(where: { $0.id == taken.id }), all[place].chosen != pages else { return }
        all[place].chosen = pages
        save()
    }

    func delete(_ taken: Taken) {
        log.notice("score \(taken.id) of \(taken.piece ?? taken.title) deleted: \(taken.kind.rawValue) from \(taken.place)")
        all.removeAll { $0.id == taken.id }
        if taken.kind == .pages { try? FileManager.default.removeItem(at: folder.appending(path: taken.id + ".pdf")) }
        if let work = taken.work {
            uses = uses.filter { $0.value != work }
            Pieces.shared.delete(work)
        }
        save()
    }

    // MARK: What there is

    /// The scores of a piece, the newest first. One that was taken off the list and added again finds them by its name.
    func of(_ piece: ScorePiece) -> [Taken] {
        let name = Self.name(piece.title, piece.composer)
        return all.filter { one in
            (one.piece != nil && one.piece == piece.id || !name.isEmpty && Self.name(one.title, one.composer) == name) && (one.kind == .pages || one.work.map { Pieces.shared[$0] != nil } ?? false)
        }
    }
    private static func name(_ title: String, _ composer: String) -> String { title.isEmpty ? "" : (PieceList.split(title) + ["/"] + PieceList.split(composer)).joined(separator: " ") }

    /// Notes from before scores were kept, by their name or as the user's own list has them, and the pictures of the pages that they were read from.
    func earlier(_ piece: ScorePiece, _ own: String?) -> [Taken] {
        let name = Self.name(piece.title, piece.composer)
        return Pieces.shared.listed.filter { work in work.source != .own && (work.id == own || !name.isEmpty && Self.name(work.sheet.title, work.sheet.composer) == name) && !all.contains { $0.work == work.id } }.flatMap { work -> [Taken] in
            let isRead = work.source == .picture, place = isRead ? "Pages" : work.source == .hand ? "Written by hand" : "File"
            return [Taken(id: "work-" + work.id, kind: isRead ? .reading : .file, piece: piece.id, title: piece.title, composer: piece.composer, place: place, name: "", added: work.added, work: work.id)] + [pictured(work)].compactMap { $0 }
        }
    }

    /// The pages that a piece was read from: the file as it came, or the picture that was kept of it.
    func pages(of work: Work) -> Taken? { all.first { $0.work == work.id }.flatMap { own in all.first { $0.id == own.from } } ?? pictured(work) }
    private func pictured(_ work: Work) -> Taken? {
        guard work.source == .picture, FileManager.default.fileExists(atPath: Pieces.shared.picture(work.id).path) else { return nil }
        return Taken(id: "picture-" + work.id, kind: .pages, piece: nil, title: work.sheet.title, composer: work.sheet.composer, place: "Pages", name: "as the app kept them", added: work.added, work: nil)
    }

    /// Pages that belong to no piece, and of which none was made.
    var loose: [Taken] { all.filter { one in one.kind == .pages && one.piece == nil && !all.contains { $0.from == one.id && $0.work.map { Pieces.shared[$0] != nil } ?? false } } }

    /// The notes in use: as the user's own list has it, as it was chosen here, or the newest.
    func use(of piece: ScorePiece, _ own: String?) -> String? {
        [own, piece.id.flatMap { uses[$0] }].compactMap { $0 }.first { Pieces.shared[$0] != nil } ?? (of(piece) + earlier(piece, nil)).lazy.compactMap(\.work).first
    }
    func use(_ work: String, for piece: String) { uses[piece] = work; save() }

    /// The pages as a file.
    func url(of taken: Taken) -> URL? {
        guard taken.kind == .pages else { return nil }
        guard taken.id.hasPrefix("picture-") else { return folder.appending(path: taken.id + ".pdf") }
        let made = URL.cachesDirectory.appending(path: taken.id + ".pdf")
        if FileManager.default.fileExists(atPath: made.path) { return made }
        guard let picture = UIImage(contentsOfFile: Pieces.shared.picture(String(taken.id.dropFirst(8))).path), let data = Self.pages(Self.parted(picture)).dataRepresentation() else { return nil }
        do { try data.write(to: made, options: .atomic) } catch { log.error("pages of \(taken.id) not made: \(error)"); return nil }
        return made
    }

    /// The pages of a picture that holds them one below the other, all of one height (PhotoReader.joined).
    static func parted(_ picture: UIImage) -> [UIImage] {
        guard let image = picture.cgImage else { return [picture] }
        let count = Int((Double(image.height) / Double(image.width) / 1.4).rounded())
        guard count > 1 else { return [picture] }
        return (0..<count).compactMap { image.cropping(to: CGRect(x: 0, y: image.height * $0 / count, width: image.width, height: image.height * ($0 + 1) / count - image.height * $0 / count)) }.map { UIImage(cgImage: $0) }
    }

    /// Each picture on a page as high or as wide as A4.
    static func pages(_ pictures: [UIImage]) -> PDFDocument {
        let out = PDFDocument()
        for picture in pictures {
            let scale = 842 / max(picture.size.width, picture.size.height, 1), box = CGRect(x: 0, y: 0, width: picture.size.width * scale, height: picture.size.height * scale)
            if let page = PDFPage(image: picture, options: [.mediaBox: box, .compressionQuality: 0.85]) { out.insert(page, at: out.pageCount) }
        }
        return out
    }
}

/// Pages as they were published on the paper that was chosen: whole, as large as the paper takes them, and in their own colours.
enum PagesOnPaper {
    /// What no printer reaches at the edge, in millimetres.
    static let edge = 5.0

    static func pdf(_ document: PDFDocument, _ pages: [Int], _ paper: PrintedScore.Paper, title: String) throws -> Data {
        let out = NSMutableData(), point = PrintedScore.point, area = CGSize(width: paper.page.width * point, height: paper.page.height * point)
        var box = CGRect(x: 0, y: 0, width: paper.sheet.width * point, height: paper.sheet.height * point)
        guard let consumer = CGDataConsumer(data: out), let context = CGContext(consumer: consumer, mediaBox: &box, [kCGPDFContextTitle: title] as CFDictionary) else { throw PrintedScore.Unprintable(description: "no PDF") }
        for side in paper.sides(pages.count) {
            context.beginPDFPage(nil)
            for (place, number) in side.enumerated() {
                guard let number, let page = document.page(at: pages[number]) else { continue }
                context.saveGState()
                context.translateBy(x: CGFloat(place) * area.width, y: 0)
                context.clip(to: CGRect(origin: .zero, size: area))
                draw(page, on: area, turns: paper != .booklet, in: context)
                context.restoreGState()
            }
            context.endPDFPage()
        }
        context.closePDF()
        return out as Data
    }

    /// How a page stands to be read.
    static func size(of page: PDFPage) -> CGSize {
        let box = page.bounds(for: .cropBox)
        return page.rotation % 180 == 0 ? box.size : CGSize(width: box.height, height: box.width)
    }

    /// `turns`: a page that is wider than high lies along the paper.
    private static func draw(_ page: PDFPage, on area: CGSize, turns: Bool, in context: CGContext) {
        let own = size(of: page), lies = turns && own.width > own.height
        guard own.width > 0, own.height > 0 else { return }
        let area = lies ? CGSize(width: area.height, height: area.width) : area
        if lies { context.translateBy(x: area.height, y: 0); context.rotate(by: .pi / 2) }
        let spot = place(own, ink(of: page, own), on: area)
        context.translateBy(x: spot.x, y: spot.y)
        context.scaleBy(x: spot.scale, y: spot.scale)
        page.draw(with: .cropBox, to: context)
    }

    /// The whole page in the middle. Only where ink would lie at the edge, out of a printer's reach, is it moved or made smaller.
    static func place(_ page: CGSize, _ ink: CGRect, on area: CGSize) -> (x: CGFloat, y: CGFloat, scale: CGFloat) {
        let edge = edge * PrintedScore.point
        var scale = min(area.width / page.width, area.height / page.height)
        if abs(scale - 1) < 0.012 { scale = 1 }
        if !ink.isEmpty { scale = min(scale, (area.width - 2 * edge) / ink.width, (area.height - 2 * edge) / ink.height) }
        func shift(_ whole: CGFloat, _ page: CGFloat, _ from: CGFloat, _ to: CGFloat) -> CGFloat {
            let middle = (whole - page * scale) / 2
            return ink.isEmpty ? middle : max(edge - from * scale, min(whole - edge - to * scale, middle))
        }
        return (shift(area.width, page.width, ink.minX, ink.maxX), shift(area.height, page.height, ink.minY, ink.maxY), scale)
    }

    /// Where something is printed, in points from the lower left corner; a speck of dust does not count.
    static func ink(of page: PDFPage, _ own: CGSize) -> CGRect {
        let scale = 300 / max(own.width, own.height), width = max(1, Int(own.width * scale)), height = max(1, Int(own.height * scale))
        var dots = [UInt8](repeating: 255, count: width * height)
        let isDrawn = dots.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.scaleBy(x: scale, y: scale)
            page.draw(with: .cropBox, to: context)
            return true
        }
        guard isDrawn else { return .zero }
        // Darker than the paper of the page, which may be yellow.
        let paper = Int(dots.sorted()[dots.count * 3 / 4]), limit = UInt8(max(0, min(paper - 60, 170)))
        var isInk = dots.map { $0 < limit }
        // The dark edge of a scan is none: what hangs together with the border goes.
        var edge = (0..<width).flatMap { [$0, (height - 1) * width + $0] } + (0..<height).flatMap { [$0 * width, $0 * width + width - 1] }
        while let dot = edge.popLast() {
            guard isInk[dot] else { continue }
            isInk[dot] = false
            let column = dot % width, row = dot / width
            if column > 0 { edge.append(dot - 1) }
            if column < width - 1 { edge.append(dot + 1) }
            if row > 0 { edge.append(dot - width) }
            if row < height - 1 { edge.append(dot + width) }
        }
        var columns = [Int](repeating: 0, count: width), rows = [Int](repeating: 0, count: height)
        for row in 0..<height { for column in 0..<width where isInk[row * width + column] { columns[column] += 1; rows[row] += 1 } }
        guard let left = columns.firstIndex(where: { $0 > 1 }), let right = columns.lastIndex(where: { $0 > 1 }), let top = rows.firstIndex(where: { $0 > 1 }), let bottom = rows.lastIndex(where: { $0 > 1 }) else { return .zero }
        // The first row of the dots is the upper one.
        return CGRect(x: CGFloat(left) / scale, y: CGFloat(height - 1 - bottom) / scale, width: CGFloat(right - left + 1) / scale, height: CGFloat(bottom - top + 1) / scale)
    }
}
