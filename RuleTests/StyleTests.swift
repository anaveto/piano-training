import Foundation
import Testing

/// Accompanying in a style: what is chosen comes under its name, is right as written, and where the rhythm is free the page says which style was heard. The patterns themselves are in tools/check-styles.swift.
@MainActor struct StyleTests {
    init() { begin() }

    private static let common = #""once":true,"gap":2,"gapSame":2"#

    /// The first exercise with its caption, played as it is written, and what is said of it.
    private func play(_ subject: Subject, _ json: String, _ change: ((SightReader, Hit) -> Hit)? = nil) throws -> (caption: String, report: String) {
        let own = try Sitting(subject, "{\(Self.common),\(json)}"), caption = try #require(own.reader.passages.first?.caption)
        if let change { own.hand.change = { _, _, _, hit in [change(own.reader, hit)] } } else { own.letsGo() }
        let report = try own.report("% right")
        own.reader.stop()
        return (caption, report)
    }
    private func leads(_ way: String, _ keys: String, tune: String = "", tempo: Int, styles: [String] = []) -> String {
        func names(_ all: [String]) -> String { all.filter { !$0.isEmpty }.map { "\"\($0)\"" }.joined(separator: ",") }
        return "\"autoLeads\":false,\"leads\":{\"ways\":[\(names([way]))],\"rhythms\":[\(names(styles))],\"keys\":[\(keys)],\"tunes\":[\(names([tune]))],\"tempo\":\(tempo),\"listens\":false}"
    }
    private func fits(_ text: String, _ pattern: String) throws -> Bool { try text.wholeMatch(of: Regex("(?s)" + pattern)) != nil }

    /// Of a progression.
    @Test(arguments: [("country", "I-IV-V-I", ".*country: bass and chord in turn.*"), ("swing", "ii7-V7-Imaj7*2", ".*swing: 1 and the and after 2.*"), ("waltz", "I-IV-V-I", ".*waltz.*"), ("bossa", "ii7-V7-Imaj7*2", ".*bossa nova.*")])
    func ofAProgression(_ style: String, _ progression: String, _ name: String) throws {
        let own = try play(.harmony, #""autoHarmony":false,"harmony":{"practice":"Off","progressions":["\#(progression)"],"voicings":[],"rhythms":["\#(style)"],"keys":[7],"tempo":110,"listens":false}"#)
        #expect(try fits(own.caption, name), "\(own.caption)")
        #expect(own.report.contains("100% right"), "\(own.report)")
    }

    /// Under a tune.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes")) func underATune() throws {
        let own = try play(.leads, leads("", "0", tempo: 110, styles: ["push"]))
        #expect(try fits(own.caption, ".*rock: 1 and the and after 2.*"), "\(own.caption)")
        #expect(own.report.contains(": 100% right"), "\(own.report)")
    }

    /// From a page of numbers: another lowest note than the chord's is no accompaniment.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: [false, true]) func fromNumbers(_ isWrong: Bool) throws {
        let own = try play(.leads, leads("chart", "-3", tune: "ewld-1110", tempo: 180), !isWrong ? nil : { _, hit in hit.key < 48 ? Hit(key: hit.key - 1, on: hit.on, off: hit.off) : hit })
        #expect(try fits(own.caption, "Aloha Oe.*number chart.*"), "\(own.caption)")
        #expect(own.report.contains(": 100% right") == !isWrong, "\(own.report)")
    }

    /// One song in three styles, each named with what was heard of it: those that are ticked, and of a song in another time those that it can have.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: [("ewld-1110", "Aloha Oe", ["Country", "Bossa nova", "Funk"]), ("ewld-1093", "The Black Velvet Band", ["Waltz", "Ballad"]), ("ewld-900", "I Want a Girl", ["Country", "Bossa nova", "Funk"])])
    func threeStyles(_ tune: String, _ title: String, _ names: [String]) throws {
        let own = try play(.leads, leads("named", "0", tune: tune, tempo: 180, styles: ["country", "bossa", "funk"]))
        #expect(try fits(own.caption, title + ".*one song, three styles.*"), "\(own.caption)")
        for name in names { #expect(own.report.contains(name + ":") || own.report.contains(name + " right"), "\(name): \(own.report)") }
    }

    /// The whole song in one's own style: what is none that the app knows is named as that.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes")) func inOnesOwnStyle() throws {
        let own = try Sitting(.leads, "{\(Self.common),\(leads("choice", "0", tune: "ewld-1110", tempo: 180))}"), caption = try #require(own.reader.passages.first?.caption)
        #expect(try fits(caption, "Aloha Oe.*whole song in your own style.*"), "\(caption)")
        #expect(try own.report("% right").contains("Bars 1 to 7: no style that the app knows"), "\(own.reader.report ?? "")")
        own.reader.stop()
    }
}
