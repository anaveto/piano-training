// Begins from a state that the app saved, and checks that nothing of the speeds is lost and where the first exercise of each training begins.
//   tools/session/build.sh OUT tools/check-saved.swift
//   check-saved FOLDER     FOLDER: a copy, with settings.plist and Application Support; the course writes into it
import Foundation

var bad = 0
func expect(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", name); if !ok { bad += 1 } }
@MainActor func go() throws {
    guard CommandLine.arguments.count > 1, FileManager.default.fileExists(atPath: CommandLine.arguments[1] + "/settings.plist") else { print("BAD  no FOLDER with settings.plist is given"); exit(1) }
    let folder = URL(fileURLWithPath: CommandLine.arguments[1]), root = folder.appending(path: "Application Support")
    let saved = try PropertyListSerialization.propertyList(from: Data(contentsOf: folder.appending(path: "settings.plist")), format: nil) as! [String: Any]
    UserDefaults.standard.setVolatileDomain(saved, forName: UserDefaults.argumentDomain)
    let settings = try (saved["settings"] as? Data).map { try Settings(saved: $0) } ?? Settings(), speeds = Speeds()
    Speeds.shared = speeds
    Pieces.shared = Pieces(root.appending(path: "pieces"))
    func count(_ key: String) -> Int { ((saved[key] as? Data).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any])?.count ?? 0 }
    for (key, now) in [("lastSpeeds", speeds.last.count), ("records", speeds.records.count), ("speeds", speeds.best.count)] { expect("\(key): \(count(key)) saved, \(now) read", count(key) > 0 && now == count(key)) }
    var wrong: [String] = []
    for (name, own) in speeds.last where own.tempo > 0 {
        let parts = name.split(separator: ":"), id = parts.dropLast().joined(separator: ":"), key = Int(parts.last!)!
        guard let climb = speeds.climb(id, [key], start: 60, settings.push) else { continue }
        let begins = max(Climb.slowest, Int((Double(max(own.tempo, own.limit ?? 0) * settings.push.begins) / 100).rounded()))
        if climb.day != speeds.climbs[name]?.day, climb.round != .graded(min(400, begins)) { wrong.append("\(name) \(own.tempo) \(climb.round)") }
    }
    expect("what was clean begins at \(settings.push.begins) % of its limit: \(wrong.count) do not \(wrong.prefix(5))", wrong.isEmpty)
    for subject in [Subject.rhythm, .technique, .passages, .harmony] {
        let course = Course(subject, settings, root.appending(path: "course"))
        course.begin()
        var first: (id: String, climb: Climb)?
        if course.isPlacing { print("     \(subject.rawValue): a check-up comes first"); continue }
        if subject == .rhythm { let item = course.begun ?? course.next(); first = course.climb(rhythm: item).map { (Course.id(rhythm: item), $0) } }
        if subject == .harmony { let group = course.begun ?? Harmony.group(course.next()); first = course.climb(harmony: group).map { (Course.id(harmony: group), $0) } }
        if course.climbs, case .climb(let own, let climb)? = course.nextTurn(settings.push) { first = (own.id, climb) }
        guard let first else { print("     \(subject.rawValue): nothing has its turn"); continue }
        print("     \(subject.rawValue): \(first.id), \(first.climb.account)")
        let before = first.climb.before ?? 0
        expect("\(subject.rawValue) begins where it stood", before == 0 || first.climb.round == .graded(first.climb.tempo) && 100 * first.climb.tempo >= min(settings.push.begins, 60) * before - 100)
    }
}
try MainActor.assumeIsolated { try go() }
print(bad == 0 ? "all right" : "\(bad) bad"); exit(bad == 0 ? 0 : 1)
