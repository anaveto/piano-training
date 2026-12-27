import Foundation

/// Plain errors of a reading that the app corrects by itself. This is the interface alone: the rules come with the branch `scan`, whose file of this name takes the place of this one.
enum ScanRepair {
    struct Change: Identifiable, Equatable {
        let id: Int
        /// Where it is, `staff` 0 for the right hand; what stood there before; and what was done, in words.
        var bars: Range<Int>, staff: Int, kind: String, before: [Sheet.Bar], text: String
    }

    static func plain(_ sheet: Sheet) -> (sheet: Sheet, changes: [Change]) { (sheet, []) }
    /// Places where two readings are possible: nothing is changed there.
    static func doubts(_ sheet: Sheet) -> [Change] { [] }
    /// Without this change, with all the others.
    static func back(_ change: Change, in sheet: Sheet) -> Sheet {
        var out = sheet
        if change.bars.upperBound <= sheet.bars.count, change.before.count == change.bars.count { out.bars.replaceSubrange(change.bars, with: change.before) }
        return out
    }
}
