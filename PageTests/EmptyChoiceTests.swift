import SwiftUI
import Testing
@testable import PianoTraining

/// A training whose choice holds nothing, before Automatic practice.
@MainActor @Suite(.serialized, .shown) struct EmptyChoiceTests {
    init() { Drawn.step("silent") }

    /// Major scales in no major key are nothing: the first page says that the training is left out. With another one beside it practice goes through that alone, and by itself there is none.
    @Test(arguments: [true, false]) func isLeftOut(_ hasOther: Bool) async throws {
        let others = Subject.allCases.filter { $0 != .technique && !(hasOther && $0 == .theory) }.map { #""\#($0.rawValue)""# }.joined(separator: ",")
        Store.shared.settings = try Settings(saved: Data(#"{"practiceWithout":[\#(others)],"technique":{"chosen":true,"materials":["major"],"keys":[15,16]}}"#.utf8))
        // As a start of the app or the rows of the settings do.
        Courses.shared.adopt(Store.shared.settings)
        let app = try await Visit(kept: true)
        try await app.see("Left out of Automatic practice, because nothing goes with what is chosen there: Scales and exercises")
        #expect(app.one("Automatic practice", .button)?.traits.contains(.notEnabled) == !hasOther)
        if hasOther {
            try await app.tap("Automatic practice")
            // Its area stands behind its name.
            try await app.see(Subject.theory.title, begins: true)
            try await app.tap("Begin now")
            // Of that area one part comes after the other, and never the one without anything.
            for _ in 1...3 where app.one("Next training") != nil {
                let before = app.one(Subject.theory.title, begins: true)?.label
                try await app.tap("Next training")
                try await app.wait(5, "nothing else comes") { app.one("Done") != nil || app.one(Subject.technique.title, begins: true) != nil || app.one(Subject.theory.title, begins: true).map { $0.label != before } == true }
                #expect(app.one(Subject.technique.title, begins: true) == nil)
            }
        }
        try await app.close()
    }
}
