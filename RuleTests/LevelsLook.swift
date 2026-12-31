import Foundation
import Testing

@MainActor struct LevelsLookTests {
    init() { begin() }
    @Test(arguments: [Subject.notes, .byEar, .chords, .theory, .rhythm, .harmony, .leads, .transposing, .solo, .keys]) func look(_ subject: Subject) {
        let own = Course(subject, Settings(), scratch.appending(path: UUID().uuidString))
        own.today = { 100 }
        own.begin()
        var out = "LOOK \(subject.rawValue): \(own.path.count) items, \(own.ladder.count) things, parts \(own.parts)\n"
        for index in [0, own.path.count / 2, own.path.count - 1] {
            for level in Level.allCases {
                let item = own.path[index], back = own.wayBack(), said = own.say(level, of: item), next = own.next()
                out += "LOOK   \(level.rawValue) \(item): next \(said.next ?? "-")\(said.isAgain ? " again" : ""); comes \(next); “\(own.words(said))”; state \(own[item].stage) due \(own[item].due)\n"
                back()
            }
        }
        var item = own.path[0], row = [item]
        for _ in 0..<14 { guard let next = own.say(.easy, of: item).next else { break }; row.append(next); item = next }
        out += "LOOK   up: \(row.joined(separator: " > "))\n"
        row = [item]
        for _ in 0..<18 { guard let next = own.say(.hard, of: item).next else { break }; row.append(next); item = next }
        out += "LOOK   down: \(row.joined(separator: " > "))"
        print(out)
    }
}
