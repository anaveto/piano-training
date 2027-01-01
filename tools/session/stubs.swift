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
    nonisolated(unsafe) static var kept: [(name: String, data: Data)] = []
    func keep(_ data: Data, _ name: String) -> String {
        if Log.on { Log.kept.append((name, data)) }
        return name
    }
}
let log = Log()
struct Drawing { init(_ line: Piece.Line, of piece: Piece, secret: Set<Int> = []) {} }
@MainActor @Observable final class Player {
    /// What is set for the sound, as at the first start.
    var output = Output.separate
    var fading = 20
    var clicksOnKeyboard = true
    var beatLevel = 100
    var subdivisionLevel = 100
    var listenTempo = MetronomeAudition.first.tempo
    var listenMetre = MetronomeAudition.first.metre
    /// How often the sounds of the metronome were put back.
    var resets = 0
    func resetSounds() { resets += 1 }
    @ObservationIgnored var clicks: [(at: Double, strong: Bool)] = []
    @ObservationIgnored var performed: [(at: Double?, notes: [Sheet.Sounding])] = []
    @ObservationIgnored var stops = 0
    /// `cut`: how many times something that sounded was stopped for what came next.
    @ObservationIgnored var cut = 0
    var velocity = 60
    /// Why nothing can be played.
    @ObservationIgnored var problem: (any Error)?
    @discardableResult func perform(_ notes: [Sheet.Sounding], at time: Double? = nil, follows: Bool = false) throws -> Double {
        if let problem { throw problem }
        if !follows, let last = performed.last, let at = last.at, (last.notes.map(\.off).max() ?? 0) + at > Clock.now { cut += 1 }
        performed.append((time, notes))
        return time ?? Clock.now
    }
    /// The questions of Ear and the chords.
    var played: [[Int]] = []
    func play(_ moments: [[Int]], duration: Double, spacing: Double) throws { played.append(moments.flatMap { $0 }) }
    func times(_ count: Int, duration: Double, spacing: Double) -> (lastStart: Double, end: Double) { let s = Double(count - 1) * (duration + spacing); return (s, s + duration) }
    func stop() { stops += 1 }
    /// The ticks between the beats.
    var between: [Double] = []
    func startClicks(_ settings: Settings, sings: Bool = false) {}
    func click(at time: Double, strong: Bool, between isBetween: Bool = false) { if isBetween { between.append(time) } else { clicks.append((time, strong)) } }
    func stopClicks() {}
}

extension Color { static let paper = Color.white, card = Color.white }; extension ShapeStyle where Self == Color { static var reading: Color { .black } }
