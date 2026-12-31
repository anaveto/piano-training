// Checks the look-up of pieces that the list does not hold: which searches go out and with what, what a library's answer says, and silence.
//   check-lookup LIST [FILE]     LIST: Repertoire.list, with Levels.list beside the program; FILE: a line for each piece, "surname title": asks the real libraries, and prints what they know.
import Foundation
import os

let log = Logger(subsystem: "check", category: "check")
var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}

let anthology = """
<results><items><mods:mods><mods:titleInfo><mods:title>American composers of today</mods:title><mods:subTitle>23 piano pieces</mods:subTitle></mods:titleInfo><mods:genre authority="fast">Piano music</mods:genre>
<mods:tableOfContents>Duet / M. Babbitt -- The small sad sparrow / V. Fine -- Little piece ; Waltz for Brenda / R. Sessions -- Pastoral / N. Slonimsky.</mods:tableOfContents><mods:subject><mods:topic>Piano music</mods:topic></mods:subject></mods:mods>
<mods:mods><mods:titleInfo><mods:nonSort>A </mods:nonSort><mods:title>quiet afternoon</mods:title></mods:titleInfo><mods:name usage="primary" type="personal"><mods:namePart>Rorem, Ned,</mods:namePart><mods:namePart type="date">1923-2022</mods:namePart></mods:name><mods:genre>Piano music</mods:genre><mods:tableOfContents>A new game -- Small sad birds -- Coming home</mods:tableOfContents></mods:mods>
<mods:mods><mods:titleInfo><mods:title>Small sad sparrow, for violin and piano</mods:title></mods:titleInfo><mods:name usage="primary"><mods:namePart>Fine, Vivian</mods:namePart></mods:name><mods:genre>Violin and piano music</mods:genre></mods:mods></items></results>
"""
let sheet = """
<searchRetrieveResponse><records><record><recordData><record><datafield tag="100" ind1="1" ind2=" "><subfield code="a">Fine, Vivian</subfield><subfield code="d">1913-2000</subfield></datafield><datafield tag="245" ind1="1" ind2="0"><subfield code="a">The small sad sparrow :</subfield><subfield code="b">for piano</subfield></datafield></record></recordData></record>
<record><recordData><record><datafield tag="245" ind1="0" ind2="0"><subfield code="a">Neue Klaviermusik</subfield></datafield><datafield tag="650" ind1=" " ind2="7"><subfield code="a">Klavier</subfield></datafield><datafield tag="700" ind1="1" ind2=" "><subfield code="a">Yuyama, Akira</subfield></datafield><datafield tag="505" ind1="0" ind2="0"><subfield code="t">Schokoladenwaffeln</subfield><subfield code="r">A. Yuyama</subfield><subfield code="t">Sperlinge</subfield><subfield code="r">V. Fine</subfield></datafield></record></recordData></record></records></searchRetrieveResponse>
"""

/// The addresses that were asked.
actor Asked { var all: [URL] = []; func add(_ url: URL) { all.append(url) } }

func go() async throws {
    var start = Date()
    func passed() -> Int { defer { start = Date() }; return Int(Date().timeIntervalSince(start) * 1000) }
    let arguments = CommandLine.arguments, list = PieceList(URL(fileURLWithPath: arguments[1]))
    print("\(list.works.count) pieces and \(list.bare.count) titles read in \(passed()) ms")
    for text in ["bartok", "chopin nocturne op 9 no 2", "sonatina", "moonlihgt sonata", "mier ladybug boogie"] { let found = list.search(text); print("“\(text)”: \(found.works.count) and \(found.bare.count) in \(passed()) ms") }
    for (text, count) in [("", 0), ("bartok", 0), ("op 3", 0), ("a b", 0), ("12 34", 0), ("mier ladybug boogie", 3), ("The small sad sparrow", 3), ("Yuyama お菓子", 2), ("fine 7", 2)] { check(PieceLookup.words(text).count == count, "“\(text)”: \(PieceLookup.words(text)) goes out") }

    let asked = Asked()
    func lookup(_ answers: [String: String]) -> PieceLookup {
        PieceLookup(load: { url in
            await asked.add(url)
            guard let answer = answers.first(where: { url.host()!.contains($0.key) }) else { throw URLError(.notConnectedToInternet) }
            return Data(answer.value.utf8)
        })
    }
    let none = "<searchRetrieveResponse><numberOfRecords>0</numberOfRecords><records/></searchRetrieveResponse>"
    var answer = await lookup(["harvard": anthology, "slsp": sheet, "obvsg": none]).pieces("small sad sparrow fine")
    check(answer.pieces.map(\.title) == ["The small sad sparrow", "The small sad sparrow"] && answer.pieces.contains { $0.composer == "Vivian Fine" && $0.book.isEmpty && $0.library == "swisscovery" } && answer.pieces.contains { $0.composer == "V. Fine" && $0.book == "American composers of today" }, "alone and in a book, not for violin: \(answer.pieces.map { "\($0.composer): \($0.title) in “\($0.book)”, \($0.library)" })")
    check(answer.silent.isEmpty, "all answered")
    for url in await asked.all {
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { ["q", "query"].contains($0.name) }!.value!
        check(url.scheme == "https" && Set(PieceList.split(query.replacingOccurrences(of: "alma.all_for_ui=", with: " "))) == ["small", "sad", "sparrow", "fine"], "only the words of the search go to \(url.host()!): \(query)")
    }
    answer = await lookup(["harvard": anthology]).pieces("waltz for brenda")
    check(answer.pieces.map { "\($0.composer): \($0.title)" } == ["R. Sessions: Waltz for Brenda"] && answer.silent == ["swisscovery", "Austrian Library Network"], "one of two pieces of one composer; silent: \(answer.silent)")
    answer = await lookup(["harvard": anthology, "slsp": none, "obvsg": none]).pieces("rorem small sad birds")
    check(answer.pieces.map { "\($0.composer): \($0.title) in \($0.book)" } == ["Ned Rorem: Small sad birds in quiet afternoon"], "the composer of the whole book: \(answer.pieces)")
    answer = await lookup(["harvard": none, "slsp": sheet, "obvsg": sheet]).pieces("yuyama schokoladenwaffeln")
    check(answer.pieces.map { "\($0.composer): \($0.title)" } == ["Akira Yuyama: Schokoladenwaffeln"], "from two libraries once, with the full name: \(answer.pieces)")
    let recording = sheet.replacingOccurrences(of: "Schokoladenwaffeln", with: "No. 3. My Frog ( 37 sec. )").replacingOccurrences(of: "A. Yuyama", with: "Rollin").replacingOccurrences(of: ">Sperlinge<", with: ">Hook, James / Gavotta ( 01 min., 05 sec. )<").replacingOccurrences(of: "<subfield code=\"r\">V. Fine</subfield>", with: "")
    answer = await lookup(["harvard": none, "slsp": recording, "obvsg": none]).pieces("rollin my frog")
    check(answer.pieces.map { "\($0.composer): \($0.title)" } == ["Rollin: My Frog"], "a recording, without number and time: \(answer.pieces)")
    answer = await lookup(["harvard": none, "slsp": recording, "obvsg": none]).pieces("hook gavotta")
    check(answer.pieces.map { "\($0.composer): \($0.title)" } == ["James Hook: Gavotta"], "the composer before the title: \(answer.pieces)")
    answer = await lookup(["harvard": anthology, "slsp": sheet, "obvsg": none]).pieces("rorem sparrow")
    check(answer.pieces.isEmpty && answer.silent.isEmpty, "a composer and the piece of another one are nothing: \(answer.pieces)")
    answer = await lookup([:]).pieces("small sad sparrow")
    check(answer.pieces.isEmpty && answer.silent.count == PieceLookup.open.count, "no connection")
    answer = await lookup(["harvard": "<html>busy</html>", "slsp": "", "obvsg": "{}"]).pieces("small sad sparrow")
    check(answer.pieces.isEmpty, "answers that are no answers")

    check(list.search("debussy clair de lune").isSure && list.search("Clair de lu").isSure && list.search("shostakowitsch prelude").isSure, "what the list has is not looked up")
    check(!list.search("debussy xqzwv").isSure && !list.search("mier xqzwv boogie").isSure && !list.search("").isSure, "what it has in part is")
    check(list.guess("The small sad sparrow", by: "Vivian Fine") != nil, "a level for it: \(list.guess("The small sad sparrow", by: "Vivian Fine")?.text ?? "none")")

    guard arguments.count > 2 else { return }
    let lines = try String(contentsOfFile: arguments[2], encoding: .utf8).split(separator: "\n").map(String.init)
    var count = 0, times: [Double] = [], by: [String: Int] = [:], silent: [String: Int] = [:]
    for line in lines {
        let began = Date(), answer = await PieceLookup.shared.pieces(line)
        times.append(Date().timeIntervalSince(began))
        count += answer.pieces.isEmpty ? 0 : 1
        for library in Set(answer.pieces.map(\.library)) { by[library, default: 0] += 1 }
        for library in answer.silent { silent[library, default: 0] += 1 }
        print(answer.pieces.isEmpty ? "none" : "has ", line, "|", answer.pieces.prefix(3).map { "\($0.composer): \($0.title) [\($0.book)] \($0.library)" }.joined(separator: " || "))
        try await Task.sleep(for: .milliseconds(1500))
    }
    print("\(count) of \(lines.count) found; by library \(by), silent \(silent); half of the answers within \(times.sorted()[times.count / 2]) s, the slowest \(times.max()!) s")
}
Task {
    do { try await go() } catch { check(false, "\(error)") }
    print(failed == 0 ? "all right" : "\(failed) BAD")
    exit(failed == 0 ? 0 : 1)
}
dispatchMain()
