import Foundation
import os
import SwiftUI

// The one scale: every curve rises, goes there and back, and covers all that the app takes; a limit in halves stays where it is set.
/// In the app from Palette.swift.
extension Color { static let paper = Color.white }
extension ShapeStyle where Self == Color { static var reading: Color { .gray } }
let log = Logger(OSLog.disabled)
var failures = 0
func expect(_ name: String, _ isRight: Bool) { print(isRight ? "ok   \(name)" : "BAD  \(name)"); if !isRight { failures += 1 } }
let ends: [(String, Scale, ClosedRange<Double>)] = [("extracts", .reading, 0...10), ("lead sheets", .lead, 1...10), ("melodies", .melody, 1...Double(Phrase.levels)), ("two voices", .voices, 1...Double(Duet.levels)), ("tunes", .tune, 1...Double(Harmonising.levels)), ("chord symbols", .symbols, 0...98)]
for (name, scale, all) in ends {
    let steps = stride(from: all.lowerBound, through: all.upperBound, by: 0.05).map { $0 }, levels = steps.map(scale.level)
    expect("\(name): rises from \(levels[0]) to \(levels.last!)", zip(levels, levels.dropFirst()).allSatisfy { $0 < $1 } && levels[0] >= 0 && levels.last! <= 12)
    expect("\(name): there and back", steps.allSatisfy { abs(scale.own(scale.level($0)) - $0) < 1e-9 })
    expect("\(name): the ends are those of the app", scale.level(all.lowerBound - 1) == levels[0] && scale.level(all.upperBound + 1) == levels.last! && scale.level(all.upperBound - 0.05) < levels.last!)
}
for (name, scale) in [("extracts", Scale.reading), ("lead sheets", .lead)] {
    let halves = stride(from: 0, through: scale.halves.upperBound, by: 0.5).map { $0 }.filter { $0 == 0 || $0 >= scale.range.lowerBound }
    let odd = halves.filter { scale.half(scale.tenths($0)) != $0 }
    expect("\(name): \(halves.count) limits stay as they are set\(odd.isEmpty ? "" : ", but \(odd)")", odd.isEmpty)
}
MainActor.assumeIsolated {
    let titles = Course.grades.map { Course.title($0) }
    expect("the book's grades: \(titles)", titles == ["1.0 (grade 2)", "1.9 (grade 4)", "3.4 (grade 6)", "4.6 (grade 8)", "5.5 (grade 10)"])
}
MainActor.assumeIsolated {
    let order = FrequentChord.order(.both, inversions: true, otherBass: true).map(\.id), own = [0, 7, 40, 100, 200, 320, order.count].map { Settings().symbolLevel(of: Array(order.prefix($0))) }
    expect("the most frequent chord symbols, known one after the other: \(own)", own.first == "0.0" && own.last == "5.7" && zip(own, own.dropFirst()).allSatisfy { Double($0)! < Double($1)! })
}
print(Scale.reading.words(3.5), "·", Scale.lead.words(5), "·", Quiz.name("melody:6") ?? "-", "·", Quiz.name("voices:3") ?? "-", "·", Quiz.name("tune:2") ?? "-")
print(failures == 0 ? "all checks passed" : "\(failures) checks failed")
exit(failures == 0 ? 0 : 1)
