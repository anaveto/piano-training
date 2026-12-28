// Plays extracts to the judge with each of the reading options: swing, another key than written, the other hand by the app; and what is said
// of the dynamics, the melody and the pedal, of music that is played as it is written and of music that is not.
//   swiftc -O -swift-version 5 -I ../Verovio/include -L ../Verovio/macosx -o check-options check-options.swift(as main.swift) player.swift
//     ../PianoTraining/{Bank,Library,Fit,Music,Evenness,Push,Kept,Day,Shade,ChordTypes,ChordOrder,Technique,Leaps,FirstSteps,TechniqueForms,TechniqueNotation,Rhythm,Harmony,Voicing,Quiz,Theory,TheoryOrder,KeyOrder,Examples,Harmonising,Solo,Sheet,SheetSigns,Signs,SheetPlayed,SheetNotation,SheetEdit,SheetRepair,Engraver,Lead,Transposing,Passage,Swing,Expression,RhythmWriter,Course,Placement,SkillMap,Statistics,Notices,NoteLog,OwnVerdict,Pieces,Repertoire,Books,ContentsPage,Taste,LevelGuess,OwnLevels,PieceLookup,RhythmPieces,RhythmOrder,Scale,Accompaniment,Together,Ticks,Areas,Practice,OwnChords,WorkTime,Returning,EarRows,SongExamples,SignExamples,SoloSong,Ideas,SameTune,Song,Learning,SongOrder,Sparing,Recall,Shift,PieceExamples,Performing,Finding,Slips,OwnPlaying,Figures,Styles,Others,Climbing,FigureOrder,Finds,Stumbles,Fingers,Fingering,FingerOrder,Wall,FingerPassages}.swift; check-options FILE.scores... PART PARTS; beside it a folder `data`, see Engraver.swift
import Foundation
import os

let log = Logger(OSLog.disabled)

@MainActor func signs() {
    typealias Sign = Piece.Sign
    func level(_ level: Double, _ at: Int) -> Sign { Sign(kind: .level(level), staff: 0, start: at, end: at) }
    let bar = 1920
    // p, a crescendo of a bar, f.
    let music = [level(2, 0), Sign(kind: .louder, staff: 0, start: bar, end: 2 * bar), level(5, 2 * bar)]
    say(Expression.stretches(music, 3 * bar) == [.init(start: 0, end: bar, from: 2, to: 2), .init(start: bar, end: 2 * bar, from: 2, to: 5), .init(start: 2 * bar, end: 3 * bar, from: 5, to: 5)], "p < f in stretches")
    func strokes(_ velocity: (Int) -> Double) -> [Expression.Stroke] { (0..<24).map { .init(tick: $0 * 240, key: 60 + $0 % 5, staff: 0, velocity: Int(velocity($0 * 240))) } }
    let right = strokes { $0 < bar ? 44 : $0 < 2 * bar ? 44 + 38 * Double($0 - bar) / Double(bar) : 82 }
    var result = Expression.dynamics(music, right, ticks: 3 * bar, touch: 0)
    say(result.right == 2 && result.count == 2, "p < f as written: \(result.text)")
    result = Expression.dynamics(music, strokes { _ in 60 }, ticks: 3 * bar, touch: 0)
    say(result.count == 2 && result.right <= 1, "all the same: \(result.text)")
    result = Expression.dynamics(music, right.map { .init(tick: $0.tick, key: $0.key, staff: 0, velocity: $0.velocity + 25) }, ticks: 3 * bar, touch: 25)
    say(result.right == 2, "all harder, on a keyboard where that is usual: \(result.text)")
    let touch = Expression.touch(music, right.map { .init(tick: $0.tick, key: $0.key, staff: 0, velocity: $0.velocity + 25) }, ticks: 3 * bar) ?? 0
    say(abs(touch - 25) < 1, "how much harder: \(touch)")
    for value in stride(from: 0.0, through: 7, by: 0.5) { if abs(Expression.level(Expression.velocity(value)) - value) > 0.001 { say(false, "level \(value) and back") } }

    // The right hand f, the left one p: what counts is the difference, whoever plays loud or soft on the whole.
    let hands = [Sign(kind: .level(5), staff: 0, start: 0, end: 0), Sign(kind: .level(2), staff: 1, start: 0, end: 0)]
    for (upper, lower, right) in [(96, 64, 1), (60, 45, 1), (70, 70, 0), (64, 96, 0)] {
        let own = (0..<16).flatMap { beat in [(72, 0, upper), (48, 1, lower)].map { Expression.Stroke(tick: beat * 480, key: $0.0, staff: $0.1, velocity: $0.2) } }
        result = Expression.dynamics(hands, own, ticks: 4 * bar, touch: 0)
        say(result.right == right && result.count == 1, "right hand \(upper), left hand \(lower): \(result.text)")
    }

    let begins = [0, bar, 2 * bar, 3 * bar], chords = (0..<12).flatMap { beat in [(72, 0), (64, 0), (48, 1)].map { Expression.Stroke(tick: beat * 480, key: $0.0, staff: $0.1, velocity: $0.0 == 72 ? 80 : 60) } }
    say(Expression.melody(chords, begins: begins, least: 5) == .init(right: 3, count: 3, text: "melody 20 louder"), "melody above the rest")
    say(Expression.melody(chords.map { .init(tick: $0.tick, key: $0.key, staff: $0.staff, velocity: 60) }, begins: begins, least: 5).right == 0, "melody as loud as the rest")

    let pedal = [Sign(kind: .down, staff: 1, start: 0, end: 0), Sign(kind: .up, staff: 1, start: bar, end: bar), Sign(kind: .down, staff: 1, start: bar, end: bar), Sign(kind: .up, staff: 1, start: 2 * bar, end: 2 * bar)]
    say(Expression.pedal(pedal, [(20, true), (1930, false), (2040, true), (3850, false)], notes: [], second: 480) == .init(right: 3, count: 3, text: "pedal 3 of 3"), "pedal as written")
    say(Expression.pedal(pedal, [(20, true)], notes: [], second: 480).right == 1, "pedal never lifted")
    let harmony = [(0, 48, 64), (bar, 43, 62), (2 * bar, 48, 64)].flatMap { [Piece.Note(key: $0.1, start: $0.0, end: $0.0 + bar, staff: 1, voice: 0, touch: .plain), Piece.Note(key: $0.2, start: $0.0, end: $0.0 + bar, staff: 0, voice: 0, touch: .plain)] }
    let clean = Expression.pedal([], [(40, true), (1935, false), (2050, true), (3860, false), (3980, true)], notes: harmony, second: 480)
    say(clean.right == 2 && clean.count == 2, "pedal with the bass: \(clean.text)")
    let muddy = Expression.pedal([], [(40, true)], notes: harmony, second: 480)
    say(muddy.right == 0 && muddy.count > 0, "pedal through: \(muddy.text)")
}

/// Swing from the slowest tempo to the fastest: where the second note of a pair sounds, how early and how late it is green, what is said of even notes,
/// and the ticks between the beats. Pieces takes 10 beats a minute and more: up to 300 in a piece written in the app, half as much again when practised faster.
@MainActor func swung() {
    func piece(_ kind: String, bars: Int, _ touch: Piece.Touch) -> Piece {
        let ticks = bars * 1920, unit = kind == "sixteenths" ? 16 : 8, half = 1920 / unit, keys = [60, 62, 64, 65, 67, 65, 64, 62], other = kind == "beside threes" ? 1 : 0
        let pairs = (0..<ticks / half).map { Piece.Note(key: keys[$0 % 8] - 12 * other, start: $0 * half, end: ($0 + 1) * half, staff: other, voice: 0, touch: touch) }
        let rest = other == 0 ? (0..<ticks / 480).map { Piece.Note(key: [36, 43][$0 % 2], start: $0 * 480, end: ($0 + 1) * 480, staff: 1, voice: 0, touch: .plain) }
            : (0..<ticks / 160).map { Piece.Note(key: [72, 74, 76, 77][$0 % 4], start: $0 * 160, end: ($0 + 1) * 160, staff: 0, voice: 0, touch: .plain) }
        return Piece(exercise: 0, key: MusicKey(rawValue: 7), beats: 4, unit: 4, upbeat: 0, ticks: ticks, notes: pairs + rest, lines: [], swings: [Piece.Swing(tick: 0, unit: unit)])
    }
    // The second note in ms after the first, from which to which part of a pair in 1000 it is green, and what is said of even ones.
    // Legato has the narrower limits of its lengths besides: a third of the note at most.
    typealias Row = (kind: String, tempo: Int, bars: Int, at: Double, green: (Int, Int), legato: (Int, Int), even: String)
    let told = Passage.Slip.even.words, slow = (575, 765)
    let rows: [Row] = [("eighths", 10, 2, 4000, slow, slow, told), ("eighths", 20, 2, 2000, slow, slow, told), ("eighths", 60, 2, 666.7, slow, slow, told), ("eighths", 100, 2, 400, (575, 825), (575, 775), told),
                       ("eighths", 120, 2, 327.5, (485, 825), (485, 765), ""), ("eighths", 120, 4, 327.5, (565, 825), (565, 765), told),
                       ("eighths", 300, 8, 104, (285, 755), (355, 675), ""), ("eighths", 450, 8, 69.3, (285, 755), (355, 675), ""),
                       ("sixteenths", 10, 1, 2000, slow, slow, told), ("sixteenths", 30, 1, 666.7, slow, slow, told), ("sixteenths", 60, 1, 327.5, (485, 825), (485, 765), ""), ("sixteenths", 60, 2, 327.5, (565, 825), (565, 765), told),
                       ("sixteenths", 300, 8, 52, (285, 755), (355, 675), ""), ("sixteenths", 450, 8, 34.7, (225, 815), (355, 675), ""),
                       ("beside threes", 10, 2, 3999, slow, slow, told), ("beside threes", 60, 2, 666.5, slow, slow, told), ("beside threes", 300, 8, 133.3, (505, 825), (505, 775), ""), ("beside threes", 450, 8, 88.9, (505, 825), (505, 775), "")]
    for row in rows {
        for touch in [Piece.Touch.plain, .legato] {
            let (least, most) = touch == .legato ? row.legato : row.green, piece = piece(row.kind, bars: row.bars, touch), pair = piece.swings[0].pair, beat = 60 / Double(row.tempo), long = beat * Double(pair) / 480
            func played(_ share: Double) -> Passage {
                let own = Passage(piece, Settings(), tempo: row.tempo, extract: ("", "", 1))
                own.schedule(start: 1000, tick: own.pace)
                func time(_ tick: Int) -> Double { 1000 + (piece.swings[0].pair == 0 || tick % pair != pair / 2 ? own.sounds(tick) * own.tick : (Double(tick / pair) + share) * long) }
                _ = perform(own, piece.notes.map { note in Press(key: note.key, on: time(note.start), off: time(note.end)) })
                own.judge()
                return own
            }
            func isGreen(_ share: Double) -> Bool { played(share).marks.allSatisfy { $0 == .right } }
            let own = played(0.5), others = own.marks.indices.filter { own.marks[$0] != .right && (piece.notes[$0].staff != piece.notes[0].staff || piece.notes[$0].start % pair == 0) }.count, at = own.sounds(pair / 2) * own.tick * 1000, reasons = Set(own.reasons.flatMap(\.words)).sorted().joined(separator: ", ")
            let green = stride(from: 205, through: 955, by: 10).filter { isGreen(Double($0) / 1000) }, starts = Set(piece.notes.map(\.start)).sorted()
            let isOrdered = zip(starts, starts.dropFirst()).allSatisfy { own.sounds($0) < own.sounds($1) } && starts.allSatisfy { abs(own.written(own.sounds($0)) - Double($0)) < 0.001 }
            say(abs(at - row.at) < 0.1 && green.first == least && green.last == most && green.count == (most - least) / 10 + 1 && reasons == row.even && others == 0 && isOrdered,
                "swung \(row.kind)\(touch == .legato ? ", legato," : "") at \(row.tempo), \(row.bars) bars: the second note at \((10 * at).rounded() / 10) ms, green from \(green.first ?? 0) to \(green.last ?? 0) in 1000\(green.count == ((green.last ?? 0) - (green.first ?? 0)) / 10 + 1 ? "" : ", but not all between"), even: \(reasons.isEmpty ? "green" : reasons)\(others == 0 ? "" : ", and \(others) notes on the beat")")
        }
    }
    // Another tempo that is told later has its own share; a practice round has that of its exercise, and says so once.
    for (first, tempo, ms) in [(10, 300, 104.0), (300, 10, 4000), (100, 180, 203.3)] {
        let own = Passage(piece("eighths", bars: 2, .plain), Settings(), tempo: first, extract: ("", "", 1))
        own.told = { tempo, _, _ in (tempo, "", []) }
        own.tell(tempo, nil, true); own.schedule(start: 0, tick: own.pace)
        let round = own.practice(isFree: false, keepsSecret: false); round.schedule(start: 0, tick: round.pace)
        let at = [own, round].map { ($0.sounds(240) * $0.tick * 10000).rounded() / 10 }
        say(at.allSatisfy { abs($0 - ms) < 0.1 }, "swung eighths at \(first), then told \(tempo): the second note at \(at[0]) ms, in the practice round at \(at[1]) ms")
    }
    for isAsked in [true, false] {
        let even = with(piece("eighths", bars: 2, .plain)) { $0.swings = [] }
        let own = isAsked ? Passage(even, Settings(), tempo: 100, caption: "A drill\nC major", extract: ("", "", 1), swing: 0.62) : Passage(even, Settings(), tempo: 100, caption: "A rhythm\n4/4", extract: ("", "", 1), tapping: { var own = Passage.Tapping(); own.swing = 0.62; return own }())
        let round = own.practice(isFree: false, keepsSecret: false)
        let at = [own, round].map { passage in passage.schedule(start: 0, tick: passage.pace); return (passage.sounds(240) * passage.tick * 10000).rounded() / 10 }
        let heads = [own, round].map { ($0.caption ?? "").replacingOccurrences(of: "\n", with: " / ") }
        say(at == [372, 372] && heads.allSatisfy { $0.components(separatedBy: "swing").count == 2 }, "62 : 38 in \(isAsked ? "Technique" : "Rhythm") at 100: the second note at \(at[0]) ms, in the practice round at \(at[1]) ms; above them \(heads)")
    }
    let ticks: [(kind: String, tempo: Int, ms: [Double])] = [("eighths", 10, (1..<12).map { 500 * Double($0) }), ("eighths", 20, (1..<6).map { 500 * Double($0) }), ("eighths", 30, [666.7, 1333.3]), ("eighths", 45, [888.9]), ("eighths", 60, []), ("eighths", 300, []),
                                                              ("sixteenths", 10, (1..<12).map { 500 * Double($0) }), ("sixteenths", 30, (1..<6).map { 333.3 * Double($0) }), ("sixteenths", 45, [666.7]), ("sixteenths", 300, []),
                                                              ("beside threes", 10, (1..<12).map { 500 * Double($0) }), ("beside threes", 30, [666.7, 1333.3]), ("beside threes", 45, [444.4, 888.9]), ("beside threes", 300, [])]
    for (kind, tempo, ms) in ticks {
        let own = Passage(piece(kind, bars: 1, .plain), Settings(), tempo: tempo, extract: ("", "", 1)); own.schedule(start: 0, tick: own.pace)
        let found = own.ticks(after: 1, own.settings).map { ((own.sounds($0) - own.sounds(480)) * own.tick * 10000).rounded() / 10 }
        say(found.count == ms.count && zip(found, ms).allSatisfy { abs($0 - $1) < 1.1 }, "ticks between the beats, \(kind) at \(tempo): \(found) ms")
    }
}

/// A note that is tied to a short one, before the same key or another one: held until the key has to come up again, and let go just before the tied one begins.
@MainActor func tied() {
    // Ticks of the tied note; from which tempo on the key cannot come up within it, so that nothing tells whether it was held.
    for (name, last, border) in [("a 32nd", 60, 88), ("a sixteenth", 120, 163), ("an eighth", 240, 313), ("a quarter", 480, 613)] {
        for isSame in [true, false] {
            for tempo in [10, 60, 180, 300, 450] {
                let long = 480 + last, starts = (0..<4).map { $0 * (long + 480) }
                let notes = starts.flatMap { [Piece.Note(key: 60, start: $0, end: $0 + long, staff: 0, voice: 0, touch: .plain, last: $0 + 480), Piece.Note(key: isSame ? 60 : 62, start: $0 + long, end: $0 + long + 480, staff: 0, voice: 0, touch: .plain)] }
                let piece = Piece(exercise: 0, key: MusicKey(rawValue: 7), beats: 4, unit: 4, upbeat: 0, ticks: starts[3] + long + 480, notes: notes, lines: [])
                func short(_ held: Int, _ ahead: Double) -> Int {
                    let own = Passage(piece, Settings(), tempo: tempo, extract: ("", "", 1)); own.schedule(start: 1000, tick: own.pace)
                    _ = perform(own, notes.map { note in Press(key: note.key, on: 1000 + Double(note.start) * own.tick, off: 1000 + Double(note.start + (note.last == nil ? 400 : held)) * own.tick - (note.last == nil ? 0 : ahead)) })
                    own.judge()
                    return own.marks.indices.filter { $0 % 2 == 0 && own.marks[$0] != .right }.count
                }
                let full = short(long, isSame ? 0.03 : 0), early = short(470, 0), wanted = isSame && tempo >= border ? 0 : 4
                say(full == 0 && early == wanted, "a quarter tied to \(name), then \(isSame ? "the same" : "another") key, at \(tempo): held \(full == 0 ? "green" : "\(full) of 4 not green"), let go before the tie \(early == 0 ? "green" : "\(early) of 4 not green")")
            }
        }
    }
}

func with(_ piece: Piece, _ change: (inout Piece) -> Void) -> Piece { var piece = piece; change(&piece); return piece }

@MainActor func extracts(_ files: [URL], _ part: Int, _ parts: Int) {
    let library = Library(files), keys = (0..<30).map { MusicKey(rawValue: $0) }
    var bad: [String: [String]] = [:], swings: [Int: [(moments: Int, isTold: Bool)]] = [:], count = 0, swung = 0, either = 0, signed = 0, sung = 0, moved: [Int: Int] = [:]
    func expect(_ name: String, _ ok: Bool, _ what: @autoclosure () -> String) { if !ok { bad[name, default: []].append(what()) } }
    for index in library.extracts.indices where index % parts == part {
        let mine = keys.filter { $0.isMinor == library.extracts[index].isMinor }, key = mine[index / parts % mine.count], name = "\(library.id(index)) in \(key.name)"
        guard let piece = try? library.piece(index, in: key) else { continue }
        count += 1
        if !piece.signs.isEmpty { signed += 1 }
        for sign in piece.signs { expect("signs lie inside", sign.start >= 0 && sign.end <= piece.ticks && sign.start <= sign.end, "\(name) \(sign) of \(piece.ticks)") }
        var settings = Settings()
        func played(_ passage: Passage) -> [Int] {
            passage.schedule(start: 1000, tick: passage.pace)
            let own = piece.notes.indices.filter { passage.isPlayed($0) }.map { piece.notes[$0] }
            return perform(passage, score(passage).map { press in
                // Staccato is played short, unless another voice holds the key.
                let here = own.filter { $0.key + passage.shift == press.key && abs(passage.start + passage.sounds($0.start) * passage.tick - press.on) < 0.001 }
                let isShort = here.contains { short in short.touch == .staccato && !here.contains { $0.touch != .staccato && $0.end >= short.end } }
                return isShort ? Press(key: press.key, on: press.on, off: (press.on + press.off) / 2) : press
            })
        }
        func yellow(_ passage: Passage) -> String { "\(piece.notes.indices.filter { passage.marks[$0] == .off || passage.marks[$0] == .wrong }.prefix(4).map { piece.notes[$0] })" }
        /// A key comes again within a tenth of a second: no hand does that, and the made-up player lets go too early.
        func isTooFast(_ passage: Passage) -> Bool {
            Dictionary(grouping: score(passage), by: \.key).values.contains { own in zip(own, own.dropFirst()).contains { $1.on - $0.on < 0.1 } }
        }
        func right(_ passage: Passage, _ marks: [Int]) -> Bool { marks[0] == piece.notes.indices.filter { passage.isPlayed($0) && piece.notes[$0].touch != .grace }.count && marks[1] + marks[2] + marks[4] == 0 }

        // Swing, where the page asks for it: played so, played even, and what has no mark played even.
        let written = with(piece) { $0.swings = [] }
        for tempo in library.extracts[index].swing > 0 ? [10, 30, 60, 90, 120, 180, 240, 300] : [[10, 60, 90, 120, 180, 240, 300][index / parts % 7]] {
            let own = Passage(piece, settings, tempo: tempo), even = Passage(written, settings, tempo: tempo)
            expect("unmarked, played even", right(even, played(even)) || isTooFast(even), "\(name) at \(tempo) \(yellow(even))")
            if piece.isEither {
                // Swung as well as even, though the page is even.
                either += 1
                let swung = with(piece) { ($0.swings, $0.isEither) = ([Piece.Swing(tick: 0, unit: 8)], false) }
                for tempo in [40, 60, 80, 100, 120, 200] {
                    for played in [written, swung] {
                        let own = Passage(piece, settings, tempo: tempo), other = Passage(played, settings, tempo: tempo)
                        other.schedule(start: 1000, tick: other.pace)
                        own.schedule(start: 1000, tick: own.pace)
                        // Staccato is played short, as above.
                        let short = Set(piece.notes.filter { note in note.touch == .staccato && !piece.notes.contains { $0.key == note.key && $0.start == note.start && $0.touch != .staccato && $0.end >= note.end } }.map { [$0.key, Int((other.sounds($0.start) * 10).rounded())] })
                        let marks = perform(own, score(other).map { press in
                            short.contains([press.key, Int(((press.on - 1000) / other.tick * 10).rounded())]) ? Press(key: press.key, on: press.on, off: (press.on + press.off) / 2) : press
                        })
                        expect("both ways", right(own, marks), "\(name) at \(tempo), \(played.swings.isEmpty ? "even" : "swung"): \(marks) \(yellow(own))")
                    }
                }
            }
            guard library.extracts[index].swing > 0 else { expect("swing only with a mark", own.swing == 0.5 && piece.swings.isEmpty, name); continue }
            var marks = played(own)
            own.judge()
            marks = [Mark.right, .off, .wrong].map { mark in own.marks.filter { $0 == mark }.count } + marks[3...]
            expect("swing, played so", right(own, marks), "\(name) at \(tempo) \(marks) \(yellow(own))")
            var last = -1.0
            for tick in Set(piece.notes.map(\.start)).sorted() {
                let now = own.sounds(tick)
                expect("swing keeps the order", now > last, "\(name) \(tick)")
                expect("swing and back", abs(own.written(now) - Double(tick)) < 0.001, "\(name) \(tick) \(own.written(now))")
                last = now
            }
            // The keys as they are written, for the page that is swung.
            even.schedule(start: 1000, tick: even.pace)
            _ = perform(own, { own.schedule(start: 1000, tick: own.pace); return score(even) }())
            own.judge()
            // A key of a rolled chord may come at any time in reach, also where the other hand has it.
            let offs = piece.notes.indices.filter { at in
                let note = piece.notes[at]
                return note.key > 0 && note.end > note.start && own.swung.place(note.start)?.isOffBeat == true && note.touch != .grace && !piece.notes.contains { $0.touch == .rolled && $0.key == note.key && $0.start == note.start }
            }
            guard !offs.isEmpty else { continue }
            let said = own.reasons.filter { $0.words.contains(Passage.Slip.even.words) }.count, moments = Set(offs.map { piece.notes[$0].start }).count
            let count = offs.filter { own.marks[$0] == .right }.count, isTold = count == 0 && said > 0
            // Twice as many pairs a minute as beats where it swings in sixteenths, and in 2/2.
            let pairs = Int((60 / (Double(piece.swings.first { $0.unit > 0 }!.pair) * own.pace)).rounded())
            swings[pairs, default: []].append((moments, isTold))
            // Where the unit changes, each off-beat by the pairs a minute of its own.
            let slow = offs.filter { 60 / (Double(own.swung.place(piece.notes[$0].start)!.own.length) * own.pace) < 100.5 }, green = slow.filter { own.marks[$0] == .right }.count
            if !slow.isEmpty { expect("played even", green == 0 && said > 0, "\(name) at \(tempo): \(green) of \(slow.count) green, \(said) told") }
        }
        if library.extracts[index].swing > 0 { swung += 1 }
        var passage: Passage, marks: [Int]

        // Another key.
        settings.options.transposes = true
        settings.options.shift = [0, 2, -3, 5, -7][index / parts % 5]
        passage = Passage(piece, settings, tempo: 60)
        moved[passage.shift, default: 0] += 1
        let heights = piece.notes.filter { $0.key > 0 }.map { $0.key + passage.shift }
        expect("on the keyboard", heights.allSatisfy { (21...108).contains($0) }, "\(name) \(passage.shift)")
        expect("another key", passage.shift != 0, "\(name) \(settings.options.shift)")
        if let target = passage.target { expect("the key's name", ((target.sharps * 7 - piece.key.sharps * 7 - passage.shift) % 12 + 12) % 12 == 0 && target.isMinor == piece.key.isMinor, "\(name) \(passage.shift) \(target.name)") }
        marks = played(passage)
        expect("in another key, played so", right(passage, marks), "\(name) \(passage.shift) \(marks) \(yellow(passage))")
        settings.options.transposes = false

        // One hand, with the app at the other one.
        settings.options.accompanied = true
        passage = Passage(piece, settings, tempo: 60, hand: index % 2)
        expect("the app plays the other hand", passage.isPerformed, name)
        settings.options.accompanied = false

        // The singer, in the key of the extract and in another one.
        if !piece.sung.isEmpty {
            expect("without the switch no note comes from the app", !Passage(piece, settings, tempo: 60).isPerformed, name)
            settings.options.sings = true
            settings.options.transposes = true
            passage = Passage(piece, settings, tempo: 60)
            let steps = Int(piece.sung[0].key) - Music.sung(try! library.music(index).root)[0].key
            let first = piece.notes.filter { $0.key > 0 }.map(\.key), written = try! library.music(index).root.every("note").compactMap { $0.attributes["key"].flatMap(Int.init) }
            expect("the singer moves with the piano", first.min()! - written.min()! == steps && passage.sung.map(\.key) == piece.sung.map { $0.key + passage.shift }, "\(name) \(steps)")
            expect("the singer ends with the piano", piece.sung.allSatisfy { $0.start >= 0 && $0.start < $0.end && $0.end <= piece.ticks }, name)
            expect("the app plays the singer", passage.isPerformed, name)
            settings.options.sings = false
            settings.options.transposes = false
            sung += 1
        }

        // Its own dynamics and pedal, played as they are written.
        guard !piece.signs.isEmpty else { continue }
        (settings.options.dynamics, settings.options.pedal) = (.counted, .shown)
        passage = Passage(piece, settings, tempo: 60)
        _ = played(passage)
        let before = passage.score
        let levels = Expression.stretches(piece.signs.filter { ![.down, .up].contains($0.kind) }, piece.ticks)
        expect("stretches follow each other", zip(levels, levels.dropFirst()).allSatisfy { $0.end <= $1.start } && levels.allSatisfy { $0.start < $0.end }, "\(name) \(levels)")
        let strokes = piece.notes.filter { $0.key > 0 && $0.end > $0.start }.compactMap { note -> Expression.Stroke? in
            guard let here = levels.last(where: { $0.start <= note.start && $0.end > note.start }) else { return nil }
            let share = Double(note.start - here.start) / Double(here.end - here.start)
            return .init(tick: note.start, key: note.key, staff: note.staff, velocity: Int(Expression.velocity(here.from + share * (here.to - here.from))))
        }
        let isShared = Set(piece.signs.filter { ![.down, .up].contains($0.kind) }.map(\.staff)).count < 2
        if isShared {
            let result = Expression.dynamics(piece.signs, strokes, ticks: piece.ticks, touch: 0)
            expect("dynamics as written", result.right == result.count, "\(name) \(result.text) \(levels.map { "\($0.start)-\($0.end) \($0.from)>\($0.to)" })")
        }
        let own = piece.signs.filter { [.down, .up].contains($0.kind) }
        if !own.isEmpty {
            let moves = Set(own.map(\.start)).sorted().flatMap { tick -> [(tick: Double, down: Bool)] in
                let kinds = own.filter { $0.start == tick }.map(\.kind)
                return (kinds.contains(.up) ? [(Double(tick) + 10, false)] : []) + (kinds.contains(.down) ? [(Double(tick) + 80, true)] : [])
            }
            let result = Expression.pedal(piece.signs, moves, notes: piece.notes, second: 480)
            expect("pedal as written", result.right == result.count, "\(name) \(result.text)")
        }
        expect("nothing said, nothing counted", passage.score == before, name)
    }
    for (name, all) in bad.sorted(by: { $0.key < $1.key }) { say(false, "\(name): \(all.count), as \(all.prefix(3))") }
    for (tempo, all) in swings.sorted(by: { $0.key < $1.key }) {
        let told = { (some: [(moments: Int, isTold: Bool)]) in "\(some.filter(\.isTold).count) of \(some.count)" }
        print("     played even at \(tempo) pairs a minute: not green in \(told(all)), with 8 off-beats or more in \(told(all.filter { $0.moments >= 8 })), with 12 in \(told(all.filter { $0.moments >= 12 }))")
    }
    say(bad.isEmpty, "part \(part): \(count) extracts, \(swung) with swing, \(either) both ways, \(signed) with signs, \(sung) with a singer, moved by \(moved.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" })")
}

let arguments = CommandLine.arguments, part = Int(arguments[arguments.count - 2])!, parts = Int(arguments.last!)!
MainActor.assumeIsolated {
    if part == 0 { signs(); swung(); tied() }
    if arguments.count < 4 { return }
    extracts(arguments[1..<(arguments.count - 2)].map { URL(fileURLWithPath: $0) }, part, parts)
}
