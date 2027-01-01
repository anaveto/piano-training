import SwiftUI

/// What is printed: a piece, or a ready score that nobody opened yet.
struct PrintJob: Identifiable {
    /// The piece whose fingerings are kept.
    let id: String
    let title: String, composer: String
    /// Not read before the pages are made.
    let file: @Sendable () throws -> Data

    @MainActor init(_ piece: Work) {
        let kept = Pieces.shared.source(of: piece.id), sheet = piece.sheet
        (id, title, composer, file) = (piece.id, piece.sheet.title, piece.sheet.composer, { try sheet.written(over: kept) })
    }
    @MainActor init(_ entry: Pieces.Shelf.Entry, of shelf: Pieces.Shelf) {
        let kept = Result { try Pieces.shared.file(entry, of: shelf) }
        (id, title, composer, file) = (shelf.id.lowercased() + "-" + entry.id, entry.title, entry.composer, { try kept.get() })
    }
}
