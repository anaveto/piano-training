import SwiftUI
import VisionKit

/// The camera that finds the page and flattens it.
struct Scanner: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let take: (UIImage) -> Void
    /// Each page by itself, where they are no music.
    var takeEach: (([UIImage]) -> Void)?

    static let isThere = VNDocumentCameraViewController.isSupported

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
            if pages.isEmpty { return }
            if let each = owner.takeEach { return each(pages) }
            owner.take(PhotoReader.joined(pages.map { PhotoReader.upright($0, most: PhotoReader.height(of: pages.count)) }))
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { owner.dismiss() }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            log.error("camera: \(error, privacy: .public)")
            owner.dismiss()
        }
    }
}
