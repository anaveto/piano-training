import SwiftUI

/// What the editor opens: a new piece or one that is there, with the picture it was read from.
struct Draft: Identifiable {
    var work: Work
    var picture: UIImage?
    /// What the app corrected in the reading.
    var fixes = ScanFixes()
    /// The names that the piece may have.
    var names: [KnownPiece.Name] = []
    /// The number of its reading in the log.
    var photo: Int?
    /// What is kept of its reading.
    var kept: ScanKept?
    /// The bars that are chosen when it opens.
    var bars: Range<Int>?
    let isNew: Bool
    var id: String { work.id }

    init(_ work: Work, picture: UIImage? = nil, fixes: ScanFixes = ScanFixes(), names: [KnownPiece.Name] = [], photo: Int? = nil, kept: ScanKept? = nil, bars: Range<Int>? = nil, isNew: Bool) { (self.work, self.picture, self.fixes, self.names, self.photo, self.kept, self.bars, self.isNew) = (work, picture, fixes, names, photo, kept, bars, isNew) }

    // The system may end the app while it is in the background: what was not confirmed yet comes back when Pieces opens.
    private struct Unsaved: Codable { let work: Work, isNew: Bool }
    private static let file = URL.applicationSupportDirectory.appending(path: "draft.json"), image = URL.applicationSupportDirectory.appending(path: "draft.jpg")
    static func keep(_ work: Work, isNew: Bool) {
        do {
            // A new app has no folder yet when a draft is the first thing that it keeps.
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try JSONEncoder().encode(Unsaved(work: work, isNew: isNew)).write(to: file, options: .atomic)
        } catch { log.error("draft not written: \(error, privacy: .public)") }
    }
    /// The picture beside it, once.
    static func keep(_ picture: UIImage) {
        Task.detached(priority: .utility) { do { try picture.jpegData(compressionQuality: 0.8)?.write(to: image, options: .atomic) } catch { log.error("picture of the draft not written: \(error, privacy: .public)") } }
    }
    static func forget() { for own in [file, image] { try? FileManager.default.removeItem(at: own) } }
    static var kept: Draft? {
        guard let data = try? Data(contentsOf: file), let own = try? JSONDecoder().decode(Unsaved.self, from: data) else { return nil }
        log.notice("an unsaved draft comes back")
        return Draft(own.work, picture: UIImage(contentsOfFile: image.path), isNew: own.isNew)
    }
}
