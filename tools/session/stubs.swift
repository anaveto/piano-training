import SwiftUI
struct Log: Sendable {
    struct Line: ExpressibleByStringInterpolation {
        enum Privacy { case `public` }
        struct StringInterpolation: StringInterpolationProtocol {
            var text = ""
            init(literalCapacity: Int, interpolationCount: Int) {}
            mutating func appendLiteral(_ literal: String) { text += literal }
            mutating func appendInterpolation(_ value: some Any, privacy: Privacy = .public) { text += "\(value)" }
        }
        let text: String
        init(stringLiteral value: String) { text = value }
        init(stringInterpolation: StringInterpolation) { text = stringInterpolation.text }
    }
    nonisolated(unsafe) static var on = false
    nonisolated(unsafe) static var lines: [String] = []
    /// What a program does at an error (start.swift).
    nonisolated(unsafe) static var heard: (String) -> Void = { _ in }
    /// Libraries answer side by side, each in a thread of its own.
    private static let own = NSLock()
    func put(_ l: Line) { if Log.on { Self.own.withLock { Log.lines.append(String(format: "%.3f ", Clock.now) + l.text) } } }
    func notice(_ l: Line) { put(l) }
    func debug(_ l: Line) {}
    func error(_ l: Line) { put(Line(stringLiteral: "ERROR " + l.text)); print("LOG ERROR", l.text)
        Log.heard(l.text)
    }
    func detail(_ l: Line) {}
    nonisolated(unsafe) static var kept: [(name: String, data: Data)] = []
    func kept(_ end: String) -> Data? { Self.kept.last { "-\($0.name)".hasSuffix(end) }?.data }
    func keep(_ data: Data, _ name: String) -> String {
        if Log.on { Self.own.withLock { Log.kept.append((name, data)) } }
        return name
    }
}
let log = Log()
struct Drawing {
    /// Where the heads stand; nothing else is drawn.
    let heads: [Int: (x: Double, y: Double)]
    var boxes: [CGRect] = []
    init(_ line: Piece.Line, of piece: Piece, secret: Set<Int> = []) { heads = Dictionary(line.heads.map { ($0.note, (Double($0.x) + 0.6 * Self.space, Double($0.y))) }) { first, _ in first } }
    @MainActor func paths(of extra: Passage.Extra, in row: SightReader.Row) -> [Path] { [] }
}
@MainActor @Observable final class Player {
    /// What is set for the sound, as at the first start.
    var output = Output.separate
    var fading = 20
    var clicksOnKeyboard = true
    var beatLevel = 100
    var subdivisionLevel = 100
    var listenTempo = MetronomeAudition.first.tempo
    var listenMetre = MetronomeAudition.first.metre
    /// How often the sounds of the metronome were put back.
    var resets = 0
    func resetSounds() { resets += 1 }
    @ObservationIgnored var clicks: [(at: Double, strong: Bool)] = []
    @ObservationIgnored var performed: [(at: Double?, notes: [Sheet.Sounding])] = []
    @ObservationIgnored var stops = 0
    /// `cut`: how many times something that sounded was stopped for what came next.
    @ObservationIgnored var cut = 0
    var velocity = 60
    /// Why nothing can be played.
    @ObservationIgnored var problem: (any Error)?
    @discardableResult func perform(_ notes: [Sheet.Sounding], at time: Double? = nil, follows: Bool = false) throws -> Double {
        if let problem { throw problem }
        if !follows, let last = performed.last, let at = last.at, (last.notes.map(\.off).max() ?? 0) + at > Clock.now { cut += 1 }
        performed.append((time, notes))
        sounded.append(notes.map(\.key))
        return time ?? Clock.now
    }
    func ahead(for all: Set<Sheet.Instrument>) -> Double { 0.07 }
    /// The questions of Ear and the chords.
    var played: [[Int]] = []
    /// The keys of all that it played, in order.
    var sounded: [[Int]] = []
    /// How long each note of a question was to sound.
    @ObservationIgnored var lengths: [Double] = []
    func play(_ moments: [[Int]], duration: Double, spacing: Double) throws { lengths.append(duration); played.append(moments.flatMap { $0 }); sounded.append(moments.flatMap { $0 }) }
    func times(_ count: Int, duration: Double, spacing: Double) -> (lastStart: Double, end: Double) { let s = Double(count - 1) * (duration + spacing); return (s, s + duration) }
    func stop() { stops += 1 }
    /// Applause and coughs.
    var sounds: [String] = []
    func play(sound name: String, _ level: Float) throws { sounds.append(name) }
    /// The ticks between the beats.
    var between: [Double] = []
    func startClicks(_ settings: Settings, with second: Sheet.Instrument? = nil) {}
    func click(at time: Double, strong: Bool, between isBetween: Bool = false) { if isBetween { between.append(time) } else { clicks.append((time, strong)) } }
    func stopClicks() {}
}

extension Color { static let paper = Color.white, card = Color.white, button = Color.white }; extension ShapeStyle where Self == Color { static var reading: Color { .black } }

/// The words in a picture (IdentifyView.swift): a test puts there what is to be read.
extension PieceSearch {
    nonisolated(unsafe) static var seen: [KnownPiece.Line] = []
    nonisolated static func words(_ picture: UIImage) async -> [KnownPiece.Line] { seen }
}
/// Which piece the pages are that a test reads: none, unless it says so.
extension KnownPiece {
    @MainActor static var knows: (Sheet, ScanFixes, [Sheet.Place], [UIImage]) -> Found = { sheet, fixes, _, _ in Found(sheet: sheet, fixes: fixes, names: []) }
    @MainActor static func look(_ sheet: Sheet, _ fixes: ScanFixes, _ unclear: [Sheet.Place], _ pages: [UIImage], isQuiet: Bool = false) async -> Found { knows(sheet, fixes, unclear, pages) }
}

#if !canImport(UIKit)
import PDFKit
/// A picture, as the iPad has it: here for the rules that take one in, turn it, cut it or make a page of it.
final class UIImage: NSObject, @unchecked Sendable {
    let cgImage: CGImage?, scale: CGFloat = 1
    var size: CGSize { CGSize(width: cgImage?.width ?? 0, height: cgImage?.height ?? 0) }
    /// Without anything in it.
    override init() { cgImage = nil }
    init(cgImage: CGImage) { self.cgImage = cgImage }
    /// Not of a PDF, which only the Mac takes for a picture.
    init?(data: Data) {
        guard let file = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetType(file) as String? != "com.adobe.pdf", let image = CGImageSourceCreateImageAtIndex(file, 0, nil) else { return nil }
        cgImage = image
    }
    convenience init?(contentsOfFile path: String) { if let data = FileManager.default.contents(atPath: path) { self.init(data: data) } else { return nil } }
    func jpegData(compressionQuality: CGFloat) -> Data? { cgImage.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .jpeg, properties: [.compressionFactor: compressionQuality]) } }
    func draw(at place: CGPoint) { draw(in: CGRect(origin: place, size: size)) }
    func draw(in box: CGRect) { cgImage.map { NSImage(cgImage: $0, size: size) }?.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil) }
}
typealias UIColor = NSColor
final class UIGraphicsImageRendererFormat { var scale: CGFloat = 1, opaque = false; fileprivate(set) var bounds = CGRect.zero }
struct UIGraphicsImageRendererContext {
    let cgContext: CGContext, format: UIGraphicsImageRendererFormat
    func fill(_ box: CGRect) { cgContext.fill(box) }
    func clip(to box: CGRect) { cgContext.clip(to: box) }
}
/// Its upper left corner is the beginning, as on the iPad.
struct UIGraphicsImageRenderer {
    let size: CGSize, format: UIGraphicsImageRendererFormat
    func image(_ draw: (UIGraphicsImageRendererContext) -> Void) -> UIImage {
        // Said, and no end of the program: then the test that asked for it fails, and the others go on.
        guard (1...30_000).contains(size.width), (1...30_000).contains(size.height) else { log.error("no picture of \(size.width) x \(size.height)"); return UIImage() }
        let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        format.bounds = CGRect(origin: .zero, size: size)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        draw(.init(cgContext: context, format: format))
        NSGraphicsContext.restoreGraphicsState()
        return UIImage(cgImage: context.makeImage()!)
    }
}
extension PDFPage {
    convenience init?(image: UIImage, options: [PDFPage.ImageInitializationOption: Any]) { self.init(image: image.cgImage.map { NSImage(cgImage: $0, size: image.size) } ?? NSImage(), options: options) }
    func thumbnail(of size: CGSize, for box: PDFDisplayBox) -> UIImage { let own: NSImage = thumbnail(of: size, for: box); return UIImage(cgImage: own.cgImage(forProposedRect: nil, context: nil, hints: nil)!) }
}
#endif
