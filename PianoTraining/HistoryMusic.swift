import Foundation

/// What an entry of the history is: its name, its notes, the piece that it is from, and how it is practised again.
@MainActor
struct HistoryThing {
    let entry: History.Entry

    init(_ entry: History.Entry) { self.entry = entry }

    private var subject: Subject { entry.subject }
    /// The newest line that has what is looked for: those of earlier versions lack some of it.
    private func line<Value>(_ of: (History.Line) -> Value?) -> Value? {
        for one in entry.tries.reversed() { if let value = of(one.line) { return value } }
        return nil
    }

    // MARK: Where it is from

    enum Origin: Equatable {
        /// Bars of a piece in the library, by the name that the record has for them.
        case extract(Extract)
        /// Some bars of a tune, or all of it.
        case tune(LeadBook.Place)
        /// A piece of the user, and the bars that were played; nothing for all of them.
        case piece(String, Range<Int>?)
        /// A whole piece of Sight reading, or one movement of it: "ms-6439578:whole", "ms-6439578:whole from 64".
        case whole(String)
    }
    /// "ms-6439578:1-3": the piece, the first bar and how many.
    struct Extract: Equatable {
        let id: String, work: String, bar: Int, count: Int
        init?(_ id: String) {
            guard let end = id.lastIndex(of: ":") else { return nil }
            let numbers = id[id.index(after: end)...].prefix { $0 != "/" }.split(separator: "-").compactMap { Int($0) }
            guard numbers.count == 2, numbers[0] >= 0, numbers[1] > 0 else { return nil }
            (self.id, work, bar, count) = (id, String(id[..<end]), numbers[0], numbers[1])
        }
        var bars: String { count == 1 ? "bar \(bar)" : "bars \(bar) to \(bar + count - 1)" }
    }

    /// What its exercise or its question is called inside of the training that asked it.
    private var inner: String? {
        switch subject {
        case .keys, .passages: entry.what
        case .spare, .transposing, .leads, .fingers: entry.what.firstIndex(of: ":").map { String(entry.what[entry.what.index(after: $0)...]) }
        case .performing: line(\.work)
        case .notes, .byEar, .shift, .mistakes: line(\.source) ?? (subject == .mistakes ? entry.what : line(\.chord).flatMap(Self.tune))
        default: nil
        }
    }
    /// Of a question whose item is a tune: all of that tune.
    private static func tune(_ item: String) -> String? {
        guard let kind = Quiz.kind(item), kind.isWhole || [.familiar, .memory, .song, .bassed, .chorded].contains(kind) else { return nil }
        return Quiz.rest(item).prefix { $0 != "/" } + "/song"
    }

    var origin: Origin? {
        guard let inner else { return heard.count == 1 ? Self.place(heard[0].source ?? "").map(Origin.tune) : nil }
        if subject == .passages || subject == .performing { return piece(inner) }
        if subject == .fingers, inner.hasPrefix("own/") { return piece(String(inner.dropFirst(4).prefix { $0 != "/" })) }
        if let place = Self.place(inner) { return .tune(place) }
        if inner.contains(":whole"), !FirstSteps.isOne(inner) { return .whole(inner) }
        return Extract(inner).map(Origin.extract)
    }
    /// The piece of which that is a movement, as the library names it.
    private static func work(_ whole: String) -> String { whole.lastIndex(of: ":").map { String(whole[..<$0]) } ?? whole }
    private func piece(_ id: String) -> Origin? {
        let own = String(id.prefix { $0 != "/" })
        guard let work = Pieces.shared[own] else { return nil }
        let bars = line(\.bars).flatMap { $0.count == 2 && $0[0] < $0[1] ? $0[0]..<$0[1] : nil } ?? work.excerpts.first { $0.id == id }?.bars
        return .piece(own, bars.map { $0.clamped(to: 0..<work.sheet.bars.count) })
    }

    /// The pieces of the library and the tunes by their names: a search through all of them for each entry would take a second a page.
    private nonisolated static let works = Dictionary(Library.shared.works.map { ($0.id, $0) }) { first, _ in first }
    private nonisolated static let tunes = Dictionary(LeadBook.shared.tunes.enumerated().map { ($0.element.id, $0.offset) }) { first, _ in first }
    /// "ewld-744/2", or "ewld-744/song" for all of it.
    static func place(_ id: String) -> LeadBook.Place? {
        guard let slash = id.lastIndex(of: "/"), let tune = tunes[String(id[..<slash])] else { return nil }
        let rest = id[id.index(after: slash)...], own = LeadBook.shared.tunes[tune]
        if rest == "song" { return own.song == nil ? own.extracts.indices.first.map { .init(tune: tune, extract: $0) } : .init(tune: tune, extract: nil) }
        return Int(rest).flatMap { number in own.extracts.indices.first { (own.extracts[$0].number ?? $0 + 1) == number } }.map { .init(tune: tune, extract: $0) }
    }

    /// Before there was a history the record did not say which tune a melody was from: those whose notes go the same way, from the same place of the key. Often it is one; where there are more they all stand there.
    var heard: [Phrase] {
        guard entry.isQuestion, let line = line({ $0.asked.count > 2 ? $0 : nil }), let key = line.tone, [.melody, .phrase].contains(line.chord.flatMap(Quiz.kind)) else { return [] }
        let first = line.asked[0], tonic = Question.tonic(key, from: 60).key
        let all = Self.phrases[Self.steps(line.asked)]?.filter { ($0.notes[0].semitones + tonic - first) % 12 == 0 && $0.isMinor == key.isMinor } ?? []
        var met: Set<String> = []
        return all.filter { met.insert($0.title).inserted }
    }
    private nonisolated static func steps(_ keys: [Int]) -> [Int] { zip(keys, keys.dropFirst()).map { $1 - $0 } }
    /// Made beside the page, before its first row stands there.
    nonisolated static func prepare() { _ = (works.count, tunes.count, phrases.count, Library.hasWholes ? Library.wholes.works.count : 0) }
    private nonisolated static let phrases: [[Int]: [Phrase]] = LeadBook.isThere ? Dictionary(grouping: (1...Phrase.levels).flatMap { level in [false, true].flatMap { minor in Phrase.all(level, minor: minor).filter { $0.isMinor == minor } } }) { steps($0.notes.map(\.semitones)) } : [:]

    // MARK: Its name

    /// Nothing of a question by ear that is still to be answered.
    var title: String { entry.isOpen ? "A question by ear, not answered yet" : name }

    /// What it was, also where the page does not say it yet.
    var name: String {
        if subject == .mistakes, let title = line(\.says) ?? place { return title }
        switch origin {
        case .extract(let own): if let work = Self.works[own.work] { return work.title }
        case .tune(let place): return LeadBook.shared.tunes[place.tune].title
        case .piece(let id, _): if let piece = Pieces.shared[id] { return piece.title }
        case .whole(let id): if let number = Library.wholes.number(of: Self.work(id)) { return Library.wholes.works[number].title }
        case nil: break
        }
        if heard.count > 1 { return heard.prefix(3).map(\.title).joined(separator: " or ") + (heard.count > 3 ? " or another tune" : "") }
        if let title = line(\.title) ?? line(\.piece), !title.isEmpty { return title }
        if subject == .keys, FirstSteps.isOne(entry.what) { return FirstSteps.style }
        if inBook != nil { return "Sight-Reading & Harmony" }
        if subject == .notes, let item = line(\.chord) { return Quiz.name(item) ?? EarRow.name(item) }
        if entry.what.hasPrefix("row "), let count = Int(entry.what.dropFirst(4)) { return count == 1 ? "Single notes" : "\(count) notes in a row" }
        if let item = line(\.chord), let name = subject.name(item) { return name }
        // The record of earlier versions has only the number of a piece.
        if subject == .passages || Extract(inner ?? "") != nil { return "A piece that is no longer in the app" }
        return subject.name(entry.what) ?? subject.title
    }
    /// "2-36": an exercise of the book on reading at sight, its grade and its number.
    private var inBook: (grade: Int, number: Int)? {
        let parts = entry.what.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        guard subject == .keys, parts.count == 2, let grade = parts[0], let number = parts[1] else { return nil }
        return (grade, number)
    }
    private var place: String? { Extract(entry.what).flatMap { own in Self.works[own.work].map { "\($0.composer): \($0.title), \(own.bars)" } } }

    /// Below the name: the bars, who wrote it, what was asked, the key.
    var details: String {
        if entry.isOpen { return subject.title }
        var all: [String] = []
        switch origin {
        case .extract(let own) where subject != .mistakes: all = [Self.works[own.work]?.composer, own.bars].compactMap { $0 }
        case .tune(let place):
            let tune = LeadBook.shared.tunes[place.tune]
            all = [tune.by, place.isWhole ? "" : "part \(tune.extracts[place.extract!].number ?? place.extract! + 1)"]
        case .piece(let id, let bars?): all = [Pieces.shared[id].map { $0.sheet.name(bars) } ?? ""]
        case .whole(let id):
            // Which movement it was stood above it, after the names of the composer and the piece.
            guard let own = Library.wholes.number(of: Self.work(id)).map({ Library.wholes.works[$0] }) else { break }
            let above = "\(own.composer): \(own.title) · "
            all = [own.composer, line(\.title).flatMap { $0.hasPrefix(above) ? String($0.dropFirst(above.count)) : nil } ?? ""]
        default: break
        }
        if let (grade, number) = inBook { all = ["Bach", "grade \(grade), exercise \(number)"] }
        // How it was asked or played, where the name is that of the music.
        if origin != nil || heard.count > 1 {
            switch subject {
            case .leads: all.append(Leads.name(String(entry.what.prefix { $0 != ":" })) ?? "")
            case .transposing: all.append(Transposing.kind(entry.what)?.name ?? "")
            case .spare: all.append(SpareStep(rawValue: String(entry.what.prefix { $0 != ":" }))?.name ?? "")
            case .fingers: all.append(Fingering.Stage(rawValue: String(entry.what.prefix { $0 != ":" }))?.name ?? "")
            case .byEar, .shift, .mistakes: all.append(line(\.chord).flatMap(subject.name) ?? "")
            default: break
            }
        }
        if let key = entry.key { all.append(key.name) }
        return all.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Everything that the search goes through; of what is still to be answered only that.
    var words: String { entry.isOpen ? title : [title, details, subject.title].joined(separator: " ") }

    // MARK: How it went

    /// "62% → 94%, 3 times", "2 of 3 right", "Skipped".
    var result: String {
        let graded = entry.graded, left = entry.tries.compactMap { if case .left(let how) = $0.end { how } else { nil } }
        if entry.isQuestion {
            guard !graded.isEmpty else { return left.last.map(Self.left) ?? "Practice round only" }
            let right = graded.count { $0.share! == 1 }
            return graded.count == 1 ? right == 1 ? "Right" : "Wrong" : "\(right) of \(graded.count) right"
        }
        if let first = entry.first, let best = entry.best {
            // The last one counts as where it stands: the best of them, where it got better.
            let shown = graded.count > 1 && best > first ? "\(AtSight.percent(first))% → \(AtSight.percent(best))%" : "\(AtSight.percent(graded.count > 1 ? graded.last!.share! : first))%"
            return shown + (graded.count > 1 ? ", \(graded.count) times" : "")
        }
        return left.last.map(Self.left) ?? "Practice round only"
    }
    static func left(_ how: String) -> String { how.isEmpty ? "Left" : how == "too easy" ? "Left as too easy" : how == "too hard" ? "Left as too hard" : how.prefix(1).uppercased() + how.dropFirst() }

    // MARK: Its notes

    /// The notes of it, and whether the lengths are only guessed.
    struct Notes { var sheet: Sheet, isGuessed = false }

    func notes() -> Notes? {
        if entry.isOpen { return nil }
        let own: Sheet?
        do { own = try sheet() } catch {
            log.error("history: no notes of \(entry.what, privacy: .public): \(error, privacy: .public)")
            own = nil
        }
        guard var found = own.map({ Notes(sheet: $0) }) ?? recorded else { return nil }
        // An exercise comes in several rhythms, rounds and positions: where what was played is not on its page, the page is what was played.
        if own != nil, entry.graded.contains(where: { !$0.line.notes.isEmpty }), plays(on: found.sheet).isEmpty, let recorded, !plays(on: recorded.sheet).isEmpty { found = recorded }
        if found.sheet.title.isEmpty || origin != nil { found.sheet.title = name + (bars.map { ", \($0)" } ?? "") }
        return found
    }
    private var bars: String? { if case .extract(let own) = origin { own.bars } else { nil } }

    private func sheet() throws -> Sheet? {
        let tempo = line(\.tempo) ?? 80, sharps = entry.key?.sharps
        switch subject {
        case .technique: return entry.key.flatMap { key in Drill(entry.what)?.sheet(in: key) }
        case .harmony:
            guard let key = entry.key, let (progression, voicing) = Harmony.split(entry.what) else { return nil }
            return HarmonyExercise.lying(progression, voicing, Harmony.style(entry.what), in: key, tempo: tempo, rounds: 1, pattern: .held, own: nil, start: 0, isFree: false, on: .whole)?.sheet
        default: break
        }
        switch origin {
        case .piece(let id, let bars):
            guard let work = Pieces.shared[id] else { return nil }
            return bars.map { work.sheet.excerpt($0) } ?? work.sheet
        case .tune(let place):
            let tune = LeadBook.shared.tunes[place.tune], music = LeadBook.shared.music(place)
            if subject == .leads { return LeadExercise(tune, music, Self.way(entry.what), sharps: sharps ?? music.sharps, tempo: tempo, style: Leads.style(entry.what))?.sheet }
            // Heard in the key of the question, which may be far from its own; a question in several keys is shown as it is written.
            return Self.twoStaves(try tune.line(music, tempo: tempo).transposed(to: sharps ?? music.sharps))
        case .extract(let own):
            guard let index = Library.shared.index(of: own.id) else { return nil }
            if let key = entry.key { return try Library.shared.sheet(index, in: key) }
            var sheet = try Sheet(Library.shared.music(index).folded.root)
            sheet.isMinor = Library.shared.extracts[index].isMinor
            return sheet
        case .whole(let id):
            let library = Library.wholes
            guard let index = library.index(of: id), let key = entry.key else { return nil }
            // The record does not say whether the repeats were written out: they were where more of what was played is found.
            let once = try library.page(index, in: key, asPrinted: false).sheet, printed = try library.page(index, in: key, asPrinted: true).sheet
            func found(_ sheet: Sheet) -> Int { plays(on: sheet).values.reduce(0) { $0 + $1.count } }
            return printed.bars.count > once.bars.count && found(printed) > found(once) ? printed : once
        case nil:
            guard let inner, FirstSteps.isOne(inner), let key = entry.key else { return nil }
            // The stage and the seed say which one it was.
            let parts = inner.split(separator: ":").compactMap { Int($0) }
            return parts.count == 2 ? FirstSteps(level: (Double(parts[0]) + 0.5) / Double(FirstSteps.Stage.allCases.count), key: key, seed: parts[1], isWhole: inner.hasSuffix(":whole")).sheet : nil
        }
    }
    private static func way(_ what: String) -> LeadWay { LeadWay(rawValue: Leads.group(what)) ?? .block }
    fileprivate static func twoStaves(_ sheet: Sheet) -> Sheet {
        var own = sheet
        for bar in own.bars.indices where !own.bars[bar].voices.contains(where: { $0.staff == 1 }) { own.bars[bar].voices.append(Sheet.Voice(staff: 1)) }
        return own
    }

    /// Written again from the record: what was made up, or has gone from the files. Of Improvisation and Playing with others the record has what the user played, and no page.
    private var recorded: Notes? {
        guard ![.solo, .others, .performing].contains(subject), let line = entry.tries.map(\.line).filter({ !$0.notes.isEmpty }).max(by: { ($0.ends != nil ? 1 : 0, $0.notes.count) < ($1.ends != nil ? 1 : 0, $1.notes.count) }) else { return nil }
        return Self.written(line)
    }
    static func written(_ line: History.Line) -> Notes? {
        let key = line.tone ?? MusicKey(rawValue: 7), metre = line.metre.flatMap { $0.count == 3 && $0[0] > 0 && $0[1] > 0 ? $0 : nil } ?? [4, 4, 0], time = Sheet.Time(beats: metre[0], unit: metre[1])
        let ends = line.ends?.count == line.notes.count ? line.ends : nil
        let notes = line.notes.enumerated().filter { $1.count > 2 && $1[0] >= 0 && (1..<128).contains($1[1]) && (0...1).contains($1[2]) }.map { (tick: $1[0], key: $1[1], staff: $1[2], end: ends?[$0]) }
        guard !notes.isEmpty else { return nil }
        let staves = (0...1).map { staff -> [(pitches: [Sheet.Pitch], start: Int, end: Int)] in
            let moments = Dictionary(grouping: notes.filter { $0.staff == staff }, by: \.tick).sorted { $0.key < $1.key }
            return moments.enumerated().map { place, moment in
                let next = place + 1 < moments.count ? moments[place + 1].key : nil, bar = metre[2] + ((moment.key - metre[2]) / time.ticks + 1) * time.ticks
                // Without its end a note goes on to the next one, and the last one of a hand to the bar line.
                let end = moment.value.compactMap(\.end).max() ?? next ?? max(moment.key + 120, bar)
                return (Set(moment.value.map(\.key)).sorted().map { Sheet.Pitch(key: $0, sharps: key.sharps) }, moment.key, max(moment.key + 30, min(end, next ?? end)))
            }
        }
        return Notes(sheet: twoStaves(Sheet(staves, time: time, upbeat: metre[2], key: key, tempo: line.tempo ?? 80)), isGuessed: ends == nil)
    }

    /// How each bar went, each time that it was played: what the page shows in colours, and what goes with it into Learn a piece.
    func plays(on sheet: Sheet) -> [Int: [Work.Play]] {
        let begins = sheet.begins
        /// Of each key where its notes begin, rising: a whole piece has thousands.
        var ticks = [[Int]](repeating: [], count: 128)
        for note in sheet.sounding(tempo: 60, order: Array(sheet.bars.indices), .plain) where ticks.indices.contains(note.key) { ticks[note.key].append(Int((note.on * 480).rounded())) }
        for key in ticks.indices { ticks[key].sort() }
        func isThere(_ key: Int, _ tick: Int) -> Bool {
            guard ticks.indices.contains(key) else { return false }
            let own = ticks[key]
            var low = 0, high = own.count
            while low < high {
                let middle = (low + high) / 2
                if own[middle] < tick - 40 { low = middle + 1 } else { high = middle }
            }
            return low < own.count && own[low] <= tick + 40
        }
        var out: [Int: [Work.Play]] = [:]
        for one in entry.graded {
            let notes = one.line.notes.filter { $0.count > 3 && $0[3] >= 0 }
            guard !notes.isEmpty else { continue }
            /// Some bars that came once more begin at 0, too: where in the whole they stand their notes tell.
            func fits(_ from: Int) -> Int { notes.count { isThere($0[1], $0[0] + from) } }
            guard let from = begins.dropLast().first(where: { 10 * fits($0) >= 8 * notes.count }) else { continue }
            let day = one.at.day(since: 2026)
            for (bar, own) in Dictionary(grouping: notes, by: { note in begins.lastIndex { $0 <= note[0] + from } ?? 0 }) where bar < sheet.bars.count {
                let isWrong = own.contains { $0[3] == 0 } || one.line.wrong.contains { $0.count > 1 && $0[0] + from >= begins[bar] && $0[0] + from < begins[bar + 1] }
                out[bar, default: []].append(Work.Play(share: Double(own.map { $0[3] }.reduce(0, +)) / Double(2 * own.count), day: day, isWrong: isWrong))
            }
        }
        return out
    }

    // MARK: Once more

    /// What has notes opens as a piece: with its tempo, its hands, its bars, as often as one likes. In Learn a piece it stands under “From the history”, and among the pieces once a passage of it is practised in every key.
    func work() -> Work? {
        if case .piece(let id, _) = origin { return Pieces.shared[id] }
        guard let notes = notes(), notes.sheet.bars.contains(where: { $0.voices.contains { $0.events.contains { !$0.pitches.isEmpty } } }) else { return nil }
        let id = Self.id("\(subject.rawValue) \(entry.what) \(entry.key?.rawValue ?? -1)")
        if let there = Pieces.shared[id] { return there }
        return Work(id: id, sheet: notes.sheet, source: .file, plays: plays(on: notes.sheet), isPast: true)
    }
    /// The same thing has the same number each time, and no piece has one like it: those of pieces are made of 8 signs.
    static func id(_ text: String) -> String { "past" + String(text.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }, radix: 16) }

    /// All of the piece that it is from, where the app has it.
    var whole: (title: String, open: @MainActor () throws -> Work)? {
        if entry.isOpen { return nil }
        switch origin {
        case .extract(let own): return WholeScore.of(own.work)
        case .tune(let place): return WholeScore.of(place.tune)
        // One movement of several; a piece that has only one is open as a whole already.
        case .whole(let id):
            let library = Library.wholes
            guard let number = library.number(of: Self.work(id)), library.extracts.lazy.filter({ $0.work == number }).prefix(2).count > 1 || id.contains(":whole from ") else { return nil }
            return WholeScore.of(Self.work(id))
        default: return nil
        }
    }

    /// The same with its name on the button; each of the first tunes that a melody of an earlier version may be from.
    var wholes: [(word: String, open: @MainActor () throws -> Work)] {
        if let whole { return [(heard.isEmpty && !isTune ? "The whole piece" : "The whole tune", whole.open)] }
        guard !entry.isOpen, origin == nil else { return [] }
        return heard.prefix(3).compactMap { one in Self.place(one.source ?? "").flatMap { WholeScore.of($0.tune) } }.map { ("All of “\($0.title)”", $0.open) }
    }
    private var isTune: Bool { if case .tune = origin { true } else { false } }

    /// Of Playing with others: the piece, or the tune with the band, where the app still has it. "goesOn:1 w:diabelli_149_03/upper:16" says the step, the piece and the bar.
    private var partnered: (piece: String?, tune: String?)? {
        guard subject == .others, let at = entry.what.range(of: " w:"), let end = entry.what.lastIndex(of: ":"), at.upperBound < end else { return nil }
        let id = String(entry.what[at.upperBound..<end])
        if entry.what.hasPrefix("\(OthersStep.band.rawValue):") { return Self.tunes[id] == nil ? nil : (nil, id) }
        return Duets.shared.pieces.contains { $0.id == id } ? (id, nil) : nil
    }
    /// All of it, with the one who plays the other part.
    func wholeWithOthers(_ settings: Settings) -> PieceDesk.Exercise? {
        guard !entry.isOpen, partnered != nil, var own = exercise(settings)?.settings else { return nil }
        own.others.bars = Others.whole
        return .init(settings: own, subject: .others)
    }

    /// The training that asked it, with nothing but this in it. The settings of the user stay as they are.
    func exercise(_ settings: Settings) -> PieceDesk.Exercise? {
        var own = settings, keys = entry.key.map { [$0] as Set }
        switch subject {
        case .notes, .byEar, .shift, .theory:
            guard let item = line(\.chord) else {
                // Single notes and rows: those that were asked.
                let all = Set(entry.tries.flatMap(\.line.asked))
                guard let low = all.min(), let high = all.max(), let count = Int(entry.what.dropFirst(4)) else { return nil }
                (own.autoNotes, own.low, own.high, own.keys, own.count, own.rowKinds) = (false, low, high, Set(all.map { $0 % 12 }), count, ["x"])
                return .init(settings: own, subject: .notes)
            }
            guard let kind = Quiz.kind(item) else {
                let parts = item.split(separator: ":").map(String.init)
                guard subject == .notes, parts.count > 1, let count = Int(parts.last!) else { return nil }
                (own.autoNotes, own.rowKinds) = (false, [parts[0]])
                if parts[0] == "r" { own.rowBars = count } else { own.count = count }
                return .init(settings: own, subject: .notes)
            }
            own[autoQuiz: subject] = false
            own[quiz: subject].kinds.insert(kind)
            own[quiz: subject].met.insert(kind)
            own[quiz: subject].kinds = [kind]
            own[quiz: subject].chosen = [item]
            if let keys { own[quiz: subject].keys = keys }
        case .rapid:
            let items = line(\.chord).map { [$0] } ?? Set(entry.tries.flatMap(\.line.asked)).sorted().map(String.init)
            return items.isEmpty ? nil : .init(settings: own, subject: .rapid, items: items)
        case .chords:
            guard let chord = line(\.chord).flatMap({ Chord(id: $0) }) else { return nil }
            (own.autoChords, own.byFrequency, own.roots, own.chords) = (false, false, [chord.root], [chord.type])
        case .mistakes:
            guard let item = line(\.chord), let (step, kinds) = Finding.split(item), !kinds.isEmpty else { return nil }
            (own.autoFinding, own.finding.chosen, own.finding.kinds) = (false, [step.rawValue], Set(kinds.map(\.rawValue)))
        case .technique:
            guard let drill = Drill(entry.what) else { return nil }
            own.autoTechnique = false
            (own.technique.materials, own.technique.forms, own.technique.inPieces) = ([drill.material], [drill.form], false)
            if drill.form == .pattern { own.technique.patterns = [String(entry.what.split(separator: ":")[1])] }
            if drill.form == .reach { (own.technique.leaps, own.technique.reaches) = ([drill.leap.kind], [drill.leap.reach]) }
            if let keys { own.technique.keys = keys }
        case .rhythm:
            guard let (skill, ratio, way) = Rhythm.split(entry.what) else { return nil }
            own.autoRhythm = false
            if let ratio { (own.rhythm.kind, own.rhythm.ratio, own.rhythm.switches, own.rhythm.pair) = (.against, ratio, false, .both) } else if let skill {
                (own.rhythm.kind, own.rhythm.skills, own.rhythm.metres) = (.read, [skill.id], [])
                own.rhythm.hands = [2: .beatLeft, 3: .both][way] ?? own.rhythm.hands
            }
            own.rhythm.on = way == Rhythm.piece ? .pieces : way == Rhythm.notes || ratio != nil && way == 1 ? .five : .tap
        case .harmony:
            guard let (progression, voicing) = Harmony.split(entry.what) else { return nil }
            let style = Harmony.style(entry.what)
            own.autoHarmony = false
            (own.harmony.progressions, own.harmony.voicings, own.harmony.rhythms, own.harmony.chosenOwn) = ([progression.id], style == nil ? [voicing] : [], style.map { [$0.id] } ?? [], nil)
            if let keys { own.harmony.keys = keys }
        case .leads:
            guard case .tune(let place) = origin else { return nil }
            let style = Leads.style(entry.what)
            own.autoLeads = false
            (own.leads.ways, own.leads.rhythms, own.leads.tunes, own.leads.styles, own.leads.byLevel) = (style == nil ? [Self.way(entry.what)] : [], style.map { [$0.id] } ?? [], [LeadBook.shared.tunes[place.tune].id], [], false)
            if let key = entry.key { own.leads.keys = [key.sharps] }
        case .solo:
            guard let (progression, way) = Solo.split(entry.what) else {
                guard let (song, way) = Songs.split(entry.what) else { return nil }
                own.autoSolo = false
                (own.solo.songs, own.solo.ways) = ([song.id], [way])
                break
            }
            own.autoSolo = false
            (own.solo.progressions, own.solo.ways) = ([progression.id], [way])
            if let keys { own.solo.keys = keys }
        case .others:
            guard let (step, stage) = OthersStep.split(String(entry.what.prefix { $0 != " " })) else { return nil }
            own.autoOthers = false
            (own.others.step, own.others.stage) = (step, stage)
            if let (piece, tune) = partnered { (own.others.pieces, own.others.tunes) = (Set([piece].compactMap { $0 }), Set([tune].compactMap { $0 })) }
        // What is read stands there as music: it opens as a piece.
        default: return nil
        }
        return .init(settings: own, subject: subject)
    }

    // MARK: Read up on it

    /// What it is, in the words of its training.
    func guide(_ settings: Settings) -> Guide? {
        if entry.isOpen { return nil }
        let item: String? = switch subject {
        case .notes, .byEar, .shift, .theory, .chords, .mistakes: line(\.chord)
        case .leads: "\(Leads.group(entry.what)):\(entry.key?.sharps ?? 0)"
        case .transposing, .spare, .fingers: String(entry.what.prefix { $0 != ":" })
        case .others: String(entry.what.prefix { $0 != " " })
        case .keys: entry.key.map { "1:\($0.rawValue)" }
        case .technique: entry.what.split(separator: ":").prefix(2).joined(separator: ":")
        case .performing: line(\.step)
        default: line(\.chord) ?? entry.what
        }
        return Guide.of(subject, item ?? "", settings, .init(isOpen: true, asked: entry.key, drill: subject == .technique ? Drill(entry.what) : nil))
    }
    /// Where to read on: the sources of what it is, then those of what its training explains; each once.
    func sources(_ settings: Settings) -> [(title: String, page: URL?)] {
        if entry.isOpen { return [] }
        var places: [String] = []
        if let item = line(\.chord), let kind = Quiz.kind(item) {
            places = [kind == .chord ? "chord \(Quiz.rest(item).prefix { $0 != ":" })" : kind == .scale ? "material \(Quiz.rest(item))" : "", "answers \(kind.rawValue)", "question \(kind.rawValue)"]
        } else {
            let parts = entry.what.split(separator: ":").map(String.init)
            switch subject {
            case .chords: if let chord = line(\.chord).flatMap({ Chord(id: $0) }) { places = ["chord \(chord.type.rawValue)"] }
            case .technique: if let drill = Drill(entry.what) { places = ["material \(drill.material)", drill.form == .pattern ? "pattern \(parts[1])" : "", "form \(drill.form.rawValue)"] }
            case .rhythm: places = ["rhythm \(parts[0])"]
            case .harmony: if let (progression, voicing) = Harmony.split(entry.what) { places = ["progression \(progression.id)", "voicing \(voicing.rawValue)"] }
            case .leads: places = ["lead \(Leads.group(entry.what))"]
            case .solo: places = ["progression \(parts[0])"] + (parts.count > 1 ? ["solo \(parts[1])"] : [])
            default: break
            }
        }
        places += guide(settings)?.rows.map { "guide \(subject.rawValue), \($0.head)" } ?? []
        var met: Set<String> = []
        return places.flatMap(Sources.of).filter { met.insert($0).inserted }.map { (Sources.title($0), Sources.named[$0].flatMap { $0.hasPrefix("http") ? URL(string: $0) : nil }) }
    }
    /// What was asked, by itself: the interval in half steps, the notes of a chord.
    var explained: String? { entry.isOpen ? nil : line(\.chord).flatMap { Quiz.explained($0, besides: nil) } }
}

/// Whole scores of the pieces that extracts are from.
@MainActor
enum WholeScore {
    /// By the name of the piece in the library: a ready score of it, else the one among the whole pieces of Sight reading.
    static func of(_ work: String) -> (title: String, open: @MainActor () throws -> Work)? {
        let whole = Library.wholes.number(of: work).map { Library.wholes.works[$0] }
        for shelf in Pieces.shared.shelves + [Pieces.shared.scores].compactMap({ $0 }) {
            let own = shelf.id.lowercased() + "-"
            if let entry = shelf.entries.first(where: { $0.id == work || own + $0.id == work || whole?.shelf == shelf.id && whole?.entry == $0.id }) { return (entry.title, { try Pieces.shared.open(entry, of: shelf) }) }
        }
        guard let whole else { return nil }
        return (whole.title, {
            let id = HistoryThing.id("whole \(work)")
            if let there = Pieces.shared[id] { return there }
            guard let sheet = Library.whole(of: work) else { throw Music.Unfit("no score of \(work)") }
            let piece = Work(id: id, sheet: sheet, source: .file, isPast: true)
            Pieces.shared.save(piece)
            return piece
        })
    }

    /// A whole tune in its own key, with its chords in the left hand.
    static func of(_ tune: Int) -> (title: String, open: @MainActor () throws -> Work)? {
        let own = LeadBook.shared.tunes[tune]
        guard let song = own.song else { return nil }
        return (own.title, {
            let id = HistoryThing.id("tune \(own.id)")
            if let there = Pieces.shared[id] { return there }
            // Without chords it is the tune alone.
            let all = song.extract(0..<song.count, level: own.level), sheet = try LeadExercise(own, all, .left, sharps: song.sharps, tempo: 90, waits: true)?.sheet ?? HistoryThing.twoStaves(own.line(all, tempo: 90))
            let work = Work(id: id, sheet: sheet, source: .file, isPast: true)
            Pieces.shared.save(work)
            return work
        })
    }
}
