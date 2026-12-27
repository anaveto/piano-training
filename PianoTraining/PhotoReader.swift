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
            // Made one by one, so that each octave line stands on the page, too.
            for change in own.changes { sheet.apply(change, isMade: true) }
            return (sheet, ScanFixes(own.changes, own.doubts))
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
            guard let first = pages.first else { return }
            if pages.count == 1 { return owner.take(first) }
            let width = pages.map(\.size.width).max()!, height = pages.reduce(0) { $0 + $1.size.height }
            owner.take(UIGraphicsImageRenderer(size: CGSize(width: width, height: height)).image { _ in
                var top: CGFloat = 0
                for page in pages {
                    page.draw(at: CGPoint(x: 0, y: top))
                    top += page.size.height
                }
            })
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { owner.dismiss() }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            log.error("camera: \(error, privacy: .public)")
            owner.dismiss()
        }
    }
}
