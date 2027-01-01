import SwiftUI
struct Log: Sendable {
    struct Line: ExpressibleByStringInterpolation {
        enum Privacy { case `public` }
        struct StringInterpolation: StringInterpolationProtocol {
            var text = ""
            init(literalCapacity: Int, interpolationCount: Int) {}
            mutating func appendLiteral(_ literal: String) { text += literal }
            mutating func appendInterpolation(_ value: some Any, privacy: Privacy = .public) { text += "\(value)" }
        }
        let text: String
        init(stringLiteral value: String) { text = value }
        init(stringInterpolation: StringInterpolation) { text = stringInterpolation.text }
    }
    nonisolated(unsafe) static var on = false
    nonisolated(unsafe) static var lines: [String] = []
    /// What a program does at an error (start.swift).
    nonisolated(unsafe) static var heard: (String) -> Void = { _ in }
    func put(_ l: Line) { if Log.on { Log.lines.append(String(format: "%.3f ", Clock.now) + l.text) } }
    func notice(_ l: Line) { put(l) }
    func debug(_ l: Line) {}
    func error(_ l: Line) { put(Line(stringLiteral: "ERROR " + l.text)); print("LOG ERROR", l.text)
        Log.heard(l.text)
    }
    func detail(_ l: Line) {}
    func keep(_ data: Data, _ name: String) -> String { name }
}
let log = Log()
struct Drawing { init(_ line: Piece.Line, of piece: Piece, secret: Set<Int> = []) {} }
struct Plate {
    let engraving: Engraving
    init(_ sheet: Sheet) throws {
        guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
        engraving = try sheet.engraved(engraver, tolerant: true, flows: true)
    }
}
@MainActor final class Player {
    var clicks: [(at: Double, strong: Bool)] = [], performed: [(at: Double?, notes: [Sheet.Sounding])] = [], stops = 0
    /// `cut`: how many times something that sounded was stopped for what came next.
    var cut = 0, velocity = 60
    @discardableResult func perform(_ notes: [Sheet.Sounding], at time: Double? = nil, follows: Bool = false) throws -> Double {
        if !follows, let last = performed.last, let at = last.at, (last.notes.map(\.off).max() ?? 0) + at > Clock.now { cut += 1 }
        performed.append((time, notes))
        sounded.append(notes.map(\.key))
        return time ?? Clock.now
    }
    func ahead(for all: Set<Sheet.Instrument>) -> Double { 0.07 }
    /// The questions of Ear and the chords.
    var played: [[Int]] = []
    /// The keys of all that it played, in order.
    var sounded: [[Int]] = []
    func play(_ moments: [[Int]], duration: Double, spacing: Double) throws { played.append(moments.flatMap { $0 }); sounded.append(moments.flatMap { $0 }) }
    func times(_ count: Int, duration: Double, spacing: Double) -> (lastStart: Double, end: Double) { let s = Double(count - 1) * (duration + spacing); return (s, s + duration) }
    func stop() { stops += 1 }
    /// Applause and coughs.
    var sounds: [String] = []
    func play(sound name: String, _ level: Float) throws { sounds.append(name) }
    /// The ticks between the beats.
    var between: [Double] = []
    func startClicks(_ settings: Settings, with second: Sheet.Instrument? = nil) {}
    func click(at time: Double, strong: Bool, between isBetween: Bool = false) { if isBetween { between.append(time) } else { clicks.append((time, strong)) } }
    func stopClicks() {}
}

extension Color { static let paper = Color.white, card = Color.white }; extension ShapeStyle where Self == Color { static var reading: Color { .black } }
