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

/// The pages of a score before they are printed: they are made anew at each change, and the user's own fingerings stay with the piece (PrintView.swift).
@MainActor @Observable
final class PrintDesk {
    let job: PrintJob
    private var id: String { job.id }
    private(set) var score: PrintedScore?
    var problem: String?
    private(set) var isMaking = false
    var writes = false { didSet { chosen = nil } }
    private(set) var fingers: [String: String]
    /// The note that gets a finger.
    var chosen: String?

    init(_ job: PrintJob) {
        self.job = job
        fingers = Pieces.shared.kept(job.id, "fingers").flatMap {
            do { return try JSONDecoder().decode([String: String].self, from: $0) } catch {
                log.error("fingerings of \(job.id) not read, \($0.count) bytes: \(error)")
                return nil
            }
        } ?? [:]
    }

    /// At each change of the paper, the size or a finger; the next one cancels it.
    func make(_ paper: PrintedScore.Paper, _ size: Double) async {
        // Not at each step of the size.
        if score != nil { try? await Clock.wait(0.25) }
        guard !Task.isCancelled else { return }
        isMaking = true
        let (file, title, composer, fingers, numbers) = (job.file, job.title, job.composer, fingers, Store.shared.settings.playing.numbers)
        let made = await Task.detached(priority: .userInitiated) { Result { try PrintedScore(file(), title: title, composer: composer, paper: paper, size: size, fingers: fingers, numbers: numbers) } }.value
        guard !Task.isCancelled else { return }
        isMaking = false
        switch made {
        case .success(let new):
            log.notice("print of \(id): \(new.pages.count) pages, \(paper.rawValue), staff \(size) mm, \(fingers.count) fingerings\(new.missing.isEmpty ? "" : ", not all notes drawn in bars \(new.missing.map { $0 + 1 })")")
            (score, problem) = (new, nil)
        case .failure(let error):
            (score, problem) = (nil, "This score cannot be printed.")
            Task.detached { [id] in log.error("not printed: \(id), \((try? file()).map { "\($0.count) bytes, kept as " + log.keep($0, id + ".musicxml") } ?? "no file"): \(error, privacy: .public)") }
        }
    }

    /// `print`: the system's dialogue; nil, or what went wrong.
    func printOut(_ print: (PrintedScore) -> String?) { if let score, let wrong = print(score) { problem = wrong } }

    var note: String {
        guard let score else { return " " }
        let pages = counted(score.pages.count, "page")
        guard score.paper == .booklet else { return score.paper == .henle ? "\(pages), 235 × 310 mm" : pages }
        let sheets = (score.sides.count + 1) / 2
        return score.sides.count == 1 ? "\(pages) on one side of A3" : "\(pages) on \(counted(sheets, "sheet")) of A3: print on both sides, turn on the short edge, fold in the middle"
    }
    /// The bars of which something could not be drawn.
    var missing: String? { Self.missing(score?.missing ?? []) }
    static func missing(_ bars: [Int]) -> String? { bars.isEmpty ? nil : "Not all notes could be drawn in bar\(bars.count == 1 ? "" : "s") \(bars.map { "\($0 + 1)" }.joined(separator: ", "))." }

    /// Nothing written takes away the one that the file has.
    func write(_ finger: String) {
        guard let note = chosen else { return }
        fingers[note] = finger
        chosen = nil
        do { Pieces.shared.keep(try JSONEncoder().encode(fingers), "fingers", of: id) } catch { log.error("fingerings of \(id) not written: \(error)") }
    }
}

/// What the system's print dialogue is told of the paper.
struct PrintSetup: Equatable {
    enum Turn { case none, long, short }
    let isAcross: Bool, turn: Turn, paper: CGSize
    /// The paper as a printer names it: upright.
    var page: CGSize { CGSize(width: min(paper.width, paper.height), height: max(paper.width, paper.height)) }

    init(_ own: PrintedScore.Paper, sides: Int) {
        (isAcross, turn) = (own == .booklet, sides == 1 ? .none : own == .booklet ? .short : .long)
        paper = CGSize(width: own.sheet.width * PrintedScore.point, height: own.sheet.height * PrintedScore.point)
    }
}
