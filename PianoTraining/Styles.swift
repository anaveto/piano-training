import Foundation

/// A way to accompany a song: what each hand plays in a bar, chord by chord, with the drums and, where the left hand has none, the bass that the app adds.
/// Shares and tempos were counted in 4,035 songs with a band and in 880 with a piano alone, the drums in the grooves of ten drummers (docs/trainings.md).
struct Style: Identifiable {
    /// From easy to hard.
    enum Step: Int, CaseIterable {
        case held, ballad, rock, fine, offbeat, swing, soul, latin
        var name: String { ["Held chords", "Ballad", "Rock and pop", "Sixteenths, and in three", "Off the beat", "Swing and blues", "Gospel, soul and funk", "Latin"][rawValue] }
        /// Of the practice: all its rhythms are one part of a training.
        var part: String { "style-\(self)" }
        init?(part: String) {
            guard let own = Self.allCases.first(where: { $0.part == part }) else { return nil }
            self = own
        }
    }
    /// What a band calls it. Several rhythms belong to one kind.
    enum Kind: String, CaseIterable, Codable {
        case pop = "Pop", ballad = "Ballad", rock = "Rock", waltz = "Waltz", slow = "Slow in six", country = "Country", reggae = "Reggae", swing = "Swing", blues = "Blues shuffle", gospel = "Gospel", soul = "Soul", funk = "Funk",
             bossa = "Bossa nova", samba = "Samba", salsa = "Salsa"
        /// It can be told from the others by its rhythm: chords held or on every beat belong to all of them.
        var isMarked: Bool { self != .pop }
        /// Those that the app can hear in a metre: the ones with a rhythm in it in which the player has the bass.
        static func heard(in metre: Metre) -> [Kind] { allCases.filter { !Style.rhythms($0, in: metre).isEmpty } }
    }
    enum Metre {
        case four, three, six
        var time: Sheet.Time { switch self { case .four: Sheet.Time(); case .three: Sheet.Time(beats: 3, unit: 4); case .six: Sheet.Time(beats: 6, unit: 8) } }
        /// Sixteenths in a bar, and in a beat.
        var cells: Int { self == .four ? 16 : 12 }
        var beat: Int { self == .six ? 6 : 4 }
        /// The metre of a tune; 2/2 is counted like 4/4.
        init?(_ time: [Int]) {
            switch time { case [4, 4], [2, 2]: self = .four; case [3, 4]: self = .three; case [6, 8]: self = .six; default: return nil }
        }
    }
    /// A sound of the drums by its key in General MIDI, and its strokes: x loud, o soft.
    typealias Drum = (key: Int, strokes: String)

    /// Of "One song, three styles": the same bars in one style after the other, each time after two bars of drums. `ticks`: of a bar.
    struct Round {
        let styles: [Style], bars: Int, ticks: Int, metre: Metre
        var length: Int { (bars + 2) * ticks }
        var feels: [Passage.Feel] { styles.enumerated().map { .init(from: $0 * length + 2 * ticks, to: ($0 + 1) * length, kind: $1.kind, metre: metre) } }
        /// A style without drums is counted off, and where the metronome is on it is counted all the way.
        func drums(_ isCounted: Bool) -> [Beat] {
            styles.enumerated().flatMap { number, style in style.drums.isEmpty ? style.count(isCounted ? bars + 2 : 2, from: number * length) : style.beats(bars + 2, from: number * length) }
        }
    }

    let id: String, name: String, details: String
    let step: Step, kind: Kind
    var metre = Metre.four
    /// How much harder than the held chord it is, in steps of the path: less often used in songs, by the logarithm to 2; what nobody counted comes in the order of the teachers.
    let level: Double
    /// Quarter notes a minute: the middle half of its songs.
    let tempo: ClosedRange<Int>
    var isSwung = false
    /// Its notes are short: one that is held on into the next silence is wrong.
    var isDry = false
    var voicing = Voicing.close
    /// A sign for each sixteenth, - while it sounds on, . for silence; | between bars.
    /// Right hand: x the chord, 1 its lowest note, u the others, b its notes one after the other.
    let right: String
    /// Left hand, by the distance to the bass note of the chord: 1 that note, 3 5 6 7 8 the notes above it, 0 the third over the octave, a 1 and 5, b 1 and 6;
    /// u and v two steps and one step below the next bass note, n that note itself; "walk" a note on each beat on the way to the next chord. Empty: the app has the bass.
    var left = ""
    /// What the app plays then.
    var bass = ""
    var drums: [Drum] = []
    /// One chord, then what its songs are made of.
    let progressions: [String]
    /// Its songs by their titles, and what others are filed under.
    var songs: Set<String> = [], tags: Set<String> = []
    /// The one that goes well before it.
    var after: String?
    /// Other rhythms of the right and the left hand that players of its kind use.
    var others: [(right: String, left: String)] = []

    var ticks: Int { metre.cells * 120 }
    /// How fast it is against the first ones: its songs begin at the lower end of the tempos.
    var pace: Double { min(1.1, Double(tempo.lowerBound) / 100) }
    /// So many bars until it begins anew.
    var bars: Int { max(1, right.split(separator: "|").count) }
    var hasBass: Bool { !left.isEmpty }
    /// With so many keys at least one tune in twenty lies there in it, by 47 to 114 of them for each (31 December 2026).
    var least: Int { ["reggae": 25, "swing": 25, "montuno": 25, "bossa": 29, "ballad": 37, "tenths": 44, "threes": 44][id] ?? 32 }
    /// What the hands do, as a sentence. Songs have chords without a seventh, too.
    /// Where the left hand has the bass.
    var basses: BassLine.Left? { left.isEmpty ? nil : .all }
    var task: String { details.prefix(1).uppercased() + details.dropFirst() + "." + (voicing == .guide ? " A chord of three notes has its fifth in place of the seventh." : "") }
    /// How it is counted aloud: as fine as the strokes of the hands are.
    var counted: String {
        let isFine = (right + "|" + left).split(separator: "|").contains { $0.enumerated().contains { $0.offset % 2 == 1 && !"-.".contains($0.element) } }
        if metre == .six { return "1 2 3 4 5 6" }
        return (1...(metre == .three ? 3 : 4)).map { isFine ? "\($0) e and a" : "\($0) and" }.joined(separator: " ")
    }

    static let named = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// The bars of 3/4 and 6/8 have one chord each.
    func suits(_ progression: Progression) -> Bool { (metre == .four || progression.chords.allSatisfy { $0.beats % 4 == 0 }) && progression.chords.allSatisfy { !voicing.forms($0.type, mixed: true).isEmpty } }
    func suits(_ time: [Int]) -> Bool { Metre(time) == metre }

    private static let pop: [Drum] = [(36, "x.......x......."), (38, "....x.......x..."), (42, "x.x.x.x.x.x.x.x.")]
    private static let rock: [Drum] = [(36, "x.......x.x....."), (38, "....x.......x..."), (42, "x.x.x.x.x.x.x.x.")]
    private static let hymns: Set = ["Swing Low, Sweet Chariot", "Go Tell It on the Mountain", "He's Got the Whole World in His Hands", "Down By The Riverside", "When The Saints Go Marching In", "Nearer, My God, to Thee", "What a Friend We Have in Jesus",
                                     "Let Us Break Bread Together", "Come Sunday", "The Preacher", "I Wish I Knew How It Would Feel To Be Free", "Sometimes I Feel Like a Motherless Child", "Were You There When They Crucified My Lord",
                                     "Satan, Your Kingdom Must Come Down", "Joshua Fit the Battle of Jericho", "Life's Railway to Heaven", "Georgia On My Mind"]
    private static let blue: Set = ["Now's The Time", "Fine And Mellow", "Sonnymoon For Two", "Sandu", "Straight No Chaser", "Cheryl", "Bags' Groove", "C Jam Blues", "Blues In The Closet", "Equinox", "Turnaround", "Blues March", "St. Louis Blues", "See See Rider Blues",
                                    "Trouble in Mind Blues", "I Believe I'll Dust My Broom", "West End Blues", "Tin Roof Blues", "Route 66", "Freddie Freeloader", "Things Ain't What They Used To Be", "Careless Love", "Frankie and Johnny", "Why Don't You Do Right?"]
    private static let souls: Set = ["For Once In My Life", "Try A Little Tenderness", "God Bless The Child", "Since I Fell For You", "On Broadway", "I Wish I Knew How It Would Feel To Be Free", "Georgia On My Mind", "Don't Know Why", "Moondance", "This Masquerade", "Work Song", "Prisoner of Love"]
    private static let bossas: Set = ["Triste", "Corcovado", "If You Never Come To Me", "How Insensitive", "O Grande Amor", "Once I Loved", "Dindi", "Chega De Saudade (No More Blues)", "Desafinado", "Agua De Beber", "One Note Samba", "Blue Bossa", "Recado Bossa Nova",
                                      "Recordame", "Ceora", "The Shadow Of Your Smile", "The Dolphin", "Manha De Carnaval (Black Orpheus)", "So Many Stars", "Estate", "Watch What Happens", "Bossa Antigua", "Song For My Father", "Lucky Southern", "The Look Of Love"]

    static let all: [Style] = [
        Style(id: "halves", name: "Chords on 1 and 3", details: "both hands on the first and the third beat, the left one with the bass note", step: .held, kind: .pop, level: 0.9, tempo: 89...128,
              right: "x-------x-------", left: "1-------1-------", drums: pop, progressions: ["I*2", "i*2", "I-V-vi-IV", "I-IV-V-I", "vi-IV-V-I"], tags: ["Pop"],
              others: [("x---------------", "1---------------"), ("x-------x-------", "1---------------")]),
        Style(id: "beats", name: "Chords on every beat", details: "the right hand has the chord on each beat, the left hand the bass note on 1 and 3", step: .held, kind: .pop, level: 1.3, tempo: 89...128,
              right: "x---x---x---x---", left: "1-------1-------", drums: pop, progressions: ["I*2", "i*2", "I-V-vi-IV", "I-IV-I-V", "I-vi-IV-V"], tags: ["Pop"], after: "halves",
              others: [("x---x---x---x---", "1---------------")]),
        Style(id: "ballad", name: "Ballad: root, fifth, octave", details: "the left hand plays root, fifth and octave one after the other, the right hand holds the chord; no drums", step: .ballad, kind: .ballad, level: 1.5, tempo: 60...90,
              right: "x---------------", left: "1-5-8-----------", progressions: ["I*2", "i*2", "I-V-vi-IV", "I-vi-IV-V", "vi-IV-I-V"], tags: ["Pop", "Stage & Screen"], after: "halves",
              others: [("x-------x-------", "1-5-8---1-5-8---"), ("x---------------", "1-5-8-5-8-5-8-5-"), ("x---------------", "1-5-0-5-8-5-0-5-")]),
        Style(id: "tenths", name: "Ballad: up to the tenth", details: "root, fifth, octave and the third over it, and back; the right hand holds the chord; no drums", step: .ballad, kind: .ballad, level: 1.9, tempo: 60...90,
              right: "x---------------", left: "1-5-8-0-8-5-8-5-", progressions: ["I*2", "i*2", "I-V-vi-IV", "I-vi-IV-V", "i-♭VII-♭VI-♭VII"], tags: ["Pop", "Stage & Screen"], after: "ballad"),
        Style(id: "eighths", name: "Rock: all eighths", details: "the right hand has the chord on each eighth, the left hand the bass note on 1 and 3", step: .rock, kind: .rock, level: 2.0, tempo: 90...133,
              right: "x-x-x-x-x-x-x-x-", left: "1-------1-------", drums: rock, progressions: ["I*2", "i*2", "I-V-vi-IV", "I-♭VII-IV-I", "I-V-IV-I"], tags: ["Rock"], after: "beats",
              others: [("x-x-x-x-x-x-x-x-", "1-1-1-1-1-1-1-1-"), ("x-----x---x-----", "1-----1---1-----")]),
        Style(id: "push", name: "Rock: 1 and the and after 2", details: "both hands on 1, then half a beat before 3, and held", step: .rock, kind: .rock, level: 2.2, tempo: 90...133,
              right: "x-----x---------", left: "1-----1---------", drums: rock, progressions: ["I*2", "i*2", "I-V-vi-IV", "vi-IV-I-V", "i-♭VI-♭III-♭VII"], tags: ["Rock"], after: "eighths"),
        Style(id: "pushes", name: "Rock: 1, the and after 2, and 4", details: "the same with the chord once more on 4", step: .rock, kind: .rock, level: 2.6, tempo: 90...133,
              right: "x-----x-----x---", left: "1-----1-----1---", drums: rock, progressions: ["I*2", "i*2", "I-V-vi-IV", "I-IV-vi-V", "I-V-IV-I"], tags: ["Rock"], after: "push",
              others: [("x-----x-----x---", "1---------------")]),
        Style(id: "rolling", name: "Broken sixteenths", details: "the right hand plays the notes of the chord one after the other, four to a beat, the left hand the bass note on 1 and 3; no drums", step: .fine, kind: .ballad, level: 2.8, tempo: 60...80,
              right: "bbbbbbbbbbbbbbbb", left: "1-------1-------", progressions: ["I*2", "i*2", "I-V-vi-IV", "I-vi-IV-V"], tags: ["Pop", "Stage & Screen"], after: "ballad", others: [("bbbbbbbbbbbbbbbb", "1---------------")]),
        Style(id: "waltz", name: "Waltz", details: "the left hand has the bass note on 1, the right hand the chord on 2 and 3", step: .fine, kind: .waltz, metre: .three, level: 2.9, tempo: 90...150,
              right: "....x---x---", left: "1-----------", drums: [(36, "x..........."), (44, "....x...x..."), (38, "....o...o...")], progressions: ["I*2", "i*2", "I-IV-V-I", "I-vi-ii-V"], after: "beats"),
        Style(id: "threes", name: "Broken in three", details: "in 3/4 the left hand goes up from the root to the tenth and back, the right hand holds the chord; no drums", step: .fine, kind: .ballad, metre: .three, level: 3.3, tempo: 70...110,
              right: "x-----------", left: "1-5-8-0-8-5-", progressions: ["I*2", "i*2", "I-V-vi-IV", "I-vi-IV-V"], after: "tenths"),
        Style(id: "six", name: "Slow in six", details: "in 6/8 the right hand has the chord on each eighth, the left hand the bass note on 1 and 4", step: .fine, kind: .slow, metre: .six, level: 3.4, tempo: 70...110,
              right: "x-x-x-x-x-x-", left: "1-----1-----", drums: [(36, "x..........."), (38, "......x....."), (42, "x.x.x.x.x.x.")], progressions: ["I*2", "i*2", "I-vi-IV-V", "I-V-vi-IV"], after: "waltz"),
        Style(id: "country", name: "Country: bass and chord in turn", details: "the left hand has the bass note on 1 and the fifth on 3, the right hand the chord on 2 and 4, short", step: .offbeat, kind: .country, level: 3.6, tempo: 87...130, isDry: true,
              right: "....x-......x-..", left: "1---....5---....", drums: [(36, "x.......x......."), (38, "..o.x.o...o.x.o."), (42, "..x...x...x...x.")], progressions: ["I*2", "I-IV-I-V", "I-IV-V-I", "I-V-IV-I"],
              songs: ["Red River Valley", "Banks of the Ohio", "Wagon Wheels", "The Prisoner's Song", "Life's Railway to Heaven", "Hobo's Meditation", "My Little Lady", "Freight Train", "Oh! Susanna", "Have You Ever Been Lonely?", "Careless Love", "Alabama Jubilee"], tags: ["Folk, World, & Country"], after: "beats",
              others: [("....x-......x-x-", "1---....5---...."), ("....x-x-....x-x-", "1---....5---....")]),
        Style(id: "reggae", name: "Reggae: between the beats", details: "the right hand has the chord half a beat after each beat, short (counted twice as fast, on 2 and 4); the app plays the bass", step: .offbeat, kind: .reggae, level: 3.9, tempo: 60...100, isDry: true,
              right: "..x-..x-..x-..x-", bass: "1-----..1---5---", drums: [(36, "........x......."), (37, "........x......."), (42, "x.x.x.x.x.x.x.x.")], progressions: ["I*2", "i*2", "I-V-vi-IV", "i-♭VII-♭VI-♭VII", "I-IV-V-I"], tags: ["Reggae", "Rock", "Pop"], after: "eighths"),
        Style(id: "dub", name: "Reggae with the bass", details: "the same, and the left hand has the bass: the root on 1 and 3, the fifth on 4", step: .offbeat, kind: .reggae, level: 4.3, tempo: 60...100, isDry: true,
              right: "..x-..x-..x-..x-", left: "1-----..1---5---", drums: [(36, "........x......."), (37, "........x......."), (42, "x.x.x.x.x.x.x.x.")], progressions: ["I*2", "i*2", "I-V-vi-IV", "i-♭VII-♭VI-♭VII"], tags: ["Reggae", "Rock", "Pop"], after: "reggae",
              others: [("..x-..x-..x-..x-", "1-------1-------"), ("..x-..x-..x-..x-", "1---------------"), ("..x-..x-..x-..x-", "........1---5---"), ("..xx..xx..xx..xx", "1-----..1---5---")]),
        Style(id: "swing", name: "Swing: 1 and the and after 2", details: "the right hand has third and seventh on 1 and late after 2, swung; the app walks in the bass", step: .swing, kind: .swing, level: 4.4, tempo: 85...160, isSwung: true, voicing: .guide,
              right: "x-----x---......", bass: "walk", drums: swing, progressions: ["ii7-V7-Imaj7*2", "Imaj7-vi7-ii7-V7", "I7*4-IV7*2-I7*2-V7-IV7-I7-V7"], songs: ["That Old Black Magic"], tags: ["Jazz"], after: "push",
              others: [("......x-......x-", "1---------------"), ("..x-......x-....", "1---------------"), ("x-----x---......", "1-------1-------"), ("......x-......x-", "1-------1-------"), ("x-----x---......", "1-----1---......")]),
        Style(id: "shuffle", name: "Blues shuffle", details: "the left hand has root and fifth, then root and sixth, twice each, in swung eighths; the right hand third and seventh on 2 and 4", step: .swing, kind: .blues, level: 4.7, tempo: 77...128, isSwung: true, voicing: .guide,
              right: "....x---....x---", left: "a-a-b-b-a-a-b-b-", drums: [(36, "x.......x......."), (38, "....x.......x..."), (51, "x.x.x.x.x.x.x.x.")], progressions: ["I7*4-IV7*2-I7*2-V7-IV7-I7-V7", "I7-IV7-I7*2-IV7*2-I7*2-V7-IV7-I7-V7"], songs: blue, tags: ["Blues"], after: "swing",
              others: [("x---------------", "a-a-b-b-a-a-b-b-"), ("x-----x---------", "a-a-b-b-a-a-b-b-"), ("x---------------", "a-b-a-b-a-b-a-b-"), ("....x---....x---", "1-3-5-6-7-6-5-3-")]),
        Style(id: "walkingChords", name: "Walking bass and chords", details: "the left hand walks, a note on each beat, the right hand has third and seventh on 1 and late after 2, swung", step: .swing, kind: .swing, level: 5.6, tempo: 85...140, isSwung: true, voicing: .guide,
              right: "x-----x---......", left: "walk", drums: swing, progressions: ["ii7-V7-Imaj7*2", "Imaj7-vi7-ii7-V7", "I7*4-IV7*2-I7*2-V7-IV7-I7-V7"], tags: ["Jazz"], after: "swing",
              others: [("......x-......x-", "1---1---1---1---"), ("..x-......x-....", "1---1---1---1---"), ("....x-......x-..", "1---1---1---1---")]),
        Style(id: "gospel", name: "Gospel: walking up", details: "the right hand has the chord on each beat and late after 3, swung; in the last beat the left hand walks up to the next bass note", step: .soul, kind: .gospel, level: 5.0, tempo: 60...90, isSwung: true,
              right: "x---x---x-x-x---", left: "1-------1---u-v-", drums: [(36, "x.......x......."), (38, "....x.......x..."), (51, "x.x.x.x.x.x.x.x.")], progressions: ["I*2", "I-IV-I-V", "I-I7/3-IV-♯iv°7-I/5-VI7-ii7-V7", "IV-I/3-ii-V"], songs: hymns, after: "beats",
              others: [("x---x---x---x---", "1-------1---u-v-"), ("x---x---x-x-x---", "1-------1-------")]),
        Style(id: "shout", name: "Gospel: fast", details: "the left hand has root and fifth on the beats, the right hand the chord between them, short", step: .soul, kind: .gospel, level: 5.3, tempo: 110...140, isDry: true,
              right: "..x-..x-..x-..x-", left: "1---5---1---5---", drums: [(36, "x...x...x...x..."), (38, "..x...x...x...x."), (44, "..x...x...x...x."), (51, "o.o.o.o.o.o.o.o.")], progressions: ["I*2", "I-IV-I-V", "I-I7/3-IV-♯iv°7-I/5-VI7-ii7-V7", "I-I/3-IV-V"], songs: hymns, after: "country",
              others: [("..x-..x-..x-..x-", "1---1---1---1---")]),
        Style(id: "soul", name: "Soul", details: "the right hand has the chord on 1, after 2 and after 3, the left hand the bass with the bass drum on 1 and after 3, and the fifth on 4", step: .soul, kind: .soul, level: 5.5, tempo: 86...105,
              right: "x-----x---x-----", left: "1---------1-5---", drums: [(36, "x.........x....."), (38, "....x.......x..."), (42, "x.x.x.x.x.x.x.x.")], progressions: ["I*2", "I-vi-ii-V", "I-iii-IV-V", "i7-IV7"], songs: souls, tags: ["Funk / Soul"], after: "pushes",
              others: [("x---..x---x-....", "1---------1-5---"), ("x---x-----x-x---", "1---------1-5---"), ("x-----x---x-----", "1-----1---------")]),
        Style(id: "funk", name: "Funk: sixteenths with gaps", details: "short sixteenths: the left hand on 1, just before 2 and after 3, the right hand third and seventh on 2 and 4 and just before 3 and 1", step: .soul, kind: .funk, level: 6.0, tempo: 84...112, isDry: true, voicing: .guide,
              right: "....x..x....x..x", left: "1..1......1.....", drums: [(36, "x..x......x....."), (38, "....x..o.o..x..o"), (42, "x.x.x.x.x.x.x.x.")], progressions: ["i7-IV7", "I7*4-IV7*2-I7*2-V7-IV7-I7-V7"], songs: ["The Chicken", "The Jody Grind", "Butterfly", "Sister Sadie", "Work Song", "On Broadway"], tags: ["Funk / Soul"], after: "soul",
              others: [("..x.x..x..x.x..x", "1..1......1....."), ("..x..x....x..x..", "1.......1.1.....")]),
        Style(id: "bossa", name: "Bossa nova", details: "the left hand has the root on 1 and after 4, the fifth after 2 and on 3, the right hand third and seventh over two bars: 1, after 2, 4, then 2 and after 3", step: .latin, kind: .bossa, level: 6.1, tempo: 110...140, voicing: .guide,
              right: "x-----x-----x---|....x-----x-----", left: "1-----5-5-----1-", drums: [(36, "x.....x.x.....x."), (44, "....x.......x..."), (42, "o.o.o.o.o.o.o.o."), (37, "x.....x.....x...|....x.....x.....")], progressions: ["ii7-V7-Imaj7*2", "Imaj7-vi7-ii7-V7", "iiø7-V7♭9-i7*2"],
              songs: bossas, tags: ["Latin"], after: "swing",
              others: [("x---..x-......x-|..x-..x-......x-", "1-----5-5-----1-"), ("....x-----x-----|x-----x-----x---", "1-----5-5-----1-"), ("x-----x-----x---|....x-----x-----", "1-------5-------")]),
        Style(id: "samba", name: "Samba", details: "the left hand has root and fifth in turn on the beats, the right hand third and seventh in sixteenths against them", step: .latin, kind: .samba, level: 6.6, tempo: 89...116, voicing: .guide,
              right: "x--x--x---x--x--", left: "1---5---1---5---", drums: [(36, "x...x...x...x..."), (44, "..x...x...x...x."), (45, "....x.......x..."), (38, "oooooooooooooooo")], progressions: ["ii7-V7-Imaj7*2", "Imaj7-VI7-ii7-V7", "Imaj7-vi7-ii7-V7"],
              songs: ["So Danco Samba", "Samba De Orfeu", "Mas Que Nada", "Brazil (Aquarela Do Brasil)", "Brazilian Like", "One Note Samba", "Chega De Saudade (No More Blues)", "Triste"], tags: ["Latin"], after: "bossa",
              others: [("x.x.xx.x.x.xx.x.", "1---5---1---5---"), ("x--x--x---x--x--", "1--15--51--15--5")]),
        Style(id: "montuno", name: "Salsa: montuno", details: "the right hand plays the chord in two parts by turns, over two bars mostly between the beats; the app has the bass and the clave; bands play it about twice as fast", step: .latin, kind: .salsa, level: 7.0, tempo: 80...120,
              right: "x---1-u---1---u-|..1---u---1---u-", bass: "......5-----n---", drums: [(75, "....x...x.......|x.....x.....x..."), (42, "x...x...x...x..."), (45, "............x.x.")], progressions: ["I-IV-V-I", "i-iv-V-i", "I*2", "i*2"],
              songs: ["Mambo Inn", "Sway", "Perhaps Perhaps Perhaps", "On Broadway", "Armando's Rhumba", "Caravan", "Poinciana", "My Little Suede Shoes", "What A Difference A Day Made", "South American Way", "Carioca"], tags: ["Latin"], after: "bossa",
              others: [("x---x-x---x---x-|..x---x---x---x-", "......5-----1---"), ("x---x-x---x---x-|..x---x---x---x-", "1---------------")]),
    ]
    private static let swing: [Drum] = [(51, "x...x.x.x...x.x."), (44, "....x.......x...")]
}

// MARK: From chords to notes

extension Style {
    /// What sounds in some bars: for each hand its events by the bar, where each stroke of a hand is, and what the app plays.
    struct Bars {
        var hands: [[[Sheet.Event]]], strokes: Set<[Int]>
        var bass: [(key: Int, start: Int, end: Int)], drums: [Beat]
    }
    /// A stroke of the drums. `force`: a part of the loudest.
    struct Beat: Equatable { let key: Int, tick: Int, force: Double }
    /// A chord from one tick on up to another one, never over a bar line, with its lowest note.
    typealias Change = (from: Int, to: Int, chord: Numeral, low: (letter: Int, alter: Int))

    /// One stroke of a pattern: from which sixteenth on, how many of them it sounds, and what.
    struct Stroke: Equatable { let at: Int, length: Int, sign: Character }

    /// The strokes of a bar of a pattern.
    static func strokes(_ pattern: String, bar: Int) -> [Stroke] {
        let all = pattern.split(separator: "|").map(Array.init)
        guard !all.isEmpty else { return [] }
        let own = all[bar % all.count]
        return own.indices.filter { !"-.".contains(own[$0]) }.map { at in Stroke(at: at, length: 1 + own[(at + 1)...].prefix { $0 == "-" }.count, sign: own[at]) }
    }

    /// The drums of so many bars from a tick on.
    func beats(_ count: Int, from tick: Int = 0) -> [Beat] {
        (0..<count).flatMap { bar in
            drums.flatMap { drum in Self.strokes(drum.strokes, bar: bar).map { Beat(key: drum.key, tick: tick + bar * ticks + 120 * $0.at, force: $0.sign == "o" ? 0.45 : drum.key == 42 || drum.key == 51 ? 0.7 : 1) } }
        }.sorted { ($0.tick, $0.key) < ($1.tick, $1.key) }
    }

    /// The hi-hat on each beat of so many bars: it shows the tempo of a style that has no drums.
    func count(_ bars: Int, from tick: Int) -> [Beat] { (0..<bars * metre.cells / metre.beat).map { Beat(key: 42, tick: tick + 120 * metre.beat * $0, force: 0.7) } }

    /// The strokes of a hand under one chord. Where the pattern leaves it out altogether, as for a chord in the middle of a bar, it begins anew with the chord.
    private static func strokes(_ pattern: String, _ change: Change, _ whole: Int) -> [Stroke] {
        let bar = change.from / whole, first = (change.from % whole) / 120, end = first + (change.to - change.from) / 120
        let all = strokes(pattern, bar: bar), own = all.filter { $0.at >= first && $0.at < end }
        // A new chord begins with its bass note: the tones are those from the beginning of the pattern on, at the places where the strokes are.
        if let begin = own.first { return zip(own, all).map { Stroke(at: $0.at, length: min($0.length, end - $0.at), sign: first == 0 || "1ax".contains(begin.sign) ? $0.sign : $1.sign) } }
        let anew = strokes(pattern, bar: 0).filter { $0.at + first < end }.map { Stroke(at: $0.at + first, length: min($0.length, end - $0.at - first), sign: $0.sign) }
        return anew.isEmpty ? [Stroke(at: first, length: end - first, sign: "x")] : anew
    }

    /// The note of a chord that lies nearest to so many half steps over its bass note.
    private static func tone(_ far: Int, over low: Sheet.Pitch, _ tones: [Sheet.Pitch]) -> Sheet.Pitch {
        let all = tones.flatMap { tone in (0...3).map { octave -> Sheet.Pitch in
            var own = tone
            while own.key < low.key { own.step += 7 }
            own.step += 7 * octave
            return own
        } }
        return all.min { (abs($0.key - low.key - far), $0.key) < (abs($1.key - low.key - far), $1.key) } ?? low
    }

    /// The bass notes as in the other ways of playing, low enough for all that goes up from them in a pattern to stay under the right hand.
    private func basses(_ changes: [Change], _ pattern: String, under high: [Int]) -> [Sheet.Pitch] {
        let reach = pattern.compactMap { ["3": 4, "5": 7, "6": 9, "7": 10, "8": 12, "0": 16, "a": 7, "b": 9][$0] }.max() ?? 0
        return BassLine.line(changes.map { Sheet.Pitch(step: $0.low.letter, alter: $0.low.alter) }, under: high.map { $0 - reach })
    }

    /// The notes of both hands for these chords, and of the app's bass and drums. `isLast`: the last chord is held to its end, for an exercise that ends there.
    /// Nil where a chord has no such form.
    func bars(_ changes: [Change], count: Int, in key: MusicKey, start: Int = 0, endsHeld: Bool = false) -> Bars? {
        guard !changes.isEmpty, let voiced = voicing.voiced(changes.map(\.chord), in: key, start: start, mixed: true, bass: changes.map { Sheet.Pitch(step: $0.low.letter, alter: $0.low.alter).key }) else { return nil }
        let whole = ticks, pattern = left.isEmpty ? bass : left, lows = basses(changes, pattern, under: voiced.map { $0[0][0].key })
        var hands = [[[Sheet.Event]]](repeating: [[Sheet.Event]](repeating: [], count: count), count: 2), marked: Set<[Int]> = [], played: [(key: Int, start: Int, end: Int)] = []
        var placed: [[(at: Int, length: Int, pitches: [Sheet.Pitch])]] = [[], []]
        var last: Sheet.Pitch?
        for (index, change) in changes.enumerated() {
            let chord = change.chord, high = voiced[index][0], tones = Voicing.tones(chord, in: key).filter { $0.degree < 7 }.map { Sheet.Pitch(step: $0.letter, alter: $0.alter) }
            let isEnd = endsHeld && index == changes.count - 1, long = [Stroke(at: (change.from % whole) / 120, length: (change.to - change.from) / 120, sign: "1")]
            var low = lows[index], next = lows[min(index + 1, lows.count - 1)]
            // A walking line ends where it has led to.
            if pattern == "walk", isEnd, let last { low = LeadExercise.walk(chord, in: key, from: low, to: next, 1, under: high[0].key, after: last)[0] }
            let from = change.from / whole * whole
            // The right hand.
            let way = high.count == 3 ? [0, 1, 2, 1] : high.count == 2 ? [0, 1, 0, 1] : [0, 1, 2, 3]
            for (number, stroke) in (isEnd ? [Stroke(at: long[0].at, length: long[0].length, sign: "x")] : Self.strokes(right, change, whole)).enumerated() {
                let own = switch stroke.sign { case "1": [high[0]]; case "u": Array(high.dropFirst()); case "b": [high[min(high.count - 1, way[number % 4])]]; default: high }
                placed[0].append((from + 120 * stroke.at, 120 * stroke.length, own))
            }
            // The left hand, or the app in its place. What goes higher than the right hand's lowest note goes down by an octave.
            var line: [(at: Int, length: Int, pitches: [Sheet.Pitch])] = []
            if pattern == "walk", !isEnd {
                let count = max(1, (change.to - change.from) / 480), notes = LeadExercise.walk(chord, in: key, from: low, to: next, count, under: high[0].key, then: voiced[min(index + 1, voiced.count - 1)][0][0].key, after: last)
                line = notes.indices.map { (change.from + 480 * $0, 480, [notes[$0]]) }
                last = notes.last
            } else {
                let strokes = isEnd ? long : Self.strokes(pattern, change, whole)
                func pitches(_ sign: Character) -> [Sheet.Pitch] {
                    func up(_ far: Int) -> Sheet.Pitch { Self.tone(far, over: low, tones) }
                    switch sign {
                    case "3": return [up(4)]
                    case "5": return [up(7)]
                    case "6": return [sixth(low)]
                    case "7": return [up(10)]
                    case "8": return [Sheet.Pitch(step: low.step + 7, alter: low.alter)]
                    case "0": return [up(16)]
                    case "a": return [low, up(7)]
                    case "b": return [low, sixth(low)]
                    case "n": return [next]
                    case "u", "v":
                        // By the scale of the key; the nearer one a half step or a step below the next bass note.
                        let step = next.step - (sign == "u" ? 2 : 1)
                        return [Sheet.Pitch(step: step, alter: OwnChords.sign(step, key.sharps))]
                    default: return [low]
                    }
                }
                let top = strokes.flatMap { pitches($0.sign) }.map(\.key).max() ?? 0
                if top >= high[0].key, low.key > 35 { (low.step, next.step) = (low.step - 7, next.step - 7) }
                line = strokes.map { (from + 120 * $0.at, 120 * $0.length, pitches($0.sign)) }
            }
            if left.isEmpty { played += line.flatMap { own in own.pitches.map { ($0.key, own.at, own.at + own.length) } } } else { placed[1] += line }
        }
        for staff in 0...1 {
            for bar in 0..<count {
                let begin = bar * whole, own = placed[staff].filter { $0.at >= begin && $0.at < begin + whole }.sorted { $0.at < $1.at }
                var now = 0
                func rest(to end: Int) {
                    while now < end {
                        let length = Self.length(now, end, metre)
                        hands[staff][bar].append(Sheet.Event(length: length))
                        now += Int(length.plain)
                    }
                }
                for (index, stroke) in own.enumerated() {
                    let at = stroke.at - begin, end = min(whole, at + stroke.length, index + 1 < own.count ? own[index + 1].at - begin : whole)
                    rest(to: at)
                    guard at >= now, end > at else { continue }
                    marked.insert([staff, begin + at])
                    while now < end {
                        let length = Self.length(now, end, metre), then = now + Int(length.plain)
                        var event = Sheet.Event(pitches: stroke.pitches.map { var pitch = $0; pitch.isTied = then < end; return pitch }, length: length)
                        if isDry, now == at, then == end, !(endsHeld && begin + at == changes.last!.from) { event.marks = ["staccato"] }
                        hands[staff][bar].append(event)
                        now = then
                    }
                }
                if own.isEmpty { hands[staff][bar] = [Sheet.Event(length: metre == .four ? Sheet.Length(type: 1) : Sheet.Length(type: 2, dots: 1))] } else { rest(to: whole) }
            }
        }
        return Bars(hands: hands, strokes: marked, bass: played, drums: beats(count))
    }

    /// The major sixth over a note, as the blues has it over each chord.
    private func sixth(_ low: Sheet.Pitch) -> Sheet.Pitch {
        let (letter, alter) = Numeral.spelled((low.step + 5) % 7, (low.key + 9) % 12, most: 2)
        var own = Sheet.Pitch(step: letter, alter: alter)
        while own.key < low.key { own.step += 7 }
        return own
    }

    /// The longest note that may be written from one tick of a bar on up to another, so that the middle of the bar, and the beats, can be seen.
    static func length(_ from: Int, _ to: Int, _ metre: Metre) -> Sheet.Length {
        let beat = metre == .six ? 720 : 480, into = from % beat
        let all: [(Int, Int, Int)] = [(1920, 1, 0), (1440, 2, 1), (960, 2, 0), (720, 4, 1), (480, 4, 0), (360, 8, 1), (240, 8, 0), (120, 16, 0)]
        for (ticks, type, dots) in all where ticks <= to - from {
            let end = from + ticks
            if metre == .four, from % 960 != 0, from < 960, end > 960, !(into == 0 && ticks == 960) { continue }
            if metre == .six, into != 0, from / 720 != (end - 1) / 720 { continue }
            if metre == .six, into == 0, ![1440, 720, 480, 240, 120].contains(ticks) { continue }
            // One that begins between two eighths ends with the beat.
            if from % 240 != 0, from / beat != (end - 1) / beat { continue }
            if from % 240 == 0, from % 480 != 0, metre != .six, ![120, 240, 480, 720].contains(ticks) { continue }
            return Sheet.Length(type: type, dots: dots)
        }
        return Sheet.Length(type: 16)
    }
}

// MARK: Which songs

extension Style {
    /// Its own song: by the title, or because it is filed under what a band calls the style.
    private func has(_ tune: Tune) -> Bool { songs.contains(tune.title) || tune.styles.contains(kind.rawValue) }

    /// A score often does not say that it is swung: a song that only swung styles have in their lists is.
    static func swings(_ tune: Tune) -> Bool? {
        let own = all.filter { $0.songs.contains(tune.title) }
        return !tune.isSwung && !own.isEmpty && own.allSatisfy(\.isSwung) ? true : nil
    }

    /// The tunes that are played like that: its own songs, where there are enough of them, else also those that are filed under one near it, else all in its metre.
    func tunes(_ places: [LeadBook.Place], of book: LeadBook) -> [LeadBook.Place] {
        let fitting = places.filter { book.metre($0) == metre }
        let own = fitting.filter { has(book.tunes[$0.tune]) }
        if Set(own.map(\.tune)).count >= 5 { return own }
        let more = own + fitting.filter { !has(book.tunes[$0.tune]) && !tags.isDisjoint(with: book.tunes[$0.tune].styles) }
        return Set(more.map(\.tune)).count >= 5 ? more : fitting
    }

    /// Three styles for one song, each of another kind, in another order each time: first those that the user ticked, then those that are firm, then the easiest that
    /// have drums. Only such as the app can hear in the metre of the song: in 3/4 there are two, in 6/8 one. `time`: that of `Tune.Extract.counted`.
    static func three(for time: [Int], ticked: Set<String>, firm: Set<String>) -> [Style] {
        guard let metre = Metre(time) else { return [] }
        let kinds = Kind.heard(in: metre), all = Style.all.filter { $0.metre == metre && kinds.contains($0.kind) }, plain = all.filter(\.kind.isMarked), drummed = plain.filter { !$0.drums.isEmpty }
        let own = all.filter { ticked.contains($0.id) }.shuffled() + drummed.filter { firm.contains($0.id) }.shuffled() + drummed + plain
        return Array(own.reduce(into: [Style]()) { out, next in if !out.contains(where: { $0.kind == next.kind }) { out.append(next) } }.prefix(3)).shuffled()
    }

    /// The metre of the drums for a tune. Where no pattern has the tune's own, bars of another one fill it: two of 2/4 are one of 4/4, one of 6/4 is two of 3/4, one of 12/8 two of 6/8.
    static func counted(_ time: [Int]) -> [Int] { [[2, 4]: [4, 4], [6, 4]: [3, 4], [12, 8]: [6, 8]][time] ?? time }
    static func hasDrums(_ time: [Int]) -> Bool { all.contains { !$0.drums.isEmpty && $0.suits(counted(time)) } }

    /// The style whose drums a band has for a tune: the one of which it is a song, else one under which it is filed; else swing, or where it is not swung pop,
    /// because most of the standards that are not swung are ballads.
    static func drummed(_ tune: Tune, _ time: [Int], isSwung: Bool) -> Style? {
        let all = Style.all.filter { !$0.drums.isEmpty && $0.suits(time) }, own = all.filter { $0.isSwung == isSwung }
        return own.first { $0.songs.contains(tune.title) } ?? own.first { $0.has(tune) } ?? own.first { !$0.tags.isDisjoint(with: tune.styles) } ?? own.first { $0.kind == (isSwung ? .swing : .pop) } ?? all.first
    }
}

// MARK: Which style someone plays

extension Style {
    /// A moment in which keys were struck: in ticks as it sounds, with a note of the bass, with a chord; nil where that cannot be told.
    struct Struck: Equatable { let at: Double, isLow: Bool?, isHigh: Bool? }

    /// The keys as moments: those within 60 ms are one. Below F3 the lowest one is the bass; three together are a chord wherever they lie; one or two in the middle
    /// can be either. `second`: ticks in one.
    static func moments(_ keys: [(key: Int, on: Double)], second: Double) -> [Struck] {
        var groups: [[(key: Int, on: Double)]] = []
        for own in keys.sorted(by: { $0.on < $1.on }) {
            if let first = groups.last?.first, own.on - first.on < 0.06 * second { groups[groups.count - 1].append(own) } else { groups.append([own]) }
        }
        return groups.map { group in
            let low = group.map(\.key).min()!, top = group.map(\.key).max()!, isChord = group.count > 2
            return Struck(at: group[0].on, isLow: low < 53 ? true : isChord || low >= 68 ? false : nil, isHigh: isChord || top >= 68 ? true : top < 53 ? false : nil)
        }
    }

    /// The rhythms of its kind in a metre, each hand by itself, with its own first; only those in which the player has the bass.
    static func rhythms(_ kind: Kind, in metre: Metre = .four) -> [(style: Style, right: String, left: String)] {
        all.filter { $0.kind == kind && $0.metre == metre }.flatMap { own in [(own, own.right, own.left == "walk" ? "1---1---1---1---" : own.left)] + own.others.map { (own, $0.right, $0.left) } }.filter { !$0.left.isEmpty }
    }

    /// How near some bars come to a rhythm, 0 to 1: strokes that are where it has them, with the right part, among all that were played and all that it has. A stroke that is half of `slack` off counts less, down to a half: so swung eighths are told from even ones.
    /// `swing`: the part of a beat that the first of two eighths has. `slack`: so many ticks early or late are the same moment.
    private static func likeness(_ struck: [[Struck]], _ right: String, _ left: String, swing: Double, slack: Double, from phase: Int) -> Double {
        var found = 0.0, all = 0.0
        for (bar, own) in struck.enumerated() {
            let highs = strokes(right, bar: bar + phase).map(\.at), lows = strokes(left, bar: bar + phase).map(\.at), rolling = right.contains("b")
            var open = Set(highs + lows)
            all += Double(open.count)
            for one in own {
                all += 1
                let near = open.map { place -> (place: Int, far: Double) in
                    let tick = Double(120 * place), even = tick.truncatingRemainder(dividingBy: 480) == 240
                    return (place, abs(one.at - (even ? tick - 240 + 480 * swing : tick)))
                }.min { $0.far < $1.far }
                guard let near, near.far <= slack else { continue }
                open.remove(near.place)
                let isLow = one.isLow.map { $0 == lows.contains(near.place) } ?? true, isHigh = rolling || one.isHigh.map { $0 == highs.contains(near.place) } ?? true
                found += (near.far <= slack / 2 ? 1 : 1.5 - near.far / slack) * ((isLow ? 1 : 0) + (isHigh ? 1 : 0))
            }
        }
        return all == 0 ? 0 : found / all
    }

    /// How near what was played comes to each kind, bar by bar; the best of its rhythms counts for the whole stretch. `swing` as the tempo has it.
    static func heard(_ struck: [[Struck]], in metre: Metre = .four, swing: Double, slack: Double) -> [Kind: (whole: Double, bars: [Double])] {
        var out: [Kind: (whole: Double, bars: [Double])] = [:]
        for kind in Kind.heard(in: metre) {
            for (style, right, left) in rhythms(kind, in: metre) {
                for phase in 0..<max(1, right.split(separator: "|").count) {
                    let share = style.isSwung ? swing : 0.5, whole = likeness(struck, right, left, swing: share, slack: slack, from: phase)
                    if whole > out[kind]?.whole ?? -1 { out[kind] = (whole, struck.indices.map { likeness([struck[$0]], right, left, swing: share, slack: slack, from: phase + $0) }) }
                }
            }
        }
        return out
    }

    /// From so much on a rhythm is one of a kind. Who plays one with each stroke up to 40 ms off and one in twenty left out comes to 0.85 at least (tools/check-styles.swift).
    static let least = 0.75
    /// And another kind may come nearer to it by less than this.
    static let margin = 0.05
}
