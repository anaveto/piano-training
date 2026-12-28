import Foundation

/// Takes of Performing as "Your own playing" reads them (OwnPlaying.swift): a few bars each at the tempo that they were played at, where nearly all of their notes were found
/// and the music did not stand still.
@MainActor enum OwnTakes {
    private static var made: [String: [OwnPlaying.Take]] = [:]

    static func of(_ day: String) -> [OwnPlaying.Take] {
        Takes.shared.all.filter { $0.work != nil && Statistics.name($0.at.ofPractice) == day }.flatMap { entry -> [OwnPlaying.Take] in
            if made[entry.id] == nil { made[entry.id] = parts(entry) }
            return made[entry.id]!
        }
    }

    private static func parts(_ entry: Takes.Entry) -> [OwnPlaying.Take] {
        guard let work = entry.work, let sheet = Pieces.shared[work]?.sheet, let sounds = Takes.shared.sound(entry.id) else { return [] }
        let strokes = sounds.map { Stroke(key: $0.key, on: $0.on, off: $0.off, velocity: $0.velocity ?? 64) }, ground = Ground(sheet), notes = ground.notes
        guard let laid = Laid(strokes, on: notes) else { return [] }
        let came = Dictionary(laid.pairs.map { ($0.note, strokes[$0.stroke]) }) { a, _ in a }, used = Set(laid.pairs.map(\.stroke)), others = strokes.indices.filter { !used.contains($0) }.map { strokes[$0] }
        func tick(_ place: Double) -> Int { Int((480 * place).rounded()) }
        let low = Set(sheet.sounding(tempo: 60, staff: 1, .plain).map { [tick($0.on), $0.key] })
        return stride(from: ground.bar(at: laid.range.lowerBound), through: ground.bar(at: laid.range.upperBound), by: OwnPlaying.length).compactMap { from -> OwnPlaying.Take? in
            let bars = from..<min(from + OwnPlaying.length, sheet.bars.count), begin = ground.begins[bars.lowerBound], end = ground.begins[bars.upperBound]
            let own = notes.indices.filter { notes[$0].on > begin - 0.001 && notes[$0].on < end - 0.001 }, there = own.filter { came[$0] != nil }
            guard let first = own.first, let last = own.last, laid.range.contains(notes[first].on), laid.range.contains(notes[last].on), 5 * there.count >= 4 * own.count else { return nil }
            let places = laid.places.filter { $0.at > begin - 0.001 && $0.at < end - 0.001 }
            guard places.count > 4 else { return nil }
            // Seconds of a quarter note from each note to the next one.
            let steps = zip(places, places.dropFirst()).map { (rate: ($1.time - $0.time) / ($1.at - $0.at), seconds: $1.time - $0.time) }, usual = steps.map(\.rate).sorted()[steps.count / 2]
            guard usual > 0, !steps.contains(where: { $0.rate > 2 * usual && $0.seconds > 0.6 }) else { return nil }
            let tempo = max(1, Int((60 * (places.last!.at - places[0].at) / (places.last!.time - places[0].time)).rounded())), quarter = 60 / Double(tempo), start = places[0].time - (places[0].at - begin) * quarter
            let played = own.map { index -> [Int] in
                let note = notes[index], at = tick(note.on - begin), staff = low.contains([tick(note.on), note.key]) ? 1 : 0
                guard let stroke = came[index] else { return [at, note.key, staff, 0, -9999, -1, -1] }
                return [at, note.key, staff, 2, Int(1000 * (stroke.on - start - (note.on - begin) * quarter)), Int(1000 * (stroke.off - stroke.on)), stroke.velocity]
            }
            let wrong = others.filter { $0.on > laid.time(at: begin) - 0.08 && $0.on < laid.time(at: notes[last].on) + 0.3 }.map { stroke -> [Int] in
                let at = max(0, tick(laid.place(at: stroke.on) - begin)), near = played.min { abs($0[0] - at) / 240 + abs($0[1] - stroke.key) < abs($1[0] - at) / 240 + abs($1[1] - stroke.key) }!
                return [at, stroke.key, near[2]]
            }
            return OwnPlaying.Take(at: entry.at.timeIntervalSince1970, kind: "take", exercise: work, key: sheet.key(at: bars.lowerBound).rawValue, tempo: tempo, beat: Piece.quarter, hand: nil, notes: played, wrong: wrong, work: work, bars: bars)
        }
    }
}
