import Foundation

// The signs of a sheet besides its notes: what they are in MusicXML, both ways. Their names and meanings stand in Signs.swift.

extension Sheet.Bar {
    /// In the order of time; a hairpin ends before the next one begins.
    /// One sign between the staves that was read once for each of them stands there once.
    mutating func joinSigns() { signs = signs?.filter { own in own.staff == 0 || own.isHairpin || !signs!.contains { $0.staff == 0 && $0.name == own.name && $0.tick == own.tick && $0.text == own.text } } }

    mutating func sortSigns() {
        signs = signs?.enumerated().sorted { ($0.element.tick, $0.element.name == "stop" ? 0 : 1, $0.offset) < ($1.element.tick, $1.element.name == "stop" ? 0 : 1, $1.offset) }.map(\.element)
        if signs?.isEmpty == true { signs = nil }
        octaves?.sort { ($0.staff, $0.from) < ($1.staff, $1.from) }
        // Two that meet are one.
        octaves = octaves?.reduce(into: [Sheet.Octaves]()) { all, line in if let last = all.last, last.staff == line.staff, last.up == line.up, last.to == line.from { all[all.count - 1].to = line.to } else { all.append(line) } }
        if octaves?.isEmpty == true { octaves = nil }
        clefs.sort { ($0.tick, $0.staff) < ($1.tick, $1.staff) }
    }
}

extension Sheet {
    /// Hairpins that are open at the same time get numbers of their own, and each keeps the end that stands in its hand: many files count those of both hands as number 1.
    mutating func numberHairpins() {
        var open: [(written: Int, staff: Int, number: Int)] = []
        for bar in bars.indices {
            for place in (bars[bar].signs ?? []).indices where bars[bar].signs![place].isHairpin {
                let sign = bars[bar].signs![place], same = open.firstIndex { $0.written == sign.number && $0.staff == sign.staff }
                if sign.name == "stop" {
                    if let own = same ?? open.firstIndex(where: { $0.written == sign.number }) { bars[bar].signs![place].number = open.remove(at: own).number }
                } else {
                    if let same { open.remove(at: same) }
                    let number = ([sign.number] + Array(1...open.count + 1)).first { number in !open.contains { $0.number == number } }!
                    open.append((sign.number, sign.staff, number))
                    bars[bar].signs![place].number = number
                }
            }
        }
    }

    /// Without the signs that earlier versions of the app did not keep.
    var notesAlone: Sheet {
        var out = self
        for bar in out.bars.indices {
            out.bars[bar].signs = out.bars[bar].signs?.filter { $0.isHairpin || $0.isPedal || $0.name.range(of: "^(p+|f+|mp|mf|(mf|f{1,3})p)$", options: .regularExpression) != nil }.map { var own = $0; (own.isAbove, own.line) = (nil, nil); return own }
            (out.bars[bar].octaves, out.bars[bar].opens, out.bars[bar].closes, out.bars[bar].ending, out.bars[bar].edge) = (nil, nil, nil, nil, nil)
            out.bars[bar].sortSigns()
            for voice in out.bars[bar].voices.indices {
                for event in out.bars[bar].voices[voice].events.indices {
                    let own = out.bars[bar].voices[voice].events[event]
                    out.bars[bar].voices[voice].events[event].marks = own.marks.filter { ["staccato", "staccatissimo", "accent", "strong-accent", "tenuto", "trill-mark", "mordent", "inverted-mordent", "turn", "inverted-turn", "arpeggiate", "fermata"].contains($0) || $0.contains(" ") }
                    for pitch in own.pitches.indices { out.bars[bar].voices[voice].events[event].pitches[pitch].finger = nil; out.bars[bar].voices[voice].events[event].pitches[pitch].isFingerBelow = nil }
                }
            }
        }
        return out
    }
}

extension Sheet {
    /// The times through that an ending is for: "1., 2." the first and the second, "1.-3." the first three.
    static func passes(_ ending: String) -> [Int] {
        ending.replacingOccurrences(of: "–", with: "-").split { $0 == "," || $0 == ";" || $0 == "+" || $0 == "/" }.flatMap { part -> [Int] in
            let numbers = part.split { !$0.isNumber }.compactMap { Int($0) }.filter { (1...20).contains($0) }
            return part.contains("-") && numbers.count == 2 && numbers[0] < numbers[1] ? Array(numbers[0]...numbers[1]) : numbers
        }
    }

    /// What stands at an ending: its words where they name other times than one, "1., 2." or "1.-3.", else the number.
    static func ending(_ number: String, _ text: String) -> String {
        let words = text.trimmingCharacters(in: .whitespaces), times = passes(words)
        return times.count > 1 && times == passes(number) ? words : passes(number).count > 1 ? passes(number).map { "\($0)." }.joined(separator: ", ") : passes(number).first.map(String.init) ?? "1"
    }
}

extension Sheet {
    /// The movements of the work. Each begins where the page names a part of it, or where the bars are numbered anew. The trio of a dance, a variation or a coda belongs to what stands
    /// before it, and so does everything from which the page leads back over a heading.
    var movements: [Range<Int>] {
        guard !bars.isEmpty else { return [] }
        var starts = [0] + bars.indices.dropFirst().filter(beginsPart)
        if starts.count > 1 {
            for bar in bars.indices { for sign in bars[bar].signs ?? [] where sign.name == "jump" {
                let own = starts.lastIndex { $0 <= bar }!
                if own > 0, let goal = goal(of: sign.text ?? "", in: starts[own]..<(own + 1 < starts.count ? starts[own + 1] : bars.count), starts[...own]) { starts.removeAll { goal < $0 && $0 <= bar } }
            } }
        }
        return zip(starts, starts.dropFirst() + [bars.count]).map { $0..<$1 }
    }

    private func beginsPart(_ bar: Int) -> Bool {
        // Each variation may be numbered by itself.
        if bars[bar].isFirst == true, !Sign.words(title).contains(where: Sign.isVariation) { return true }
        let words = (bars[bar].signs ?? []).filter { $0.tick == 0 && ["movement", "words", "tempo"].contains($0.name) }
        return words.contains { $0.name == "movement" && !Sign.isSection($0.text ?? "") } || (bars[bar - 1].edge == "light-heavy" || bars[bar - 1].closes != nil) && words.contains { Sign.isNumbered($0.text ?? "") }
    }

    /// The beginning of an earlier part to which a jump in this one leads; nothing where it stays in its own.
    private func goal(of jump: String, in own: Range<Int>, _ starts: ArraySlice<Int>) -> Int? {
        let text = jump.lowercased().replacingOccurrences(of: " ", with: ""), before = zip(starts, starts.dropFirst()).map { $0..<$1 }
        func has(_ range: Range<Int>, _ test: (Sign) -> Bool) -> Bool { bars[range].contains { $0.signs?.contains(where: test) == true } }
        if text.contains("d.s") || text.contains("dalsegno") { return has(own) { $0.name == "segno" } ? nil : before.last { has($0) { $0.name == "segno" } }?.lowerBound }
        guard text.contains("d.c") || text.contains("dacapo") else { return nil }
        let name = Sign.named(in: jump)
        if !name.isEmpty { return names(name, in: own, besides: jump) ? nil : before.last { names(name, in: $0, besides: jump) }?.lowerBound }
        func ends(_ range: Range<Int>) -> Bool { has(range) { $0.name == "jump" && Sign.isFine($0.text ?? "") } }
        return !text.contains("fin") || ends(own) ? nil : before.last(where: ends)?.lowerBound
    }

    /// Whether these words are the name of something in these bars. "Menuett" names a "Menuetto", but "Menuet I" no "Menuet II".
    func names(_ name: [String], in range: Range<Int>, besides jump: String) -> Bool {
        func isSame(_ a: String, _ b: String) -> Bool { a == b || a.count > 4 && b.count > 4 && a.prefix(5) == b.prefix(5) }
        return ((range.lowerBound == 0 ? [title] : []) + bars[range].flatMap { ($0.signs ?? []).compactMap(\.text).filter { $0 != jump } }).contains { text in
            let all = Sign.words(text)
            return all.count >= name.count && (0...all.count - name.count).contains { from in zip(all[from...], name).allSatisfy(isSame) }
        }
    }

    /// The name of a movement: as the page has it, else its tempo, else its number. Nothing where the work has only one.
    func name(ofMovement movement: Range<Int>) -> String? {
        let all = movements
        guard all.count > 1, let number = all.firstIndex(of: movement) else { return nil }
        let signs = (bars[movement.lowerBound].signs ?? []).filter { $0.tick == 0 }
        let text = (signs.first { $0.name == "movement" } ?? signs.first { Sign.isNumbered($0.text ?? "") } ?? signs.first { $0.name == "tempo" })?.text?.trimmingCharacters(in: CharacterSet(charactersIn: " .,:;")) ?? ""
        return text.isEmpty ? "movement \(number + 1)" : text == text.uppercased() ? text.capitalized.replacing(#/\b[IVX][ivx]+\b/#) { $0.output.uppercased() } : text
    }
}

extension Sheet.Sign {
    static func words(_ text: String) -> [String] { text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }
    /// What stands before the "D.C." or "D.S." of a jump: "Menuetto D.C." names the piece to which it leads.
    static func named(in jump: String) -> [String] {
        jump.range(of: #"(?i)\bd\. ?[cs]\b|\bd\.[cs]\.|\bda ?capo|\bdal ?segno"#, options: .regularExpression).map { words(String(jump[..<$0.lowerBound])) } ?? []
    }
    /// A heading within a movement: the trio of a dance, a variation, the coda, the minor part.
    static func isSection(_ text: String) -> Bool {
        let own = words(text)
        return own.isEmpty || isTrio(text) || own.contains { word in ["tema", "thema", "theme", "coda", "minore", "maggiore", "minor", "major", "alternativo", "fine", "refrain", "ritornello", "couplet", "episode"].contains(word) || isVariation(word) }
    }
    static func isVariation(_ word: String) -> Bool { word == "var" || word.hasPrefix("variat") || word.hasPrefix("variaz") }
    /// "2. Romanze", "III. Rondo", "No. 4 Gavotte": the number and name of a part; not "1. Tempo", which goes back to the first one.
    static func isNumbered(_ text: String) -> Bool {
        text.range(of: #"^ *((?i:no|nr)\.? *)?([0-9]{1,2}|[IVX]{1,5})[.):] *\p{Lu}\p{L}{2}"#, options: .regularExpression) != nil && !isSection(text) && words(text).dropFirst() != ["tempo"]
    }

    /// The dynamics that MusicXML has a name for; any others are letters.
    private static let named: Set = ["p", "pp", "ppp", "pppp", "ppppp", "pppppp", "mp", "mf", "f", "ff", "fff", "ffff", "fffff", "ffffff", "fp", "pf", "sf", "sfz", "fz", "rfz", "rf", "sfp", "sffz", "sfpp", "sfzp"]
    /// Letters of loudness in any number and order, such as "mfp" or "sff"; one that rests on no such letters is a word.
    static func isLoudness(_ text: String) -> Bool { !text.isEmpty && text.count <= 8 && text.allSatisfy { "pmfszr".contains($0) } && text.contains { "pf".contains($0) } }
    private static let tempi = ["allegr", "andant", "adagi", "larg", "lent", "moderato", "vivac", "vivo", "presto", "prestissimo", "grave", "tempo", "rit", "rall", "accel", "string", "più mosso", "meno mosso", "sostenuto", "slow", "fast", "swing", "lively"]
    private static let above: Set = ["tempo", "metronome", "rehearsal", "segno", "coda", "jump", "harmony", "movement"]

    var isLoudness: Bool { isHairpin || Self.isLoudness(name) }
    /// Whether it stands above its staff, unless the page says otherwise.
    var stands: Bool { isAbove ?? Self.above.contains(name) }

    /// "Fine", as pages print it: "Fine.", "FINE", "Fin", "Fine o da capo"; not "al Fine", which goes there.
    static func isFine(_ text: String) -> Bool { ["fine", "fin"].contains(text.lowercased().split { !$0.isLetter }.first.map(String.init) ?? "") }
    /// The heading of the middle part of a menuet or a scherzo: "Trio", "Menuetto II".
    static func isTrio(_ text: String) -> Bool {
        let own = text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return own.first == "trio" && own.count < 4 || own.count == 2 && ["ii", "2", "secondo"].contains(own[1])
    }
    /// "D.C. al Fine", "To Coda", "Fine": words that say where to go on.
    static func isJump(_ text: String) -> Bool {
        isFine(text) || text.range(of: #"(?i)\bd *\. *[cs]\b|\bda *capo|\bdal *segno|\b(to|al) *coda"#, options: .regularExpression) != nil
    }
    static func isTempo(_ text: String) -> Bool { let own = text.lowercased(); return tempi.contains { own.hasPrefix($0) } }

    /// Words at which the tempo changes or is free, wherever they stand in the text: "a tempo", "poco rit.", "un poco più mosso", "morendo".
    private static let bends = ["allegr", "andant", "adag", "larg", "lent", "vivac", "prest", "tempo", "mosso", "movimento", "accel", "affrett", "stringend", "stretto", "animando", "rall", "ritar", "riten", "allarg", "slent", "smorz",
                                "moren", "calando", "rubato", "piacere", "cédez", "cedez", "serrez", "pressez", "retenu", "ralent", "mouv", "zögern", "zurückh", "eilend", "drängend", "langsam", "schnell"]
    static func changesTempo(_ text: String) -> Bool {
        isTempo(text) && !text.lowercased().hasPrefix("ritm") || text.lowercased().split { !$0.isLetter }.contains { word in ["rit", "string", "vivo"].contains(String(word)) || bends.contains { word.hasPrefix($0) } }
    }

    /// The signs of a direction of MusicXML, those that are words in one piece.
    static func read(_ e: Node, staff: Int, tick: Int) -> [Sheet.Sign] {
        let sound = e.first("sound")?.attributes ?? [:]
        var out: [Sheet.Sign] = [], words = "", isBold = false, size = 0.0
        func add(_ name: String, _ number: Int = 1, _ text: String? = nil) {
            var own = Sheet.Sign(name: name, number: number, staff: staff, tick: tick, text: text)
            if let place = e.attributes["placement"], (place == "above") != own.stands { own.isAbove = place == "above" }
            out.append(own)
        }
        func plain(_ text: String) -> String {
            // MuseScore leaves its letters' style in some words: "<b><font face="FreeSans"/>D.C.</b>".
            let text = text.replacingOccurrences(of: "</?[A-Za-z][^<>]*>", with: "", options: .regularExpression)
            return String(String.UnicodeScalarView(text.unicodeScalars.filter { !(0xE000...0xF8FF).contains($0.value) })).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        for kind in e.all("direction-type").flatMap(\.children) {
            let type = kind.attributes["type"] ?? ""
            switch kind.name {
            case "dynamics":
                for own in kind.children { let name = own.name == "other-dynamics" ? own.text.filter { !$0.isWhitespace } : own.name; if isLoudness(name) { add(name) } else if own.name == "other-dynamics" { words += " " + own.text } }
            case "wedge" where ["crescendo", "diminuendo", "stop"].contains(type): add(type, Int(kind.attributes["number"] ?? "") ?? 1)
            case "pedal" where ["start", "stop", "change"].contains(type) || ["resume", "discontinue"].contains(type) && kind.attributes["line"] == "yes":
                add("pedal " + type)
                if kind.attributes["line"] == "yes" { out[out.count - 1].line = type == "start" && kind.attributes["sign"] == "yes" ? .signed : .whole }
            case "words", "other-direction":
                words += " " + kind.text
                isBold = isBold || kind.attributes["font-weight"] == "bold"
                size = max(size, kind.attributes["font-size"].flatMap(Double.init) ?? 0)
            case "rehearsal": if !plain(kind.text).isEmpty { add("rehearsal", 1, plain(kind.text)) }
            case "segno", "coda": add(kind.name)
            case "metronome":
                if let unit = kind.text("beat-unit"), kind.all("beat-unit").count == 1, let number = Int((kind.text("per-minute") ?? "").drop { !$0.isNumber }.prefix { $0.isNumber }), number > 1 {
                    add("metronome", number, unit + String(repeating: ".", count: kind.all("beat-unit-dot").count))
                }
            default: break
            }
        }
        words = plain(words)
        // Swing is kept by the bar (Swing.swift).
        if Sheet.swing(e) != nil { words = "" }
        let jump = ["dacapo": "D.C.", "dalsegno": "D.S.", "tocoda": "To Coda", "fine": "Fine"].first { sound[$0.key] != nil && sound[$0.key] != "no" }?.value
        if isJump(words) || jump != nil {
            add("jump", 1, words.isEmpty ? jump : words)
            if !words.isEmpty, !isJump(words) { out[out.count - 1].goes = jump }
        } else if !words.isEmpty {
            let speed = sound["tempo"].flatMap(Double.init).flatMap { Int(exactly: $0.rounded()) }.flatMap { (10..<1000).contains($0) ? $0 : nil }
            let isAlone = !out.contains { $0.name == "metronome" }
            // The name of a movement stands in larger letters than its tempo.
            if speed == nil, !isTempo(words), isBold, size >= 14, e.attributes["placement"] != "below" { add("movement", 1, words) } else if speed != nil && isAlone || isTempo(words) || isBold && e.attributes["placement"] == "above" { add("tempo", isAlone ? speed ?? 1 : 1, words) } else { add("words", 1, words) }
        }
        return out
    }

    /// Where a line begins: what stands at the end of the line before, and what in this one.
    var parted: (before: Sheet.Sign?, after: Sheet.Sign?) {
        guard tick == 0, ["pedal stop", "pedal change"].contains(name) else { return (nil, self) }
        var star = self, own = self
        (star.name, own.name) = ("pedal stop", "pedal start")
        return (star, name == "pedal change" ? own : nil)
    }

    /// Quarter notes a minute from here on, where the sign says so.
    var speed: Double? {
        if name == "tempo" { return number > 1 ? Double(number) : nil }
        guard name == "metronome", let text else { return nil }
        let quarters = ["whole": 4.0, "half": 2, "quarter": 1, "eighth": 0.5, "16th": 0.25, "32nd": 0.125][text.filter { $0 != "." }] ?? 1
        return Double(number) * quarters * (2 - pow(0.5, Double(text.filter { $0 == "." }.count)))
    }

    /// `id`: by which the drawing finds it again.
    func node(id: String? = nil) -> Node {
        if name == "harmony" { return Sheet.node(harmony: text ?? "", staff: staff) }
        var kind: Node, sound: Node?
        switch name {
        case "crescendo", "diminuendo", "stop": kind = Node("wedge", ["type": name, "number": "\(number)"])
        case "words": kind = Node("words", ["font-style": "italic"], text: text ?? "")
        case "tempo":
            kind = Node("words", ["font-weight": "bold"], text: text ?? "")
            if number > 1 { sound = Node("sound", ["tempo": "\(number)"]) }
        case "movement": kind = Node("words", ["font-weight": "bold", "font-size": "16"], text: text ?? "")
        case "jump":
            kind = Node("words", ["font-weight": "bold"], text: text ?? "")
            let says = goes ?? text ?? "", own = says.lowercased().replacingOccurrences(of: " ", with: "")
            sound = Node("sound", Self.isFine(says) && !own.contains("dacapo") ? ["fine": "yes"] : own.contains("tocoda") ? ["tocoda": "coda"] : own.contains("d.s") || own.contains("dalsegno") ? ["dalsegno": "segno"] : ["dacapo": "yes"])
        case "rehearsal": kind = Node("rehearsal", text: text ?? "")
        case "segno", "coda": kind = Node(name)
        case "metronome":
            let unit = (text ?? "quarter").filter { $0 != "." }, dots = (text ?? "").filter { $0 == "." }.count
            kind = Node("metronome", [:], [Node("beat-unit", text: unit)] + (0..<dots).map { _ in Node("beat-unit-dot") } + [Node("per-minute", text: "\(number)")])
        default: kind = isPedal ? Node("pedal", ["type": String(name.dropFirst(6)), "line": line == nil ? "no" : "yes", "sign": line == .whole ? "no" : "yes"]) : Node("dynamics", [:], [Self.named.contains(name) ? Node(name) : Node("other-dynamics", text: name)])
        }
        if let id { kind.attributes["id"] = id }
        return Node("direction", ["placement": stands ? "above" : "below"], [Node("direction-type", [:], [kind]), Node("staff", text: "\(staff + 1)")] + (sound.map { [$0] } ?? []))
    }
}

extension Sheet {
    static let articulations = ["staccato", "staccatissimo", "spiccato", "tenuto", "detached-legato", "accent", "strong-accent", "stress", "unstress", "breath-mark", "caesura"]
    static let ornaments = ["trill-mark", "mordent", "inverted-mordent", "turn", "inverted-turn", "delayed-turn", "delayed-inverted-turn", "schleifer"]

    /// What stands at a note of MusicXML.
    static func marks(_ e: Node) -> Set<String> {
        var out: Set<String> = []
        for own in e.all("notations").flatMap({ $0.children + $0.all("articulations").flatMap(\.children) + $0.all("ornaments").flatMap(\.children) }) {
            let type = own.attributes["type"] ?? ""
            switch own.name {
            case "arpeggiate": out.insert(own.attributes["direction"] == "down" ? "arpeggiate-down" : "arpeggiate")
            case "fermata", "non-arpeggiate": out.insert(own.name)
            case "glissando", "slide": if type == "start" { out.insert(own.name) }
            case "tremolo": if type != "stop" { out.insert("tremolo-" + (type == "start" ? "to-" : "") + "\(min(4, max(1, Int(own.text.trimmingCharacters(in: .whitespaces)) ?? 3)))") }
            case "wavy-line": if type != "continue" { out.insert(type == "stop" ? "wavy-line-end" : "wavy-line") }
            case "accidental-mark": if Music.marks[own.text] != nil { out.insert((own.attributes["placement"] == "below" ? "below " : "above ") + own.text) }
            default: if articulations.contains(own.name) || ornaments.contains(own.name) { out.insert(own.name) }
            }
        }
        if e.first("cue") != nil { out.insert("cue") }
        if let grace = e.first("grace") {
            if grace.attributes["slash"] == "yes" { out.insert("slash") } else if grace.attributes["steal-time-following"] != nil { out.insert("long") }
        }
        return out
    }

    /// With each finger at its usual place.
    var usuallyFingered: Sheet {
        var out = self
        for bar in out.bars.indices { for voice in out.bars[bar].voices.indices { for event in out.bars[bar].voices[voice].events.indices {
            for pitch in out.bars[bar].voices[voice].events[event].pitches.indices { out.bars[bar].voices[voice].events[event].pitches[pitch].isFingerBelow = nil }
        } } }
        return out
    }

    /// Several numbers at one note are one finger after the other.
    static func finger(_ e: Node) -> String? {
        let own = e.all("notations/technical/fingering").map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return own.isEmpty ? nil : own.joined(separator: "-")
    }

    /// Two neighbours that are played in turn, as one tremolo: the first one has the mark.
    static func areTurned(_ a: Event, _ b: Event) -> Bool {
        a.marks.contains { $0.hasPrefix("tremolo-to-") } && [a, b].allSatisfy { !$0.isGrace && !$0.pitches.isEmpty && $0.length.type > 1 } && a.length.actual == b.length.actual && a.length.normal == b.length.normal
    }

    /// Its marks as MusicXML has them. `strokes`: of a tremolo between it and the next note ("start"), or the one before ("stop"). `glides`: whether the next note is there.
    static func notations(_ event: Event, tremolo: (type: String, strokes: String)?, glides: Bool) -> [Node] {
        var out: [Node] = []
        let own = event.marks.sorted(), articulated = own.filter(articulations.contains)
        if !articulated.isEmpty { out.append(Node("articulations", [:], articulated.map { Node($0) })) }
        var decorated = own.filter(ornaments.contains).map { Node($0) }
        if own.contains("wavy-line") { decorated.append(Node("wavy-line", ["type": "start", "number": "1"])) }
        if own.contains("wavy-line-end") { decorated.append(Node("wavy-line", ["type": "stop", "number": "1"])) }
        if let tremolo { decorated.append(Node("tremolo", ["type": tremolo.type], text: tremolo.strokes)) }
        else if let single = own.first(where: { $0.hasPrefix("tremolo-") }) { decorated.append(Node("tremolo", ["type": "single"], text: String(single.last!))) }
        if !decorated.isEmpty {
            decorated += own.map { $0.components(separatedBy: " ") }.filter { $0.count == 2 }.map { Node("accidental-mark", ["placement": $0[0]], text: $0[1]) }
            out.append(Node("ornaments", [:], decorated))
        }
        if own.contains("fermata") { out.append(Node("fermata")) }
        if glides { for name in ["glissando", "slide"] where own.contains(name) { out.append(Node(name, ["type": "start", "number": "1", "line-type": name == "slide" ? "solid" : "wavy"])) } }
        return out
    }
}

// MARK: - Slurs

extension Sheet {
    /// The program's name in the files that it writes.
    static let program = "Piano Training"

    /// An event by its numbers.
    struct Place: Hashable, Comparable {
        var bar: Int, voice: Int, event: Int
        func moved(_ bars: Int) -> Place { Place(bar: bar + bars, voice: voice, event: event) }
        static func < (a: Place, b: Place) -> Bool { (a.bar, a.event, a.voice) < (b.bar, b.event, b.voice) }
    }
    struct Slur: Hashable { var from: Place, to: Place }

    /// Which voice of its staff it is: the same from bar to bar, however many the other hand has.
    func lane(_ bar: Int, _ voice: Int) -> (staff: Int, number: Int) { let staff = bars[bar].voices[voice].staff; return (staff, bars[bar].voices[..<voice].count { $0.staff == staff }) }

    /// Every slur that has both its ends.
    var slurs: [Slur] {
        var out: [Slur] = [], open: [Int: [Place]] = [:], begun: [Int: Place] = [:], ended: [Int: Place] = [:]
        for bar in bars.indices where bars[bar].hasSlurs {
            for voice in bars[bar].voices.indices {
                let lane = lane(bar, voice), key = 100 * lane.staff + lane.number
                for (index, event) in bars[bar].voices[voice].events.enumerated() {
                    let place = Place(bar: bar, voice: voice, event: index)
                    for _ in 0..<event.slurEnds { if let from = open[key]?.popLast() { out.append(Slur(from: from, to: place)) } }
                    for _ in 0..<event.slurBegins { open[key, default: []].append(place) }
                    for end in event.slurs ?? [] {
                        if end.begins { if let to = ended.removeValue(forKey: end.id) { out.append(Slur(from: place, to: to)) } else { begun[end.id] = place } }
                        else if let from = begun.removeValue(forKey: end.id) { out.append(Slur(from: from, to: place)) } else { ended[end.id] = place }
                    }
                }
            }
        }
        return out.sorted { ($0.from, $0.to) < ($1.from, $1.to) }
    }

    /// These slurs and no others.
    mutating func set(slurs: [Slur]) {
        for bar in bars.indices where bars[bar].hasSlurs {
            for voice in bars[bar].voices.indices { for event in bars[bar].voices[voice].events.indices { (bars[bar].voices[voice].events[event].slurBegins, bars[bar].voices[voice].events[event].slurEnds, bars[bar].voices[voice].events[event].slurs) = (0, 0, nil) } }
        }
        for (id, own) in Set(slurs).sorted(by: { ($0.from, $0.to) < ($1.from, $1.to) }).enumerated() where own.from != own.to {
            for (place, begins) in [(own.from, true), (own.to, false)] { bars[place.bar].voices[place.voice].events[place.event].slurs = (bars[place.bar].voices[place.voice].events[place.event].slurs ?? []) + [SlurEnd(id: id + 1, begins: begins)] }
        }
    }

    /// One that lost an end, as where a reader saw only a part of it, is none.
    mutating func dropLooseSlurs() { if bars.contains(where: \.hasSlurs) { set(slurs: slurs) } }

    /// The slurs of a file that have both their ends, each at a note, as Verovio has none at rests: one that begins at a rest or in silence begins at the
    /// next note of its voice, one that ends there ends at the note before.
    mutating func slursToNotes() {
        guard bars.contains(where: \.hasSlurs) else { return }
        set(slurs: slurs.compactMap { own in
            func event(_ place: Place) -> Event { bars[place.bar].voices[place.voice].events[place.event] }
            func start(_ place: Place) -> Int { Self.starts(bars[place.bar].voices[place.voice].events, bar: ticks(of: place.bar))[place.event] }
            func note(from place: Place, by step: Int) -> Place? {
                let own = lane(place.bar, place.voice)
                for bar in stride(from: place.bar, through: step > 0 ? bars.count - 1 : 0, by: step) {
                    guard let voice = bars[bar].voices.indices.first(where: { lane(bar, $0) == own }) else { continue }
                    let events = bars[bar].voices[voice].events, first = bar == place.bar ? place.event : step > 0 ? 0 : events.count - 1
                    if let found = stride(from: first, to: step > 0 ? events.count : -1, by: step).first(where: { !events[$0].pitches.isEmpty }) { return Place(bar: bar, voice: voice, event: found) }
                }
                return nil
            }
            guard event(own.from).pitches.isEmpty || event(own.to).pitches.isEmpty else { return own }
            guard let from = note(from: own.from, by: 1), let to = note(from: own.to, by: -1), from != to, from.bar <= to.bar else { return nil }
            if from.bar == to.bar, start(from) > start(to) || start(from) == start(to) && !event(from).isGrace { return nil }
            return Slur(from: from, to: to)
        })
    }

    /// The parts of the slurs that lie in these bars: one that comes over the edge begins or ends there with the first or last note of its voice.
    func slurs(in range: Range<Int>, of all: [Slur]? = nil) -> [Slur] {
        (all ?? slurs).compactMap { own in
            guard let own = clipped(own, to: range), own.from != own.to, own.from.bar < own.to.bar || own.from.bar == own.to.bar && (own.from.voice != own.to.voice || own.from.event < own.to.event) else { return nil }
            return own
        }
    }

    /// The part of a slur that these bars have: from their first note of its voice, or to their last. One note alone where it ends at the first or begins at the last.
    func clipped(_ own: Slur, to range: Range<Int>) -> Slur? {
        func edge(_ bars: [Int], _ lane: (staff: Int, number: Int), first: Bool) -> Place? {
            for bar in bars {
                let voices = self.bars[bar].voices.indices.filter { self.bars[bar].voices[$0].staff == lane.staff }.sorted { abs(self.lane(bar, $0).number - lane.number) < abs(self.lane(bar, $1).number - lane.number) }
                for voice in voices {
                    let events = self.bars[bar].voices[voice].events, isNote = { (event: Event) in !event.pitches.isEmpty && !event.isGrace }
                    if let event = first ? events.firstIndex(where: isNote) : events.lastIndex(where: isNote) { return Place(bar: bar, voice: voice, event: event) }
                }
            }
            return nil
        }
        guard own.from.bar < range.upperBound, own.to.bar >= range.lowerBound else { return nil }
        let from = own.from.bar >= range.lowerBound ? own.from : edge(Array(range), lane(own.from.bar, own.from.voice), first: true), to = own.to.bar < range.upperBound ? own.to : edge(range.reversed(), lane(own.to.bar, own.to.voice), first: false)
        guard let from, let to else { return nil }
        return Slur(from: from, to: to)
    }
}

extension Sheet.Bar {
    var hasSlurs: Bool { voices.contains { $0.events.contains { $0.slurs != nil || $0.slurBegins > 0 || $0.slurEnds > 0 } } }
}

/// Finds the two ends of each slur in a file by their numbers. The same number may be open in both hands, and an end may stand before its beginning.
struct SlurReader {
    private var open: [(number: String, voice: String, staff: Int, id: Int)] = [], early: [(number: String, voice: String, id: Int, time: Double)] = [], count = 0

    mutating func read(_ e: Node, voice: String, staff: Int, at time: Double, into event: inout Sheet.Event) {
        for slur in e.all("notations/slur").sorted(by: { ($0.attributes["type"] == "stop" ? 0 : 1) < ($1.attributes["type"] == "stop" ? 0 : 1) }) {
            let number = slur.attributes["number"] ?? "1"
            func add(_ id: Int, _ begins: Bool) { event.slurs = (event.slurs ?? []) + [Sheet.SlurEnd(id: id, begins: begins)] }
            switch slur.attributes["type"] {
            case "start":
                if let index = early.lastIndex(where: { $0.number == number && ($0.time > time || $0.time == time && $0.voice != voice) }) { add(early.remove(at: index).id, true); continue }
                // The one before it with this number never ended.
                open.removeAll { $0.number == number && $0.voice == voice }
                count += 1
                open.append((number, voice, staff, count))
                add(count, true)
            case "stop":
                let mine = open.indices.filter { open[$0].number == number }
                if let index = mine.last(where: { open[$0].voice == voice }) ?? mine.last(where: { open[$0].staff == staff }) ?? mine.last { add(open.remove(at: index).id, false) } else {
                    count += 1
                    early.append((number, voice, count, time))
                    add(count, false)
                }
            default: break
            }
        }
    }
}

// MARK: - Chord symbols

extension Sheet {
    private static let kinds = [("", "major"), ("m", "minor"), ("7", "dominant"), ("maj7", "major-seventh"), ("m7", "minor-seventh"), ("dim", "diminished"), ("dim7", "diminished-seventh"), ("m7♭5", "half-diminished"), ("+", "augmented"), ("7♯5", "augmented-seventh"),
                                ("m(maj7)", "major-minor"), ("6", "major-sixth"), ("m6", "minor-sixth"), ("9", "dominant-ninth"), ("maj9", "major-ninth"), ("m9", "minor-ninth"), ("11", "dominant-11th"), ("maj11", "major-11th"), ("m11", "minor-11th"),
                                ("13", "dominant-13th"), ("maj13", "major-13th"), ("m13", "minor-13th"), ("sus2", "suspended-second"), ("sus4", "suspended-fourth"), ("5", "power")]
    private static let signs = [-2: "𝄫", -1: "♭", 0: "", 1: "♯", 2: "𝄪"]

    /// "B♭m7/E♭" in its parts; nothing where it names no root.
    static func parts(harmony text: String) -> (root: (step: String, alter: Int), kind: String, bass: (step: String, alter: Int)?)? {
        func note(_ text: Substring) -> ((step: String, alter: Int), Substring)? {
            guard let letter = text.first.map({ String($0).uppercased() }), Music.letters.contains(letter), text.first!.isUppercase else { return nil }
            var rest = text.dropFirst(), alter = 0
            while let sign = rest.first, let by = ["♭": -1, "b": -1, "♯": 1, "#": 1, "𝄫": -2, "𝄪": 2][sign], abs(alter + by) < 3 { (alter, rest) = (alter + by, rest.dropFirst()) }
            return ((letter, alter), rest)
        }
        guard let (root, rest) = note(Substring(text.trimmingCharacters(in: .whitespaces))) else { return nil }
        if let slash = rest.lastIndex(of: "/"), let (bass, left) = note(rest[rest.index(after: slash)...]), left.isEmpty { return (root, String(rest[..<slash]), bass) }
        return (root, String(rest), nil)
    }

    /// As the app writes chords: ♭ and ♯ in place of b and #.
    static func tidy(harmony text: String) -> String {
        guard let own = parts(harmony: text) else { return text.trimmingCharacters(in: .whitespaces) }
        return own.root.step + signs[own.root.alter]! + tidy(kind: own.kind) + (own.bass.map { "/" + $0.step + signs[$0.alter]! } ?? "")
    }
    private static func tidy(kind: String) -> String { kind.replacingOccurrences(of: "#", with: "♯").replacingOccurrences(of: #"b(?=\d)"#, with: "♭", options: .regularExpression) }

    static func moved(harmony text: String, by steps: Int) -> String {
        guard let own = parts(harmony: text) else { return text }
        func name(_ note: (step: String, alter: Int)) -> String { let new = Music.along(note.step, note.alter, steps); return new.step + signs[new.alter]! }
        return name(own.root) + own.kind + (own.bass.map { "/" + name($0) } ?? "")
    }

    fileprivate static func node(harmony text: String, staff: Int) -> Node {
        var out: [Node]
        if let own = parts(harmony: text) {
            func note(_ name: String, _ note: (step: String, alter: Int)) -> Node { Node(name, [:], [Node(name + "-step", text: note.step)] + (note.alter == 0 ? [] : [Node(name + "-alter", text: "\(note.alter)")])) }
            let plain = tidy(kind: own.kind).replacing(#/\(([♭♯]\d+)\)/#) { $0.output.1 }
            let kind = kinds.first { $0.0 == plain }?.1 ?? kinds.filter { !$0.0.isEmpty && plain.hasPrefix($0.0) }.max { $0.0.count < $1.0.count }?.1 ?? "other"
            out = [note("root", own.root), Node("kind", ["text": own.kind], text: kind)] + (own.bass.map { [note("bass", $0)] } ?? [])
        } else { out = [Node("root", [:], [Node("root-step", ["text": ""], text: "C")]), Node("kind", ["text": text], text: "none")] }
        return Node("harmony", [:], out + [Node("staff", text: "\(staff + 1)")])
    }

    static func harmony(_ e: Node) -> String? {
        guard let step = e.text("root/root-step"), let kind = e.first("kind") else { return nil }
        if kind.text == "none" { return kind.attributes["text"].flatMap { $0.isEmpty ? nil : $0 } ?? "N.C." }
        func name(_ part: String) -> String? { e.text("\(part)/\(part)-step").map { $0.trimmingCharacters(in: .whitespaces) + (signs[e.number("\(part)/\(part)-alter") ?? 0] ?? "") } }
        guard Music.letters.contains(step.trimmingCharacters(in: .whitespaces)), let root = name("root") else { return nil }
        let more = e.all("degree").compactMap { degree -> String? in
            guard let value = degree.text("degree-value"), kind.attributes["text"]?.contains(value) != true else { return nil }
            let type = degree.text("degree-type") ?? "add"
            return (type == "subtract" ? "no" : type == "add" && (degree.number("degree-alter") ?? 0) == 0 ? "add" : "") + (signs[degree.number("degree-alter") ?? 0] ?? "") + value
        }
        let own = kind.attributes["text"] ?? kinds.first { $0.1 == kind.text }?.0 ?? ""
        // Right after the root a ♯ or ♭ would be the root's own.
        return tidy(harmony: root + own + (more.isEmpty ? "" : more.count == 1 && !own.isEmpty && !more[0].hasPrefix("add") && !more[0].hasPrefix("no") ? more[0] : "(" + more.joined(separator: ",") + ")") + (name("bass").map { "/" + $0 } ?? ""))
    }
}
