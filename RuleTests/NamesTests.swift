import Foundation
import Testing

/// Which name a page gets by the words above its music, where nothing is known by its notes.
@MainActor struct NamesTests {
    init() { begin() }

    /// The lines as they stand on the page, from the top; the first one in large letters.
    private func names(_ lines: [String]) -> [KnownPiece.Name] {
        KnownPiece.names([], lines.enumerated().map { KnownPiece.Line(text: $0.element, x: 0.4, y: 0.05 + 0.04 * Double($0.offset), height: $0.offset == 0 ? 0.03 : 0.012) }, .shared)
    }

    @Test(.enabled(if: PieceList.isThere, "this copy of the app has no list of pieces"), arguments: [
        (["Invention 1", "J. S. Bach", "BWV 772"], "Bach", "Invention"), (["Sonate", "Opus 27 Nr. 2", "L. van Beethoven", "Adagio sostenuto"], "Beethoven", "27"), (["Prelude", "Op. 28, No. 4", "F. Chopin"], "Chopin", "Prel"),
    ]) func aPieceOfTheList(_ lines: [String], _ composer: String, _ title: String) throws {
        let first = try #require(names(lines).first)
        #expect(first.composer.contains(composer) && first.title.contains(title), "\(first)")
    }

    /// What no list has is called as it is printed; words of tempo are no title.
    @Test func aTitleThatNoListHas() throws {
        #expect(names(["Lantern over the harbour", "Allegro moderato"]).first?.title == "Lantern over the harbour")
        #expect(names(["Allegro moderato"]).isEmpty)
    }
}
