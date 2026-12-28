// Lead sheets: every tune with every way of playing in every key has chords of its symbols, under the tune and in reach of the hand; engraved,
// and played exactly, each one is right.
//   swiftc -O -swift-version 5 -I ../Verovio/include -L ../Verovio/macosx -o check-leads check-leads.swift(as main.swift) player.swift
//   no-passages.swift ../PianoTraining/{Lead,Transposing,Harmony,Styles,Voicing,Quiz,Finding,Theory,TheoryOrder,KeyOrder,Harmonising,Solo,SoloSong,Ideas,SameTune,Song,Sheet,SheetSigns,Signs,SheetEdit,SheetNotation,TechniqueNotation,Engraver,Passage,Swing,Expression,Bank,Music,Evenness,Push,Kept,Day,Shade,ChordTypes,ChordOrder,Technique,Leaps,TechniqueForms,Rhythm,Sparing,Others,OwnVerdict,Performing,Fingers,Fingering,FingerOrder,Wall,Accompaniment,Ticks,NoteLog,Statistics,Scale,OwnChords,Notices,Library,Recall,Shift,SkillMap,Course,EarRows,Areas,FirstSteps,Pieces,Placement,Repertoire,Practice,Books,WorkTime,Figures,OwnPlaying,Slips,Returning}.swift; check-leads FILE.leads PART PARTS
// beside a folder `data`, see Engraver.swift.
import Foundation
import os

let log = Logger(subsystem: "check", category: "leads")
setvbuf(stdout, nil, _IOLBF, 0)
var bad: [String: Int] = [:]
func fail(_ kind: String, _ text: String) { bad[kind, default: 0] += 1; if bad[kind]! < 6 { print("BAD ", kind, text) } }

let part = Int(CommandLine.arguments[2])!, parts = Int(CommandLine.arguments[3])!
let book = LeadBook([URL(fileURLWithPath: CommandLine.arguments[1])])
if part == 0 { print("\(book.tunes.count) tunes, \(book.all.count) extracts, styles \(book.styles)") }
if part == 0 {
    // The whole songs: full bars, phrases that hold all notes, and each eight bars of one can be played.
    var songs = 0, lengths: [Int] = [], sizes: [Int] = [], ends = 0, unbuilt = 0, pieces = 0
    for tune in book.tunes {
        guard let song = tune.song else { continue }
        songs += 1; lengths.append(song.count)
        for (number, bar) in song.bars.enumerated() {
            let ticks = bar.n.map { $0[2] == 0 ? Double(song.whole) : 1920 / Double($0[2]) * (2 - pow(0.5, Double($0[3]))) * Double($0[5]) / Double($0[4]) }.reduce(0, +)
            if abs(ticks - Double(song.whole)) > 1 { fail("a bar of a song is not full", "\(tune.title) \(number): \(ticks) of \(song.whole)") }
        }
        let line = song.line, held = song.parts.map { part in line.filter { part.contains($0.start) }.count }
        sizes += held
        if held.reduce(0, +) != line.count || held.contains(where: { $0 < 3 }) { fail("phrases", "\(tune.title): \(held) of \(line.count)") }
        if song.changes.isEmpty || song.changes.contains(where: { $0.to <= $0.from }) { fail("chords of a song", tune.title) }
        if line.last!.end > song.count * song.whole { ends += 1 }
        for from in stride(from: 0, to: song.count, by: 8) {
            pieces += 1
            let own = song.extract(from..<min(song.count, from + 8), level: tune.level)
            if LeadExercise(tune, own, .left, sharps: song.sharps, tempo: 80) == nil { unbuilt += 1 }
        }
    }
    print("\(songs) whole songs of \(lengths.min()!) to \(lengths.max()!) bars; \(sizes.count) phrases of \(sizes.min()!) to \(sizes.max()!) notes, \(sizes.sorted()[sizes.count / 2]) in the middle; \(unbuilt) of \(pieces) parts of eight bars without a chord at their beginning, or without a left hand")
    if ends > 0 { fail("a song goes on after its last bar", "\(ends)") }
    // The left hand is free: each symbol asks for its bass note and one of the others, also over several bars and after an upbeat without a chord.
    var wholes = 0, upbeats = 0, asked = 0, alone = 0, longest = 0
    for place in book.songs {
        let tune = book.tunes[place.tune], music = book.music(place), whole = tune.song!.whole
        for sharps in [-6, -1, 0, 3, 5] {
            guard let it = LeadExercise(tune, music, .whole, sharps: sharps, tempo: 80) else { fail("no whole tune", "\(tune.title) \(sharps)"); continue }
            wholes += 1; upbeats += it.symbols[0].tick > 0 ? 1 : 0
            if it.sheet.bars.count != tune.song!.count { fail("bars of a whole tune", tune.title) }
            if it.sheet.bars.indices.contains(where: { it.sheet.excess($0) != 0 }) { fail("bars not full", "\(tune.title) whole \(sharps)") }
            if it.unders.map(\.from) != it.symbols.map(\.tick) || it.unders.last!.to != tune.song!.count * whole || zip(it.unders, it.unders.dropFirst()).contains(where: { $0.to != $1.from }) { fail("what each symbol asks", tune.title) }
            for own in it.unders {
                asked += 1; longest = max(longest, (own.to - own.from + whole - 1) / whole)
                let bar = it.sheet.bars[own.from / whole].voices.last!, begins = Sheet.starts(bar.events, bar: whole)
                let keys = begins.firstIndex(of: own.from % whole).map { bar.events[$0].pitches.map(\.key) } ?? []
                if keys.first.map({ $0 % 12 }) != own.bass { fail("the example's bass note", "\(tune.title) \(sharps) at \(own.from): \(keys)") }
                if own.others.isEmpty || own.others.contains(own.bass) { fail("nothing but the bass note asked", "\(tune.title) at \(own.from)") }
                if keys.count < 2 { alone += 1 } else if !Set(keys.dropFirst().map { $0 % 12 }).isSubset(of: own.others) { fail("the example's other notes", "\(tune.title) \(sharps) at \(own.from): \(keys), \(own.others)") }
                guard let free = it.tensions.last(where: { $0.tick <= own.from })?.keys, free.contains(own.bass), own.others.isSubset(of: free) else { fail("its own notes are wrong", "\(tune.title) at \(own.from)"); continue }
            }
        }
    }
    if longest > 16 { fail("a symbol that never ends", "\(longest) bars") }
    print("\(wholes) whole tunes with a free left hand (\(book.songs.count) of \(songs) in 5 keys), \(upbeats) with an upbeat without a chord; \(asked) symbols, the longest over \(longest) bars, \(alone) with room for the bass note alone")
    // Progressions in tunes: where one was found, the symbols of the tune name its roots in a row, major or minor as it says.
    var stands = 0, without: [String] = [], some = 0, wholes = 0, begin = Date(); _ = book.places(of: Progression.all[1]); let once = Date().timeIntervalSince(begin)
    func merged(_ all: [String]) -> [String] { all.reduce(into: []) { if $0.last != $1 { $0.append($1) } } }
    func plain(_ root: Int, _ type: String) -> String { "\(root % 12)" + (type.hasPrefix("m") && !type.hasPrefix("maj") || type.hasPrefix("dim") ? "m" : "") }
    begin = Date()
    let having = Progression.all.filter { $0.chords.count > 1 }.map { ($0, book.places(of: $0)) }
    print("   looked up \(having.count) progressions in \(book.all.count + book.songs.count) places: \(Int(1000 * once)) ms the first one, \(Int(1000 * Date().timeIntervalSince(begin))) ms all")
    for (own, places) in having {
        let eight = places.filter { $0.key.extract != nil }, tunes = Set(eight.keys.map(\.tune)), whole = Set(places.filter { $0.key.extract == nil }.keys.map(\.tune))
        print("   \(own.group.rawValue): \(own.label): eight bars of \(tunes.count) tunes, \(whole.count) whole tunes")
        if places.isEmpty { without.append(own.title) }
        (some, wholes) = (some + (eight.isEmpty ? 0 : 1), wholes + (eight.isEmpty && !whole.isEmpty ? 1 : 0))
        for (place, shifts) in places.sorted(by: { ($0.key.tune, $0.key.extract ?? -1) < ($1.key.tune, $1.key.extract ?? -1) }).enumerated().filter({ $0.offset % max(1, places.count / 12) == 0 }).map(\.element) {
            let sharps = place.tune % 11 - 5
            guard let it = LeadExercise(book.tunes[place.tune], book.music(place), .position, sharps: sharps, tempo: 80) else { fail("a progression without chords to play", "\(book.tunes[place.tune].title) \(own.title)"); continue }
            let read = it.symbols.map { symbol in
                let name = symbol.name, signs = name.dropFirst().prefix { "♯♭".contains($0) }, root = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11][name.first!]!
                return (root: (root + signs.map { $0 == "♯" ? 1 : 11 }.reduce(0, +)) % 12, type: String(name.dropFirst(1 + signs.count)))
            }, names = merged(read.map { plain($0.root, $0.type) })
            for shift in shifts {
                stands += 1
                let home = Together.tonic(it.key) + shift, looked = merged(own.chords.prefix(own.group == .blues ? own.chords.lastIndex { $0.semitones == 0 }! + 1 : 99).map { plain(home + $0.semitones, $0.type.rawValue) })
                if !names.indices.contains(where: { names[$0...].starts(with: looked) }) { fail("a progression that is not there", "\(book.tunes[place.tune].title) in \(it.key.name), \(own.title) \(shift) above: \(looked) in \(names)") }
                if own.group == .blues, !looked[0].hasSuffix("m"), !read.contains(where: { $0.root == (home + 5) % 12 && ["7", "9", "1"].contains($0.type.prefix(1)) }) { fail("a blues without a seventh on IV", "\(book.tunes[place.tune].title) in \(it.key.name), \(own.title)") }
            }
        }
    }
    print("\(some) of \(having.count) progressions stand in eight bars of a tune, \(wholes) more in a whole one, \(stands) places looked at; in none: \(without.joined(separator: ", "))")
    // A whole tune with chords under it, while the app plays the tune.
    var under = 0
    for (number, place) in book.songs.enumerated() {
        for way in LeadWay.allCases where way.group == .accompany {
            let tune = book.tunes[place.tune], sharps = [-6, -1, 0, 3, 5][number % 5]
            guard let it = LeadExercise(tune, book.music(place), way, sharps: sharps, tempo: 80) else { fail("no whole tune with chords under it", "\(tune.title) \(way) \(sharps)"); continue }
            under += 1
            if it.sheet.bars.count != tune.song!.count || it.sheet.bars.indices.contains(where: { it.sheet.excess($0) != 0 }) { fail("bars not full", "\(tune.title) whole \(way) \(sharps)") }
            if it.line.count != tune.song!.line.count { fail("the tune that the app plays", "\(tune.title) \(way): \(it.line.count) of \(tune.song!.line.count) notes") }
        }
    }
    print("\(under) whole tunes with chords under them, each in one key")
    // By hand every way of playing goes through whole tunes; a way that a tune has no voicing for leaves it out.
    var ways: [String] = []
    for way in LeadWay.allCases where way.group != .accompany && !way.isWhole {
        var built = 0
        for (number, place) in book.songs.enumerated() {
            let tune = book.tunes[place.tune], sharps = [-6, -1, 0, 3, 5][number % 5]
            guard let it = LeadExercise(tune, book.music(place), way, sharps: sharps, tempo: 80) else { continue }
            built += 1
            if it.sheet.bars.count != tune.song!.count || it.sheet.bars.indices.contains(where: { it.sheet.excess($0) != 0 }) { fail("bars not full", "\(tune.title) whole \(way) \(sharps)") }
        }
        ways.append("\(way.rawValue) \(built)")
        if built * 10 < book.songs.count * 9 { fail("whole tunes in one way", "\(way): \(built) of \(book.songs.count)") }
    }
    print("of \(book.songs.count) whole tunes: \(ways.joined(separator: ", "))")
    // The order: the rarest chord of each tune occurs no more often than that of the one before.
    for sharps in [0, 3, -5] {
        let sorted = book.byChords(book.all, sharps: sharps, .both), some = book.known(book.all, sharps: sharps) { Together.share(chord: $0, .both) >= 300 }
        print("   \(MusicKey(rawValue: sharps + 7).name): first \(sorted.prefix(3).map { "\(book.tunes[$0.tune].title) \(Set(LeadExercise(book.tunes[$0.tune], $0.extract!, .yours, sharps: sharps, tempo: 80)?.symbols.map(\.name) ?? []).sorted())" }); \(some.count) of \(sorted.count) with nothing but chords of 300 in 2,000")
        if Set(sorted.prefix(some.count)) != Set(some) { fail("the order of the tunes", "\(sharps)") }
    }
}
var built = 0, none: [LeadWay: Int] = [:], moves: [LeadWay: [Int]] = [:], lows: [LeadWay: (Int, Int)] = [:], some: [(Tune, Int, LeadWay, Int)] = []
for index in book.all.indices where index % parts == part {
    let (tune, extract) = (book.tunes[book.all[index].tune], book.all[index].extract!), own = tune.extracts[extract], whole = 1920 * own.time[0] / own.time[1]
    // A bass note that the symbol names is the right key, and as many letters from the root as it is written.
    for change in own.bars.flatMap(\.c) {
        guard let bass = change.bass else { continue }
        let chord = Numeral(letter: change.letter, semitones: change.semitones, type: change.type)
        for sharps in -7...7 {
            let key = MusicKey(rawValue: sharps + (tune.minor ? 22 : 7)), low = chord.low(bass.letter, bass.semitones, in: key), root = chord.root(in: key)
            let home = 7 * sharps + (tune.minor ? 9 : 0), sound = Sheet.Pitch(step: low.letter, alter: low.alter).key
            if (sound - home - bass.semitones) % 12 != 0 { fail("bass of a symbol", "\(tune.title) \(sharps): \(Numeral.name(low))") }
            if (low.letter - root.letter - bass.letter + change.letter) % 7 != 0 { fail("letter of a bass", "\(tune.title) \(sharps): \(Numeral.name(root))/\(Numeral.name(low))") }
        }
    }
    for way in LeadWay.allCases {
        for sharps in -7...7 {
            guard let it = LeadExercise(tune, extract, way, sharps: sharps, tempo: 80) else { none[way, default: 0] += 1; continue }
            built += 1
            if it.sheet.bars.indices.contains(where: { it.sheet.excess($0) != 0 }) { fail("bars not full", "\(tune.title) \(way) \(sharps)") }
            // Each left hand over the time that it is held against the tune, and against its chord.
            var before: [Int] = []
            for (number, bar) in it.sheet.bars.enumerated() {
                let left = bar.voices.last!, begins = Sheet.starts(left.events, bar: whole)
                for (event, begin) in zip(left.events, begins) where !event.pitches.isEmpty {
                    let keys = event.pitches.map(\.key)
                    if keys.last! - keys[0] > 14 { fail("span", "\(tune.title) \(way) \(sharps): \(keys)") }
                    if event.pitches.contains(where: { abs($0.alter) > 2 }) { fail("sign", "\(tune.title) \(way) \(sharps)") }
                    let old = lows[way] ?? (99, 0); lows[way] = (min(old.0, keys[0]), max(old.1, keys.last!))
                    if !before.isEmpty, before.count == keys.count { moves[way, default: []].append(zip(before, keys).map { abs($0 - $1) }.reduce(0, +) / keys.count) }
                    before = keys
                    if way.group != .accompany {
                        let tune = bar.voices[0], from = Sheet.starts(tune.events, bar: whole), end = begin + Int(event.length.ticks)
                        for (other, at) in zip(tune.events, from) where at < end && at + Int(other.length.ticks) > begin {
                            // A line in the bass is struck anew at each beat, and what fills a gap belongs to its own chord.
                            if let low = other.pitches.first?.key, low <= keys.last! { fail("hands cross", "\(it.tune.title) bar \(number + 1) \(way) \(sharps): \(keys) under \(low)") }
                        }
                    }
                }
            }
            if !way.isFree, (index / parts + sharps + 7 + LeadWay.allCases.firstIndex(of: way)! * 4) % 29 == 0 { some.append((tune, extract, way, sharps)) }
        }
    }
}
// The written lines: the walking bass has the root on each chord and comes to the next one by a step; what fills the gaps is of the chord and under the note that is held.
func bass(of symbol: String) -> Int? {
    let name = symbol.split(separator: "/").last.map(String.init) ?? symbol, own = name.first.map { "CDEFGAB".contains($0) } == true ? name : symbol
    guard let letter = own.first, let base = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11][letter] else { return nil }
    return (base + own.dropFirst().prefix { $0 == "♯" || $0 == "♭" }.map { $0 == "♯" ? 1 : -1 }.reduce(0, +) + 12) % 12
}
var stroked = 0, cramped = 0, walked = 0, roots = 0, near = 0, filled = 0
for index in book.all.indices where index % (parts * 5) == part {
    let (tune, extract) = (book.tunes[book.all[index].tune], book.all[index].extract!), whole = 1920 * tune.extracts[extract].time[0] / tune.extracts[extract].time[1]
    if let it = LeadExercise(tune, extract, .walking, sharps: 0, tempo: 80) {
        let line = it.sheet.bars.enumerated().flatMap { number, bar in zip(bar.voices.last!.events, Sheet.starts(bar.voices.last!.events, bar: whole)).map { (at: number * whole + $1, key: $0.pitches.first?.key ?? 0) } }
        for symbol in it.symbols {
            guard let place = line.firstIndex(where: { $0.at == symbol.tick }) else { fail("no bass", "\(tune.title): \(symbol.name)"); continue }
            walked += 1
            let bass = bass(of: symbol.name)
            if bass == nil || bass! == line[place].key % 12 { roots += 1 } else { fail("root", "\(tune.title) \(symbol.name): \(line[place].key)") }
            if place > 0, abs(line[place].key - line[place - 1].key) <= 2 { near += 1 }
        }
    }
    // The note behind a stroke is the left hand's lowest one, alone or with the chord over it, which stays under the tune.
    for way in [LeadWay.block, .guide, .left, .shell, .fills] {
        guard let it = LeadExercise(tune, extract, way, sharps: 0, tempo: 80) else { continue }
        let low = it.sheet.bars.enumerated().flatMap { number, bar in bar.voices.filter { $0.staff == 1 }.flatMap { voice in zip(voice.events, Sheet.starts(voice.events, bar: whole)).map { (at: number * whole + $1, key: $0.pitches.first?.key) } } }
        for symbol in it.symbols where symbol.name.contains("/") && !symbol.name.hasSuffix("6/9") {
            guard let place = low.first(where: { $0.at == symbol.tick && $0.key != nil }), let bass = bass(of: symbol.name) else { continue }
            stroked += 1
            if place.key! % 12 != bass {
                // Where no place under a low tune is left, the chord stays as it was.
                if [.left, .shell, .fills].contains(way) { cramped += 1 } else { fail("the note behind the stroke", "\(tune.title) \(way) \(symbol.name): \(place.key!)") }
            }
        }
    }
    if let plain = LeadExercise(tune, extract, .left, sharps: 0, tempo: 80), let it = LeadExercise(tune, extract, .fills, sharps: 0, tempo: 80) {
        // Notes that fill a gap do not repeat each other.
        let old = plain.sheet.bars.map { $0.voices[0].events.filter { !$0.pitches.isEmpty }.count }
        for (number, bar) in it.sheet.bars.enumerated() where bar.voices[0].events.filter({ !$0.pitches.isEmpty }).count > old[number] {
            let line = bar.voices[0].events.filter { $0.length.type == 8 }.compactMap(\.pitches.first?.key)
            if Set(line).count < 2 { fail("a gap filled with one note", "\(tune.title) bar \(number + 1): \(line)") }
        }
        filled += it.sheet.bars.map { $0.voices[0].events.filter { !$0.pitches.isEmpty }.count }.reduce(0, +) - plain.sheet.bars.map { $0.voices[0].events.filter { !$0.pitches.isEmpty }.count }.reduce(0, +)
    }
}
print("walking bass: \(roots) of \(walked) chords begin on their root, \(near) come by a step; \(filled) notes fill gaps; \(stroked) notes behind strokes, \(cramped) without room under the tune")
print("\(built) exercises; none for \(none.map { "\($0.key): \($0.value)" }.sorted())")
for way in LeadWay.allCases { let own = (moves[way] ?? [0]).sorted(); print("\(way.name): left hand on keys \(lows[way]!.0) to \(lows[way]!.1), a finger moves \(own[own.count / 2]) semitones, one of ten times more than \(own[own.count * 9 / 10])") }

/// `secret`: the notes of the chords are hidden, and are played an octave lower.
@MainActor func playedExactly(_ piece: Piece, _ settings: Settings, secret: Set<Int> = []) -> (Double, Int) {
    var tapping = Passage.Tapping(share: 100)
    (tapping.secret, tapping.isAnywhere) = (secret, !secret.isEmpty)
    let passage = Passage(piece, settings, tempo: 80, extract: ("check", "", 0), tapping: tapping)
    passage.schedule(start: 100, tick: passage.pace)
    if secret.contains(where: passage.isSeen) { fail("hidden", "a chord is seen before it is played") }
    let chords = Set(secret.map { [piece.notes[$0].key, piece.notes[$0].start] })
    perform(passage, score(passage).map { press in
        let tick = Int(((press.on - passage.start) / passage.tick).rounded())
        return chords.contains([press.key, tick]) ? Press(key: press.key - 12, on: press.on, off: press.off) : press
    })
    passage.score(at: passage.end + 1)
    if !secret.allSatisfy(passage.isSeen) { fail("hidden", "a chord is hidden after it was played") }
    let own = passage.score
    return (own.count == 0 ? 0 : own.points / Double(own.count), passage.extras.count)
}

/// A free left hand: plays the tune as it is written, and under it what `left` makes of each symbol. Returns the share that was right, wrong keys, and how many of the
/// bass notes and of the others were right.
@MainActor func freely(_ it: LeadExercise, _ piece: Piece, _ settings: Settings, _ left: (Under, [Int], (Int) -> Double) -> [Press]) -> (share: Double, extras: Int, low: Int, others: Int, count: Int) {
    var tapping = Passage.Tapping(share: 100)
    (tapping.unders, tapping.tensions, tapping.secret) = (it.unders, it.tensions, Set(piece.notes.indices.filter { it.isChord(staff: piece.notes[$0].staff, start: piece.notes[$0].start, key: piece.notes[$0].key) }))
    let passage = Passage(piece, settings, tempo: 80, extract: ("check", "", 0), tapping: tapping)
    passage.schedule(start: 100, tick: passage.pace)
    if tapping.secret.contains(where: passage.isSeen) { fail("hidden", "a chord is seen before it is played") }
    func time(_ tick: Int) -> Double { passage.start + Double(tick) * passage.tick }
    // The second note of a swung pair sounds later than it is written.
    let tune = score(passage).filter { press in let tick = (press.on - passage.start) / passage.tick; return piece.notes.contains { $0.staff == 0 && $0.key == press.key && abs(passage.sounds($0.start) - tick) < 1 } }
    // Tied over a bar line one key has several notes.
    func model(_ own: Under) -> [Int] { Set(piece.notes.filter { $0.staff == 1 && $0.start == own.from && $0.key > 0 }.map(\.key)).sorted() }
    // What a chord asks for does not come up before it was played or its time is over.
    let under = it.unders.flatMap { left($0, model($0), time) }
    for own in it.unders.prefix(6) {
        let notes = piece.notes.indices.filter { piece.notes[$0].staff == 1 && piece.notes[$0].start == own.from && piece.notes[$0].key > 0 }
        let begin = under.filter { $0.on >= time(own.from) - 0.24 && $0.on < time(own.to) }.map(\.on).min() ?? time(own.to), before = Passage(piece, settings, tempo: 80, extract: ("check", "", 0), tapping: tapping)
        before.schedule(start: 100, tick: before.pace)
        perform(before, (tune + under).filter { $0.on < begin - 0.001 }, until: begin - 0.001)
        before.score(at: begin - 0.001)
        if own.from > 0, notes.contains(where: before.isSeen) { fail("hidden", "\(it.tune.title): a chord at \(own.from) is seen before it was due") }
    }
    perform(passage, tune + under)
    passage.score(at: passage.end + 1)
    let marks = it.unders.map { own in model(own).map { key -> Mark? in
        let all = Set(piece.notes.indices.filter { piece.notes[$0].staff == 1 && piece.notes[$0].start == own.from && piece.notes[$0].key == key }.map { passage.marks[$0] })
        if all.count > 1 { fail("one key judged twice", it.tune.title) }
        return all.first!
    } }
    if marks.joined().contains(where: { $0 == nil }) { fail("not judged", it.tune.title) }
    if !tapping.secret.allSatisfy(passage.isSeen) { fail("hidden", "a chord is hidden after it was due") }
    let own = passage.score
    return (own.count == 0 ? 0 : own.points / Double(own.count), passage.extras.count, marks.filter { $0.first == .right }.count, marks.filter { $0.count > 1 && $0[1] == .right }.count, marks.count)
}

/// Tunes at four tempos, with the limit that the training has: swung ones played as they sound with swing and as their eighths are written, even ones as
/// they are written, and with the user's switch at the tune swung.
/// With a file as the last argument a line for each: tune, part, tempo, off-beats, share right when swung and when even, off-beats that are green when even.
@MainActor func swings(_ engraver: Engraver, _ settings: inout Settings) {
    settings.timing = settings.leads.timing
    var rows: [String] = [], count = 0, turned = 0, sums: [Int: (even: Int, all: Int)] = [:]
    for index in book.all.indices where index % parts == part {
        let (tune, extract) = (book.tunes[book.all[index].tune], book.all[index].extract), own = tune.extracts[extract], sharps = index / parts % 15 - 7
        func page(_ swings: Bool?) -> Piece? { LeadExercise(tune, extract, .roots, sharps: sharps, tempo: 80, swings: swings).flatMap { try? $0.sheet.engraved(engraver, flows: true).piece } }
        guard let piece = page(nil), let even = page(false) else { fail("swing", "\(tune.title)/\(extract + 1) not engraved"); continue }
        let isSwung = own.swing != nil && own.time[1] < 8
        if piece.swings.contains(where: { $0.unit > 0 && $0.isMark }) != isSwung || !even.swings.isEmpty { fail("the mark on the page", "\(tune.title)/\(extract + 1): \(piece.swings)") }
        /// Played by the times of one page to the judge of another.
        func play(_ played: Piece, to page: Piece, _ tempo: Int) -> (share: Double, passage: Passage) {
            let passage = Passage(page, settings, tempo: tempo, extract: ("check", "", 0), tapping: Passage.Tapping(share: 100)), other = Passage(played, settings, tempo: tempo, extract: ("check", "", 0), tapping: Passage.Tapping(share: 100))
            passage.schedule(start: 100, tick: passage.pace)
            other.schedule(start: 100, tick: other.pace)
            perform(passage, score(other))
            passage.score(at: passage.end + 1)
            passage.judge()
            return (passage.score.count == 0 ? 0 : passage.score.points / Double(passage.score.count), passage)
        }
        if !isSwung {
            var other: Piece?
            if own.time[1] < 8, !tune.isSwung {
                var leads = Leads(), saved = Settings()
                leads.turnSwing(of: tune); saved.leads = leads
                let again = try? Settings(saved: JSONEncoder().encode(saved))
                if again?.leads != leads || !leads.isSwung(tune) { fail("the switch", tune.title) }
                other = page(leads.swings[tune.id])
                if marks(other) != [[0, 8]] { fail("the switch", "\(tune.title): not swung") }
                leads.turnSwing(of: tune)
                if leads != Leads() { fail("the switch", "\(tune.title): not as before") }
                turned += 1
            }
            for tempo in [30, 60, 120, 200] {
                let plain = play(piece, to: piece, tempo).share, swung = other.map { play($0, to: $0, tempo).share }
                if plain < 1 { fail("even, not right", "\(tune.title)/\(extract + 1) at \(tempo): \(plain)") }
                if let swung, swung < 1 { fail("switched to swing, not right", "\(tune.title)/\(extract + 1) at \(tempo): \(swung)") }
                rows.append("\(tune.id)\t\(extract + 1)\t\(tempo)\teven\t\(swung.map { "\($0)" } ?? "")\t\(plain)\t")
            }
            continue
        }
        count += 1
        for tempo in [30, 60, 120, 200] {
            let swung = play(piece, to: piece, tempo), plain = play(even, to: piece, tempo)
            let offs = piece.notes.indices.filter { swung.passage.swung.place(piece.notes[$0].start)?.isOffBeat == true && piece.notes[$0].key > 0 && piece.notes[$0].end > piece.notes[$0].start }
            let moments = Set(offs.map { piece.notes[$0].start }).count, green = offs.filter { plain.passage.marks[$0] == .right }.count
            if swung.share < 1 { fail("swung, not right", "\(tune.title)/\(extract + 1) at \(tempo): \(swung.share)") }
            if moments > 0, tempo <= 60, green > 0 || plain.share >= 1 { fail("even, all right", "\(tune.title)/\(extract + 1) at \(tempo): \(green) of \(offs.count), \(plain.share)") }
            if moments == 0, plain.share < 1 { fail("without an off-beat", "\(tune.title)/\(extract + 1) at \(tempo): \(plain.share)") }
            if moments > 0 { sums[tempo, default: (0, 0)].all += 1; if plain.share < 1 { sums[tempo]!.even += 1 } }
            rows.append("\(tune.id)\t\(extract + 1)\t\(tempo)\t\(moments)\t\(swung.share)\t\(plain.share)\t\(green)")
        }
    }
    print("\(count) parts swung, played so at 30, 60, 120 and 200; played even, with an off-beat, less than all right: " + sums.sorted { $0.key < $1.key }.map { "\($0.value.even) of \($0.value.all) at \($0.key)" }.joined(separator: ", ") + "; the others, played even: right; \(turned) of them switched to swing, played so: right, and back")
    if CommandLine.arguments.count > 4 { try? rows.joined(separator: "\n").write(toFile: CommandLine.arguments[4], atomically: true, encoding: .utf8) }
}
/// Tunes that are played even and swung, at slow and middle tempos: even, swung by the curve and halfway between is all right, with the lengths that go with it;
/// too early and too late is not. Beside it the same page judged as even alone.
@MainActor func either(_ engraver: Engraver, _ settings: Settings) {
    var count = 0, alone: [Int: (right: Int, all: Int, red: Int)] = [:]
    for index in book.all.indices where index % parts == part {
        let (tune, extract) = (book.tunes[book.all[index].tune], book.all[index].extract), name = "\(tune.title)/\(extract + 1)"
        guard tune.either == true, let own = LeadExercise(tune, extract, .roots, sharps: index / parts % 15 - 7, tempo: 80), own.isEither else { continue }
        guard let page = try? own.sheet.engraved(engraver, flows: true).piece, let asked = LeadExercise(tune, extract, .roots, sharps: index / parts % 15 - 7, tempo: 80, swings: true), !asked.isEither, let swungPage = try? asked.sheet.engraved(engraver, flows: true).piece else { fail("either", name); continue }
        if !page.swings.isEmpty || !page.isEither { fail("a word over a tune that is played both ways", name) }
        count += 1
        for tempo in [40, 55, 60, 80, 100, 120, 200] {
            func passage(_ isEither: Bool) -> Passage {
                var page = page
                page.isEither = isEither
                let own = Passage(page, settings, tempo: tempo, extract: ("check", "", 0), tapping: Passage.Tapping(share: 100))
                own.schedule(start: 100, tick: own.pace)
                return own
            }
            // Where the page swings when it is asked for: a beat with sixteenths stays even.
            let swung = Passage(swungPage, settings, tempo: tempo, extract: ("check", "", 0), tapping: Passage.Tapping(share: 100))
            swung.schedule(start: 100, tick: swung.pace)
            let offs = Set(page.notes.filter { $0.key > 0 && $0.end > $0.start }.map(\.start)).filter { swung.sounds($0) - Double($0) > 1 }
            /// So much of the way from even to swung, each note until the next one or its end as it sounds then; and so many seconds off besides.
            func play(_ passage: Passage, _ way: Double, off: Double = 0) -> (share: Double, red: Int) {
                func at(_ time: Double) -> Double {
                    let tick = (time - 100) / passage.tick, near = Int(tick.rounded())
                    guard abs(tick - Double(near)) < 0.01 else { return time }
                    return time + way * (swung.sounds(near) - Double(near)) * passage.tick + (offs.contains(near) ? off : 0)
                }
                perform(passage, score(passage).map { Press(key: $0.key, on: at($0.on), off: at($0.off)) })
                passage.score(at: passage.end + 1)
                passage.judge()
                return (passage.score.points / Double(max(1, passage.score.count)), passage.marks.filter { $0 == .wrong }.count)
            }
            for way in [0, 0.25, 0.5, 0.75, 1] where play(passage(true), way).share < 1 { fail("both ways", "\(name) at \(tempo), \(way) of the way to swing") }
            // Between slow beats sixths tick, in which both places lie, as long as they are not too fast.
            if page.unit == 4, tempo < 60 {
                let own = passage(true), ticks = own.ticks(after: 1, settings).map { $0 - own.beats[1].tick }
                if ticks != [80, 160, 240, 320, 400] { fail("ticks between the beats", "\(name) at \(tempo): \(ticks)") }
            }
            guard !offs.isEmpty else { continue }
            // The limit is 120 ms on either side.
            for (way, off) in [(0.0, -0.15), (1.0, 0.15)] where tempo <= 60 && play(passage(true), way, off: off).share >= 1 { fail("too far off, yet right", "\(name) at \(tempo), \(off) s") }
            let even = play(passage(false), 1)
            alone[tempo, default: (0, 0, 0)].all += 1
            if even.share >= 1 { alone[tempo]!.right += 1 }
            if even.red > 0 { alone[tempo]!.red += 1 }
        }
    }
    print("\(count) parts even or swung: right even, swung and between at 40 to 200; judged as even alone and played swung, all right: " + alone.sorted { $0.key < $1.key }.map { "\($0.value.right) of \($0.value.all) at \($0.key)" + ($0.value.red > 0 ? ", red notes in \($0.value.red)" : "") }.joined(separator: "; "))
}
func marks(_ piece: Piece?) -> [[Int]] { piece?.swings.map { [$0.tick, $0.unit] } ?? [] }

MainActor.assumeIsolated {
    let engraver = Engraver(fonts: URL(fileURLWithPath: "data"))!
    do {
        // Some extracts and whole tunes, each with other left hands.
        var settings = Settings(), tried = 0, tunes = 0
        (settings.judgeRests, settings.timing) = (false, 120)
        let some = (book.all.enumerated().filter { $0.offset % (7 * parts) == 7 * part }.map(\.element) + book.songs.enumerated().filter { $0.offset % (3 * parts) == 3 * part }.map(\.element)).prefix(24)
        for (number, place) in some.enumerated() {
            let tune = book.tunes[place.tune], sharps = (number * 5) % 15 - 7
            guard let it = LeadExercise(tune, book.music(place), place.extract == nil ? .whole : .yours, sharps: sharps, tempo: 80), let piece = try? it.sheet.engraved(engraver, flows: true).piece else { fail("no free left hand", tune.title); continue }
            tunes += 1
            let full = it.unders.filter { own in Set(piece.notes.filter { $0.staff == 1 && $0.start == own.from && $0.key > 0 }.map(\.key)).count > 1 }.count
            func expect(_ name: String, _ got: (share: Double, extras: Int, low: Int, others: Int, count: Int), low: Int? = nil, others: Int? = nil) {
                tried += 1
                let isAll = low == nil && others == nil
                if got.low != low ?? got.count || got.others != others ?? full || got.extras > 0 || isAll && got.share < 1 {
                    fail(name, "\(book.id(place)) \(tune.title) \(sharps): \(got), \(full) with others")
                }
            }
            func hold(_ keys: [Int], _ from: Double, _ to: Double) -> [Press] { keys.map { Press(key: $0, on: from, off: to - 0.02) } }
            expect("as in the example", freely(it, piece, settings) { own, model, time in hold(model, time(own.from), time(own.to)) })
            // Within the judge's reach, 0.24 s, a key that the tune has with the next symbol is the tune's, played too early.
            expect("struck late, at the end of its time", freely(it, piece, settings) { own, model, time in hold(model, time(own.to) - 0.3, time(own.to)) })
            expect("a little before the symbol", freely(it, piece, settings) { own, model, time in own.from == 0 ? hold(model, time(0), time(own.to)) : hold(model, time(own.from) - 0.1, time(own.to) - 0.15) })
            expect("one after the other", freely(it, piece, settings) { own, model, time in
                let step = (time(own.to) - time(own.from)) / Double(model.count + 1)
                return model.enumerated().map { Press(key: $1, on: time(own.from) + Double($0) * step, off: time(own.from) + Double($0 + 1) * step + 0.03) }
            })
            expect("an octave lower, bass note below again", freely(it, piece, settings) { own, model, time in hold([model[0] - 12] + model.dropFirst().map { $0 - 12 }, time(own.from), time(own.to)) })
            expect("bass note alone", freely(it, piece, settings) { own, model, time in hold([model[0]], time(own.from), time(own.to)) }, others: 0)
            expect("no bass note", freely(it, piece, settings) { own, model, time in hold(Array(model.dropFirst()), time(own.from), time(own.to)) }, low: 0)
            // The chord upside down: its bass note lies above another one.
            expect("another note of the chord at the bottom", freely(it, piece, settings) { own, model, time in model.count < 2 ? [] : hold([model[1] - 12, model[0]] + model.dropFirst(), time(own.from), time(own.to)) }, low: 0)
            expect("nothing", freely(it, piece, settings) { _, _, _ in [] }, low: 0, others: 0)
            // A bass note a half step beside it is wrong, and counts once.
            let beside = freely(it, piece, settings) { own, model, time in hold([model[0] - 1] + model.dropFirst(), time(own.from), time(own.to)) }
            if beside.low > 0 || beside.others != full { fail("a wrong bass note", "\(tune.title) \(sharps): \(beside)") }
            // What sounds on from the chord before does not have to be struck again.
            var last: (keys: [Int], own: Under)?
            expect("held on", freely(it, piece, settings) { own, model, time in
                defer { last = (model, own) }
                // Until the end of the last of the chords that are the same.
                if let last, last.own.bass == own.bass, last.own.others == own.others { return [] }
                let same = it.unders.drop { $0.from <= own.from }.prefix { $0.bass == own.bass && $0.others == own.others }.last ?? own
                return hold(model, time(own.from), time(same.to))
            })
        }
        print("a free left hand: \(tried) ways to play \(tunes) tunes")
        // From memory: more of the notes and symbols is hidden each time, each comes up when it was played or its time is over.
        var before = 0, counts: [String] = []
        for place in book.songs.enumerated().filter({ $0.offset % (3 * parts) == 2 * part + 1 }).prefix(4).map(\.element) {
            let tune = book.tunes[place.tune], name = tune.title
            guard let it = LeadExercise(tune, book.music(place), .heart, sharps: 2, tempo: 80), let piece = try? it.sheet.engraved(engraver, flows: true).piece else { fail("no tune from memory", name); continue }
            let line = piece.notes.indices.filter { piece.notes[$0].staff == 0 && piece.notes[$0].key > 0 }, chords = Set(piece.notes.indices.filter { it.isChord(staff: piece.notes[$0].staff, start: piece.notes[$0].start, key: piece.notes[$0].key) })
            var last: (notes: Set<Int>, symbols: Set<Int>) = ([], [])
            for turn in 1...7 {
                var tapping = Passage.Tapping(share: 100)
                let own = piece.secret(Double(turn) / 7, 0, rests: true)
                (tapping.unders, tapping.tensions, tapping.symbols) = (it.unders, it.tensions, it.symbols.map { ($0.tick, $0.name, $0.form) })
                (tapping.secret, tapping.hidden) = (chords.union(own), Piece.secret(Double(turn) / 7, of: it.symbols.map(\.tick)))
                if !last.notes.isSubset(of: own) || !last.symbols.isSubset(of: tapping.hidden) || own.count <= last.notes.count { fail("hidden from memory", "\(name), time \(turn): not more than before") }
                last = (own, tapping.hidden)
                let passage = Passage(piece, settings, tempo: 80, extract: ("check", "", 0), tapping: tapping)
                passage.schedule(start: 100, tick: passage.pace)
                if line.contains(where: { passage.isSeen($0) == own.contains($0) }) || it.symbols.contains(where: { passage.shows(symbol: $0.tick) == tapping.hidden.contains($0.tick) }) { fail("hidden from memory", "\(name), time \(turn): what stands there before the beginning") }
                // Nothing played for the first half: what was due stands there in red, the rest is still hidden.
                let half = Double(piece.ticks / 2) * passage.tick + 100
                let silent = Passage(piece, settings, tempo: 80, extract: ("check", "", 0), tapping: tapping)
                silent.schedule(start: 100, tick: silent.pace)
                perform(silent, [], until: half); silent.advance(to: half); silent.score(at: half)
                for own in it.unders where silent.shows(symbol: own.from) != (!tapping.hidden.contains(own.from) || 100 + Double(own.to) * silent.tick < half - 1) && abs(100 + Double(own.to) * silent.tick - half) > 5 { fail("hidden from memory", "\(name), time \(turn): the symbol at \(own.from) of \(own.to), half at \(piece.ticks / 2)") }
                perform(passage, score(passage)); passage.score(at: passage.end + 1)
                let result = passage.score
                if result.points < Double(result.count) || !passage.extras.isEmpty { fail("from memory", "\(name), time \(turn): \(result), \(passage.extras.count) wrong keys") }
                if !line.allSatisfy(passage.isSeen) || !it.symbols.allSatisfy({ passage.shows(symbol: $0.tick) }) { fail("hidden from memory", "\(name), time \(turn): not all there in the end") }
                before += 1
            }
            if last.notes.isSuperset(of: line) == false || last.symbols.count != it.symbols.count { fail("hidden from memory", "\(name): not all of it the last time") }
            counts.append("\(name): \(line.count) notes and \(it.symbols.count) symbols")
        }
        print("from memory: \(before) times, \(counts)")
    }
    var settings = Settings(), played = 0, widest = 0, ledgers = 0
    settings.judgeRests = false
    for (tune, extract, way, sharps) in some {
        do {
            let own = LeadExercise(tune, extract, way, sharps: sharps, tempo: 80)!, piece = try own.sheet.engraved(engraver, flows: true).piece
            if piece.key != own.key { fail("key", "\(tune.title) \(way) \(sharps): \(piece.key.name)") }
            let chords = piece.notes.filter { own.isChord(staff: $0.staff, start: $0.start, key: $0.key) }.count
            if chords == 0, way != .walking { fail("no chord notes", "\(tune.title) \(way) \(sharps)") }
            let (share, extras) = playedExactly(piece, settings)
            if share < 1 || extras > 0 { fail("not right", "\(tune.title)/\(extract + 1) \(way) \(sharps): \(share), \(extras) wrong keys") }
            let secret = Set(piece.notes.indices.filter { own.isChord(staff: piece.notes[$0].staff, start: piece.notes[$0].start, key: piece.notes[$0].key) })
            // No ledger line stays where only hidden notes stand.
            for line in piece.lines {
                let heads = line.heads, seen = heads.filter { !secret.contains($0.note) }, seenBy = { (stroke: Piece.Stroke) in seen.contains { $0.x + 180 > min(stroke.x1, stroke.x2) && $0.x < max(stroke.x1, stroke.x2) } }
                // Half the bracket of a triplet may stand at the height of a ledger line; its number is next to it.
                let numbers = line.glyphs.filter { (0xE880...0xE889).contains($0.code) }
                for stroke in line.strokes where line.isLedger(stroke) && !numbers.contains(where: { abs($0.y - stroke.y1) < 180 && ($0.x > stroke.x1 - 400 && $0.x < stroke.x2 + 400) }) {
                    widest = max(widest, abs(stroke.x2 - stroke.x1)); ledgers += 1
                    if piece.hidden(under: stroke, in: line, heads, secret) == nil, !seenBy(stroke) {
                        fail("ledger line of a hidden note", "\(tune.title)/\(extract + 1) \(way) \(sharps): \(stroke), staves \(line.staves)")
                    }
                }
            }
            let hidden = playedExactly(piece, settings, secret: secret)
            if hidden.0 < 1 || hidden.1 > 0 { fail("octave lower not right", "\(tune.title)/\(extract + 1) \(way) \(sharps): \(hidden.0), \(hidden.1) wrong keys") }
            played += 1
        } catch { fail("engraving", "\(tune.title)/\(extract + 1) \(way) \(sharps): \(error)") }
    }
    // Whole tunes with chords under them, played as they are written; half of them begin before their first chord.
    var whole = 0, waiting = 0
    let early = book.songs.filter { book.music($0).bars[0].c.first?.tick != 0 }, late = book.songs.filter { book.music($0).bars[0].c.first?.tick == 0 }
    for (number, place) in [early, late].flatMap({ $0.enumerated().filter { $0.offset % parts == part }.prefix(5) }) {
        let way = [LeadWay.position, .block, .guide, .spread, .bass][number / parts % 5], tune = book.tunes[place.tune]
        guard let it = LeadExercise(tune, book.music(place), way, sharps: number % 9 - 4, tempo: 80), let piece = try? it.sheet.engraved(engraver, flows: true).piece else { fail("engraving", "\(tune.title) whole \(way)"); continue }
        let secret = Set(piece.notes.indices.filter { it.isChord(staff: piece.notes[$0].staff, start: piece.notes[$0].start, key: piece.notes[$0].key) })
        for (share, extras) in [playedExactly(piece, settings), playedExactly(piece, settings, secret: secret)] where share < 1 || extras > 0 { fail("not right", "\(tune.title) whole \(way): \(share), \(extras) wrong keys") }
        let first = it.symbols[0].tick
        if piece.notes.contains(where: { $0.key > 0 && $0.start < first }) { fail("a chord before the first symbol", "\(tune.title) whole \(way)") }
        whole += 1
        if first > 0 { waiting += 1 }
    }
    print("\(whole) whole tunes with chords under them played, \(waiting) of them begin before their first chord")
    if waiting == 0, !early.isEmpty { fail("no whole tune that begins before its first chord", "") }
    print("\(played) of \(some.count) engraved and played; \(ledgers) ledger lines, the widest \(widest) of 180 a space")
    swings(engraver, &settings)
    either(engraver, settings)
}
print(bad.isEmpty ? "all checks passed" : "bad: \(bad)")
exit(bad.isEmpty ? 0 : 1)
