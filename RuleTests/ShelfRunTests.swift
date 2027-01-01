import Foundation
import Testing

/// Whole runs of the shelf: books, contents pages, the search, the list of pieces and the user's own list, each with made-up input of every kind it knows. What the user would get of it is written down and compared with what stands in RuleTests/Runs/, as in RunTests.
/// Composers and pieces are made up here; a name that the app itself knows by heart (an editor, whose numbers begin with BWV) is used where its rule is about that name.
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct ShelfRunTests {
    init() {
        begin()
        Scores.none()
        Today.held = Self.noon
        (Log.on, Log.lines) = (true, [])
    }
    /// A Friday at noon.
    private static let noon = Date(timeIntervalSince1970: 1_793_966_400)
    private let root = scratch.appending(path: UUID().uuidString)

    // MARK: The list of pieces

    /// Name; given names; born; died; other names.
    private static let people = """
        Bach; Johann Sebastian; 1685; 1750
        Bach; Carl Philipp Emanuel; 1714; 1788
        Handel; George Frideric; 1685; 1759; Händel
        Haydn; Joseph; 1732; 1809
        Buxtehude
        Veldmann; Friedrich; 1810; 1849; Veldeman
        Corvin; Anna; 1870; 1930
        Corvin; Peter; 1840; 1901
        Scriabin; Alexander; 1872; 1915
        Rose; Clara; 1901; 1985
        Tal; E.
        Vega de la Torre; Luis; 1867; 1916
        Saint Amand; Paul; 1835; 1921
        Folk song
        Lindqvist; Josefin
        Marlow; Charles; 1926; 1991
        Marlow; Milton; 1930
        Mozart; Wolfgang Amadeus; 1756; 1791
        Brandt; Hugo; 1833; 1897; Brand, Brandtner
        O'Neil; Sean; 1950; 2010
        Zimmerli; Karl-Heinz; 1790; 1857
        """
    /// Composer | id | title | number | the set it belongs to | other titles | in how many lists.
    private static let works = """
        0|inv1|Invention in C major|BWV 772–786 No. 1|Two-part Inventions||6
        0|inv8|Invention in F major|BWV 772–786 No. 8|Two-part Inventions||7
        0|inv|Two-part Inventions|BWV 772–786||Inventionen|5
        0|wtc1|Prelude and Fugue in C major|BWV 846|The Well-Tempered Clavier|First Prelude|9
        0|wtc2|Prelude and Fugue in C minor|BWV 847|The Well-Tempered Clavier||8
        0|wtc3|Prelude and Fugue in C-sharp major|BWV 848|The Well-Tempered Clavier||3
        0|wtc24|Prelude and Fugue in B minor|BWV 869|The Well-Tempered Clavier||3
        0|par1|Partita No. 1 in B-flat major|BWV 825|||5
        0|par1-m1|Praeludium|BWV 825, mvt 1|||2
        0|par1-m2|Allemande|BWV 825, mvt 2|||2
        0|par1-m5|Menuet I & II|BWV 825, mvt 5|||1
        0|par1-m6|Gigue|BWV 825, mvt 6|||4
        0|men114|Minuet in G major|BWV Anh. 114|Notebook for Anna||9
        0|men115|Minuet in G minor|BWV Anh. 115|Notebook for Anna||8
        0|mus|Musette in D major|BWV Anh. 126|Notebook for Anna||6
        0|pre999|Prelude in C minor|BWV 999|||4
        0|air|Air on a string|||Aria|3
        1|solf|Solfeggio in C minor|H. 220, Wq. 117:2||Solfeggietto|8
        1|cson|Sonata in F minor|H. 173|||2
        2|hsar|Sarabande in D minor|HWV 437|||5
        2|hpas|Passacaglia in G minor|HWV 432|||5
        2|hbou|Bourrée in G major|||Bourree|2
        2|hbou2|Bourrée in D minor||||2
        2|hbou3|Bourrée in F major|HWV 500|||2
        3|hay34|Sonata in E minor|Hob. XVI:34|||7
        3|hay34-m1|Presto|Hob. XVI:34, mvt 1|||2
        3|hay34-m2|Adagio|Hob. XVI:34, mvt 2|||2
        3|hay34-m3|Vivace molto|Hob. XVI:34, mvt 3|||3
        3|hay35|Sonata in C major|Hob. XVI:35|||8
        3|hayes|Sonata in E-flat major|Hob. XVI:es2|||2
        3|haydv|Divertimento in F major|Hob. XVIIa:1||Teacher and pupil|2
        3|hayd9|German Dance in D major|Hob. IX:22/2|Dances||3
        4|bux|Courante in A minor|BuxWV 226|||2
        6|gard|Album for the Garden|Op. 39||Gartenalbum|9
        6|gard1|Morning Prayer|Op. 39 No. 1|Album for the Garden|Morgengebet|6
        6|gard2|The Wooden Rider|Op. 39 No. 2|Album for the Garden||5
        6|gard3|March|Op. 39 No. 3|Album for the Garden||4
        6|gard4|Sweet Evening|Op. 39 No. 4|Album for the Garden|Süßer Abend|8
        6|gard5|Old French Song|Op. 39 No. 5|Album for the Garden||7
        6|gard6|Polka|Op. 39 No. 6|Album for the Garden||3
        6|gard10|Mazurka in D minor|Op. 39 No. 10|Album for the Garden||3
        6|gard12|The Farmer plays|Op. 39 No. 12|Album for the Garden||2
        6|river|Scenes from the River|Op. 15|||6
        6|river1|Of Distant Boats|Op. 15 No. 1|Scenes from the River||8
        6|river7|Reverie|Op. 15 No. 7|Scenes from the River|Träumerei|9
        6|stud|25 Easy Studies|Op. 100||25 leichte Etüden|9
        6|stud2|Arabesque|Op. 100 No. 2|25 Easy Studies||9
        6|stud15|Ballade|Op. 100 No. 15|25 Easy Studies||7
        6|stud25|The Lady on Horseback|Op. 100 No. 25|25 Easy Studies||6
        6|lant|Lantern Song|||Laternenlied|4
        6|bells|Evening Bells|Op. 47|||3
        6|bells-arr-1|Evening Bells for small hands|Op. 47|||2
        6|ware|Les vents du courroux||||2
        6|march|Four Marches|Op. 76|||2
        6|march1|March|Op. 76 No. 1|Four Marches||2
        6|march2|March in E-flat major|Op. 76 No. 2|Four Marches||2
        6|cson1|Sonata in F minor|Op. 2 No. 1|||6
        6|cson1-m1|Allegro|Op. 2 No. 1, mvt 1|||3
        6|cson1-m2|Adagio|Op. 2 No. 1, mvt 2|||3
        6|cson1-m3|Menuetto: Allegretto|Op. 2 No. 1, mvt 3|||1
        6|cson1-m4|Prestissimo|Op. 2 No. 1, mvt 4|||1
        6|cson13|Sonata in C minor|Op. 13||Sonate pathétique, Grande Sonate|9
        6|cson13-m1|Grave – Allegro di molto|Op. 13, mvt 1|||4
        6|cson13-m2|Adagio cantabile|Op. 13, mvt 2|||8
        6|cson13-m3|Rondo: Allegro|Op. 13, mvt 3|||4
        6|cson28|Sonata in D major|Op. 28|||3
        6|violin|Romance for violin and piano|Op. 11|||1
        6|waltz|Waltz in A minor|WoO 7|||5
        6|waltz2|Waltz in E minor|WoO 8|||5
        7|pbal|Ballade in D minor|Op. 10 No. 1|Four Ballades||4
        7|pint|Intermezzo in A major|Op. 118 No. 2|Six Pieces||9
        7|pintset|Six Pieces|Op. 118|||5
        7|plull|Lullaby|Op. 49 No. 4||Wiegenlied|7
        7|ptune|Lantern Song|||From the old town|2
        8|sc8|Etude in D-sharp minor|Op. 8 No. 12|Twelve Etudes||8
        8|sc11|Prelude in B major|Op. 11 No. 11|24 Preludes||5
        9|rtoy|The Toy Box|||Toys|3
        9|rwalk|A giddy walk|Op. 3|||4
        10|tal1|Winter Morning|Op. 1 No. 1|Two Winter Pieces||2
        10|tal2|Winter Evening|Op. 1 No. 2|Two Winter Pieces||2
        11|vega|Tango in D|Op. 165 No. 2|España||6
        12|swan|The Heron|||Le Héron|5
        13|folk|Over the Hills||||3
        14|li1|Impromptu in G-flat major|D 899, Op. 90 No. 3|Impromptus||9
        14|li2|Impromptu in A-flat major|D 899, Op. 90 No. 4|Impromptus||8
        14|limom|Moment musical in F minor|D 780, Op. 94 No. 3|Six moments musicaux||7
        14|liw1|Waltz in B minor|D 145, Op. 18 No. 6|||5
        14|liw365|36 Original Dances|D 365|||2
        14|li960|Sonata in B-flat major|D 960|||6
        15|blue|Blue in Green||||7
        15|free|All Blues||||2
        15|brown|Sweet Georgia Brown||||3
        16|milt|Freddie Freeloader (arrangement)||||3
        17|mo330|Sonata in C major|K. 330|||7
        17|mo330-m1|Allegro moderato|K. 330, mvt 1|||3
        17|mo330-m2|Andante cantabile|K. 330, mvt 2|||3
        17|mo331|Sonata in A major|K. 331|||9
        17|mo331-m1|Andante grazioso|K. 331, mvt 1|||4
        17|mo331-m3|Rondo alla Turca|K. 331, mvt 3||Turkish March|9
        17|mo394|Prelude and Fugue in C major|K. 394|||1
        17|mo15|Piece in C major|K. 15 No. 1|London Notebook||1
        17|mo15b|Piece in F major|K. 15 No. 2|London Notebook||1
        17|mo2|Minuet in F major|K. 2|||7
        18|brw|Waltz in A-flat major|Op. 39 No. 15|Sixteen Waltzes||8
        18|brr|Rhapsody in G minor|Op. 79 No. 2|Two Rhapsodies||8
        18|brh|Hungarian Dance No. 5 in F-sharp minor|WoO 1 No. 5|21 Hungarian Dances||7
        18|brh1|Hungarian Dance No. 1 in G minor|WoO 1 No. 1|21 Hungarian Dances||3
        18|brh6|Hungarian Dance No. 6 in D-flat major|WoO 1 No. 6|21 Hungarian Dances||3
        18|brhs|21 Hungarian Dances|WoO 1|||4
        19|sean|The Harbour Light|||Solas an Chuain|3
        20|czw|Practical Exercises|Op. 599||Erster Lehrmeister|8
        20|cz299|School of Velocity|Op. 299|||7
        20|cz299-1|Exercise No. 1|Op. 299 No. 1|School of Velocity||2
        20|cz849|30 Studies of Technique|Op. 849|||6
        """
    /// The one of whom there are many works: nocturnes, preludes, etudes, mazurkas and a sonata, by their numbers.
    private static let many: [[String: Any]] = {
        let keys = ["C major", "A minor", "G major", "E minor", "D major", "B minor", "A major", "F-sharp minor", "E major", "C-sharp minor", "B major", "G-sharp minor", "F-sharp major", "E-flat minor", "D-flat major", "B-flat minor", "A-flat major", "F minor", "E-flat major", "C minor", "B-flat major", "G minor", "F major", "D minor"]
        func set(_ kind: String, _ opus: Int, _ count: Int, _ of: String, _ shift: Int = 0) -> [[String: Any]] {
            (1...count).map { ["id": "v\(opus)-\($0)", "c": 5, "t": "\(kind) in \(keys[($0 * 7 + shift - 7) % 24])", "n": "Op. \(opus) No. \($0)", "of": of, "lists": $0 % 9 + 1, "play": Double($0 % 7) + 3] }
        }
        return set("Nocturne", 9, 3, "Three Nocturnes", 4) + set("Nocturne", 27, 2, "Two Nocturnes") + set("Prelude", 28, 24, "24 Preludes") + set("Etude", 10, 12, "Twelve Etudes") + set("Etude", 25, 12, "Twelve Etudes", 3) + set("Mazurka", 7, 5, "Five Mazurkas", 9)
            + [["id": "v28", "c": 5, "t": "24 Preludes", "n": "Op. 28", "lists": 6], ["id": "v10", "c": 5, "t": "Twelve Etudes", "n": "Op. 10", "lists": 4], ["id": "v35", "c": 5, "t": "Sonata in B-flat minor", "n": "Op. 35", "lists": 7, "also": ["Funeral March Sonata"]],
               ["id": "v35-m1", "c": 5, "t": "Grave – Doppio movimento", "n": "Op. 35, mvt 1", "lists": 1], ["id": "v35-m3", "c": 5, "t": "Marche funèbre", "n": "Op. 35, mvt 3", "lists": 4], ["id": "v23", "c": 5, "t": "Ballade No. 1 in G minor", "n": "Op. 23", "lists": 9],
               ["id": "vfan", "c": 5, "t": "Fantaisie-Impromptu", "n": "Op. 66", "lists": 9], ["id": "vwa", "c": 5, "t": "Waltz in A minor", "n": "B. 150, KK IVb/11", "lists": 9], ["id": "vwb", "c": 5, "t": "Waltz in D-flat major", "n": "Op. 64 No. 1", "also": ["Minute Waltz"], "of": "Three Waltzes", "lists": 9]]
    }()
    private static func list() -> PieceList {
        let composers = people.split(separator: "\n").map { line -> [String: Any] in
            let own = line.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
            var row: [String: Any] = ["name": own[0]]
            if own.count > 1 { row["given"] = own[1] }
            if own.count > 2 { row["born"] = Int(own[2]) }
            if own.count > 3 { row["died"] = Int(own[3]) }
            if own.count > 4 { row["also"] = own[4].components(separatedBy: ", ") }
            return row
        }
        let rows = works.split(separator: "\n").map { line -> [String: Any] in
            let own = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            var row: [String: Any] = ["id": own[1], "c": Int(own[0])!, "t": own[2], "lists": Int(own[6])!, "play": Double(own[1].count)]
            if !own[3].isEmpty { row["n"] = own[3] }
            if !own[4].isEmpty { row["of"] = own[4] }
            if !own[5].isEmpty { row["also"] = own[5].components(separatedBy: ", ") }
            return row
        }
        return made(composers: composers, works: rows + many)
    }

    // MARK: What a line of contents means

    /// Lines of contents pages as books print them: with and without the composer, the number written in every way, one number or several, a part of a work, a key, a name alone. The number before them is the composer of the book.
    private static let lines: [Int: String] = [
        -1: """
            Veldmann: Nocturne op. 9,2
            Veldmann, Nocturne in E-flat major
            Nocturne op. 9 no. 2 (Veldmann)
            Nocturne op. 9 no. 2 / Veldmann
            F. Veldmann: Prelude op. 28/4
            Friedrich Veldmann: Prelude in E minor
            Veldmann: Prelude in E minor, op. 28
            Veldmann: Waltz in A minor
            Veldman: Waltz in D flat
            Morning Prayer (Album for the Garden, op. 39)
            Corvin: Morning Prayer (Album for the Garden, op. 39)
            Anna Corvin: Morning Prayer
            Peter Corvin: Morning Prayer
            P. Corvin: Lantern Song
            A. Corvin: Lantern Song
            Corvin: Lantern Song
            Corvin: Lullaby
            Lantern Song
            Evening Bells
            The Wooden Rider
            Arabesque, op. 100 no. 2
            Arabesque, op. 39 no. 2
            Something, op. 39 no. 15
            Waltz, op. 39 no. 15
            A giddy walk
            A giddy walk, Op. 3
            The Toy Box
            Clara Rose: The Toy Box
            Rose: The Toy Box
            The last Rose: The Toy Box
            Winter Morning
            E. Tal: Winter Morning
            Tal: Winter Morning
            Luis Vega de la Torre: Tango in D
            de la Torre: Tango
            Torre: Tango in D major, op. 165 no. 2
            Saint Amand: The Heron
            Amand: The Heron
            Paul Saint-Amand, Le Héron
            Folk song: Over the Hills
            Over the Hills
            Miles Marlow: Blue in Green
            Charles Marlow: Blue in Green
            C. Marlow: Blue in Green
            Marlow: Blue in Green
            Charlie Marlow: Blue and Green Day
            Miles Marlow: Freddie Freeloader
            Milton Marlow: Freddie Freeloader
            attrib. Marlow: Freddie Freeloader
            Miles Marlow & Bill Stone: Freddie Freeloader
            Miles Marlow: All Blues
            Marlow: Sweet Georgia Bright
            Marlow: Sweet Georgia Brown / Over the Rainbow
            Skrâbin: Etude op. 8 no. 12
            Skrjabin, Alexander: Prelude op. 11 no. 11
            Händel: Sarabande in d-Moll
            Haendel: Sarabande HWV 437
            Sean O'Neil: The Harbour Light
            O'Neil: Harbour Light
            Bach: Minuet in G
            C.P.E. Bach: Solfeggietto
            J.S. Bach: Invention no. 8
            Carl Philipp Emanuel Bach: Sonata in F minor
            BWV 846
            Prelude, BWV 846
            BWV Anh. 114
            Minuet, BWV Anh. 114
            Hob. XVI:34
            HWV 437
            BuxWV 226
            K. 330
            Rondo alla Turca, K. 331
            Hungarian Dance no. 5
            Hungarian Dance no. 5, Brandt
            Brandtner: Rhapsody op. 79 no. 2
            An unknown tune
            Sonata
            Sonata in G
            March
            12

            """,
        0: """
            BWV 846-869
            BWV 846-BWV 848
            BWV 846-48
            BWV 846–7
            BWV 846 to 847
            BWV 846 bis 847
            BWV 846 & 847
            BWV 846, 847, 848
            BWV 846; 847
            BWV 846 und BWV 869
            BWV 846a
            BWV 12-900
            BWV 772-786
            BWV 772
            BWV 779
            BWV 787
            BWV 772-786 no. 8
            Two-part Inventions
            Invention no. 8 in F major
            Invention in F
            Invention 1
            Inventions
            15 Inventions, BWV 772-786
            The Well-Tempered Clavier
            The Well-Tempered Clavier, selections
            Prelude and Fugue in C
            Prelude & Fugue in C sharp
            Präludium und Fuge c-Moll
            Prelude in C minor
            Prelude in C minor, BWV 999
            Prelude in B minor
            Partita no. 1
            Partita no. 1, BWV 825
            Gigue from Partita no. 1, BWV 825
            Gigue from Partita BWV 825
            Gigue aus der Partita Nr. 1
            Menuet I (from Partita BWV 825)
            Partita BWV 825 (II)
            Partita BWV 825 (II: Allemande)
            Partita BWV 825, 2nd movement
            Partita BWV 825, sixth movement
            Partita BWV 825, 1. Satz
            Partita BWV 825 : erster Satz
            Partita BWV 825, excerpts
            Gigue
            Allemande
            Minuet in G
            Minuet in G minor
            Menuett G-dur BWV Anh. 114
            Menuet, BWV Anh 114-115
            Menuet, BWV Anhang 126
            Musette, BWV App. 126
            Musette in D, BWV Anh. II 126
            Musette
            Air on a string
            Air
            Aria
            Sarabande
            """,
        3: """
            Sonata Hob. XVI:34
            Sonata Hob. XVI/34
            Sonata Hob. XVI, 34
            Sonata Hob. XVI No. 34
            Sonata Hob. 16:34
            Sonata H. XVI:34
            Sonata H XVI 34
            Hob. XVI:34-35
            Hob. XVI:34, 35
            Hob. XVI
            Hob
            Sonata Hob. XVI:es2
            Sonata in Es Hob. XVI:Es2
            Hob. XVIIa:1
            Hob. XVIIa: 1
            Hob. XVII a:1
            German Dance Hob. IX:22 no. 2
            German Dance Hob. IX:22/2
            Sonata in E minor
            Sonata e-Moll
            Sonata in C
            Presto
            Adagio from Sonata Hob. XVI:34
            Finale from Sonata Hob. XVI:34
            Vivace molto
            Teacher and pupil
            """,
        5: """
            Op. 9 No. 1
            op.9/2
            Op. 9,2
            Op. 9, 2
            Op. 9 Nos. 1, 2 & 3
            op. 9 no 1-3
            op. 9 Nr.1 bis 3
            op. 9 no. 1 and 3
            op. 9 n° 2
            op. 9 numero 2
            op. 9 to 27
            op. 9 through 10
            Op. 9 bis op. 10
            Opus 9 Nr. 2
            Oeuvre 9 no. 2
            Œuvre 9 no. 2
            op. posth. no. 2
            op. posthumous 66
            op. posth. 66
            Op. Nr. 9
            Op. 9 posth
            op. 27, 28
            op. 27 u. 28
            op. 9 op. 27
            op. 9, 3 pieces
            op. 9, 2 for piano
            op. 10 book 1 no. 2
            op. 10 vol. 1 no. 2
            op. 10 vol 1 no 2
            op. 10 heft 1 nr 2
            op. 10 no. 2, 5
            op. 10 no. 2, 5, 9 and 12
            op. 10 no. 2, 5 etudes
            op. 28 no. 4-7
            op. 28 no. 24-4
            op. 28 no 4, 6, 7, 20
            Prelude op. 28 no. 99
            Prelude in E minor, op. 28
            Prelude in E minor
            Prelude e-moll
            Prelude in E
            Prelude in D flat
            Prelude in Des-dur
            Prelude in B flat major
            Prelude B-dur
            Prelude h-moll
            Prelude cis-moll
            Prelude in C#
            Prelude in A♭ major
            Prelude in F♯ minor
            Praeludium op. 28, 15
            24 Preludes
            Preludes op. 28
            Nocturnes
            Nocturnes op. 9
            Nocturne
            Nocturne in E flat
            Nocturne (Es-dur)
            Three Nocturnes, op. 9
            12 Etudes, op. 10
            Etudes op. 10 and op. 25
            Etudes op. 10 & 25
            Etudes op. 10, 25
            Mazurka op. 7 no. 1
            Mazurkas, op. 7
            Sonata op. 35
            Sonata in B flat minor
            Marche funèbre
            Marche funebre from Sonata op. 35
            Funeral March (from Sonata op. 35)
            Funeral March Sonata
            Movement from Sonata op. 35
            Third movement from Sonata op. 35
            Sonata op. 35, 3rd movement
            Sonata op. 35, mvt 3
            Sonata op. 35 (III)
            Sonata op. 35 (III: Marche funèbre)
            Sonata op. 35 (IV)
            Theme from Sonata op. 35
            Ballade no. 1
            Ballade in G minor
            Ballade
            Fantaisie-Impromptu
            Fantasie Impromptu op. 66
            Impromptu
            Minute Waltz
            Waltz "Minute"
            Waltz in A minor
            Waltz in A minor, B. 150
            Valse la mineur
            Waltz in D flat
            Waltzes
            Waltz
            Polonaise
            Polonaise op. 40 no. 1
            no. 2 from Nocturnes, op. 9
            No. 2 in E flat from Nocturnes, op. 9
            no. 2 of op. 9
            Veldmann: Nocturne
            Veldmann: 2
            """,
        6: """
            Album for the Garden
            Album for the Garden, op. 39
            Album for the Garden, selections
            Gartenalbum op. 39
            From Album for the Garden
            Morning Prayer
            Morning Prayer, op. 39
            Morning Prayer, op. 39 no. 1
            Morning Prayer (Album for the Garden, op. 39)
            Morning Prayer from op. 39
            Morgengebet
            Morning
            Evening Prayer
            No. 10 from Album for the Garden, op. 39
            No. 4 (Sweet Evening) from Album for the Garden, op. 39
            Mazurka from Album for the Garden op. 39
            March op. 39
            March (Album for the Garden, op. 39)
            March
            Four Marches op. 76
            March op. 76
            March in E flat, op. 76
            Sweet evening
            Süßer Abend
            Old French Song
            French Song
            Polka
            The Farmer plays
            The Farmer plays his song
            The happy Farmer
            Scenes from the River op. 15
            Scenes from the River
            Of Distant Boats
            Reverie
            Träumerei
            Reverie (Scenes from the River)
            Reverie / Träumerei
            25 Easy Studies
            25 Easy Studies op. 100
            Studies op. 100
            Arabesque from 25 Easy Studies, op. 100 no. 2
            Arabesque
            Arabesque, op. 100
            Ballade
            The Lady on Horseback
            Lady on Horse
            Lantern Song
            Laternenlied
            Lantern
            Evening Bells
            Evening Bells, op. 47
            Evening Bells (arr.)
            Les vents du courrou
            Les vents
            Sonata op. 2 no. 1
            Sonata op. 2
            Adagio from the sonata op. 2 no. 1
            Adagio from Sonata op. 2 no. 1
            Adagio from the Sonata in F minor
            Minuet from Sonata op. 2 no. 1
            Sonata op. 2 no. 1, first movement
            Sonata op. 2 no. 1 (IV)
            Sonata op. 2 no. 1: Prestissimo
            Sonata pathétique
            Sonate pathétique op. 13
            Grande Sonate
            Adagio cantabile
            Adagio cantabile from op. 13
            Adagio
            Theme from Adagio cantabile (Sonata op. 13)
            Rondo
            Rondo from Sonata op. 13
            Sonata in C minor
            Sonata in C minor op. 13 and 28
            Sonatas
            Sonatas op. 2 to 28
            Sonatas op. 2 no. 1 - op. 28
            Waltz
            Waltz in E minor
            Waltz in E minor, WoO 8
            WoO 7, 8
            WoO 7 a
            WoO 7b
            Variations
            Romance
            Romance for violin and piano op. 11
            Opus 15 nr. 7
            op 15 no. 99
            op. 999
            (from) op. 15
            """,
        14: """
            Impromptu op. 90 no. 3
            Impromptu D 899
            Impromptu D. 899 no. 3
            Impromptus op. 90 no. 3 (D. 899)
            Impromptu in G flat
            Op. 18 No. 6 (D. 145)
            Waltz D. 145
            in D 899
            no. D 899
            d 899
            Moment musical op. 94 no. 3
            Moment musical no. 3
            Moments musicaux D 780
            Moments musicaux
            36 Dances D 365
            Dances D 365 no. 4
            Sonata D 960
            Sonata D. 960, D. 899
            Sonata
            """,
        17: """
            Sonata K. 330
            Sonata KV 330
            Sonata K 330 (300h)
            Sonata KV 330/300h
            Sonata KV 300h
            Sonata K. 330-331
            Sonata in C major, K. 330 (I)
            Sonata K. 330 (III: Rondo alla Turca)
            Sonata K. 331 (III: Rondo alla Turca)
            Rondo alla Turca
            Turkish March
            Rondo
            Rondo from Sonata K. 331
            Prelude and Fugue K. 394/383a
            K. 394 (383a)
            K. 15mm
            K. 15
            K. 15 no. 2
            K. 15a
            Minuet K. 2
            Minuet in F
            1st movement from Sonata K. 331
            1st and 2nd movement: K. 330 ; 3. Satz: KV 331
            KV 330 ; 3. Satz: KV 331
            KV 330, 331 und 2
            KV 1999
            k 330
            """,
        18: """
            Hungarian Dance no. 5
            Hungarian Dance
            Hungarian Dances
            21 Hungarian Dances
            Hungarian Dances WoO 1
            Hungarian Dances WoO 1 no. 1, 5, 6
            Hungarian Dance in F sharp minor
            Waltz op. 39
            Waltz in A flat op. 39
            Sixteen Waltzes
            Rhapsodies op. 79
            Two Rhapsodies op. 79
            """,
        20: """
            School of Velocity
            op. 299 no. 1
            op. 299
            Exercise no. 1
            Practical Exercises op. 599
            Erster Lehrmeister
            30 Studies
            Studies op. 299, 599, 849
            op. 299 - 849
            op. 200 - 950
            """]

    /// What the page of a book would show for each line.
    @Test(arguments: [-1, 0, 3, 5, 6, 14, 17, 18, 20]) func linesOfContents(_ composer: Int) throws {
        var run = WholeRun(hides: [root.path: "the folder"])
        let list = Self.list(), reader = BookReader(list, BookTable(packed(["publishers": [String](), "books": [[String: Any]](), "namesakes": ["Evening Bells"]])))
        for line in Self.lines[composer]!.split(separator: "\n").map(String.init) + [""] {
            run.say("“\(line)”: " + reader.line(line, composer < 0 ? nil : composer).map(\.id).joined(separator: " "))
            if composer >= 0 { run.say("    under any composer: " + reader.line(line).map(\.id).joined(separator: " ") + " · under another one: " + reader.line(line, composer == 6 ? 7 : 6).map(\.id).joined(separator: " ")) }
        }
        let names = [-1: "without a composer", 0: "Bach", 3: "Haydn", 5: "Veldmann", 6: "Corvin", 14: "Lindqvist", 17: "Mozart", 18: "Brandt", 20: "Zimmerli"]
        try run.compare("shelf lines \(names[composer]!)")
    }

    // MARK: Books

    private struct Row { let title: String, composer: String, lines: [String]; var publisher = 0, edition = "", why: String?; init(_ title: String, _ composer: String = "", _ lines: [String] = [], publisher: Int = 0, edition: String = "", why: String? = nil) { (self.title, self.composer, self.lines, self.publisher, self.edition, self.why) = (title, composer, lines, publisher, edition, why) } }
    private static let publishers = ["North Press", "Hal Leonard", "Verlag Ost", ""]
    private static func table(_ rows: [Row], given: [String] = [], from first: Int = 1001) -> BookTable {
        BookTable(packed(["publishers": publishers, "given": given, "books": rows.enumerated().map { at, row in
            var out: [String: Any] = ["n": ["K-\(first + at)"], "p": row.publisher, "c": row.composer, "t": row.title, "l": row.lines]
            if !row.edition.isEmpty { out["e"] = row.edition }
            if let why = row.why { out["g"] = why }
            return out
        }]))
    }
    /// Titles and composers as catalogues and shops write them.
    private static let rows: [Row] = [
        Row("Nocturnes", "Friedrich Veldmann"), Row("Nocturnes op. 9", "Veldmann, Friedrich"), Row("NOCTURNES FOR THE PIANO", "VELDMANN  FRIEDRICH"), Row("Nocturnes / edited by Jan Ekier", "Veldmann, F."), Row("Nocturnes / hrsg. von Jemand", "Veldman, Fredrik"),
        Row("Nocturnes (Hal Leonard Piano Library)", "Veldmann"), Row("Nocturnes (North series)", "F. X. Veldmann"), Row("Nocturnes - Piano Solo", "Veldeman, Friedrich"), Row("Nocturnes, with CD", "Friedr. Veldmann"), Row("Nocturnes - Softcover - A Note", "Veldmann, Georg"),
        Row("Nocturnes With Online Audio", "Friederich Veldmann"), Row("Nocturnes® & Ballades", "Friedrich Veldmann"), Row("Sonatas 1 (v. 1)", "Anna Corvin"), Row("Sonatas, Volume 1 (vol. 1)", "Corvin, Anna"), Row("Miniatures op. 15, piano solo", "Corvin, A."),
        Row("Op. 28, piano solo", "Veldmann"), Row("CD", "Veldmann"), Row("Selected Nocturnes", "Veldmann"), Row("Complete Nocturnes", "Veldmann"), Row("Three Nocturnes", "Veldmann"), Row("Nocturnes, Volume 2", "Veldmann"), Row("2 Waltzes", "Anna Corvin"), Row("Waltzes", "Anna Corvin"),
        Row("Preludes op. 28", "Veldmann"), Row("24 Preludes", "Veldmann", ["Prelude op. 28 no. 1", "Prelude op. 28 no. 2"]), Row("Preludes op. 28", "Veldmann", ["Prelude op. 28 no. 1", "Prelude op. 28 no. 2", "An unknown prelude"]), Row("Preludes op. 28", "Veldmann", (1...20).map { "Prelude op. 28 no. \($0)" }),
        Row("Preludes op. 28", "Veldmann", ["Agitato", "Lento", "Vivace"]), Row("Preludes and Etudes op. 28 to 10", "Veldmann"), Row("Sonatas op. 2 to 28", "Anna Corvin"), Row("Works op. 2 to 28", "Anna Corvin"), Row("Album for the Garden op. 39", "Anna Corvin"), Row("Album for the Garden", "Anna Corvin"),
        Row("Album for the Garden", "Anna Corvin", ["Morning Prayer", "The Wooden Rider", "March", "Sweet Evening", "Nobody knows it"]), Row("Scenes from the River op. 15", "Anna Corvin", ["Scenes from the River op. 15", "Of Distant Boats", "Reverie"]),
        Row("Scenes from the River", "Corvin, Anna", ["Scenes from the River op. 15"]), Row("Evenings", "Corvin, Anna", ["Reverie op. 15", "Of Distant Boats from op. 15", "Reverie op. 15 no. 7", "Reverie op. 15 no. 7"]), Row("Four Marches op. 76", "Corvin, Anna", ["March op. 76"]),
        Row("Veldmann: Nocturnes", "Friedrich Veldmann"), Row("Veldmann -- Nocturnes", "Friedrich Veldmann"), Row("Veldmann -- Nocturnes", "Jan Ekier"), Row("Veldmann - Corvin - Brandt", "Friedrich Veldmann"), Row("Veldmann and his friends", "Friedrich Veldmann"), Row("Veldmann preludes for all", "Friedrich Veldmann"),
        Row("Veldmann", "Friedrich Veldmann"), Row("VELDMANN", "Friedrich Veldmann"), Row("Friedrich Veldmann: his best", ""), Row("The best of Friedrich Veldmann", "Willard Palmer"), Row("The best of Veldmann", ""), Row("The best of Corvin", ""), Row("Anna Corvin for beginners", ""), Row("Marlow and Veldmann", ""),
        Row("Hugo Brandt and Anna Corvin", ""), Row("Songs of Clara Rose", ""), Row("First Folk Song Book", ""), Row("Six Sonatinas", "Various"), Row("Sonatinen", "Divers compositeurs"), Row("Piano Pieces", "Hal Leonard Corp."), Row("Piano Pieces", "Somebody Unknown"), Row("PIANO PIECES", "SOMEBODY UNKNOWN"),
        Row("Two Evenings", "Somebody Unknown", ["Lantern Song", "Morning Prayer", "op. 39 no. 1"]), Row("Two Evenings", "Various", ["Lantern Song", "Morning Prayer", "op. 39 no. 1"]), Row("Two Evenings", "Hal Leonard Corporation", ["The Wooden Rider", "Something else"]),
        Row("Sonatina Album", "Zimmerli, Karl", ["Corvin: Morning Prayer", "Veldmann: Nocturne op. 9 no. 2", "Haydn: Sonata Hob. XVI:35", "School of Velocity"]), Row("Sonatina Album", "Anna Corvin", ["Corvin: Morning Prayer", "Lantern Song / Peter Corvin", "Of Distant Boats", "Reverie"]),
        Row("Notebook for Anna", "Johann Sebastian Bach", ["Minuet in G, BWV Anh. 114", "Minuet in G minor, BWV Anh. 115", "Sonata / C.P.E. Bach", "Solfeggietto (C.P.E. Bach)", "Musette in D"]), Row("Notebook for Anna", "Bach, Johann Christian", ["Minuet in G", "Solfeggietto"]),
        Row("Tunes", "", ["Polka [Anna Corvin]", "March op. 39 no. 3 [Anna Corvin]"]), Row("Tunes", "Anna Corvin", ["Polka [Anna Corvin]", "March op. 39 no. 3 [Anna Corvin]"]), Row("Tunes", "", ["Polka [Nobody here]", "March [Nobody here]"]), Row("Tunes", "", ["Polka [Anna Corvin]"]), Row("Tunes", "", ["Polka [Anna Corvin]", "March"]),
        Row("Ten Tunes", "", (1...10).map { "Tune \($0)" }), Row("Nine Tunes", "", (1...9).map { "Tune \($0)" }), Row("R&amp;B &quot;Tunes&quot; &#8211; for all", "", ["Rock &amp; Roll", "Nanny&#x2019;s song"]), Row("<Smyrne.>", "Anna Corvin"),
        Row("Etudes", "Skrâbin, Aleksandr", ["op. 8 no. 12"]), Row("Etudes", "Scriabine"), Row("Airs", "O'Neil, Sean", ["The Harbour Light"]), Row("Airs", "Oʹneil, S.", ["The Harbour Light"]), Row("Airs", "ONEIL SEAN"), Row("Tangos", "Vega de la Torre, L.", ["Tango in D"]), Row("Pieces", "Tal, E.", ["Winter Morning", "Winter Evening"]), Row("Pieces", "Tal, Emma"),
        Row("Smith's pieces", "Zimmerlin, Hans", ["School of Velocity"]), Row("25 Easy Studies op. 100", "Corvin, Annette", ["Arabesque"]), Row("25 Easy Studies op. 100, 2 15 25", "Peter Corvin"), Row("Album for the Garden op. 39", "Corvin, Xaver"), Row("Album for the Garden op. 39", "Xaver Corvin", ["Album for the Garden op. 39"]),
        // What the title counts.
        Row("17 well-known original pieces", "Anna Corvin", ["Scenes from the River op. 15", "Album for the Garden op. 39", "Lantern Song"]), Row("2 well-known original pieces", "Anna Corvin", ["Scenes from the River op. 15", "Lantern Song"]), Row("21 Hungarian Dances", "Hugo Brandt"), Row("21 Hungarian Dances, Volume 1", "Hugo Brandt"),
        Row("3 Hungarian Dances", "Hugo Brandt"), Row("4 Hungarian Dances", "Hugo Brandt", ["Hungarian Dances WoO 1"]), Row("51 Exercises and 3 Dances", "Hugo Brandt"), Row("Level 3 Hungarian Dances", "Hugo Brandt"), Row("Opus 21 Hungarian Dances", "Hugo Brandt"), Row("500 Hungarian Dances", "Hugo Brandt"), Row("1 Hungarian Dance", "Hugo Brandt"),
        Row("3 easy and very pretty Hungarian Dances", "Hugo Brandt"), Row("21 Ungarische Tänze", "Brandt, Hugo"), Row("Klavierstücke op. 118", "Peter Corvin"), Row("Klavierstücke op. 118", "Peter Corvin", ["Klavierstücke op. 118", "Intermezzo op. 118 no. 2"]),
        // What a line stands for.
        Row("Evenings", "Johann Sebastian Bach", ["Appendix: Ornamented versions", "Appendix: first version of BWV 825", "Anhang", "Contents", "Supplement", "Fragments", "Invention in F", "Invention 8, BWV 779a", "Invention 8 (ornamented) BWV 779a", "Fughetta BWV 779b"]),
        Row("Inventions", "Johann Sebastian Bach", ["Inventions", "Invention BWV 772", "Invention BWV 779"]), Row("Evenings", "Johann Sebastian Bach", ["Inventions BWV 772-786", "Invention BWV 772", "Invention BWV 779"]), Row("Evenings", "Johann Sebastian Bach", ["BWV 846-848", "BWV 846"]),
        Row("Evenings", "Mozart", ["1st and 2nd movement: K. 330; 3rd movement: K. 331", "K. 330", "Rondo alla Turca", "K. 15"]), Row("Evenings", "Friedrich Veldmann", ["Etudes: f minor ; A flat major", "Etudes ; Nothing", "Vogel op. 10", "Etudes op. 10", "Nocturnes op. 9", "Prelude op. 28 no. 4", "Prelude op. 28 no. 4", "Prelude in E minor"]),
        Row("Evenings", "Lindqvist", ["Impromptus op. 90", "Impromptu D 899 no. 3", "Moment musical"]), Row("Evenings", "Anna Corvin", ["Evening Bells", "Evening Bells for small hands", "Lantern Song", "Lantern Song (arr.)", "Sonata op. 13", "Adagio cantabile", "Sonata op. 2 no. 1", "Allegro from Sonata op. 2 no. 1", "Gartenalbum"]),
        Row("", "Anna Corvin"), Row("", ""), Row("Evenings", "", [""]), Row("Opus 9 No. 2 BWV 846 IV THE BEST OF", "Veldmann", publisher: 3), Row("OPUS 9 NO. 2 BWV 846 IV AND THE BEST OF ANNA", "", publisher: 3), Row("NOCTURNE", "VELDMANN", publisher: 3)]

    private func told(_ books: Books, _ id: String) -> String {
        guard let own = books[id] else { return "\(id) is not there" }
        let all = books.pieces(in: own)
        return "\(own.id) “\(own.name)” · \(own.detail)\(own.unsure.map { " · not certain: \($0)" } ?? "")\(own.isChosen == true ? " · chosen" : "")\(own.asked == nil ? "" : " · asked")\(books.isOpen(own) ? " · open" : "")\n"
            + books.contents(own).map { "    “\($0.text)”: \($0.works.map(\.id).joined(separator: " "))\n" }.joined() + "    shown: \(all.works.map(\.id).joined(separator: " ")) | \(all.others.joined(separator: " | ")) | \(all.count)"
    }

    /// Every book of the table taken in by its number: its names in order, what its lines mean, and how many pieces it has.
    @Test func booksOfTheTable() throws {
        var run = WholeRun(hides: [root.path: "the folder"])
        let books = Books(root, Self.list(), Self.table(Self.rows), Catalogues { _ in throw URLError(.notConnectedToInternet) })
        for at in Self.rows.indices {
            guard let own = books.add(number: "K-\(1001 + at)") else { run.say("no book \(at)"); continue }
            run.say("“\(Self.rows[at].title)” by “\(Self.rows[at].composer)”:\n  " + told(books, own.id))
        }
        run.say("\(books.all.count) books, \(books.pieces.count) pieces: " + books.pieces.sorted().joined(separator: " "))
        for id in ["v9-2", "gard1", "lant", "inv8", "rtoy"] { run.say("\(id) stands in " + books.names(with: id)) }
        try run.compare("shelf books of the table")
    }

    /// Pieces put in by hand and taken out again, lines taken out, another book chosen, a new table, a book taken away, and everything after a new start.
    @Test func aBookIsChanged() async throws {
        var run = WholeRun(hides: [root.path: "the folder"])
        let list = Self.list(), silent = Catalogues { _ in throw URLError(.notConnectedToInternet) }
        let rows = [Row("Evenings", "Anna Corvin", ["Album for the Garden op. 39", "Lantern Song", "Sonata op. 2 no. 1", "Evening Bells", "Nobody knows it", "Nobody knows it either"], edition: "NP 12", why: "by the order of the numbers"),
                    Row("Inventions", "Bach", ["BWV 772-786"], why: "by the order of the numbers"), Row("Nocturnes", "Veldmann", ["op. 9"], edition: "NP 14"), Row("Nocturnes", "Veldmann", ["op. 27"], publisher: 1), Row("", "Veldmann"), Row("Preludes", "Veldmann", edition: "NP 16")]
        let table = Self.table(rows, given: ["K-1002", "K-1003-R100", "K-4444"]), books = Books(root, list, table, silent)
        await books.ready()
        books.renew(table)
        run.say("the table gives " + books.all.map(\.id).joined(separator: " "))
        for number in ["K-1001", "k 1001", "K1002-R100", "K-1006", "9999", "", "978-0-7390-3687-7"] { run.say("added “\(number)”: " + (books.add(number: number)?.name ?? "nothing")) }
        await go(5) { books.asked.isEmpty }
        run.say("added “9999” as it is: " + (books.add(number: "9999", isAny: true)?.name ?? "nothing"))
        for id in books.all.map(\.id) { run.say(told(books, id)) }
        let first = "K1001", ids = books.all.map(\.id)
        func id(_ text: String) -> String { ids.first { BookNumber.plain($0) == text } ?? text }
        for (what, piece) in [("in or out", "rtoy"), ("in or out", "gard1"), ("out", "gard1"), ("out", "gard2"), ("in or out", "gard2"), ("out", "rtoy"), ("out", "bells"), ("out", "cson1"), ("out", "river7"), ("in or out", "lant"), ("out", "lant"), ("out", "lant")] {
            let work = try #require(list[piece])
            if what == "out" { books.takeOut(id(first), work) } else { books.change(id(first), work) }
            run.say("\(piece) \(what): " + told(books, id(first)))
            run.say("    it stands in “\(books.names(with: piece))”, \(books.books(with: piece).count) books")
        }
        for line in ["Nobody knows it", "Lantern Song", "not there"] { books.takeOut(id(first), line: line); run.say("without “\(line)”: " + told(books, id(first))) }
        for (own, other) in [("K1002", 0), ("K1003", 1)] {
            let others = books.others(than: try #require(books[id(own)]))
            run.say("\(own) may be " + others.map { "\($0.id) “\($0.title)”" }.joined(separator: ", "))
            if others.indices.contains(other) { books.fill(id(own), others[other]); run.say(told(books, id(own))) }
        }
        books.settle(id("K1006"))
        for missing in ["nobody"] { books.settle(missing); books.fill(missing, Book(id: "x")); books.takeOut(missing, line: "x"); books.takeOut(missing, try #require(list["lant"])); books.change(missing, try #require(list["lant"])) }
        books.remove(id("K1003"))
        run.say("left " + books.all.map(\.id).joined(separator: " "))
        run.files(root)
        var later = rows
        later[0] = Row("Evenings and Mornings", "Anna Corvin", ["Album for the Garden op. 39 no. 1-3"], edition: "NP 13"); later[1] = Row("Inventions", "Bach", ["BWV 772"]); later[5] = Row("Preludes", "Veldmann", ["op. 28 no. 1", "op. 28 no. 2"], edition: "NP 16")
        for (name, next) in [("the same table", table), ("a later table", Self.table(later, given: ["K-1003", "K-1004"])), ("and again", Self.table(later, given: ["K-1003", "K-1004"])), ("an empty one", Self.table([]))] {
            let again = Books(root, list, next, silent)
            await again.ready()
            again.renew(next)
            run.say("\(name): " + again.all.map { told(again, $0.id) }.joined(separator: "\n"))
            if name == "a later table" {
                again.take([Book(id: "own-1", title: "Songs of mine", composer: "Anna Corvin", byHand: ["lant"]), Book(id: "K1001", title: "An old one")])
                await Scores.until { Log.lines.contains { $0.contains("a new table") && $0.contains("1 given") } || true }
                run.say("out of a file: " + again.all.map(\.name).joined(separator: ", "))
            }
        }
        run.files(root)
        try run.compare("shelf a book is changed")
    }

    /// Numbers as they are typed or scanned, the search by words and by number, and what two books have in common.
    @Test func booksAreFound() async throws {
        var run = WholeRun(hides: [root.path: "the folder"])
        for text in ["978-0-7390-3687-7", "9780739036877", "0-7390-3687-3", "0739036873", "0-7390-3687-0", "0-8044-2957-X", "080442957X", "X804429570", "979-0-2018-0185-8", "M-2018-0185-8", "M 2018 0185 9", "9790201801858", "9770201801858", "9790201801859", "817388-R100", "817388 - R 20", "817388-R1", "0817388012345", "0123456789012", "123456789012", "KPSZ-0500", "ä 12", "", "9791234567896", "9780000000002"] {
            run.say("“\(text)”: read \(BookNumber.read(text) ?? "-"), compared as \(BookNumber.plain(text)), written \(BookNumber.written(BookNumber.plain(text))), edition \(BookNumber.edition(BookNumber.plain(text)) ?? "-")")
        }
        let rows = [Row("Nocturnes", "Friedrich Veldmann", ["op. 9 no. 1"], edition: "HN 185"), Row("Nocturnes and Ballades", "Friedrich Veldmann", ["op. 9 no. 1"], edition: "HN 1850"), Row("Nocturnes", "Friedrich Veldmann", publisher: 1), Row("Preludes", "Anna Corvin", edition: "NP 12", why: "open"), Row("Pieces 12", "Anna Corvin", edition: "NP 12"),
                    Row("Album", "Anna Corvin", ["Polka"]), Row("Album", "Anna Corvin", publisher: 2), Row("Album for the Garden", "", ["Polka"], publisher: 2), Row("", "Anna Corvin"), Row("Twelve", "Tal, E.", why: "open"), Row("Late Album", "E. Tal", publisher: 2, why: "open")]
        let table = Self.table(rows), books = Books(root, Self.list(), table, Catalogues { _ in throw URLError(.notConnectedToInternet) })
        for text in ["nocturnes", "noct veld", "veldmann nocturnes north", "HN 185", "hn185", "185", "1850", "979-0-2018-0185-8", "K-1003", "k1003", "K-1003-R200", "album", "album corvin", "12", "1", "NP 12", "garden polka", "xyz", "", "the", "9780739036877", "cor", "press 12"] {
            run.say("“\(text)”: " + table.search(text).map { "\($0.id) “\($0.title)” \($0.edition)" }.joined(separator: ", ") + " | at most two: " + table.search(text, most: 2).map(\.id).joined(separator: " ") + " | by its number \(table[text]?.id ?? "-")")
            run.say("    and as the page shows it: " + (await books.search(text)).map { "\($0.name) · \($0.detail)" }.joined(separator: ", "))
        }
        for book in table.books { run.say("\(book.id) may be \(table.others(than: book).map(\.id).joined(separator: " "))") }
        for (title, composer, publisher) in [("Nocturnes", "Veldmann, F.", "North Press"), ("Nocturnes North", "Friedrich Veldmann", "The North"), ("Nocturnes", "", "North Press"), ("Nocturnes", "Anna Corvin", "North Press"), ("Nocturnes and Ballades", "Veldmann", "North Press"), ("Ballades and Nocturnes", "Veldmann", "Press"), ("Album", "Corvin", "Hal Leonard"),
                                             ("Album", "Anna Corvin", "North Press"), ("Album for the Garden", "", "Verlag Ost"), ("Album for the Garden", "Tal", "Verlag Ost"), ("Album for the Garden", "Corvin", "Verlag Ost"), ("Album", "", "North Press"), ("Nocturnes", "Veldmann", "")] {
            run.say("“\(title)” by \(composer), \(publisher), is \(table.like(Book(id: "x", title: title, composer: composer, publisher: publisher))?.id ?? "none of them")")
        }
        for table in [BookTable(nil), BookTable(try Scores.file(Data("no table".utf8), "broken.list"))] { run.say("no table: \(table.books.count) books, “\(table.mark)”") }
        try run.compare("shelf books are found")
    }

    /// The camera over one book after the other: barcodes and print, in turn and together, and the time that goes by between two pictures.
    @Test func booksAreScanned() throws {
        var run = WholeRun()
        let known = ["817388": "817388", "817388-R100": "817388", "5012345678900": "K77"]
        enum Look { case codes([String]), print([String]) }
        let ways: [(String, [(Double, Look)])] = [
            ("an ISBN", [(0, .codes(["9780739036877"])), (1, .codes(["9780739036877"]))]), ("the shop's code alone", [(0, .codes(["4006680123456"])), (1, .print(["Nothing"])), (1.4, .print([])), (1.6, .print([])), (1.8, .print([])), (2, .codes(["4006680123456"])), (2.2, .print([])), (2.4, .print([])), (2.6, .print([])), (5, .codes(["4006680123456"]))]),
            ("the shop's code beside a number in print", [(0, .codes(["4006680123456"])), (0.5, .print(["ISBN 978-0-7390-3687-7"])), (9, .codes(["4006680123456"])), (9.2, .codes(["4006680123456", "9790201801858"]))]),
            ("both codes at once", [(0, .codes(["4006680123456", "9780739036877"])), (1, .codes(["4006680123456"])), (2, .codes(["12", "5012345678900"])), (3, .codes(["12"])), (4, .codes(["1234"])), (4.2, .codes(["5678"])), (4.3, .print(["9780739036877"]))]),
            ("print alone", [(0, .print(["ISBN 0-7390-3687-3"])), (1, .print(["ISBN 0-7390-3687-3"])), (2, .print(["ISBN 0-7390-3687-3"])), (7, .print(["ISBN 0-7390-3687-3"])), (12, .print(["ISMN M-2018-0185-8"])), (13, .print(["ISBN 0-7390-3687-3"])), (14, .print(["ISMN M-2018-0185-8"])), (15, .print(["ISMN M-2018-0185-8"]))]),
            ("two numbers in print", [(0, .print(["ISBN 0-7390-3687-3", "ISMN M-2018-0185-8"])), (1, .print(["ISBN 0-7390-3687-3", "ISMN M-2018-0185-8"]))]),
            ("the publisher's number", [(0, .print(["817388", "817388-R100"])), (1, .print(["817388-R100"])), (2, .print(["817388", "5012345678900"])), (3, .print(["817388", "5012345678900"])), (4, .codes(["998877"])), (4.5, .print(["817388"])), (5, .print(["the 817388"])), (5.5, .print(["12"]))]),
            ("unknown, then the number comes", [(0, .codes(["4006680123456"])), (0.5, .print([])), (1, .print([])), (1.3, .print([])), (1.4, .codes(["4006680123456"])), (1.6, .print([])), (1.7, .print([])), (1.9, .print(["ISBN 0-7390-3687-3"])), (3.5, .codes(["4006680123456"]))]),
            ("the code is gone too long", [(0, .codes(["4006680123456"])), (2, .print(["ISBN 0-7390-3687-3"])), (2.5, .codes(["4006680123456"])), (6, .codes(["4006680123456"])), (6.5, .print([])), (7.2, .print([])), (7.4, .print([])), (7.45, .print([])), (7.5, .print([]))])]
        for (name, looks) in ways {
            var scan = BookScan { known[$0] }
            run.say(name)
            for (at, look) in looks {
                let now = Self.noon.addingTimeInterval(at), found = switch look { case .codes(let all): scan.see(codes: all, now); case .print(let all): scan.see(print: all, now) }
                run.say("  \(at) \(look): \(found.map { "\($0)" } ?? "-")\(scan.isReading ? ", reading" : "")")
            }
        }
        for line in ["ISBN 0-7390-3687-3", "ISBN: 978-0-7390-3687-7", "ISBN-13: 978-0-7390-3687-7", "ISBN 10 0739036873", "ISBN O-7390-3687-3", "ISBN 0-7390-3687-0", "ISMN 979-0-2018-0185-8", "ISMN M-2018-0185-8", "M-2018-0185-8", "M 2018 0185 8", "XM-2018-0185-8", "979–0–2018–0185–8", "979-0-2018-0185-8 and more", "9 780739 036877", "9 780739 036877 >", "9 780739 036877 51295", "9 780739 036877 12", "9 7 8 0739036877", "19780739036877", "isbn 0 8044 2957 x", "ISBN 0-7390-3687-3 ISBN 0-8044-2957-X", "no number", "", "ISBN 97S-0-7390-3687-7", "ISBN I-2345-6789-X", "ISBN 1-2345-6789-X"] { run.say("“\(line)”: " + BookScan.numbers(line).joined(separator: " ")) }
        try run.compare("shelf books are scanned")
    }

    // MARK: Contents pages

    /// Words as they stand on a page: each line below the last one, "@0.5" goes on at the middle of the page, a line with nothing leaves a space. `size`: of the print.
    private static func page(_ text: String, size: Double = 0.014, step: Double = 0.02) -> [ContentsPage.Word] {
        var out: [ContentsPage.Word] = []
        for (row, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            var at = 0.06
            for part in line.split(separator: " ") {
                if part.hasPrefix("@"), let place = Double(part.dropFirst()) { at = place; continue }
                out.append(.init(text: String(part), left: at, right: at + 0.008 * Double(part.count), y: 0.05 + step * Double(row) + (row % 3 == 1 ? 0.001 : 0), height: size))
                at += 0.008 * Double(part.count + 1)
            }
        }
        return out
    }
    private static let contents: [(name: String, text: String)] = [
        ("the composer above", """
            CONTENTS
            @0.8 Page

            VELDMANN, FRIEDRICH (1810-1849)
            Nocturne in E-flat major, op. 9 no. 2 ........ @0.85 4
            Prelude in E minor, op. 28 no. 4 @0.85 8
            Mazurka op. 7 no. 1 @0.85 12

            CORVIN, ANNA (1870-1930)
            Morning Prayer @0.85 14
            Sweet Evening (from Album for the
            @0.08 Garden, op. 39) @0.85 16
            Reverie @0.85 18
            PASQUALLI, ERNESTO (BORN ABOUT 1580)
            Canzona @0.85 20
            (Italian, 1580-1620)
            The Romantic Period
            Hugo Brandt
            Hungarian Dance no. 5 @0.85 24
            Rhapsody, op. 79 no. 2 @0.85 128
            Preface
            © 1990 North Press Ltd.
            """),
        ("the composer behind", """
            Contents
            Nocturne in E-flat major, op. 9 no. 2 @0.6 Veldmann @0.85 4
            Morning Prayer @0.6 Corvin @0.85 8
            Hungarian Dance no. 5 @0.6 Hugo Brandt @0.85 12
            Berceuse @0.6 Kvostin @0.85 16
            Tarantella @0.6 Veldmanm @0.85 18
            Musette in D @0.6 J. S. Bach @0.85 20
            An Evening in
            @0.1 Town @0.6 Corvin @0.85 22
            Lantern Song @0.6 Corvin, Peter @0.85 24
            """),
        ("the composer below", """
            Nocturne in E-flat major, op. 9 no. 2 @0.85 4
            Prelude in E minor, op. 28 no. 4 @0.85 8
            Friedrich Veldmann
            Morning Prayer @0.85 14
            Sweet Evening @0.85 16
            Anna Corvin
            Hungarian Dance no. 5 @0.85 24
            Hugo Brandt
            """),
        ("the composer in front", """
            Table of Contents
            1. Veldmann: Nocturne op. 9 no. 2 @0.85 4
            2. Veldmann, F.: Prelude op. 28 no. 4 @0.85 8
            3. Corvin: Morning Prayer @0.85 14
            4. CORVIN / Sweet Evening @0.85 16
            5. KVOSTIN / Berceuse @0.85 18
            6. Kvostin, Pavel: Berceuse @0.85 19
            7. Legend @0.85 23
            8. Rose @0.85 24
            9. BRANDT, Hugo: Hungarian Dance no. 5 @0.85 25
            10. Brandt Rhapsody op. 79 no. 2 @0.85 26
            """),
        ("the page in front", """
            INDEX
            4 Nocturne in E-flat major, op. 9 no. 2
            8 Prelude in E minor, op. 28 no. 4
            12 March in E flat op. 76
            14 / Morning Prayer
            16 Sweet Evening
            Anna Corvin
            18 Reverie
            """),
        ("old print", """
            Veldmann, Nocturne Op. 9 No. I @0.85 I4
            Veldmann, Nocturne Op. 9 Nº 2 @0.85 l6
            Veldmann, Prelude Op. 28, N" 4 @0.85 2O
            Veldmann, Prelude " 28, " 20 @0.85 22
            Veldmann, Etude Op. I0, No. I2 @0.85 24 .
            Veldmann, Etude N? 5, Op. 10 @0.85 26
            Veldmann, Etude Op. 25 No. 1
            Veldmann, Etude Op. 25 No. 11 · · · · 28
            Veldmann, Mazurka Op. 7 No. O @0.85 30
            """),
        ("two columns", """
            @0.05 VELDMANN @0.55 CORVIN
            @0.05 Nocturne op. 9 no. 1 @0.42 2 @0.55 Morning Prayer @0.9 30
            @0.05 Nocturne op. 9 no. 2 @0.42 4 @0.55 The Wooden Rider @0.9 31
            @0.05 Nocturne op. 9 no. 3 @0.42 6 @0.55 Sweet Evening @0.9 32
            @0.05 Prelude op. 28 no. 1 @0.42 8 @0.55 Old French Song @0.9 33
            @0.05 Prelude op. 28 no. 2 @0.42 9 @0.55 Polka @0.9 34
            @0.05 Prelude op. 28 no. 3 @0.42 10 @0.55 Reverie @0.9 35
            @0.05 Prelude op. 28 no. 4 @0.42 11 @0.55 BRANDT
            @0.05 Mazurka op. 7 no. 1 @0.42 12 @0.55 Hungarian Dance no. 5 @0.9 36
            @0.05 Mazurka op. 7 no. 2 @0.42 13 @0.55 Hungarian Dance no. 6 @0.9 38
            """),
        ("three columns", """
            @0.03 Veldmann @0.36 Corvin @0.70 Brandt
            @0.03 Nocturne op. 9 no. 1 @0.27 2 @0.36 Morning Prayer @0.61 30 @0.70 Rhapsody op. 79 no. 2 @0.95 50
            @0.03 Nocturne op. 9 no. 2 @0.27 4 @0.36 Wooden Rider @0.61 31 @0.70 Dance WoO 1 no. 1 @0.95 52
            @0.03 Nocturne op. 9 no. 3 @0.27 6 @0.36 Sweet Evening @0.61 32 @0.70 Dance WoO 1 no. 5 @0.95 54
            @0.03 Prelude op. 28 no. 1 @0.27 8 @0.36 Old French Song @0.61 33 @0.70 Dance WoO 1 no. 6 @0.95 56
            @0.03 Prelude op. 28 no. 2 @0.27 9 @0.36 Polka @0.61 34 @0.70 Waltz op. 39 no. 15 @0.95 58
            @0.03 Prelude op. 28 no. 3 @0.27 10 @0.36 Reverie @0.61 35 @0.70 Waltz in A flat @0.95 59
            """),
        ("read across two columns", """
            Nocturne op. 9 no. 1 / 2 / Morning Prayer / 30
            Nocturne op. 9 no. 2 4 / 2. Sweet Evening 32
            Prelude op. 28 / 12 / Polka
            Prelude op. 28 no. 4 11
            Reverie 35
            """),
        ("between the music", """
            BWV 846
            Prelude and Fugue in C BWV 847
            Nocturne op. 9 no. 1
            Nocturne op. 9 no. 2
            fingered and explained
            Nocturne op. 9 no. 3
            Prelude op. 28 no. 1
            Prelude op. 28 no. 2
            Prelude op. 28 no. 3
            Prelude op. 28 no. 4
            how to practise it
            """),
        ("with grades", """
            Veldmann @0.3 Nocturne op. 9 no. 1 @0.7 a @0.85 2
            Veldmann @0.3 Nocturne op. 9 no. 2 @0.7 b @0.85 4
            Corvin @0.3 Morning Prayer @0.7 c @0.85 6
            A. Corvin @0.3 Reverie @0.7 B. @0.85 8
            Corvin @0.3 Allegro from Sonata op. 2 no. 1, @0.7 c @0.85 9
            @0.3 first movement
            Corvin @0.3 Sonata op. 13 @0.85 12
            """),
        ("names in many ways", """
            JOHANN FRIEDRICH VELDMANN
            Nocturne op. 9 no. 1 @0.85 2
            Veldman
            Nocturne op. 9 no. 2 @0.85 3
            C.P.E. BACH
            Solfeggietto @0.85 5
            Bach, Johann Sebastian
            Musette in D @0.85 6
            SEAN O'NEIL
            The Harbour Light @0.85 7
            Turini, F.
            Something @0.85 8
            A. B. C. D. E. F. CORVIN
            Polka @0.85 9
            March
            Tango in D @0.85 10
            Marlow 1926
            Blue in Green @0.85 11
            Ed
            Clara Rose
            The Toy Box @0.85 12
            """),
        ("titles that go on", """
            Corvin
            @0.1 Morning Prayer @0.85 2
            @0.1 The Wooden Rider @0.85 3
            @0.1 Sweet Evening and @0.85 4
            @0.1 Old French Song @0.85 5
            @0.1 Polka @0.85 6
            @0.1 A very long title that goes on, and
            @0.13 on in the second row @0.85 7
            @0.1 The Farmer
            @0.1 plays his song @0.85 8
            @0.1 Reverie from
            Scenes from the River, op. 15 no. 7 @0.85 9
            @0.1 A lost line


            @0.1 Evening Bells op. 47
            @0.1 Lantern Song op. 48 @0.85 10
            @0.3 A note of the editor
            @0.1 Waltz in A minor op. 1
            """),
        ("nothing that helps", """
            Contents
            Page
            12
            Foreword
            Biographical notes
            The Baroque Era
            Modern
            20th Century Music (1900-)
            Printed in Nowhere
            """)]

    /// Each page by itself, with and without a composer of the book, in larger and in smaller print, without the numbers of its pages, and without its first line; then all of them as one book.
    @Test func contentsPagesAreRead() throws {
        var run = WholeRun()
        let list = Self.list(), reader = BookReader(list, BookTable(nil))
        for (name, text) in Self.contents {
            let bare = text.split(separator: "\n", omittingEmptySubsequences: false).map { $0.replacing(#/ @0\.(?:85|9|42|27|61|95) \S+( \.)?$/#, with: "") }.joined(separator: "\n"), cut = String(text.drop { $0 != "\n" }.dropFirst())
            for (way, page, composer) in [("as it is", Self.page(text), ""), ("of a book by Corvin", Self.page(text), "Anna Corvin"), ("in large print", Self.page(text, size: 0.034), ""), ("in rows close together", Self.page(text, size: 0.014, step: 0.0125), "Friedrich Veldmann"),
                                          ("without its numbers", Self.page(bare), ""), ("without its numbers, by Veldmann", Self.page(bare), "Friedrich Veldmann"), ("without its first line", Self.page(cut), "")] {
                run.say("\(name), \(way):\n" + ContentsPage(reader: reader, composer: composer).lines([page]).map { "    " + $0 }.joined(separator: "\n"))
            }
        }
        run.say("all of them:\n" + ContentsPage(reader: reader, composer: "").lines(Self.contents.map { Self.page($0.text) } + [[], Self.page("Veldmann")]).map { "    " + $0 }.joined(separator: "\n"))
        try run.compare("shelf contents pages")
    }

    // MARK: Catalogues

    /// A record as libraries give it: fields by their number, "a" and so on before each part.
    private static func marc(_ records: [[(String, [(String, String)])]]) -> Data {
        Data(records.map { fields in "<recordData>" + fields.map { tag, parts in "<datafield ind1=\" \" tag=\"\(tag)\">" + parts.map { "<subfield code=\"\($0.0)\">\($0.1)</subfield>" }.joined() + "</datafield>" }.joined() }.joined().utf8)
    }
    private static let records: [[(String, [(String, String)])]] = [
        [("020", [("a", "9780739036877")]), ("245", [("a", "Nocturnes = Notturni /"), ("b", "for piano, op. 9 = op. 9")]), ("100", [("a", "Veldmann, Friedrich,")]), ("264", [("b", "North Press,")]), ("028", [("a", "12345"), ("a", "NP 12")]), ("505", [("a", "Nocturne op. 9 no. 1 -- Nocturne op. 9 no. 2. - Nocturne op. 9 no. 3 ; X")])],
        [("024", [("a", "M-2018-0185-8")]), ("245", [("a", "[Album] &amp; more"), ("n", "Volume 2,"), ("p", "Easy pieces")]), ("260", [("b", "Verlag Ost")]), ("383", [("b", "op. 39"), ("b", "op. 15")]), ("505", [("t", "Morning Prayer"), ("r", "Corvin"), ("t", "Polka")]), ("505", [("g", "March ; Waltz"), ("x", "no")])],
        [("245", [("a", "Sonatas")]), ("240", [("n", "op. 2"), ("n", "op. 13")])], [("245", [("b", "without a title")])], [("245", [("a", "Preludes, op. 28")]), ("240", [("n", "op. 99")]), ("383", [("b", "op. 98")])],
        [("020", [("a", "9780739036877"), ("a", "0-8044-2957-X")]), ("245", [("a", "All volumes together")])]]
    private static func mods(_ title: String, _ more: String = "", numbers: [String] = [], composer: String = "", publisher: String = "", contents: [String] = [], topic: String = "Piano music") -> String {
        "<mods:mods><mods:titleInfo><mods:title>\(title)</mods:title>" + (more.isEmpty ? "" : "<mods:subTitle>\(more)</mods:subTitle>") + "</mods:titleInfo>" + numbers.map { "<mods:identifier type=\"isbn\">\($0)</mods:identifier>" }.joined()
            + (composer.isEmpty ? "" : "<mods:name type=\"personal\" usage=\"primary\"><mods:namePart>\(composer)</mods:namePart></mods:name>") + "<mods:name type=\"personal\"><mods:namePart>Corvin, Anna, 1870-1930</mods:namePart></mods:name>"
            + (publisher.isEmpty ? "" : "<mods:publisher>\(publisher)</mods:publisher>") + contents.map { "<mods:tableOfContents>\($0)</mods:tableOfContents>" }.joined() + "<mods:topic>\(topic)</mods:topic>"
    }

    private static func told(_ book: Book) -> String { "\(book.id) “\(book.title)” · \(book.composer) · \(book.publisher) · \(book.edition) · \(book.lines.joined(separator: " | "))" }

    /// What libraries and shops answer, as it is read: whole, with parts missing, broken, and nothing at all.
    @Test func cataloguesAnswer() async throws {
        var run = WholeRun(hides: [root.path: "the folder"])
        for (name, data) in [("all", Self.marc(Self.records)), ("only the set", Self.marc([Self.records[5]])), ("nothing", Data())] { run.say("libraries, \(name):\n  " + Catalogues.marc(data).map(Self.told).joined(separator: "\n  ")) }
        run.say("another library:\n  " + Catalogues.harvard(Data((Self.mods("Nocturnes /", "op. 9", numbers: ["nothing", "9780739036877"], composer: "Veldmann, Friedrich.", publisher: "North Press,", contents: ["Nocturne -- Other ; X", "Third"]) + Self.mods("Sonata op. 2", "op. 13") + Self.mods("") + Self.mods("Album", "for the young")).utf8)).map(Self.told).joined(separator: "\n  "))
        for (name, page) in [
            ("a book by one", "<title>Nocturnes (Sheet Music) by Hal Leonard</title><label>ISBN:</label> 9780739036877 <label>Composer: </label> Friedrich Veldmann</a><label>Publisher:</label>North Press</a><div class=\"song-list-container\"><li>Nocturne <b>1</b></li><li>Nocturne 2</li></div>"),
            ("by several, with their names", "<title>Tunes by Hal Leonard</title><label>ISBN:</label>9780739036877<label>Composer:</label>Various</a>Contents: VELDMANN: Nocturne • Prelude • ANNA CORVIN: Polka • March<br><div class=\"song-list-container\"><li>Nocturne</li><li>Prelude</li></div>"),
            ("by several, songs with names", "<title>Tunes (123456)</title><label>ISBN:</label>9780739036877Contents: VELDMANN: Nocturne • Prelude<br><div class=\"song-list-container\"><li>Nocturne (Veldmann)</li><li>Prelude (Veldmann)</li><li>Polka (Corvin)</li></div>"),
            ("contents without names", "<title>Tunes</title><label>ISBN:</label>9780739036877Contents: Nocturne • Prelude<"), ("songs alone", "<title>Tunes</title><label>ISBN:</label>9780739036877<div class=\"song-list-container\"><li>Nocturne</li></div>"),
            ("another number", "<title>Tunes</title><label>ISBN:</label>9780739036899"), ("no title", "<label>ISBN:</label>9780739036877")] { run.say("a shop, \(name): " + (Catalogues.shop(Data(page.utf8), "9780739036877").map(Self.told) ?? "nothing")) }
        for (name, text) in [("whole", #"{"docs":[{"title":"Nocturnes","subtitle":"for piano","author_name":["Veldmann","Other"],"publisher":["North Press"],"isbn":["x","0739036873"]},{"title":"Bare","subtitle":""}]}"#), ("empty", #"{"docs":[]}"#), ("broken", "<html>")] { run.say("the open library, \(name):\n  " + Catalogues.open(Data(text.utf8)).map(Self.told).joined(separator: "\n  ")) }
        run.say("a page of pieces: " + Catalogues.pieces("<p>Nocturne in E flat [Veldmann] </p><li>Polka [Corvin]</li><li>Polka [Corvin]</li><b>No name</b><i>[Corvin]</i>").joined(separator: " | "))
        for text in ["a <b>b</b>&nbsp;c", "&#8217;&#x2019;&#39;&#039;", "&lt;&lt;The&gt;&gt; Album &amp; &quot;more&quot; &lt;1&gt;", "&eacute;&egrave;&uuml;&ouml;&auml; &ldquo;x&rdquo; &lsquo;y&rsquo; &ndash; &bull;", "&#xFFFFFFFF; &#; \n two\t\tspaces "] { run.say("“\(text)” is “\(Catalogues.plain(text))”") }
        // Each answer by itself, as one of them alone is there.
        let shop = "<title>Nocturnes</title><label>ISBN:</label>9780739036877<label>Composer:</label>Friedrich Veldmann</a>"
        let answers: [(String, String, [(String, String)])] = [
            ("one library", "9780739036877", [("41SLSP", String(decoding: Self.marc([Self.records[0]]), as: UTF8.self))]), ("the other library", "9780739036877", [("43ACC", String(decoding: Self.marc([Self.records[0]]), as: UTF8.self))]), ("the third", "9780739036877", [("harvard", Self.mods("Nocturnes", numbers: ["9780739036877"]))]),
            ("the shop", "9780739036877", [("halleonard", shop)]), ("the open one", "9780739036877", [("openlibrary", #"{"docs":[{"title":"Nocturnes"}]}"#)]),
            ("the board", "9780739036877", [("suggest", #"{"resources":{"results":{"products":[{"title":"Grade 1","url":"/products/grade-1?x=2"}]}}}"#), ("products/grade-1", "9780739036877 <li>Polka [Corvin]</li>")]), ("the board with another book", "9780739036877", [("suggest", #"{"resources":{"results":{"products":[{"title":"Grade 1","url":"/products/grade-1"}]}}}"#), ("products/grade-1", "nothing")]),
            ("the board with nothing", "9780739036877", [("suggest", #"{"resources":{"results":{"products":[]}}}"#)]), ("music, by its old number", "9790201801858", [("M201801858", String(decoding: Self.marc([Self.records[1]]), as: UTF8.self))]), ("music, by its number", "9790201801858", [("9790201801858", String(decoding: Self.marc([Self.records[1]]), as: UTF8.self))]), ("none", "9780739036877", [])]
        for (name, number, there) in answers {
            for isSilent in [false, true] {
                let asked = Asked(), all = Catalogues { url in
                    asked.add(url.absoluteString)
                    if let own = there.first(where: { url.absoluteString.contains($0.0) }) { return Data(own.1.utf8) }
                    if isSilent { throw URLError(.timedOut) }
                    return Data((url.absoluteString.contains("json") ? #"{"docs":[],"resources":{"results":{"products":[]}}}"# : "<x/>").utf8)
                }
                let found = await all.books(number: number)
                run.say("\(name), the others \(isSilent ? "silent" : "with nothing"): " + (found.map { "\($0.isWhole ? "whole" : "not whole")\n  " + $0.books.map(Self.told).sorted().joined(separator: "\n  ") } ?? "no answer"))
                if isSilent { run.say("  asked:\n    " + asked.all.sorted().joined(separator: "\n    ")) }
                let books = Books(root.appending(path: UUID().uuidString), Self.list(), Self.table([Row("Nocturnes", "Friedrich Veldmann", ["op. 9 no. 1", "op. 9 no. 2"], edition: "NP 9")]), all)
                books.add(number: number)
                await go(60) { books.asked.isEmpty }
                for _ in 0..<200 where !books.asked.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
                run.say("  on the shelf: " + told(books, number))
            }
            let words = Catalogues { url in
                guard let own = there.first(where: { url.absoluteString.contains($0.0) }) else { throw URLError(.timedOut) }
                return Data(own.1.utf8)
            }
            run.say("  by words: " + ((await words.books(title: "Nocturnes op. 9 a"))?.map(Self.told).sorted().joined(separator: " || ") ?? "no answer") + " | by nothing: \((await words.books(title: "-"))?.count ?? -1)")
        }
        try run.compare("shelf catalogues")
    }
    /// The addresses that were asked, from whichever thread.
    private final class Asked: @unchecked Sendable {
        private let lock = NSLock()
        private var own: [String] = []
        func add(_ one: String) { lock.withLock { own.append(one) } }
        var all: [String] { lock.withLock { own } }
    }

    /// What the catalogues say against what the user has of a book: which title, composer, publisher and lines stay.
    @Test func anAnswerAndWhatIsThere() async throws {
        var run = WholeRun(hides: [root.path: "the folder"])
        let number = "9780739036877", list = Self.list(), table = Self.table([Row("Nocturnes", "Friedrich Veldmann", ["op. 9 no. 1", "op. 9 no. 2"], edition: "NP 9")])
        let owns: [(String, Book)] = [("its number alone", Book(id: number)), ("a typed title", Book(id: number, title: "My nocturnes")), ("the composer's name as title", Book(id: number, title: "Veldmann", composer: "Friedrich Veldmann")), ("a title and lines", Book(id: number, title: "My nocturnes", composer: "Friedrich Veldmann", lines: ["op. 9 no. 1"], byHand: ["lant"])),
                                      ("a chosen one", Book(id: number, title: "My nocturnes", byHand: ["lant"], unsure: "x", isChosen: true))]
        let gives: [(String, [[(String, [(String, String)])]])] = [
            ("nothing", []), ("a title", [[("245", [("a", "Nocturnes")])]]), ("only the name", [[("245", [("a", "Friedrich Veldmann")]), ("100", [("a", "Veldmann, Friedrich")]), ("264", [("b", "North Press")])]]),
            ("a title and the composer", [[("245", [("a", "Nocturnes")]), ("100", [("a", "Veldmann, Friedrich")])]]), ("what the table has, too", [[("245", [("a", "Nocturnes")]), ("100", [("a", "Veldmann, Friedrich")]), ("264", [("b", "North Press")])]]),
            ("several", [[("245", [("a", "Veldmann")]), ("100", [("a", "Veldmann, Friedrich")]), ("028", [("a", "XX 1")])], [("245", [("a", "Nocturnes")]), ("028", [("a", "XY 2")])], [("245", [("a", "Nocturnes and more")]), ("264", [("b", "Verlag Ost")]), ("505", [("a", "Nocturne op. 9 no. 1 ; Nocturne op. 9 no. 2 ; Another")])]])]
        for (own, book) in owns {
            for (name, records) in gives {
                let data = Self.marc(records), books = Books(root.appending(path: UUID().uuidString), list, table, Catalogues { url in
                    if url.absoluteString.contains("41SLSP") { return data }
                    return Data((url.absoluteString.contains("json") ? #"{"docs":[],"resources":{"results":{"products":[]}}}"# : "<x/>").utf8)
                })
                books.put(book)
                if own == "its number alone" { await books.lookUp() } else { await books.lookUp(number) }
                run.say("\(own), the answer has \(name): " + told(books, number) + " · \(books[number]?.byHand ?? [])")
            }
        }
        // By typed words: the table first, the catalogues where it has nothing or for other editions.
        let data = Self.marc([Self.records[0], Self.records[1], Self.records[2], Self.records[0]]), books = Books(root, list, table, Catalogues { url in if url.absoluteString.contains("41SLSP") { return data }; throw URLError(.timedOut) })
        for (text, further) in [("nocturnes", false), ("nocturnes", true), ("ballades", false), ("abc", false), ("abc", true), (number, true), ("", true)] { run.say("searched “\(text)”\(further ? ", further" : ""): " + (await books.search(text, further: further)).map { "\($0.id) “\($0.title)”" }.joined(separator: ", ")) }
        try run.compare("shelf answers and what is there")
    }
}
