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
                let renewed = Log.lines.count { $0.contains("a new table of") }
                again.take([Book(id: "own-1", title: "Songs of mine", composer: "Anna Corvin", byHand: ["lant"]), Book(id: "K1001", title: "An old one")])
                await Scores.until { Log.lines.count { $0.contains("a new table of") } > renewed }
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
    nonisolated private static func marc(_ records: [[(String, [(String, String)])]]) -> Data {
        Data(records.map { fields in "<recordData>" + fields.map { tag, parts in "<datafield ind1=\" \" tag=\"\(tag)\">" + parts.map { "<subfield code=\"\($0.0)\">\($0.1)</subfield>" }.joined() + "</datafield>" }.joined() }.joined().utf8)
    }
    private static let records: [[(String, [(String, String)])]] = [
        [("020", [("a", "9780739036877")]), ("245", [("a", "Nocturnes = Notturni /"), ("b", "for piano, op. 9 = op. 9")]), ("100", [("a", "Veldmann, Friedrich,")]), ("264", [("b", "North Press,")]), ("028", [("a", "12345"), ("a", "NP 12")]), ("505", [("a", "Nocturne op. 9 no. 1 -- Nocturne op. 9 no. 2. - Nocturne op. 9 no. 3 ; X")])],
        [("024", [("a", "M-2018-0185-8")]), ("245", [("a", "[Album] &amp; more"), ("n", "Volume 2,"), ("p", "Easy pieces")]), ("260", [("b", "Verlag Ost")]), ("383", [("b", "op. 39"), ("b", "op. 15")]), ("505", [("t", "Morning Prayer"), ("r", "Corvin"), ("t", "Polka")]), ("505", [("g", "March ; Waltz"), ("x", "no")])],
        [("245", [("a", "Sonatas")]), ("240", [("n", "op. 2"), ("n", "op. 13")])], [("245", [("b", "without a title")])], [("245", [("a", "Preludes, op. 28")]), ("240", [("n", "op. 99")]), ("383", [("b", "op. 98")])],
        [("020", [("a", "9780739036877"), ("a", "0-8044-2957-X")]), ("245", [("a", "All volumes together")])]]
    nonisolated private static func mods(_ title: String, _ more: String = "", numbers: [String] = [], composer: String = "", publisher: String = "", contents: [String] = [], topic: String = "Piano music") -> String {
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

    // MARK: The list of pieces, by level

    /// Pieces of every level, period, length and kind, with and without what the list may know of them; made by their number.
    private static let gradedRows: [[String: Any]] = (0..<180).map { n in
        let names = ["Evening", "Morning", "River", "Lantern", "Harbour", "Garden", "Window", "Meadow"], forms = ["Nocturne in E minor", "Waltz in A major", "Study", "Ballad", "Song without words", "Fugue in D minor", "Elegy", "Rag", "Aria", "Prelude in C major"]
        let kinds = [["nocturne"], ["waltz", "dance"], ["set"], ["etude", "runs"], ["jazz"], ["song", "romance"], ["fugue"], [], ["rag", "jazz"], ["mazurka", "dance"]], areas = Trained.allCases.map(\.rawValue)
        var row: [String: Any] = ["id": "g\(n)", "c": n % 9, "t": "\(names[n * 5 % 8]) \(forms[n % 10]) \(n)", "tags": kinds[n * 3 % 10], "lists": n % 11]
        if n % 23 != 0 { row["era"] = n * 3 % 5 }
        if n % 13 != 0 { row["play"] = 0.5 + Double(n * 37 % 110) / 10 }
        if n % 5 != 0 { row["read"] = Double(n * 31 % 90) / 10 }
        if n % 19 != 0 { row["bars"] = [4, 12, 24, 40, 41, 80, 120, 150, 300][n * 7 % 9] }
        if n % 17 != 0 { row["trains"] = [areas[n % 14]: 40 + n * 7 % 60, areas[(n + 5) % 14]: 30 + n * 11 % 70, areas[(n * 3 + 1) % 14]: 75 + n % 26] }
        if n % 4 == 0 { row["rank"] = n }
        if n % 3 == 0 { row["sure"] = n / 3 % 5 }
        if n % 6 == 1 { row["of"] = "Set \(n / 30)" }
        row["scores"] = (n % 2 == 0 ? [["typed", "x"]] : []) + (n % 7 == 0 ? [["imslp", "Page \(n)"]] : []) + (n % 9 == 0 ? [["musescore", n % 18 == 0 ? "" : "https://example.org/\(n)"]] : []) + (n % 29 == 0 ? [["own", "mine-\(n)"]] : []) as [[String]]
        return row
    }
    private static let gradedPeople: [[String: Any]] = [["name": "Alder", "given": "Ada", "born": 1700], ["name": "Birk", "given": "Bo"], ["name": "Castell", "given": "Clara", "also": ["Kastell"]], ["name": "Dorn"], ["name": "Ekholm", "given": "Erik", "m": "Ekholm, Erik"], ["name": "Farr", "given": "F."], ["name": "Gallo", "given": "Gino"], ["name": "Hartwig", "given": "Hanna"], ["name": "Ibsen Holm", "given": "Ida"], ["name": "Castell", "given": "Anton"]]
    private static func graded() -> PieceList {
        PieceList(packed(["composers": gradedPeople, "works": gradedRows + [["id": "set", "c": 2, "t": "Winter Pieces", "n": "Op. 4", "tags": ["set"], "lists": 9, "play": 5], ["id": "set-2", "c": 2, "t": "Snow", "n": "Op. 4 No. 2", "of": "Winter Pieces", "play": 4, "lists": 3, "scores": [["imslp", "Winter Pieces, Op. 4"]]], ["id": "set-10", "c": 2, "t": "Ice", "n": "Op. 4 No. 10", "of": "Winter Pieces", "also": ["Glace"], "play": 6, "scores": [["imslp", "Winter Pieces, Op. 4"]]],
                                                                       ["id": "set-3-fugue", "c": 2, "t": "Fugue", "play": 7, "of": "Winter Pieces"], ["id": "set-3-prelude", "c": 2, "t": "Prelude", "play": 5, "of": "Winter Pieces"], ["id": "dusk", "c": 4, "t": "Au crépuscule, Op. 83", "scores": [["imslp", "Au crépuscule"]]], ["id": "etude22", "c": 4, "t": "Etude", "n": "No. 22", "of": "Etudes", "scores": [["imslp", "Etudes"]]]] as [[String: Any]],
                          "titles": [[2, "Twilight for piano", 4.2, true], [4, "Twilight for piano", 0, true], [4, "Dawn", 3, "Dawn and dusk"], [3, "Dawn"], [1, "Nameless", 5], [9, "Twilight for piano", 2, "Twilight (Castell, Anton)"]] as [[Any]], "joined": ["old-g3": "g3", "g4": "g5", "gone": "nowhere"]]))
    }

    /// Words as they are typed, to the last letter and not, right and wrong, and what the list has for them; the parts of a set, and pieces like another one, easier and harder.
    @Test func piecesAreFound() throws {
        var run = WholeRun()
        let list = Self.graded(), other = Self.list()
        for text in ["evening", "evenin", "e", "ev", "evning", "eveinng", "vening", "evenxxg", "evenign study", "lantern waltz alder", "lantern waltz nobody", "castell", "kastel", "castel snow", "snow castell", "glace", "ice", "no 10", "op 4 no 10", "op4/2", "winter pieces", "wintr peices", "twilight", "twilight piano ekholm", "nameless birk", "holm ibsen", "river fugue d minor", "harbour 12", "12", "1", "ß", "", "the", "crépuscule", "crepuscule op 83", "garden meadow", "xyzzy", "garden xyzzy", "garden xyzzy plugh", "ab", "bo", "erik dawn", "dawm", "studdy"] {
            let found = list.search(text, most: 12)
            run.say("“\(text)”\(found.isSure ? " is sure" : ""): \(found.works.map(\.id).joined(separator: " ")) | \(found.bare.map { "\($0.c) \($0.title)" }.joined(separator: ", "))")
        }
        for text in ["veldmann nocturne", "schostakowitsch", "feldmann", "nocturne e flat", "nocturne es dur", "lanternlied", "bwv 772", "bach invention 8", "sonata pathétique", "sonate pathetique corvin", "haendel", "handel sarabande", "funeral march", "marche funebre", "op 28 4", "op28no4", "blue green", "oneil", "o'neil light", "träumerei", "traumerei", "skriabin", "skrjabin etude", "saint amand", "brandt ungarische"] { run.say("“\(text)”: " + other.search(text, most: 6).works.map(\.id).joined(separator: " ")) }
        for id in ["set", "set-3", "g1", "g3", "old-g3", "g4", "gone", "nobody"] { run.say("\(id) is \(list[id]?.title ?? "nothing"), its parts " + list.parts(of: id).map(\.id).joined(separator: " ")) }
        for id in ["g1", "g2", "g17", "g34", "g40", "g77", "g13", "set-2", "g100"] { for way in [-1, 0, 1] { run.say("like \(id), \(way): " + list.like(list[id]!, way).map { "\($0.id) \($0.play ?? 0)" }.joined(separator: " ")) } }
        for (title, composer) in [("Snow", "Clara Castell"), ("Snow", "Kastell"), ("Snow", "C. Castell"), ("Snow", "Anton Castell"), ("Snow", ""), ("Snow, Op. 4 No. 2", "Castell"), ("Glace", "Castell"), ("Twilight for piano", "Clara Castell"), ("Twilight for piano", "Castell"), ("Twilight for piano", "Anton Castell"), ("Twilight for piano", "Erik Ekholm"), ("Twilight", "Ekholm"), ("Au crépuscule", "Ekholm"), ("Au crepuscule, Op. 83", "E. Ekholm"),
                                  ("Dawn", "Ekholm"), ("Dawn", "Dorn"), ("Etude No. 22", "Ekholm"), ("Etudes Etude No. 22", "Ekholm"), ("Nameless", "Birk"), ("Nothing like it", "Birk"), ("", "Birk")] { run.say("page of “\(title)” by “\(composer)”: \(list.page(title: title, composer: composer) ?? "none")") }
        for word in ["tschaikowsky", "tchaikovsky", "schostakowitsch", "shostakovich", "rachmaninow", "rachmaninoff", "khachaturian", "zhukov", "phillips", "becker", "joplin", "mozart", "metzler", "botsford", "wolf", "yoshii"] { run.say("\(word) sounds \(PieceList.sound(word))") }
        for one in list.works where one.id.hasPrefix("g") && Int(one.id.dropFirst())! < 60 { run.say("\(one.id) \(one.title) · \(one.levels) · \(one.isTyped ? "typed " : "")\(one.mine ?? "") \(one.page ?? "") \(one.museScore.map { "“\($0)”" } ?? "") · " + list.tags(of: one).map { "\($0.group.rawValue) \($0.name)" }.joined(separator: ", ")) }
        run.say("kinds \(list.kinds) · styles \(list.styles) · others \(list.otherKinds) · levels \(list.levels)\n\(list.allTags.map(\.id))")
        for (name, filter, centre) in [("all", PieceList.Most(), nil), ("about 5", .init(), 5.0), ("of level 3", .init(level: 3), 5), ("of level 11", .init(level: 11), nil), ("romantic and modern", .init(eras: [2, 4]), nil), ("waltzes and jazz", .init(kinds: ["waltz", "jazz"]), nil), ("old fugues of level 4", .init(level: 4, eras: [0], kinds: ["fugue"]), 2)] as [(String, PieceList.Most, Double?)] {
            run.say("most listed, \(name): " + list.most(filter, centre: centre, without: ["g10", "g21"]).map(\.id).joined(separator: " "))
        }
        for aim in ["sight", "rubato", "cantabile", "kind:jazz", "kind:fugue", "other"] { run.say("\(aim), \(PieceAim(id: aim)?.name ?? "nothing"), \(PieceAim(id: aim)?.id ?? "-"): " + list.works.filter { PieceAim(id: aim)?.holds($0) ?? false }.map(\.id).joined(separator: " ")) }
        for list in [PieceList(nil), PieceList(try Scores.file(Data("no list".utf8), "broken.list"))] { run.say("no list: \(list.works.count), \(list.search("evening").works.count), \(list.page(title: "Snow", composer: "Castell") ?? "-")") }
        try run.compare("shelf pieces are found")
    }

    /// What comes next for players who have nothing, a little and much, for each wish by itself and for some together.
    @Test func whatComesNext() throws {
        var run = WholeRun()
        let list = Self.graded(), day = { (days: Double) in Self.noon.addingTimeInterval(86400 * days) }
        func own(_ id: String, _ state: OwnPiece.State, level: Double? = nil, _ begun: Double? = nil, _ learned: Double? = nil) -> OwnPiece {
            var own = OwnPiece(id: id, state: state, title: id, composer: "", level: level)
            (own.begun, own.learned) = (begun.map(day), learned.map(day))
            return own
        }
        let weak = Trained.allCases.enumerated().filter { $0.offset % 5 != 4 }.map { at, area in NextPieces.Weak(area: area, share: at % 3 == 2 ? nil : 0.5 + Double(at) / 30, text: "\(area.name) \(at)") }
        let much = (1...30).map { (n: Int) -> OwnPiece in own("g\(n * 5)", n % 4 == 0 ? .learning : .can, -400, Double(-400 + 50 * (n % 3))) }
        let liking = Liking(values: [PieceTag(.kind, "waltz"): 1, PieceTag(.era, "Romantic"): -0.5], hidden: [PieceTag(.kind, "jazz"), PieceTag(.trains, "leaps")], weight: 25)
        let players: [(String, NextPieces)] = [
            ("nothing", NextPieces(list: list, own: [], unwanted: [], weak: weak, reads: nil, day: 9000)), ("reads at 3", NextPieces(list: list, own: [], unwanted: ["g40"], weak: weak, reads: 3, day: 9001)), ("reads at 12", NextPieces(list: list, own: [], unwanted: [], weak: weak, reads: 12, day: 9001)),
            ("plays a little, learns fast", NextPieces(list: list, own: [own("g1", .can, -20, -15), own("g2", .once, -12, -9), own("x", .can, level: 4, -8, -3), own("g5", .want), own("set-2", .learning, -2)], unwanted: ["g20"], seen: ["g30"], weak: weak, reads: 2.5, day: 9002)),
            ("plays much, learns slowly", NextPieces(list: list, own: much, unwanted: [], liking: liking, weak: weak, reads: 6, day: 9003)),
            ("one book", NextPieces(list: list, own: [], unwanted: [], weak: Array(weak.prefix(2)), reads: 4, day: 9004, within: Set((0..<60).map { "g\($0 * 3)" }))), ("an empty book", NextPieces(list: list, own: [], unwanted: [], weak: weak, reads: 4, day: 9004, within: [])), ("no list", NextPieces(list: PieceList(nil), own: [], unwanted: [], weak: weak, reads: 4, day: 9004))]
        var wishes: [(String, NextPieces.Wish)] = [("as it is", .init())]
        for shift in [-3, -1, 1, 4] { wishes.append(("shifted by \(shift)", .init(shift: shift))) }
        for stay in NextPieces.Stay.allCases { wishes.append(("for \(stay.rawValue)", .init(stay: stay))) }
        for area in Trained.allCases { wishes.append(("for \(area.rawValue)", .init(focus: [area]))) }
        for aim in ["sight", "rubato", "cantabile", "kind:jazz", "kind:nothing"] { wishes.append(("for \(aim)", .init(aims: [aim]))) }
        for era in 0..<5 { wishes.append(("of period \(era)", .init(eras: [era]))) }
        wishes += [("leaps and runs, at sight too", .init(focus: [.leaps, .runs], aims: ["sight"])), ("leaps and jazz for months", .init(shift: 1, focus: [.leaps], aims: ["kind:jazz"], stay: .months)), ("short romantic rubato", .init(aims: ["rubato", "cantabile"], eras: [2, 3], stay: .days)), ("five areas", .init(focus: [.leaps, .runs, .chords, .octaves, .voicing]))]
        for (name, player) in players {
            run.say("\(name): around \(String(format: "%.2f", player.centre))")
            for (wish, own) in wishes { run.say("  \(wish) (\(own.chosen)): " + player.picks(own).map { "\($0.id)\($0.isSight ? " at sight" : "") “\($0.reason)”" }.joined(separator: ", ")) }
        }
        for stay in NextPieces.Stay.allCases { run.say("\(stay.rawValue): \(stay.bars), \(stay.shift)") }
        try run.compare("shelf what comes next")
    }

    /// Ratings with and without reasons, choices by hand, and the switch: what each tag counts, and what is hidden.
    @Test func tasteIsLearned() throws {
        var run = WholeRun()
        let list = Self.graded()
        let ratings: [(String, [String: Rating])] = [("none", [:]), ("one liked", ["g0": Rating(stars: 5)]), ("one in the middle", ["g0": Rating(stars: 3)]), ("one in the middle with reasons", ["g0": Rating(stars: 3, reasons: ["Kind:nocturne": 1, "Period:Romantic": -1, "broken": 1])]), ("one disliked", ["g1": Rating(stars: 1)]), ("one that the list does not have", ["x": Rating(stars: 1), "y": Rating(stars: 4, reasons: ["Key:minor": 1])]),
                                                       ("many", Dictionary(uniqueKeysWithValues: (0..<40).map { ("g\($0)", Rating(stars: $0 % 5 + 1, reasons: $0 % 3 == 0 ? ["Kind:waltz": $0 % 2 == 0 ? 1 : -1, "Length:short": 1] : [:])) }))]
        let tastes: [(String, Taste)] = [("as it is", Taste()), ("off", Taste(isOn: false, choices: ["Kind:jazz": .never])), ("much", Taste(weight: .much, choices: ["Kind:waltz": .like, "Kind:jazz": .dislike, "Period:Baroque": .paused, "Key:minor": .never, "broken": .never])), ("a little", Taste(weight: .little, choices: ["Length:long": .never]))]
        for (rated, all) in ratings {
            let learned = Taste.learned(all, list)
            run.say("rated \(rated): " + learned.map { "\($0.key.id) \(String(format: "%.3f", $0.value))" }.sorted().joined(separator: ", "))
            for (name, taste) in tastes {
                let liking = Liking(values: taste.values(learned), hidden: taste.hidden, weight: taste.weight.points)
                run.say("  \(name), hidden \(liking.hidden.map(\.id).sorted()): " + [0, 1, 2, 3, 7, 8, 9, 12, 21, 25, 44].map { n in
                    let work = list["g\(n)"]!
                    return "g\(n) \(liking.hides(work, list) ? "hidden" : String(format: "%.2f", liking.points(work, list))) \(liking.marks(work, list).map { ($0.likes ? "+" : "-") + $0.tag.name })"
                }.joined(separator: " · "))
            }
        }
        for id in ["Kind:jazz", "What it trains:leaps", "What it trains:unknown", "nothing", "No:such", ":", "Kind:a:b"] { run.say("\(id): \(PieceTag(id: id).map { "\($0.group.rawValue), \($0.value), \($0.name)" } ?? "none")") }
        try run.compare("shelf taste")
    }

    /// Titles in every form, and what each part of them adds to the level, by a rule in which every part has a number of its own.
    @Test func levelsByTheName() throws {
        var run = WholeRun()
        let words = ["w:moon": 0.13, "w:child": 0.27, "w:easy": -1.1, "k:sonata": 1.7, "k:etude": 1.31, "k:easy": -0.9, "k:children": -0.73, "k:sonata old": 0.11, "k:sonata classic": 0.22, "k:sonata romantic": 0.33, "k:sonata new": 0.44, "no kind": 0.19, "minor": 0.21, "major": -0.17, "opus": 0.3, "opus log": 0.1, "number": -0.4, "number log": 0.23, "catalogue": 0.37, "set": -0.6, "set log": 0.29, "words": 0.07, "movement": 0.41, "arranged": -0.53]
            .merging(Dictionary(uniqueKeysWithValues: (0...7).map { ("key \($0)", Double($0) * 0.051) })) { $1 }
        let rule = try JSONDecoder().decode(LevelGuess.self, from: JSONSerialization.data(withJSONObject: ["start": 3.1, "unknown": 0.4, "words": words, "kinds": ["sonata": "sonata", "etude": "etude", "etudes": "etude", "easy": "easy", "childrens": "children"], "small": ["the", "of", "for"], "numbers": ["three": 3, "twelve": 12]]))
        let people: [(String, LevelGuess.Person)] = [("unknown", .init()), ("old", .init(born: 1685, lv: 1.3, lk: ["sonata": 0.5], ls: ["op9": 0.7, "bwv846": 1.9, "hobxvi34": 0.8, "k331": 1.2])), ("classic", .init(born: 1770, lv: -0.5, lk: ["etude": 0.9], ls: [:])), ("romantic", .init(born: 1810, lv: 0.2)), ("new", .init(born: 1900))]
        for title in ["", "Moon", "Moons", "The Moon of the Child", "Sonata", "Sonatas", "Sonata in C major", "Sonata in A minor", "Sonata in B flat major", "Sonata in B♭ major", "Sonata B-dur", "Sonata h-moll", "Sonata b minor", "Sonata in F sharp minor", "Sonata in F♯ major", "Sonata cis-moll", "Sonata es-dur", "Sonata in C flat major", "major", "flat major", "sharp minor", "Sonata H minor", "Etude op. 9 no. 2", "Etude opus 9 nr 2", "Etude op. 900", "Etude op", "Etude no", "Etude No. 250", "12 Etudes op. 10", "Twelve Etudes", "three moons", "250 Etudes", "0 Etudes", "Prelude BWV 846", "Prelude BWV", "Sonata Hob. XVI:34", "Sonata Hob XVI 34", "Sonata KV 331", "Sonata K. 331", "Sonata K. 331, 2nd movement", "Andante, mvt 2", "Easy Sonata", "Easy Children's Pieces", "Children's moon", "child's", "Childrens'", "Moon (arr.)", "Moon arranged", "Étude à l'été", "Strauß & Łódź øæœđı", "Moon’s ʹ light", "pass moss glass", "a b c d e f g h i j k", "one two three four five six seven eight nine ten moons", "Etude op. 9/2", "Etude Op. 9, No. 2"] {
            run.say("“\(title)”: " + people.map { "\($0.0) \(rule.level(of: title, by: $0.1))" }.joined(separator: ", "))
        }
        try run.compare("shelf levels by the name")
    }

    // MARK: The user's own list

    /// 100 days with a list of one's own: pieces are added, learned, played, kept ready, come back, are rated and refused; files go out and come in.
    @Test func theUsersList() async throws {
        var run = WholeRun(hides: [root.path: "the folder"])
        let list = Self.graded(), mine = Repertoire(root, list)
        func say(_ what: String) { run.say("\(what): " + mine.all.map { own in "\(own.id) \(own.state.rawValue)\(own.pause.map { " every \($0)" } ?? "")\(own.played.isEmpty ? "" : " played \(own.played.count)")\(own.due.map { " due \($0.formatted(.iso8601.year().month().day()))" } ?? "")" }.joined(separator: ", ") + " | due \(mine.due.map(\.id)) | unwanted \(mine.unwanted.sorted()) | seen \(mine.seen.sorted())") }
        func to(_ day: Int) { Today.held = Self.noon.addingTimeInterval(86400 * Double(day)) }
        mine.add(list["g1"]!); mine.add(list["g2"]!, .learning); mine.add(list["g3"]!, .can); mine.add(list["g4"]!, .once)
        mine.put(OwnPiece(id: "own-1", title: "A song of mine, with \"marks\"", composer: "Me", level: 3, book: "Songs; all", note: "Two\nlines", work: "w1"))
        say("added")
        for (day, what, act) in [
            (1, "played in Pieces", { mine.worked(on: "w1", isWhole: false); mine.worked(on: "nothing", isWhole: true) }), (1, "and again", { mine.worked(on: "w1", isWhole: false) }), (2, "from beginning to end", { mine.worked(on: "w1", isWhole: true) }), (3, "kept ready", { RepertoireEntry(id: "own-1", mine: mine).keep(ready: true); RepertoireEntry(id: "g3", mine: mine).keep(ready: true) }),
            (9, "nine days", {}), (10, "it comes back", { _ = mine.isDue(work: "w1") }), (11, "a part of it", { mine.played("own-1", isWhole: false) }), (12, "all of it", { mine.played("own-1") }), (13, "another one", { mine.played("g3") }), (20, "too early", { mine.played("g3") }), (40, "later", {}), (41, "moved", { mine.add(list["g1"]!, .learning); mine.add(list["g2"]!, .can); mine.add(list["g2"]!, .can); mine.add(list["g3"]!, .once) }),
            (42, "refused and read", { mine.refuse("g50"); mine.readAtSight("g51"); mine.played("nobody") }), (43, "rated", { mine.rate("g1", Rating(stars: 5, reasons: ["Kind:waltz": 1])); mine.rate("g2", Rating(stars: 1)); mine.rate("g3", Rating(stars: 2)); mine.rate("g3", nil); mine.taste.weight = .much }), (90, "taken off", { mine.remove("g4"); mine.remove("nobody") }),
            (99, "not ready any more", { RepertoireEntry(id: "own-1", mine: mine).keep(ready: false) })] as [(Int, String, () -> Void)] { to(day); act(); say("day \(day), \(what)"); run.say("    w1 is \(mine.isDue(work: "w1") ? "" : "not ")due; likes \(mine.liking.values.map { "\($0.key.id) \(String(format: "%.2f", $0.value))" }.sorted())") }
        for id in ["g1", "g2", "g17", "g3", "own-1", "nobody"] {
            var page = RepertoireEntry(id: id, mine: mine)
            if id == "nobody" { page.named = ("A name", "Somebody") }
            let ready = page.ready.map { "\($0.isOn) \($0.back?.formatted(.iso8601) ?? "-")" } ?? "-", last = page.lastPlayed?.formatted(.iso8601) ?? "-", forYou = page.forYou.map { "\($0)" } ?? "-"
            run.say("page of \(id): \(page.title) | \(page.composer) | \(page.about) | trains \(page.trains ?? "-") | \(page.address ?? "-") | today \(page.isPlayedToday) | last \(last)")
            run.say("    ready \(ready) | own \(page.isOwn) | kept \(page.own?.isKept ?? false), \(page.own?.loss ?? "-") | for you \(forYou)")
            run.say("    like it: " + (await page.like()).sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.map { page.line($0) })" }.joined(separator: " "))
            run.say("    a part: \(page.work.map(RepertoireEntry.line) ?? "-"); taken off: \(page.set(nil)); wanted again: \(page.set(.want)), \(page.own?.state.rawValue ?? "-")")
            page.set(level: 7.5)
            run.say("    with a level: \(page.own?.level ?? 0) \(page.own?.isGuessed.map { "\($0)" } ?? "-")")
        }
        let whole = try mine.whole(), table = mine.table()
        run.say("the table:\n" + table.replacingOccurrences(of: "\r\n", with: "\n"))
        run.files(root)
        try run.compare("shelf the user's list")

        // What comes in, in every form that other programs write.
        var taken = WholeRun(hides: [root.path: "the folder"])
        let files: [(String, Data)] = [("everything", whole), ("the table", Data(table.utf8)), ("with semicolons", Data("Title;Composer;Status;Last played;Book;Remarks\nSnow;Castell;learning;2026-03-01;A book;\"a \"\"b\"\"; c\"\n;;;;;\nWinter;Castell;;;;\nEvening;;can play\n".utf8)), ("with tabs", Data("Composer\tTitle\tBegun\tLearned\nCastell\tIce\t2026-01-02\t2026-02-03\nCastell\tIce\tno day\t\n".utf8)),
            ("a list", Data("Castell Snow\n\nIce\nEvening\nNothing that is known\nClara Castell: Winter Pieces\n\"Snow\"\n".utf8)), ("by the number", Data("Number in the list,Title\ng7,Another name\nold-g3,x\nnobody,Snow\n".utf8)), ("an unfinished cell", Data("Title,Composer\n\"Snow".utf8)), ("nothing", Data()), ("empty lines", Data("\n\n".utf8)), ("everything, older", Data(#"{"version":1,"pieces":[{"id":"z","state":"Want to play","title":"Old","composer":"","level":2,"added":0,"played":[],"book":"","note":""}],"unwanted":["g9"]}"#.utf8)),
            ("everything, with a taste and ratings", Data(#"{"version":1,"pieces":[],"unwanted":[],"seen":["g8"],"ratings":{"g1":{"stars":2,"reasons":{},"day":900000000},"g5":{"stars":4,"reasons":{},"day":1}},"taste":{"isOn":true,"weight":"A little","choices":{}},"books":[{"id":"own-b","title":"Mine","composer":"","publisher":"","edition":"","lines":[],"byHand":[],"added":0}]}"#.utf8))]
        for (name, data) in files {
            for isNew in [true, false] {
                let folder = root.appending(path: UUID().uuidString), other = isNew ? Repertoire(folder, list) : mine, result = other.take(data)
                taken.say("\(name), \(isNew ? "into an empty list" : "into the list that is there"): \(result.count) came in, unclear " + result.unclear.map { "“\($0.line)” \($0.state?.rawValue ?? "-") \($0.found.prefix(4).map(\.id))" }.joined(separator: ", "))
                taken.say("    " + other.all.map { "\($0.id) \($0.state.rawValue) \($0.begun?.formatted(.iso8601) ?? "-") \($0.learned?.formatted(.iso8601) ?? "-") \($0.played.count) “\($0.book)” “\($0.note)”" }.joined(separator: " | ") + " · \(other.unwanted.sorted()) \(other.seen.sorted()) \(other.ratings.map { "\($0.key) \($0.value.stars)" }.sorted()) \(other.taste.weight.rawValue)")
                if isNew { taken.say("    after a new start \(Repertoire(folder, list).all == other.all ? "the same" : "another one")") }
            }
        }
        for text in ["Title,Composer\na,b", "a,b\nc", "\"Title\",\"x\"\n\"a\nb\",\"c\"\"d\"\r\ne,f", "title;a,b;c\n1;2,3;4", "x"] { taken.say("rows of \(text.debugDescription): \(Repertoire.rows(text))") }
        taken.say("books: \(Books.shared.all.map(\.title))")
        try taken.compare("shelf lists come in")
    }

    // MARK: Libraries online

    /// What libraries say of sheet music, as each writes it, and the pieces that are taken out of it for the words that were typed.
    @Test func librariesAreAsked() async throws {
        var run = WholeRun()
        let records: [(String, PieceLookup.Record)] = [
            ("a sheet", .init(title: "Evening Rain", composer: "Corvin, Anna, 1870-1930", names: ["Corvin, Anna, 1870-1930"], about: "Piano music")), ("for voice", .init(title: "Evening Rain for voice", about: "piano")), ("no piano", .init(title: "Evening Rain", about: "harp")),
            ("a book", .init(title: "Album of rain", composer: "", names: ["Corvin, Anna", "Brandt, Hugo", "Brandt, Anna Maria"], lines: ["Evening Rain / A. Corvin", "1. Evening Rain / by Hugo Brandt", "No. 12 Evening Rain (Brandt)", "IV. Evening rain [3:20]", "Evening Rain (3:20)", "Brandt, Hugo / Evening Rain", "Brandt, Hugo / Evening Rain, op. 2", "Evening Rain for violin / Brandt", "Evening Rain / Part two / de Brandt", "Rainy evenings", "An evening with much rain and wind and snow and hail and other weather to be seen in town", "Morning", "Evening Rain / X. Unknown", "Evening Rain (arranged for the young)", "ER"], about: "Klavier")),
            ("a book by one", .init(title: "Evening Rain", composer: "Corvin, Anna", names: ["Corvin, Anna"], lines: ["Evening Rain", "Corvin's rain"], about: "clavier")), ("a name with a point", .init(title: "Evening Rain", composer: "Corvin, Ann. Mar.", about: "piano")), ("only a surname", .init(title: "Evening Rain", composer: "Corvin", about: "piano"))]
        for text in ["evening rain", "evening rain corvin", "anna corvin evening rain", "hugo evening rain", "even rain", "rain unknown evening", "corvin anna"] {
            let words = PieceLookup.words(text)
            for (name, record) in records { run.say("“\(text)” \(words) in \(name): " + PieceLookup.pieces(in: record, words, "The library").map { "“\($0.title)” · \($0.composer) · in “\($0.book)” · \($0.id)" }.joined(separator: " | ")) }
        }
        for text in ["", "a", "a b", "ab cd", "12 34", "rain 12", "rain", "the rain", "x rain"] { run.say("words of “\(text)”: \(PieceLookup.words(text))") }
        func told(_ one: PieceLookup.Record) -> String { "“\(one.title)” · \(one.composer) · \(one.names) · \(one.lines)" }
        let mods = Self.mods("Evening Rain", "for piano", composer: "Corvin, Anna", contents: ["Evening rain -- Morning ; Noon / Corvin -- Night / Brandt ; Day -- A ; B - C"]) + Self.mods("", topic: "Songs")
        let marc = Self.marc([[("245", [("a", "Evening Rain :"), ("n", "1."), ("p", "First")]), ("100", [("a", "Corvin, Anna")]), ("700", [("a", "Brandt, Hugo")]), ("505", [("t", "Rain"), ("r", "Corvin"), ("r", "Brandt"), ("t", "Sun ; Moon")]), ("505", [("r", "lost"), ("t", "Wind")]), ("505", [("a", "Snow -- Hail"), ("g", "Ice"), ("x", "no")])], [("650", [("a", "piano")])]])
        run.say("one catalogue:\n  " + PieceLookup.mods(Data(mods.utf8)).map { told($0) + " · \($0.about)" }.joined(separator: "\n  ") + "\nanother one:\n  " + PieceLookup.marc(marc).map(told).joined(separator: "\n  "))
        run.say(PieceLookup.open.map { "\($0.name): \($0.address(["evening", "rain"]).absoluteString)" }.joined(separator: "\n") + "\n\(PieceLookup.names)")
        for (name, silent) in [("all answer", []), ("one is silent", ["swisscovery"]), ("none answers", ["harvard", "swisscovery", "obvsg"])] as [(String, [String])] {
            var lookup = PieceLookup()
            lookup.load = { url in
                if silent.contains(where: url.absoluteString.contains) { throw URLError(.timedOut) }
                return url.absoluteString.contains("harvard") ? Data((Self.mods("Evening Rain", composer: "Corvin, Anna") + Self.mods("Evening Rain", composer: "") + Self.mods("The Evening Rain over the town", composer: "Brandt, Hugo")).utf8) : Self.marc([[("245", [("a", "Evening Rain")]), ("100", [("a", "Corvin, Anna")]), ("650", [("a", "piano")])], [("245", [("a", "Evening Rain")]), ("100", [("a", "Brandt, Hugo")]), ("650", [("a", "piano")])]])
            }
            for most in [12, 2] { let answer = await lookup.pieces("evening rain", most: most); run.say("\(name), at most \(most): " + answer.pieces.map { "“\($0.title)” · \($0.composer) · \($0.library)" }.joined(separator: " | ") + " · silent \(answer.silent)") }
        }
        try run.compare("shelf libraries")
    }

    // MARK: The search of the settings

    /// A table of what words mean, made for these tests: each word points where its group does, and a little to a side of its own.
    private static func meaning(_ groups: [[String]], rare: Set<String> = []) -> Meaning {
        var all: [(word: String, numbers: [Int8])] = []
        for (group, words) in groups.enumerated() {
            for (number, word) in words.enumerated() {
                var numbers = [Int8](repeating: 0, count: 16)
                numbers[group % 16] = 100
                numbers[(group + 3 + number) % 16] = Int8(truncatingIfNeeded: 12 + 5 * number)
                all.append((word, numbers))
            }
        }
        all.sort { Array($0.word.utf8).lexicographicallyPrecedes(Array($1.word.utf8)) }
        var text = Data(all.map { $0.word + "\n" }.joined().utf8)
        while text.count % 4 != 0 { text.append(0) }
        var out = Data()
        func add(_ value: some Any) { withUnsafeBytes(of: value) { out.append(contentsOf: $0) } }
        add(UInt32(all.count)); add(UInt32(16)); add(UInt32(text.count))
        out.append(text)
        for (number, own) in all.enumerated() { add(UInt16(rare.contains(own.word) ? 20_000 + number : 10 * number)) }
        if all.count % 2 == 1 { add(UInt16(0)) }
        for _ in all { add(Float(0.01)) }
        for own in all { out.append(contentsOf: own.numbers.map { UInt8(bitPattern: $0) }) }
        return Meaning(out)!
    }

    private static let findables: [Findable] = {
        func row(_ name: String, _ about: String?, _ place: String, also: [String] = []) -> Findable { Findable(id: "\(place) › \(name)", name: name, about: about, place: place.isEmpty ? [] : place.components(separatedBy: " › "), also: also) }
        var all: [Findable] = [
            row("Beat volume", "How loud the ticks are.", "Metronome"), row("Ticks between slow beats", "Lighter ticks that divide the beat.", "Metronome"), row("Tempo", "How fast the music goes, in beats a minute.", "Sight reading"), row("Tempo", "How fast the scales go.", "Technique"), row("Metronome", "Sound, beats and the count before the music.", ""),
            row("Sight reading", "New music in time.", ""), row("Technique", "Scales and exercises.", ""), row("Colors of the notes", "Green is right, red is wrong.", "Look"), row("Look", nil, ""), row("Size of the music", "How large the staff is drawn.", "Look", also: ["Large", "Small"]), row("Dark page", "The colors of the page at night.", "Look"),
            row("Time before a new key signature", "How long it is counted before another key comes.", "Sight reading"), row("Hands", "Which hand plays.", "Technique", also: ["Both", "Right alone", "Left alone"]), row("Fingering", "Numbers over the notes.", "Look"), row("Pedals", "What each pedal does.", ""), row("Right pedal", nil, "Pedals", also: ["Start", "Pause", "Nothing"]),
            row("Left pedal", "What it does while nothing is played.", "Pedals", also: ["Start", "Skip"]), row("Chosen chords", "Which kinds come.", "Chords"), row("Chords", "Play what the symbol says.", ""), row("Short: held for at most", "How long a short note may be held.", "Strictness"), row("Strictness", "How exactly it has to be right.", ""), row("Remind me", "A message when it is time for a break.", "Messages"),
            row("Messages", nil, ""), row("The 4th finger", "Exercises for the weakest finger.", "Technique"), row("Repeats as printed", "What is repeated on the page is played twice.", "Pieces"), row("Favorites first", "What you like stands at the top.", "Pieces"), row("Pieces", nil, ""), row("Memorize", "The notes disappear bit by bit.", "Pieces"), row("Ghost's hand", "The app plays one hand.", "Pieces")]
        let roots = ["C", "C♯", "D♭", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"], kinds = ["", "m", "7", "maj7", "m7", "m7♭5", "dim7", "dim", "aug", "sus4", "6", "m6", "9", "m9", "13", "7♭9", "7♯9", "add9", "6/9", "m(maj7)", "7alt"]
        for kind in kinds { all.append(row("C" + kind, nil, "Chords › Chosen chords › Kinds", also: ["like " + "C" + kind])) }
        for root in roots { all.append(row(root + " major", nil, "Sight reading › Keys")); all.append(row(root + " minor", nil, "Sight reading › Keys")) }
        for root in roots { for kind in kinds { all.append(row(root + kind, nil, "Chords › Order")) } }
        for count in 1...7 { all.append(row("\(count) sharp\(count > 1 ? "s" : "")", nil, "Sight reading › Signs")); all.append(row("\(count) flat\(count > 1 ? "s" : "")", nil, "Sight reading › Signs")) }
        for number in 0..<80 { all.append(row(["Waltz", "Song", "March", "Étude", "Air"][number % 5] + " of the \(["river", "hill", "lake", "garden"][number % 4]) no. \(number + 1)", nil, "Pieces › Tunes")) }
        return all
    }()

    nonisolated static let typed: [[String]] = [
        ["tempo", "Tempo", "temp", "tmpo", "tepmo", "tempos", "speed", "how fast", "fast", "faster", "bpm", "pace", "quick", "slow beats", "slwo", "metronome", "metronme", "metronom", "click", "tick", "ticks", "beat volume", "volume beat", "loud", "louder", "loudest", "loudness", "quiet", "beep", "beet", "volum", "turn down", "turn up", "turn_up", "count in", "countin", "countdown"],
        ["colour", "colours", "color", "coloured notes", "grey", "gray", "favourite", "favourites", "memorise", "memorising", "memorize", "metre", "centre", "practise", "practice", "honour", "our", "dark", "night", "theme", "red", "green", "blue", "size", "bigger", "biggest", "sizes", "small", "large", "zoom", "stave", "staff", "page", "hand", "hands", "left hand", "right alone", "both", "fingering", "fingerings", "finger", "fourth finger", "4th finger", "4 finger", "four"],
        ["pedal", "pedals", "pedall", "right pedal", "pedal right", "rightpedal", "right pedal pause", "skip", "nothing", "start", "remind", "reminder", "message", "messages", "notify", "break", "tired", "how do I change the tempo", "the", "a", "to the", "I want to set the pedal", "what does the left pedal do", "ghosts", "ghost’s", "ghost's hand", "sightreading", "sight reading", "sight-reading", "sigth reading", "reading", "readin", "key signature", "keysignature", "signature", "new key", "staccato", "short", "held", "strict", "strictnes", "tolerance"],
        ["C", "c major", "C major", "Cmaj7", "C maj7", "CΔ", "Cma7", "CM7", "c major seventh", "c maj seven", "Cmj7", "Cm7", "C minor 7", "c minor seventh", "C-7", "C−7", "Cmin7", "Cmi7", "cm7b5", "Cm7♭5", "Cø", "Cø7", "c half diminished", "c half diminished seventh", "C°", "C°7", "Co7", "Cdim7", "c diminished", "c fully diminished", "C+", "Caug", "c augmented", "Csus4", "Csus", "c suspended fourth", "C6", "c sixth", "C6/9", "C69", "Cadd9", "c added ninth", "C7#9", "C7♯9", "C7+9", "C7-9", "C7b9", "C7(b9)", "Cm(maj7)", "CmM7", "c minor major seventh", "C7alt", "c altered", "c dominant seventh", "C13", "c thirteenth", "C9", "c ninth"],
        ["Bb7", "B♭7", "b flat 7", "B-flat seventh", "bb minor", "b flat minor", "Bbm", "bes", "A#7", "D#m7", "d sharp minor 7", "Gb", "g flat major", "F#", "f sharp", "f sharp minor", "F#m", "fis", "C#m", "db", "D♭ major", "eb", "E flat", "ab m7", "h7", "m7", "maj7", "7alt", "m7b5", "sus4", "dim", "13", "3 flats", "three flats", "e flat major signature", "2 sharps", "4 sharps", "sharps", "flats", "1 flat", "c minro", "c mnior 7", "diminshed", "c diminishd", "augmentd", "seventh", "C/E", "6/9", "Dmja9", "Cm7x", "7"],
        ["waltz", "walz", "waltz of the river", "river waltz", "wal riv", "etude", "étude", "Etude of the hill", "song 2", "no. 17", "17", "no 17", "march garden", "air", "aire", "garden", "gardens", "gardn", "x", "zz", "qqqq", "xylophone", "   ", "", "!!!", "ß", "日本", "like C", "quavers", "semitone", "stopwatch", "how loud is it", "ticking", "jaz", "practice round", "repeats", "repeat again", "printed twice", "weakest", "top"]]

    /// By its name, a part of it, mistyped, by another word, as a chord in every writing: what comes first. Without a table of meanings, with one, and with known searches.
    @Test(arguments: 0..<3) func settingsAreSearched(_ kind: Int) throws {
        var run = WholeRun()
        let groups = [["tempo", "speed", "fast", "slow", "pace", "stopwatch"], ["volume", "loud", "noise", "quiet", "beep"], ["color", "red", "green", "night", "dark", "theme", "paint"], ["pedal", "foot", "##al", "##s", "start"], ["hand", "finger", "left", "right", "thumb"], ["music", "notes", "staff", "page", "jazz", "song", "waltz"],
                      ["time", "count", "minute", "long", "short", "clock"], ["key", "signature", "sharp", "flat", "scale", "ped", "##tle"], ["break", "message", "remind", "tired", "rest"], ["play", "plays", "played", "practice", "exercise", "exercises"]]
        let searches = "Tempo | How fast the music goes, in beats a minute. | stopwatch, how quick is it, bpm setting\nTempo | | velocity\nDark page | | night mode, black screen, paint it dark\nTempo | none has this | adagio\nSize of the music | | quavers, bigger notes, zoom in\nCm7♭5 | | semitone\nnone | | none"
        let finder = switch kind {
        case 0: Finder(Self.findables, meaning: nil, searches: [:])
        case 1: Finder(Self.findables, meaning: Self.meaning(groups, rare: ["jazz", "paint", "waltz"]), searches: [:])
        default: Finder(Self.findables, meaning: Self.meaning(groups), searches: Meaning.searches(searches))
        }
        for text in Self.typed.joined() { run.say("“\(text)”: " + finder.find(text, limit: 7).map { "\($0.place.last ?? "") \($0.name)" }.joined(separator: ", ")) }
        run.say("many of them: \(finder.find("c").count) \(finder.find("major", limit: 200).count) \(finder.find("tempo", limit: 1).count)")
        if kind == 2 {
            run.say("searches " + Meaning.searches(searches).sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.map { "“\($0.about)” \($0.words)" }.joined(separator: " "))" }.joined(separator: "; "))
            let own = Self.meaning(groups, rare: ["jazz"])
            for words in [["tempo"], ["pedal"], ["pedals"], ["pedtle"], ["pedfoot"], ["none"], [], ["tempo", "none"], ["red", "green"]] { run.say("\(words): " + (own.vector(words)?.map { String(format: "%.3f", $0) }.joined(separator: " ") ?? "none") + ", rank \(words.first.flatMap(own.rank) ?? -1)") }
            run.say("none of \([Data(), Data([1, 2, 3]), Data(repeating: 0, count: 12)].map { Meaning($0) == nil })")
        }
        try run.compare("shelf settings are searched \(["by their words", "by what they mean", "by known searches"][kind])")
    }

    /// Words beside each other: how much is wrong between them.
    @Test func lettersAreCompared() throws {
        var run = WholeRun()
        for (a, b) in [("tempo", "tempo"), ("tmpo", "tempo"), ("temmpo", "tempo"), ("tepmo", "tempo"), ("lempo", "tempo"), ("tem", "tempo"), ("", "tempo"), ("tempo", ""), ("tempos", "tempo"), ("metronme", "metronome"), ("etronome", "metronome"), ("ab", "ba"), ("a", "b"), ("c7", "c9"), ("loud", "cloud"), ("aabb", "ab"), ("pedall", "pedal"), ("xyz", "metronome")] {
            run.say("\(a) for \(b): " + [0, 8, 13, 22, 30].map { limit in let own = Letters(a).cost(to: Letters(b), atMost: limit); return "\(own.whole)/\(own.begun)" }.joined(separator: " ") + (Letters(a).isSign ? " a sign" : ""))
        }
        try run.compare("shelf letters are compared")
    }

    // MARK: The player's pieces

    @Test func piecesAreKept() throws {
        var run = WholeRun(), names: [String] = []
        Log.on = true
        let folder = scratch.appending(path: UUID().uuidString)
        Pieces.shared = Pieces(folder)
        func add(_ right: String, _ left: String? = nil, _ title: String, sharps: Int = 0) -> String {
            var own = Work(id: Pieces.newID(), sheet: sheet([(0, right)] + (left.map { [(1, $0)] } ?? []), title: title), source: .hand)
            own.sheet.bars[0].sharps = sharps
            own.added = Self.noon + Double(names.count) * 3600
            Pieces.shared.save(own)
            names.append(own.id)
            run.hides[own.id] = "piece \(names.count)"
            return own.id
        }
        let two = "C4:4 D4:4 E4:4 F4+A4:4 | G4:8 F4:8 E4:8 D4:8 C4:8 D4:8 E4:8 F4:8", low = "C3:2 G3:2 | E3:1"
        let first = add(two, nil, "Little tune"), second = add([two, two, two].joined(separator: " | "), [low, low, low].joined(separator: " | "), "Longer tune", sharps: 2), third = add("C4:4 r:4 r:2", "r:1", "One note", sharps: -3)
        for (id, bars, apart) in [(first, 0..<2, nil), (first, 0..<2, 1), (first, 0..<1, 2), (second, 1..<5, nil), (second, 0..<6, nil), (second, 2..<3, nil), (second, 1..<5, nil), (third, 0..<1, nil), (third, 0..<1, 1), ("none", 0..<1, nil)] as [(String, Range<Int>, Int?)] {
            let own = Pieces.shared.add(bars, of: id, apart: apart)
            run.say("passage \(bars) \(apart.map { "\($0) apart" } ?? ""): \(own.map { "\($0.id.split(separator: "/").last ?? "") \($0.bars) on \($0.isOn), “\(Pieces.shared[id]!.name($0))”, fits \(Pieces.shared[id]!.fits(bars, apart)), staves \(Pieces.shared[id]!.staves(bars).sorted())" } ?? "none")")
        }
        for id in names { for excerpt in Pieces.shared[id]?.excerpts ?? [] {
            let items = Pieces.shared.items(of: excerpt, Pieces.shared[id]!)
            run.say("\(excerpt.id): " + items.map { String($0.split(separator: ":").last ?? "") }.joined(separator: " ") + "; with few keys " + Pieces.shared.items(of: excerpt, Pieces.shared[id]!, on: Room(keys: 25)).map { String($0.split(separator: ":").last ?? "") }.joined(separator: " "))
            for item in [items.first, items.last, items.dropFirst(4).first].compactMap({ $0 }) {
                let own = try Pieces.shared.sheet(item), found = Pieces.shared.find(item)
                run.say("  \(item) “\(Pieces.shared.name(item) ?? "-")” \(found?.key?.name ?? "no key"): " + own.bars.map { bar in (bar.sharps.map { "signs \($0) " } ?? "") + bar.voices.map { voice in "\(voice.staff) " + voice.events.map { event in event.pitches.map { "\($0.key)" }.joined(separator: "+") + ":\(event.length.type)" }.joined(separator: " ") }.joined(separator: " / ") }.joined(separator: " | "))
            }
        } }
        for item in ["none", "none:7", "\(first):7", "\(first)/9:7"] { run.say("\(item): \(Pieces.shared.name(item) ?? "no name") \(Pieces.shared.find(item) == nil ? "not there" : "there") \((try? Pieces.shared.sheet(item)) == nil ? "no sheet" : "a sheet")") }
        for octaves in 1...2 { run.say("doubled \(octaves): " + Pieces.shared[second]!.sheet.doubled(octaves).bars.prefix(2).map { bar in bar.voices.map { voice in "\(voice.staff) " + voice.events.map { $0.pitches.map { "\($0.key)" }.joined(separator: "+") }.joined(separator: " ") }.joined(separator: " / ") }.joined(separator: " | ")) }
        let few = Pieces.shared[second]!.exercise(1..<4), other = Pieces.shared[second]!.exercise(0..<1)
        for own in [few, other] { run.hides[own.id] = "exercise \(own.title)"; Pieces.shared.save(own) }
        run.say("listed \(Pieces.shared.listed.map(\.title)), exercises \(Pieces.shared.exercises.map(\.title)), all \(Pieces.shared.items.count) items, own " + Pieces.shared.all.flatMap(\.excerpts).map { "\(Pieces.shared.isOwn($0.id)) \(Pieces.shared.isExercise($0.id)) \(Pieces.shared.added($0.id) ?? -1)" }.joined(separator: ", "))
        for round in 0..<14 { Pieces.shared.played(second, [0: .init(share: Double(round % 5) / 4, isSlow: round % 6 == 5, day: round), 3: .init(share: 1, day: round), 99: .init(share: 1)]) }
        Pieces.shared.played("none", [0: .init(share: 1)])
        run.say("plays " + Pieces.shared[second]!.plays.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.map { "\($0.share)\($0.isSlow ? "s" : "")" })" }.joined(separator: " ") + "; weak \(Pieces.shared[second]!.weak), sections \(Pieces.shared[second]!.sections), key \(Pieces.shared[second]!.sheet.key(at: 1).name)")
        Pieces.shared.keep(Data("4 5 1".utf8), "fingers", of: first); Pieces.shared.save(picture: Data([1, 2, 3]), of: first)
        run.say("kept \(Pieces.shared.kept(first, "fingers").map { String(decoding: $0, as: UTF8.self) } ?? "-") \(Pieces.shared.kept(first, "none") == nil) \(FileManager.default.fileExists(atPath: Pieces.shared.picture(first).path))")
        Pieces.shared.flush()
        // Read again, one of them damaged and one from an older version.
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).sorted { $0.path < $1.path }
        run.say("files \(files.map { $0.lastPathComponent.replacingOccurrences(of: $0.deletingPathExtension().lastPathComponent, with: run.hides[$0.deletingPathExtension().lastPathComponent] ?? "another") }.sorted())")
        try Data("{".utf8).write(to: folder.appending(path: third + ".json"))
        var again = Pieces(folder)
        run.say("again \(again.all.map(\.title).sorted()), the same \(again[first] == Pieces.shared[first]), \(again.items.count) items")
        again.delete(first); again.delete("none"); again.flush()
        again = Pieces(folder)
        run.say("without one \(again.all.map(\.title).sorted()), \(again.kept(first, "fingers") == nil)")
        Pieces.shared = Pieces(scratch.appending(path: UUID().uuidString))
        try run.compare("shelf pieces are kept")
    }
}
