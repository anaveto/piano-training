import Foundation

/// How much of a day goes to what was learned and comes back: in all trainings and with the pieces kept ready together at most so many per cent of the practice. What does not fit waits, the longest overdue
/// first, so that the days do not fill up with old things however much is known. The first one of a day comes at once; one that takes longer than the share uses up some of the next days.
@MainActor final class Returning {
    static var shared = Returning()

    private struct Saved: Codable { var day = "", left = 0.0 }
    private let isKept: Bool
    private var saved: Saved
    /// Seconds of practice of which nobody has said yet what they were for.
    private var open = 0.0
    /// Per cent of the practice; the training that is open sets it.
    var share = Settings().practiceBack

    init(isKept: Bool = true) {
        self.isKept = isKept
        saved = isKept ? Kept.defaults(Saved.self, "returning", "how much came back today") ?? Saved() : Saved()
    }

    /// Seconds that are left for it now; below 0: so many were taken ahead.
    var left: Double { saved.left }
    /// Rounding must not close it where there is no limit.
    var isOpen: Bool { share >= 100 || left >= 0 }

    /// Practised, in whichever training.
    func practised(_ seconds: Double, day: String) {
        // What a day did not use is gone, or a day of old things would come after some without any.
        if day != saved.day { (saved.day, saved.left) = (day, min(0, left)) }
        open += seconds
        saved.left += seconds * Double(share) / 100
    }

    /// What was practised since the last call was something that comes back, or it was not.
    func count(isBack: Bool) {
        if isBack, open > 0 {
            saved.left -= open
            log.notice("came back for \(self.open) s, \(self.left) s left")
        }
        if isKept, open > 0 { Kept.set(saved, "returning") }
        open = 0
    }
}
