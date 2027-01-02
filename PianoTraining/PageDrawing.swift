import Foundation
import os

/// A page that is drawn beside the main thread, line by line: a whole piece takes up to a second, the longest more than three, and every touch is answered meanwhile.
final class PageDrawing: @unchecked Sendable {
    /// Where it is drawn. For the tests at once, or when they say so.
    @MainActor static var runs: (@escaping @Sendable () -> Void) -> Void = aside
    static let aside: (@escaping @Sendable () -> Void) -> Void = { DispatchQueue.global(qos: .userInitiated).async(execute: $0) }

    let sheet: Sheet
    private let began = ProcessInfo.processInfo.systemUptime, turn = NSLock()
    private let made = OSAllocatedUnfairLock<Result<Piece, Error>?>(uncheckedState: nil)
    /// Somebody waits for it.
    @MainActor private var isBeside = false

    /// `then`: on the main thread, once it is drawn; not where it was drawn before this returns.
    @MainActor init(_ sheet: Sheet, then: @escaping @MainActor (PageDrawing) -> Void) {
        self.sheet = sheet
        Self.runs { [self] in
            _ = piece
            let tell: @Sendable () -> Void = { MainActor.assumeIsolated { if self.isBeside { then(self) } } }
            // A test has it drawn on the main thread.
            if Thread.isMainThread { tell() } else { DispatchQueue.main.async(execute: tell) }
        }
        isBeside = !isDone
    }

    var isDone: Bool { made.withLockUnchecked { $0 != nil } }

    /// Whoever cannot wait draws it there and then, or waits for the rest of it.
    var piece: Result<Piece, Error> {
        turn.lock()
        defer { turn.unlock() }
        if let own = made.withLockUnchecked({ $0 }) { return own }
        let own = Result { () throws -> Piece in
            guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
            return try sheet.engraved(engraver, tolerant: true, flows: true).piece
        }
        log.notice("a page of \(self.sheet.bars.count) bars drawn in \(Int(1000 * (ProcessInfo.processInfo.systemUptime - self.began))) ms")
        made.withLockUnchecked { $0 = own }
        return own
    }
}
