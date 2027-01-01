import Foundation

/// Every sign that a sheet can hold: for the buttons of the note editor, its info button and Theory.
struct NoteSign: Identifiable, Hashable {
    enum Group: String, CaseIterable { case notes = "Notes", groups = "Groups", ornaments = "Ornaments", octaves = "Octaves", fingers = "Fingers", loudness = "Loudness", touch = "Touch", order = "Repeats", words = "Words", bars = "Bars", keys = "Keyboard" }
    /// What the app does with it when the piece is played by the user.
    enum Judged: String {
        case yes = "It counts when you play, unless “Rhythm only: any key counts” is on."
        case tie = "A key that is struck again is an extra note. How long you hold it counts, too, as long as “Note length” is on."
        case time = "It counts when you play, as long as “Timing” is on."
        case length = "It counts when you play, as long as “Note length” is on."
        case loudness = "As the app comes you are told after playing, and nothing turns yellow. It counts when “Dynamics” in the options is set to “Counts”."
        case pedal = "As the app comes it does not count when you play. It counts when “Right pedal” in the options is set to “Counts”."
        case waits = "When you play, how long you hold it does not count. The metronome waits for you as long as “Fermatas: the beat waits” is on."
        case tempo = "“Listen” follows it. When you play, the beat does, too, at the share of it that you set."
        case beginning = "When you play, its beginning counts, not how it is carried out."
        case keys = "When you play, its beginning and its keys count, not how many or how fast. Left out, the note turns red."
        case small = "When you play, one of the small notes is enough, and when it comes does not count. Left out altogether, the note after them turns red. Another key in their place is wrong."
        case shown = "The app shows it and plays it to you; when you play, it does not count."
        case page = "The app shows it; it changes nothing in what is played or judged."
        case order = "“Listen” follows it. When you play, too, unless “Repeats as printed” is off: then each bar comes once."
    }

    let id: String, name: String, group: Group
    /// How it looks: signs of the music font, or words.
    var glyphs: [UInt16] = [], text: String?
    let meaning: String, judged: Judged

    /// The editor's setting, and what it does.
    static let fixing = (name: "Fix clear reading errors automatically", text: "When the app reads a scan or a photo, it looks at the picture again and fixes what it clearly read wrong: octave lines, clefs, double sharps and flats, and turns. Each fix is marked green, and one tap takes it back. Where the app is not sure, it changes nothing and marks the place for you. Off: you see the page as it was first read.")

    static let all: [NoteSign] = [
        // Notes.
        .init(id: "sharp", name: "Sharp", group: .notes, glyphs: [0xE262], meaning: "This line or space a half step higher than its natural note, to the end of the bar.", judged: .yes),
        .init(id: "natural", name: "Natural", group: .notes, glyphs: [0xE261], meaning: "This line or space neither sharp nor flat, to the end of the bar.", judged: .yes),
        .init(id: "flat", name: "Flat", group: .notes, glyphs: [0xE260], meaning: "This line or space a half step lower than its natural note, to the end of the bar.", judged: .yes),
        .init(id: "double-sharp", name: "Double sharp", group: .notes, glyphs: [0xE263], meaning: "This line or space two half steps higher than its natural note, to the end of the bar.", judged: .yes),
        .init(id: "flat-flat", name: "Double flat", group: .notes, glyphs: [0xE264], meaning: "This line or space two half steps lower than its natural note, to the end of the bar.", judged: .yes),
        .init(id: "tie", name: "Tie", group: .notes, text: "Tie", meaning: "Held on into the next note of the same pitch, which is not struck again.", judged: .tie),
        .init(id: "tuplet", name: "Tuplet", group: .groups, glyphs: [0xE885, 0xE88A, 0xE884], meaning: "So many notes in the time of so many others: 3 in the time of 2, 5 in the time of 4, 12 in the time of 8.", judged: .time),
        .init(id: "join", name: "Join", group: .groups, text: "Join", meaning: "The chosen eighths, or shorter notes, stand under one beam.", judged: .page),
        .init(id: "separate", name: "Split", group: .groups, text: "Split", meaning: "The chosen eighths, or shorter notes, have a beam of their own, apart from the notes beside them.", judged: .page),
        .init(id: "treble", name: "Treble clef", group: .notes, glyphs: [0xE050], meaning: "Its curl goes round the line of the G above middle C.", judged: .yes),
        .init(id: "bass", name: "Bass clef", group: .notes, glyphs: [0xE062], meaning: "Its two dots stand around the line of the F below middle C.", judged: .yes),
        // Ornaments.
        .init(id: "trill-mark", name: "Trill", group: .ornaments, glyphs: [0xE566], meaning: "The note and the one above it in quick turns, as long as the note lasts. “Listen” begins with the note itself; in music up to about 1800 it begins with the one above. Either is right here.", judged: .keys),
        .init(id: "arpeggiate", name: "Rolled chord", group: .ornaments, glyphs: [0xEAA9, 0xEAA9, 0xEAA9], meaning: "The notes of the chord quickly one after the other, from the lowest up.", judged: .beginning),
        .init(id: "grace-short", name: "Short grace note", group: .ornaments, glyphs: [0xE560], meaning: "A small note with a stroke through its stem: as short as possible, just before the note after it; in older music on the beat. Either is right here.", judged: .small),
        .init(id: "mordent", name: "Mordent", group: .ornaments, glyphs: [0xE56D], meaning: "The note, the one below it, and the note again, quickly. Some books call it lower or inverted mordent.", judged: .keys),
        .init(id: "inverted-mordent", name: "Inverted mordent", group: .ornaments, glyphs: [0xE56C], meaning: "The note, the one above it, and the note again, quickly. Also called short trill or upper mordent; some books call it mordent.", judged: .keys),
        .init(id: "turn", name: "Turn", group: .ornaments, glyphs: [0xE567], meaning: "Around the note: the one above, the note, the one below, the note.", judged: .keys),
        .init(id: "delayed-turn", name: "Turn after the note", group: .ornaments, glyphs: [0xECA5, 0xE567], meaning: "The sign stands to the right of the note: first the note, and the turn at the end of its time.", judged: .keys),
        .init(id: "inverted-turn", name: "Inverted turn", group: .ornaments, glyphs: [0xE568], meaning: "Around the note from below: the one below, the note, the one above, the note.", judged: .keys),
        .init(id: "grace-long", name: "Long grace note", group: .ornaments, glyphs: [0xE562], meaning: "A single small note without a stroke, on the beat: it takes half of the time of the note after it, two thirds of a dotted one. When you play, that note is right on the beat, too. Where the file does not say how long, “Listen” plays it short.", judged: .small),
        .init(id: "arpeggiate-down", name: "Rolled downwards", group: .ornaments, glyphs: [0xEAAA, 0xEAAA, 0xEAAE], meaning: "The notes of the chord quickly one after the other, from the highest down.", judged: .beginning),
        .init(id: "non-arpeggiate", name: "Not rolled", group: .ornaments, text: "[ :", meaning: "All notes of the chord together, where others around it are rolled.", judged: .shown),
        .init(id: "tremolo-3", name: "Tremolo", group: .ornaments, glyphs: [0xE222], meaning: "Three strokes: the note or chord again and again, as fast as thirty-seconds. The flags or beams of the note count as strokes, too.", judged: .keys),
        .init(id: "tremolo-to-3", name: "Tremolo between two", group: .ornaments, text: "≡ 2", meaning: "Two notes or chords in quick turns, for as long as both last.", judged: .keys),
        .init(id: "wavy-line", name: "Long trill", group: .ornaments, glyphs: [0xE566, 0xE59D, 0xE59D], meaning: "A trill with a wavy line: it goes on over all the notes under the line. Either beginning is right here.", judged: .keys),
        .init(id: "above sharp", name: "Sharp above the ornament", group: .ornaments, text: "♯ ↑", meaning: "The note above, which the ornament goes to, is a half step higher than its natural note.", judged: .keys),
        .init(id: "above natural", name: "Natural above the ornament", group: .ornaments, text: "♮ ↑", meaning: "The note above, which the ornament goes to, is neither sharp nor flat.", judged: .keys),
        .init(id: "above flat", name: "Flat above the ornament", group: .ornaments, text: "♭ ↑", meaning: "The note above, which the ornament goes to, is a half step lower than its natural note.", judged: .keys),
        .init(id: "below sharp", name: "Sharp below the ornament", group: .ornaments, text: "♯ ↓", meaning: "The note below, which the ornament goes to, is a half step higher than its natural note.", judged: .keys),
        .init(id: "below natural", name: "Natural below the ornament", group: .ornaments, text: "♮ ↓", meaning: "The note below, which the ornament goes to, is neither sharp nor flat.", judged: .keys),
        .init(id: "below flat", name: "Flat below the ornament", group: .ornaments, text: "♭ ↓", meaning: "The note below, which the ornament goes to, is a half step lower than its natural note.", judged: .keys),
        .init(id: "cue", name: "Small notes beside the piece", group: .ornaments, glyphs: [0xE0A4, 0xE0A4], meaning: "Notes in small print that another player has, or that show another way to play. They keep their time, and you need not play them.", judged: .shown),
        .init(id: "glissando", name: "Glissando", group: .ornaments, text: "gliss.", meaning: "Slide over the keys from this note to the next one.", judged: .shown),
        // Octave lines.
        .init(id: "8va", name: "8va", group: .octaves, glyphs: [0xE511], meaning: "Everything under the line sounds an octave higher than it stands.", judged: .yes),
        .init(id: "8vb", name: "8vb", group: .octaves, glyphs: [0xE51C], meaning: "Everything over the line sounds an octave lower than it stands.", judged: .yes),
        .init(id: "15ma", name: "15ma", group: .octaves, glyphs: [0xE515], meaning: "Everything under the line sounds two octaves higher than it stands.", judged: .yes),
        .init(id: "15mb", name: "15mb", group: .octaves, glyphs: [0xE51D], meaning: "Everything over the line sounds two octaves lower than it stands.", judged: .yes),
        .init(id: "loco", name: "No octave line", group: .octaves, text: "loco", meaning: "The notes sound where they stand.", judged: .yes),
        // Fingers.
        .init(id: "finger-1", name: "Finger 1", group: .fingers, glyphs: [0xED11], meaning: "The thumb.", judged: .page),
        .init(id: "finger-2", name: "Finger 2", group: .fingers, glyphs: [0xED12], meaning: "The index finger.", judged: .page),
        .init(id: "finger-3", name: "Finger 3", group: .fingers, glyphs: [0xED13], meaning: "The middle finger.", judged: .page),
        .init(id: "finger-4", name: "Finger 4", group: .fingers, glyphs: [0xED14], meaning: "The ring finger.", judged: .page),
        .init(id: "finger-5", name: "Finger 5", group: .fingers, glyphs: [0xED15], meaning: "The little finger.", judged: .page),
        // Loudness and pedal.
        .init(id: "p", name: "p", group: .loudness, glyphs: [0xE520], meaning: "Piano: soft.", judged: .loudness),
        .init(id: "f", name: "f", group: .loudness, glyphs: [0xE522], meaning: "Forte: loud.", judged: .loudness),
        .init(id: "crescendo", name: "Louder", group: .loudness, glyphs: [0xE53E], meaning: "Crescendo: louder from its beginning to its end.", judged: .loudness),
        .init(id: "diminuendo", name: "Softer", group: .loudness, glyphs: [0xE53F], meaning: "Diminuendo: softer from its beginning to its end.", judged: .loudness),
        .init(id: "pp", name: "pp", group: .loudness, glyphs: [0xE52B], meaning: "Pianissimo: very soft.", judged: .loudness),
        .init(id: "mf", name: "mf", group: .loudness, glyphs: [0xE52D], meaning: "Mezzo forte: rather loud.", judged: .loudness),
        .init(id: "ff", name: "ff", group: .loudness, glyphs: [0xE52F], meaning: "Fortissimo: very loud.", judged: .loudness),
        .init(id: "mp", name: "mp", group: .loudness, glyphs: [0xE52C], meaning: "Mezzo piano: rather soft.", judged: .loudness),
        .init(id: "sf", name: "sf", group: .loudness, glyphs: [0xE536], meaning: "Sforzato: this note or chord with force.", judged: .shown),
        .init(id: "sfz", name: "sfz", group: .loudness, glyphs: [0xE539], meaning: "Sforzando: this note or chord with force.", judged: .shown),
        .init(id: "fp", name: "fp", group: .loudness, glyphs: [0xE534], meaning: "Loud, and soft right after it.", judged: .loudness),
        .init(id: "ppp", name: "ppp", group: .loudness, glyphs: [0xE52A], meaning: "Pianississimo: even softer than pp.", judged: .loudness),
        .init(id: "fff", name: "fff", group: .loudness, glyphs: [0xE530], meaning: "Fortississimo: even louder than ff.", judged: .loudness),
        .init(id: "pppp", name: "pppp", group: .loudness, glyphs: [0xE529], meaning: "As soft as possible.", judged: .loudness),
        .init(id: "ffff", name: "ffff", group: .loudness, glyphs: [0xE531], meaning: "As loud as possible.", judged: .loudness),
        .init(id: "fz", name: "fz", group: .loudness, glyphs: [0xE535], meaning: "Forzando: this note or chord with force.", judged: .shown),
        .init(id: "sfp", name: "sfp", group: .loudness, glyphs: [0xE537], meaning: "This note or chord with force, and soft right after it.", judged: .loudness),
        .init(id: "rf", name: "rf", group: .loudness, glyphs: [0xE53C], meaning: "Rinforzando: these notes stronger.", judged: .shown),
        .init(id: "rfz", name: "rfz", group: .loudness, glyphs: [0xE53D], meaning: "Rinforzando: these notes stronger.", judged: .shown),
        .init(id: "sffz", name: "sffz", group: .loudness, glyphs: [0xE53B], meaning: "This note or chord with great force.", judged: .shown),
        .init(id: "loudness", name: "Other loudness", group: .loudness, text: "mfp", meaning: "Any other letters of loudness, such as mfp or ppppp. sff and the like are accents and do not count.", judged: .loudness),
        .init(id: "pedal", name: "Pedal", group: .loudness, glyphs: [0xE650], meaning: "The right pedal down from Ped. to the star.", judged: .pedal),
        .init(id: "pedal-bars", name: "Pedal, new in each bar", group: .loudness, glyphs: [0xE650, 0xE655], meaning: "The right pedal down, up and down again where each bar begins, and up at the end.", judged: .pedal),
        .init(id: "pedal-line", name: "Pedal line", group: .loudness, glyphs: [0xE672, 0xE673], meaning: "The right pedal down from the beginning of the line to its end.", judged: .pedal),
        .init(id: "pedal-line-bars", name: "Pedal line, new in each bar", group: .loudness, glyphs: [0xE672, 0xE656, 0xE673], meaning: "The right pedal down along the line, and up and down again at each notch, where a bar begins.", judged: .pedal),
        // Touch.
        .init(id: "staccato", name: "Staccato", group: .touch, glyphs: [0xE4A2], meaning: "Short: about half of the note's time. Up to three quarters is green.", judged: .length),
        .init(id: "slur", name: "Slur", group: .touch, text: "Slur", meaning: "Legato: each note goes over into the next one without a gap. A gap of up to a fifth of the note stays green, of fast notes up to a third.", judged: .length),
        .init(id: "accent", name: "Accent", group: .touch, glyphs: [0xE4A0], meaning: "Louder than the notes around it. After an exercise the app says how much louder the accents were.", judged: .shown),
        .init(id: "tenuto", name: "Tenuto", group: .touch, glyphs: [0xE4A4], meaning: "Held for its whole time, with some weight.", judged: .length),
        .init(id: "fermata", name: "Fermata", group: .touch, glyphs: [0xE4C0], meaning: "Held longer than written, for as long as it seems right: the metronome waits for your next key.", judged: .waits),
        .init(id: "staccatissimo", name: "Staccatissimo", group: .touch, glyphs: [0xE4A8], meaning: "Very short: about a quarter of the note's time. It is judged like staccato: up to three quarters is green.", judged: .length),
        .init(id: "spiccato", name: "Staccato stroke", group: .touch, glyphs: [0xE4AA], meaning: "A short upright stroke: very short, like staccatissimo, and judged like it. Files call it spiccato, which is a bow stroke of string players.", judged: .length),
        .init(id: "strong-accent", name: "Marcato", group: .touch, glyphs: [0xE4AC], meaning: "Louder than an accent, and often a little shorter.", judged: .shown),
        .init(id: "detached-legato", name: "Portato", group: .touch, glyphs: [0xE4B2], meaning: "Each note a little apart from the next, with some weight: about three quarters of its time. Green from a fifth of it up to the next note.", judged: .length),
        .init(id: "breath-mark", name: "Breath", group: .touch, glyphs: [0xE4CE], meaning: "A short gap after the note.", judged: .shown),
        .init(id: "caesura", name: "Caesura", group: .touch, glyphs: [0xE4D1], meaning: "The music stops for a moment after the note.", judged: .shown),
        // Repeats.
        .init(id: "repeat", name: "Repeat these bars", group: .order, glyphs: [0xE040, 0xE041], meaning: "The chosen bars come twice: the sign before the first and the one after the last. At the beginning of a movement the first sign is left out.", judged: .order),
        .init(id: "repeat-begin", name: "Repeat begins", group: .order, glyphs: [0xE040], meaning: "From here on the music comes twice, up to the sign with the dots on its left.", judged: .order),
        .init(id: "repeat-end", name: "Repeat ends", group: .order, glyphs: [0xE041], meaning: "Back to the sign with the dots on its right, or to the beginning, once.", judged: .order),
        .init(id: "ending-1", name: "First ending", group: .order, text: "⌈1.", meaning: "These bars come the first time only.", judged: .order),
        .init(id: "ending-2", name: "Second ending", group: .order, text: "⌈2.", meaning: "These bars come the second time, in place of the first ending.", judged: .order),
        .init(id: "ending", name: "Other ending", group: .order, text: "⌈1.-3.", meaning: "An ending for other times: 3. for the third, “1., 2.” for the first two, 1.-3. for the first three.", judged: .order),
        .init(id: "D.C.", name: "D.C.", group: .order, text: "D.C.", meaning: "Da capo: once more from the beginning, this time without the repeats.", judged: .order),
        .init(id: "D.C. al Fine", name: "D.C. al Fine", group: .order, text: "D.C. al Fine", meaning: "Once more from the beginning, up to the word Fine, this time without the repeats.", judged: .order),
        .init(id: "D.S.", name: "D.S.", group: .order, text: "D.S.", meaning: "Dal segno: once more from the sign Segno, this time without the repeats.", judged: .order),
        .init(id: "D.S. al Coda", name: "D.S. al Coda", group: .order, text: "D.S. al Coda", meaning: "Once more from the sign Segno up to “To Coda”, this time without the repeats, and from there to the sign Coda.", judged: .order),
        .init(id: "segno", name: "Segno", group: .order, glyphs: [0xE047], meaning: "The place to which D.S. goes back.", judged: .order),
        .init(id: "coda", name: "Coda", group: .order, glyphs: [0xE048], meaning: "The ending to which “To Coda” leads.", judged: .order),
        .init(id: "To Coda", name: "To Coda", group: .order, text: "To Coda", meaning: "After D.C. or D.S.: from here to the sign Coda.", judged: .order),
        .init(id: "Fine", name: "Fine", group: .order, text: "Fine", meaning: "The end, after D.C. or D.S.", judged: .order),
        .init(id: "light-light", name: "Double bar line", group: .order, glyphs: [0xE031], meaning: "A part of the piece ends here.", judged: .page),
        .init(id: "light-heavy", name: "Final bar line", group: .order, glyphs: [0xE032], meaning: "The piece ends here.", judged: .page),
        // Words.
        .init(id: "words", name: "Words of your own", group: .words, text: "dolce", meaning: "Any words, as they stand on the page, such as how to play: dolce, legato, cresc.", judged: .page),
        .init(id: "tempo", name: "Tempo word", group: .words, text: "Allegro", meaning: "How fast, such as Allegro, rit. or a tempo.", judged: .page),
        .init(id: "movement", name: "Name of a movement", group: .words, text: "Romanze", meaning: "The name of a part of the work. It begins a new line.", judged: .page),
        .init(id: "metronome", name: "Metronome number", group: .words, text: "♩ = 80", meaning: "So many of these notes a minute. It sets the tempo at which the piece begins here.", judged: .tempo),
        .init(id: "harmony", name: "Chord symbol", group: .words, text: "Am7", meaning: "The chord that belongs to the notes.", judged: .page),
        .init(id: "rehearsal", name: "Letter", group: .words, text: "A", meaning: "The name of a part of the piece, in a frame.", judged: .page),
    ] + frequent
    /// The words that stand most often in the scores of the most listed pieces (work/repertoire, signs.json), the most frequent first.
    static let frequent: [NoteSign] = [
        ("cresc.", "Crescendo", "Louder little by little."),
        ("dim.", "Diminuendo", "Softer little by little."),
        ("rit.", "Ritardando", "Slower little by little. It can also stand for ritenuto: held back at once."),
        ("a tempo", "A tempo", "Back in the tempo from before, such as after rit."),
        ("dolce", "Dolce", "Sweetly."),
        ("legato", "Legato", "The notes joined, without a gap."),
        ("simile", "Simile", "Go on in the same way, such as with the same pedal or touch."),
        ("m.d.", "Mano destra", "With the right hand."),
        ("m.s.", "Mano sinistra", "With the left hand."),
        ("sempre", "Sempre", "Always: what stands beside it holds from here on."),
        ("sotto voce", "Sotto voce", "In an undertone, quietly."),
        ("con forza", "Con forza", "With force."),
        ("una corda", "Una corda", "The left pedal down, until tre corde."),
        ("tre corde", "Tre corde", "The left pedal up again, after una corda."),
        ("stretto", "Stretto", "Faster, hurrying ahead."),
        ("sempre legato", "Sempre legato", "The notes joined from here on."),
        ("espressivo", "Espressivo", "With expression."),
        ("legatissimo", "Legatissimo", "The notes joined as closely as possible."),
        ("leggiero", "Leggiero", "Lightly."),
        ("sostenuto", "Sostenuto", "Sustained: the notes held for their full time, often a little slower."),
    ].map { NoteSign(id: $0, name: $1, group: .words, text: $0, meaning: $2, judged: .page) }
    static let named = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    static func group(_ group: Group) -> [NoteSign] { all.filter { $0.group == group } }

    /// The ones that go to a note or chord, as `Sheet.Event.marks` names them.
    static let marks: Set<String> = Set(Sheet.articulations + Sheet.ornaments + ["above", "below"].flatMap { place in ["sharp", "natural", "flat"].map { place + " " + $0 } } + ["arpeggiate", "arpeggiate-down", "non-arpeggiate", "fermata", "tremolo-3", "tremolo-to-3", "glissando", "cue"])
    static let octaves = ["8va": 1, "8vb": -1, "15ma": 2, "15mb": -2, "loco": 0]
    static let levels = all.filter { $0.group == .loudness && $0.glyphs.count == 1 && !["crescendo", "diminuendo", "pedal"].contains($0.id) }.map(\.id)
}

// MARK: - What is played besides the notes

extension Piece {
    /// Whether a key is no mistake at this time: it belongs to a tremolo between two chords, or to a glissando. `slack`: ticks before and after it.
    func belongs(_ key: Int, at tick: Double, slack: Double = 0) -> Bool {
        extras.contains { $0.keys.contains(key) && tick >= Double($0.start) - slack && tick <= Double($0.end) + slack }
    }
}

extension Sheet {
    /// Those of its signs, in ticks from its beginning.
    var extras: [Piece.Extra] {
        var out: [Piece.Extra] = [], begun = 0
        for number in bars.indices {
            let whole = ticks(of: number)
            for (v, voice) in bars[number].voices.enumerated() {
                let starts = Self.starts(voice.events, bar: whole)
                for (e, event) in voice.events.enumerated() where event.marks.contains(where: { $0.hasPrefix("tremolo-to-") || $0 == "glissando" || $0 == "slide" }) {
                    guard let next = follower(Engraving.Spot(bar: number, voice: v, event: e, pitch: nil)), let other = self.event(next) else { continue }
                    let start = begun + starts[e], here = event.pitches.map(\.key), there = other.pitches.map(\.key)
                    if event.marks.contains(where: { $0.hasPrefix("tremolo-to-") }) {
                        let end = next.bar == number ? begun + starts[next.event + 1] : begun + starts[e + 1]
                        out.append(.init(keys: Set(here + there), start: start, end: end))
                    } else if let low = (here + there).min(), let high = (here + there).max() { out.append(.init(keys: Set(low...high), start: start, end: begun + starts[e + 1])) }
                }
            }
            begun += whole
        }
        return out
    }

    /// The next note or chord of its voice, over the bar line in that staff's first voice.
    func follower(_ spot: Engraving.Spot) -> Engraving.Spot? {
        var spot = spot
        while let next = event(after: spot) {
            if let own = event(next), !own.pitches.isEmpty, !own.isGrace { return next }
            spot = next
        }
        return nil
    }
}
