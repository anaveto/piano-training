// A player for check-reading.swift and check-library.swift: it presses keys, and the judge of the app marks them.
import Foundation

struct Press { let key: Int, on: Double, off: Double }

/// Plays keys as SightReader does, and returns the marks: green, yellow, red, none, wrong keys.
@MainActor @discardableResult func perform(_ passage: Passage, _ presses: [Press], until: Double = .infinity) -> [Int] {
    // A key has to come up before it goes down again, 30 ms if there is time for that.
    let presses = presses.map { press in
        let next = presses.filter { $0.key == press.key && $0.on > press.on }.map(\.on).min() ?? .infinity
        return Press(key: press.key, on: press.on, off: min(press.off, max(next - 0.03, (press.on + next) / 2)))
    }
    var events = presses.flatMap { [(time: $0.on, key: $0.key, down: true), (time: $0.off, key: $0.key, down: false)] }
    events.sort { ($0.time, $0.down ? 1 : 0) < ($1.time, $1.down ? 1 : 0) }
    var held: [Int: Int?] = [:]
    var clock = passage.start - 0.5
    for event in events where event.time < until {
        while clock + 0.05 < event.time { clock += 0.05; passage.advance(to: clock) }
        passage.advance(to: event.time)
        if !event.down {
            if let hold = held.removeValue(forKey: event.key) {
                if let due = hold { passage.release(due, at: event.time) } else { passage.lift(event.key, at: event.time) }
            }
        } else if let match = passage.match(passage.own(event.key, at: event.time), at: event.time) {
            passage.press(match.due, late: match.late); held[event.key] = .some(match.due)
        } else {
            passage.pressWrong(passage.own(event.key, at: event.time), at: event.time); held[event.key] = .some(nil)
        }
    }
    while clock < min(until, passage.end + 2) - 0.05 { clock += 0.05; passage.advance(to: clock) }
    return [Mark.right, .off, .wrong].map { mark in passage.marks.filter { $0 == mark }.count } + [passage.marks.filter { $0 == nil }.count, passage.extras.count]
}

/// What a player presses: one key for the notes of all voices that begin on it together, until the last of them ends
/// or the key is due again.
/// `adorns`: which ornaments and grace notes are played, too, by the key of their note and its beginning.
@MainActor func score(_ passage: Passage, adorns: (Int, Int, Bool) -> Bool = { _, _, _ in true }) -> [Press] {
    let notes = passage.piece.notes.indices.filter { passage.isPlayed($0) }.map { passage.piece.notes[$0] }.filter { $0.key > 0 && $0.end > $0.start && $0.touch != .grace }
    let plain = Dictionary(grouping: notes) { [$0.key, $0.start] }.map { place, group in
        let next = notes.filter { $0.key == place[0] && $0.start > place[1] }.map(\.start).min() ?? .max
        return Press(key: place[0] + passage.shift + passage.lift, on: passage.start + passage.sounds(place[1]) * passage.tick,
                     off: passage.start + passage.sounds(min(group.map(\.end).max()!, next)) * passage.tick)
    }
    return passage.adorned(plain.map { ($0.key, $0.on, $0.off) }, asked: adorns).map { Press(key: $0.key, on: $0.on, off: $0.off) }.sorted { ($0.on, $0.key) < ($1.on, $1.key) }
}

func say(_ ok: Bool, _ text: String) { print(ok ? "ok  " : "BAD ", text) }
