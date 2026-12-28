import SwiftUI
import VisionKit
#if canImport(PhotoScore)
import PhotoScore
#endif

/// Reads sheet music from a picture with homr (tools/photo-reader). Without its library and models the app has no such reader.
enum PhotoReader {
    private static let models = ["segnet", "staff_pieces", "staff_relations", "encoder", "decoder"].map { Bundle.main.url(forResource: $0, withExtension: "onnx") }

    static var isThere: Bool {
        #if canImport(PhotoScore)
        models.allSatisfy { $0 != nil }
        #else
        false
        #endif
    }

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
    }

    /// Each page is read by itself, as large as the reader takes it, repaired, and put below the ones before. `page` is asked for each when its turn comes.
    /// `keepsEmpty`: a page without notes stays in the picture.
    @MainActor static func read(_ count: Int, keepsEmpty: Bool = false, progress: @escaping @Sendable (Int, Double) -> Bool, page: (Int) -> UIImage?) async throws -> Reading {
        var out = Reading(), top: CGFloat = 0, failure: Error?
        for number in 0..<count {
            guard progress(number, 0) else { throw CancellationError() }
            guard let own = page(number) else { continue }
            let picture = await straight(own)
            do {
                let (sheet, own) = try await read(picture) { progress(number, $0) }
                out.fixes.add(own, bars: out.sheet.bars.count, down: top)
                if out.sheet.bars.isEmpty { out.sheet = sheet.moved(down: top) } else { out.sheet.append(sheet.moved(down: top)) }
            } catch {
                log.error("page \(number + 1): \(error, privacy: .public)")
                (failure, out.empty) = (error, out.empty + [number + 1])
                guard keepsEmpty else { continue }
            }
            out.pages.append(picture)
            top += picture.size.height
        }
        guard !out.sheet.bars.isEmpty else { throw failure ?? Sheet.Unfit("no notes") }
        return out
    }

    /// The camera may hand over a page on its side.
    private static func straight(_ picture: UIImage) async -> UIImage {
        await Task.detached(priority: .userInitiated) {
            guard let image = picture.cgImage, case let turns = ScanTurn.needed(image), turns > 0, let own = ScanTurn.turned(image, turns) else { return picture }
            log.notice("page turned by \(turns) quarters")
            return UIImage(cgImage: own)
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

    /// Takes some seconds. `progress`: 0 to 1; false ends it. With what the app sees otherwise than the reader (ScanRepair.swift).
    static func read(_ picture: UIImage, progress: @escaping @Sendable (Double) -> Bool) async throws -> (sheet: Sheet, fixes: ScanFixes) {
        #if canImport(PhotoScore)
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
            log.notice("photo reader ready after \(SystemClock.now() - began) s")
            final class Box { let call: @Sendable (Double) -> Bool; init(_ call: @escaping @Sendable (Double) -> Bool) { self.call = call } }
            let box = Unmanaged.passRetained(Box(progress))
            defer { box.release() }
            var failed: Int32 = 0
            guard let text = photo_read(reader, bgr, width, height, { Unmanaged<Box>.fromOpaque($0!).takeUnretainedValue().call($1) }, box.toOpaque(), &failed) else { throw Sheet.Unfit("nothing was read") }
            defer { photo_text_free(text) }
            let words = String(cString: text)
            log.notice("photo \(width) x \(height) read in \(SystemClock.now() - began) s, failed \(failed)")
            guard failed == 0 else { throw Sheet.Unfit(words) }
            var sheet = try Sheet(file: Data(words.utf8))
            sheet.repairRhythm()
            let own = ScanRepair.plain(sheet, file: Data(words.utf8), picture: image)
            let fixes = ScanFixes(own.changes, own.doubts, in: &sheet)
            if let ink = ScanInk(image) { sheet = ScanSigns.added(to: sheet, ink: ink, picture: image) }
            log.notice("repaired and its signs found after \(SystemClock.now() - began) s")
            return (sheet, fixes)
        }.value
        #else
        throw Sheet.Unfit("no reader of pictures")
        #endif
    }

    #if canImport(PhotoScore)
    private static func withBytes<Out>(_ files: [Data], _ body: (UnsafePointer<PhotoBytes>) -> Out) -> Out {
        func go(_ index: Int, _ all: [PhotoBytes]) -> Out {
            guard index < files.count else { return all.withUnsafeBufferPointer { body($0.baseAddress!) } }
            return files[index].withUnsafeBytes { go(index + 1, all + [PhotoBytes(data: $0.bindMemory(to: UInt8.self).baseAddress, length: files[index].count)]) }
        }
        return go(0, [])
    }
    #endif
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

/// The camera that finds the page and flattens it.
struct Scanner: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let take: (UIImage) -> Void

    static var isThere: Bool { VNDocumentCameraViewController.isSupported }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ camera: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let owner: Scanner
        init(_ owner: Scanner) { self.owner = owner }

        /// The pages one below the other.
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let pages = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            owner.dismiss()
            if !pages.isEmpty { owner.take(PhotoReader.joined(pages.map { PhotoReader.upright($0, most: PhotoReader.height(of: pages.count)) })) }
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { owner.dismiss() }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            log.error("camera: \(error, privacy: .public)")
            owner.dismiss()
        }
    }
}
