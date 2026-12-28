import Foundation

// What goes wrong in music says what to work on: a figure goes to Technique, a rhythm to Rhythm, a kind of chord to Chord notation.

extension Sheet {
    /// By bar, what is in it that a training has exercises for: "t.major:run", "h.3v2"; `chords`: the kinds of the chord symbols above it.
    func figures(chords: [[ChordType]] = []) -> [Set<String>] {
        bars.indices.map { bar in
            var out = Set(finds(bar..<bar + 1).compactMap { find in
                if let form = find.form { return find.material.map { "t.\($0):\(form.short)" } }
                return ["3 against 2": "h.3v2", "3 against 4": "h.3v4"][find.name]
            })
            if chords.indices.contains(bar) { out.formUnion(chords[bar].map { "c.\($0.rawValue)" }) }
            return out
        }
    }
}

extension Passage {
    /// The bars that were not read: a tenth and more went wrong, as in Pieces, or the music stood still in them.
    func failed(in sheet: Sheet) -> [Int] {
        let shares = shares(sheet.begins), slow = hesitations(sheet.begins)
        return shares.indices.filter { shares[$0].map { $0 < 0.9 } ?? false || slow[$0] }
    }

    /// The run of them with the worst one, four at most.
    func stumbled(in sheet: Sheet) -> Range<Int>? {
        let shares = shares(sheet.begins), failed = failed(in: sheet)
        guard let worst = failed.min(by: { shares[$0] ?? 1 < shares[$1] ?? 1 }) else { return nil }
        var out = worst..<worst + 1
        while out.count < 4, failed.contains(out.upperBound) { out = out.lowerBound..<out.upperBound + 1 }
        while out.count < 4, failed.contains(out.lowerBound - 1) { out = out.lowerBound - 1..<out.upperBound }
        return out
    }

    /// In free tempo: how much was right, where what is in a bar in which the music stood still counts half.
    var fluency: Double? {
        guard let music else { return nil }
        let all = zip(tallies(music.sheet.begins), hesitations(music.sheet.begins)).compactMap { tally, isSlow in tally.map { (points: $0.points * (isSlow ? 0.5 : 1), count: $0.count) } }
        let count = all.reduce(0) { $0 + $1.count }
        return count == 0 ? nil : all.reduce(0) { $0 + $1.points } / Double(count)
    }

    /// How each figure in it went, for the record: the share that was right of the bars with it, and how many notes were due in them.
    /// The bars with none of them stand under "".
    func figures() -> [String: [Double]]? {
        guard let music else { return nil }
        var out: [String: [Double]] = [:]
        for (own, tally) in zip(music.sheet.figures(chords: music.chords), tallies(music.sheet.begins)) {
            guard let tally else { continue }
            for id in own.isEmpty ? [""] : own {
                let old = out[id] ?? [0, 0]
                out[id] = [old[0] + tally.points, old[1] + Double(tally.count)]
            }
        }
        return out.isEmpty ? nil : out.mapValues { [($0[0] / $0[1] * 1000).rounded() / 1000, $0[1]] }
    }

    /// Puts the bars that went wrong into Pieces, to be practised in every key; `name`: the bars, in words.
    func makeExercise() {
        guard made == nil, let music, let bars = stumbled(in: music.sheet) else { return }
        var sheet = music.whole ?? music.sheet
        sheet.tempo = max(sheet.tempo, tempo)
        let id = Pieces.newID(), own = bars.lowerBound + music.first..<bars.upperBound + music.first, piece = Work(id: id, sheet: sheet, source: .own, excerpts: [Excerpt(id: id + "/1", bars: own)])
        Pieces.shared.save(piece)
        made = piece.sheet.name(own)
        log.notice("exercise made of \(self.id, privacy: .public): \(self.made!, privacy: .public), \(id, privacy: .public)")
    }

    /// The music bar by bar, where it is there: of an extract and of a lead sheet, not of the book.
    struct Score {
        var sheet: Sheet, chords: [[ChordType]] = []
        /// It is some bars of this, the first of them this one.
        var whole: Sheet?, first = 0
    }
}

extension Ability {
    /// What trains something that goes wrong in music: items of Rhythm and kinds of chords by their beginning, exercises of Technique.
    var works: [(subject: Subject, id: String)] {
        if id.hasPrefix("f.") {
            let own = String(id.dropFirst(4))
            return ["t": Subject.technique, "h": .rhythm, "c": .chords][String(id.dropFirst(2).prefix(1))].map { [($0, own)] } ?? []
        }
        return switch id {
        case "r.triplets": [(.rhythm, "triplets")]
        case "r.sixteenths": [(.rhythm, "sixteenths"), (.rhythm, "mixed")]
        case "r.offbeat": [(.rhythm, "offbeats")]
        case "r.syncopes": [(.rhythm, "syncopes"), (.rhythm, "ties")]
        case "r.against": [(.rhythm, "3v2"), (.rhythm, "2v3")]
        case "r.chords": [(.technique, "M:solid"), (.technique, "m:solid")]
        case "r.leap": [(.technique, "major:leaps")] + Leap.ready.map { (.technique, "major:\($0.id)") }
        default: []
        }
    }
}

extension SkillMap {
    /// What this training should work on, because it goes clearly worse in music than the rest; with the gap that says so.
    func called(_ subject: Subject) -> [String: SkillReport.Gap] {
        Dictionary(report.gaps.flatMap { gap in gap.ability.works.filter { $0.subject == subject }.map { ($0.id, gap) } }) { first, _ in first }
    }
}

extension Course {
    /// The gap in music that an area of this training can close.
    func call(_ part: String) -> SkillReport.Gap? {
        guard [.technique, .rhythm, .chords].contains(subject) else { return nil }
        return SkillMap.shared.called(subject).first { id, _ in subject == .chords || (subject == .technique ? Drill(id)?.family.rawValue : id) == part }?.value
    }
}
