import SwiftUI
import Testing
@testable import PianoTraining

/// What stands on the page of a lead sheet before its first note.
@MainActor @Suite(.serialized) struct FirstNoteTests {
    init() { Drawn.step("silent") }

    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: [Drawn.upright, Drawn.across]) func pictureOfSpain(_ size: CGSize) async throws {
        let words = #"{"gap":8,"gapSame":8,"waitForPedal":false,"options":{},"autoLeads":false,"leads":{"ways":["bass"],"keys":[-2],"tunes":["ms-9076145"],"tempo":116}}"#
        let own = try Settings(saved: Data(words.utf8)), course = Course(.leads, Settings(), emptyFolder())
        let app = try await Visit(on: NavigationStack { SightReadingView(Drawn.player, Drawn.statistics, course, own, waiting: false) }, size, own)
        try await app.says("(?s)Spain.*accompany: bass notes", within: 30)
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "first note \(Int(size.width)).png")
        for one in app.all { print("SEEN \(Int(one.frame.minX)) \(Int(one.frame.minY)) \(one.label ?? "")") }
        try await app.close()
    }
}
