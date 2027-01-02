import Foundation
import PDFKit
import Testing

/// Whole runs of the shelf: books, contents pages, the search, the list of pieces and the user's own list, each with made-up input of every kind it knows. What the user would get of it is written down and compared with what stands in RuleTests/Runs/, as in RunTests.
/// Composers and pieces are made up here; a name that the app itself knows by heart (an editor, whose numbers begin with BWV) is used where its rule is about that name.
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct ShelfRunTests {
    init() throws {
        try MadeMusic.takesPlace()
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
        15|blue|Grey in Amber||||7
        15|free|All Greys||||2
        15|brown|Sweet Nora Brown||||3
        16|milt|Freddie Farmhand (arrangement)||||3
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
        20|cz299|School of Patience|Op. 299|||7
        20|cz299-1|Exercise No. 1|Op. 299 No. 1|School of Patience||2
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
            Miles Marlow: Grey in Amber
            Charles Marlow: Grey in Amber
            C. Marlow: Grey in Amber
            Marlow: Grey in Amber
            Charlie Marlow: Grey and Amber Day
            Miles Marlow: Freddie Farmhand
            Milton Marlow: Freddie Farmhand
            attrib. Marlow: Freddie Farmhand
            Miles Marlow & Bill Stone: Freddie Farmhand
            Miles Marlow: All Greys
            Marlow: Sweet Nora Bright
            Marlow: Sweet Nora Brown / Over the Harbour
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
            School of Patience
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
        Row("Nocturnes", "Friedrich Veldmann"), Row("Nocturnes op. 9", "Veldmann, Friedrich"), Row("NOCTURNES FOR THE PIANO", "VELDMANN  FRIEDRICH"), Row("Nocturnes / edited by Jan Eller", "Veldmann, F."), Row("Nocturnes / hrsg. von Jemand", "Veldman, Fredrik"),
        Row("Nocturnes (Hal Leonard Piano Library)", "Veldmann"), Row("Nocturnes (North series)", "F. X. Veldmann"), Row("Nocturnes - Piano Solo", "Veldeman, Friedrich"), Row("Nocturnes, with CD", "Friedr. Veldmann"), Row("Nocturnes - Softcover - A Note", "Veldmann, Georg"),
        Row("Nocturnes With Online Audio", "Friederich Veldmann"), Row("Nocturnes® & Ballades", "Friedrich Veldmann"), Row("Sonatas 1 (v. 1)", "Anna Corvin"), Row("Sonatas, Volume 1 (vol. 1)", "Corvin, Anna"), Row("Miniatures op. 15, piano solo", "Corvin, A."),
        Row("Op. 28, piano solo", "Veldmann"), Row("CD", "Veldmann"), Row("Selected Nocturnes", "Veldmann"), Row("Complete Nocturnes", "Veldmann"), Row("Three Nocturnes", "Veldmann"), Row("Nocturnes, Volume 2", "Veldmann"), Row("2 Waltzes", "Anna Corvin"), Row("Waltzes", "Anna Corvin"),
        Row("Preludes op. 28", "Veldmann"), Row("24 Preludes", "Veldmann", ["Prelude op. 28 no. 1", "Prelude op. 28 no. 2"]), Row("Preludes op. 28", "Veldmann", ["Prelude op. 28 no. 1", "Prelude op. 28 no. 2", "An unknown prelude"]), Row("Preludes op. 28", "Veldmann", (1...20).map { "Prelude op. 28 no. \($0)" }),
        Row("Preludes op. 28", "Veldmann", ["Agitato", "Lento", "Vivace"]), Row("Preludes and Etudes op. 28 to 10", "Veldmann"), Row("Sonatas op. 2 to 28", "Anna Corvin"), Row("Works op. 2 to 28", "Anna Corvin"), Row("Album for the Garden op. 39", "Anna Corvin"), Row("Album for the Garden", "Anna Corvin"),
        Row("Album for the Garden", "Anna Corvin", ["Morning Prayer", "The Wooden Rider", "March", "Sweet Evening", "Nobody knows it"]), Row("Scenes from the River op. 15", "Anna Corvin", ["Scenes from the River op. 15", "Of Distant Boats", "Reverie"]),
        Row("Scenes from the River", "Corvin, Anna", ["Scenes from the River op. 15"]), Row("Evenings", "Corvin, Anna", ["Reverie op. 15", "Of Distant Boats from op. 15", "Reverie op. 15 no. 7", "Reverie op. 15 no. 7"]), Row("Four Marches op. 76", "Corvin, Anna", ["March op. 76"]),
        Row("Veldmann: Nocturnes", "Friedrich Veldmann"), Row("Veldmann -- Nocturnes", "Friedrich Veldmann"), Row("Veldmann -- Nocturnes", "Jan Eller"), Row("Veldmann - Corvin - Brandt", "Friedrich Veldmann"), Row("Veldmann and his friends", "Friedrich Veldmann"), Row("Veldmann preludes for all", "Friedrich Veldmann"),
        Row("Veldmann", "Friedrich Veldmann"), Row("VELDMANN", "Friedrich Veldmann"), Row("Friedrich Veldmann: his best", ""), Row("The best of Friedrich Veldmann", "Willard Palmer"), Row("The best of Veldmann", ""), Row("The best of Corvin", ""), Row("Anna Corvin for beginners", ""), Row("Marlow and Veldmann", ""),
        Row("Hugo Brandt and Anna Corvin", ""), Row("Songs of Clara Rose", ""), Row("First Folk Song Book", ""), Row("Six Sonatinas", "Various"), Row("Sonatinen", "Divers compositeurs"), Row("Piano Pieces", "Hal Leonard Corp."), Row("Piano Pieces", "Somebody Unknown"), Row("PIANO PIECES", "SOMEBODY UNKNOWN"),
        Row("Two Evenings", "Somebody Unknown", ["Lantern Song", "Morning Prayer", "op. 39 no. 1"]), Row("Two Evenings", "Various", ["Lantern Song", "Morning Prayer", "op. 39 no. 1"]), Row("Two Evenings", "Hal Leonard Corporation", ["The Wooden Rider", "Something else"]),
        Row("Sonatina Album", "Zimmerli, Karl", ["Corvin: Morning Prayer", "Veldmann: Nocturne op. 9 no. 2", "Haydn: Sonata Hob. XVI:35", "School of Patience"]), Row("Sonatina Album", "Anna Corvin", ["Corvin: Morning Prayer", "Lantern Song / Peter Corvin", "Of Distant Boats", "Reverie"]),
        Row("Notebook for Anna", "Johann Sebastian Bach", ["Minuet in G, BWV Anh. 114", "Minuet in G minor, BWV Anh. 115", "Sonata / C.P.E. Bach", "Solfeggietto (C.P.E. Bach)", "Musette in D"]), Row("Notebook for Anna", "Bach, Johann Christian", ["Minuet in G", "Solfeggietto"]),
        Row("Tunes", "", ["Polka [Anna Corvin]", "March op. 39 no. 3 [Anna Corvin]"]), Row("Tunes", "Anna Corvin", ["Polka [Anna Corvin]", "March op. 39 no. 3 [Anna Corvin]"]), Row("Tunes", "", ["Polka [Nobody here]", "March [Nobody here]"]), Row("Tunes", "", ["Polka [Anna Corvin]"]), Row("Tunes", "", ["Polka [Anna Corvin]", "March"]),
        Row("Ten Tunes", "", (1...10).map { "Tune \($0)" }), Row("Nine Tunes", "", (1...9).map { "Tune \($0)" }), Row("R&amp;B &quot;Tunes&quot; &#8211; for all", "", ["Rock &amp; Roll", "Nanny&#x2019;s song"]), Row("<Smyrne.>", "Anna Corvin"),
        Row("Etudes", "Skrâbin, Aleksandr", ["op. 8 no. 12"]), Row("Etudes", "Scriabine"), Row("Airs", "O'Neil, Sean", ["The Harbour Light"]), Row("Airs", "Oʹneil, S.", ["The Harbour Light"]), Row("Airs", "ONEIL SEAN"), Row("Tangos", "Vega de la Torre, L.", ["Tango in D"]), Row("Pieces", "Tal, E.", ["Winter Morning", "Winter Evening"]), Row("Pieces", "Tal, Emma"),
        Row("Smith's pieces", "Zimmerlin, Hans", ["School of Patience"]), Row("25 Easy Studies op. 100", "Corvin, Annette", ["Arabesque"]), Row("25 Easy Studies op. 100, 2 15 25", "Peter Corvin"), Row("Album for the Garden op. 39", "Corvin, Xaver"), Row("Album for the Garden op. 39", "Xaver Corvin", ["Album for the Garden op. 39"]),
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
        for text in ["978-0-7390-3687-7", "9780739036877", "0-7390-3687-4", "0739036874", "0-7390-3687-0", "0-8044-2957-X", "080442957X", "X804429570", "979-0-2018-0185-8", "M-2018-0185-8", "M 2018 0185 9", "9790201801858", "9770201801858", "9790201801859", "817388-R100", "817388 - R 20", "817388-R1", "0817388012345", "0123456789012", "123456789012", "KPSZ-0500", "ä 12", "", "9791234567896", "9780000000002"] {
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
            ("print alone", [(0, .print(["ISBN 0-7390-3687-4"])), (1, .print(["ISBN 0-7390-3687-4"])), (2, .print(["ISBN 0-7390-3687-4"])), (7, .print(["ISBN 0-7390-3687-4"])), (12, .print(["ISMN M-2018-0185-8"])), (13, .print(["ISBN 0-7390-3687-4"])), (14, .print(["ISMN M-2018-0185-8"])), (15, .print(["ISMN M-2018-0185-8"]))]),
            ("two numbers in print", [(0, .print(["ISBN 0-7390-3687-4", "ISMN M-2018-0185-8"])), (1, .print(["ISBN 0-7390-3687-4", "ISMN M-2018-0185-8"]))]),
            ("the publisher's number", [(0, .print(["817388", "817388-R100"])), (1, .print(["817388-R100"])), (2, .print(["817388", "5012345678900"])), (3, .print(["817388", "5012345678900"])), (4, .codes(["998877"])), (4.5, .print(["817388"])), (5, .print(["the 817388"])), (5.5, .print(["12"]))]),
            ("unknown, then the number comes", [(0, .codes(["4006680123456"])), (0.5, .print([])), (1, .print([])), (1.3, .print([])), (1.4, .codes(["4006680123456"])), (1.6, .print([])), (1.7, .print([])), (1.9, .print(["ISBN 0-7390-3687-4"])), (3.5, .codes(["4006680123456"]))]),
            ("the code is gone too long", [(0, .codes(["4006680123456"])), (2, .print(["ISBN 0-7390-3687-4"])), (2.5, .codes(["4006680123456"])), (6, .codes(["4006680123456"])), (6.5, .print([])), (7.2, .print([])), (7.4, .print([])), (7.45, .print([])), (7.5, .print([]))])]
        for (name, looks) in ways {
            var scan = BookScan { known[$0] }
            run.say(name)
            for (at, look) in looks {
                let now = Self.noon.addingTimeInterval(at), found = switch look { case .codes(let all): scan.see(codes: all, now); case .print(let all): scan.see(print: all, now) }
                run.say("  \(at) \(look): \(found.map { "\($0)" } ?? "-")\(scan.isReading ? ", reading" : "")")
            }
        }
        for line in ["ISBN 0-7390-3687-4", "ISBN: 978-0-7390-3687-7", "ISBN-13: 978-0-7390-3687-7", "ISBN 10 0739036874", "ISBN O-7390-3687-3", "ISBN 0-7390-3687-0", "ISMN 979-0-2018-0185-8", "ISMN M-2018-0185-8", "M-2018-0185-8", "M 2018 0185 8", "XM-2018-0185-8", "979–0–2018–0185–8", "979-0-2018-0185-8 and more", "9 780739 036877", "9 780739 036877 >", "9 780739 036877 51295", "9 780739 036877 12", "9 7 8 0739036877", "19780739036877", "isbn 0 8044 2957 x", "ISBN 0-7390-3687-4 ISBN 0-8044-2957-X", "no number", "", "ISBN 97S-0-7390-3687-7", "ISBN I-2345-6789-X", "ISBN 1-2345-6789-X"] { run.say("“\(line)”: " + BookScan.numbers(line).joined(separator: " ")) }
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
            Grey in Amber @0.85 11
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
        /// Without the time that the Mac took.
        func say(_ text: String) { Log.lines = Log.lines.map { $0.replacing(#/ in \d+ ms/#, with: " in a moment") }; run.say(text) }
        for (name, data) in [("all", Self.marc(Self.records)), ("only the set", Self.marc([Self.records[5]])), ("nothing", Data())] { say("libraries, \(name):\n  " + Catalogues.marc(data).map(Self.told).joined(separator: "\n  ")) }
        say("another library:\n  " + Catalogues.harvard(Data((Self.mods("Nocturnes /", "op. 9", numbers: ["nothing", "9780739036877"], composer: "Veldmann, Friedrich.", publisher: "North Press,", contents: ["Nocturne -- Other ; X", "Third"]) + Self.mods("Sonata op. 2", "op. 13") + Self.mods("") + Self.mods("Album", "for the young")).utf8)).map(Self.told).joined(separator: "\n  "))
        for (name, page) in [
            ("a book by one", "<title>Nocturnes (Sheet Music) by Hal Leonard</title><label>ISBN:</label> 9780739036877 <label>Composer: </label> Friedrich Veldmann</a><label>Publisher:</label>North Press</a><div class=\"song-list-container\"><li>Nocturne <b>1</b></li><li>Nocturne 2</li></div>"),
            ("by several, with their names", "<title>Tunes by Hal Leonard</title><label>ISBN:</label>9780739036877<label>Composer:</label>Various</a>Contents: VELDMANN: Nocturne • Prelude • ANNA CORVIN: Polka • March<br><div class=\"song-list-container\"><li>Nocturne</li><li>Prelude</li></div>"),
            ("by several, songs with names", "<title>Tunes (123456)</title><label>ISBN:</label>9780739036877Contents: VELDMANN: Nocturne • Prelude<br><div class=\"song-list-container\"><li>Nocturne (Veldmann)</li><li>Prelude (Veldmann)</li><li>Polka (Corvin)</li></div>"),
            ("contents without names", "<title>Tunes</title><label>ISBN:</label>9780739036877Contents: Nocturne • Prelude<"), ("songs alone", "<title>Tunes</title><label>ISBN:</label>9780739036877<div class=\"song-list-container\"><li>Nocturne</li></div>"),
            ("another number", "<title>Tunes</title><label>ISBN:</label>9780739036899"), ("no title", "<label>ISBN:</label>9780739036877")] { say("a shop, \(name): " + (Catalogues.shop(Data(page.utf8), "9780739036877").map(Self.told) ?? "nothing")) }
        for (name, text) in [("whole", #"{"docs":[{"title":"Nocturnes","subtitle":"for piano","author_name":["Veldmann","Other"],"publisher":["North Press"],"isbn":["x","0739036874"]},{"title":"Bare","subtitle":""}]}"#), ("empty", #"{"docs":[]}"#), ("broken", "<html>")] { say("the open library, \(name):\n  " + Catalogues.open(Data(text.utf8)).map(Self.told).joined(separator: "\n  ")) }
        say("a page of pieces: " + Catalogues.pieces("<p>Nocturne in E flat [Veldmann] </p><li>Polka [Corvin]</li><li>Polka [Corvin]</li><b>No name</b><i>[Corvin]</i>").joined(separator: " | "))
        for text in ["a <b>b</b>&nbsp;c", "&#8217;&#x2019;&#39;&#039;", "&lt;&lt;The&gt;&gt; Album &amp; &quot;more&quot; &lt;1&gt;", "&eacute;&egrave;&uuml;&ouml;&auml; &ldquo;x&rdquo; &lsquo;y&rsquo; &ndash; &bull;", "&#xFFFFFFFF; &#; \n two\t\tspaces "] { say("“\(text)” is “\(Catalogues.plain(text))”") }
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
                say("\(name), the others \(isSilent ? "silent" : "with nothing"): " + (found.map { "\($0.isWhole ? "whole" : "not whole")\n  " + $0.books.map(Self.told).sorted().joined(separator: "\n  ") } ?? "no answer"))
                if isSilent { say("  asked:\n    " + asked.all.sorted().joined(separator: "\n    ")) }
                let books = Books(root.appending(path: UUID().uuidString), Self.list(), Self.table([Row("Nocturnes", "Friedrich Veldmann", ["op. 9 no. 1", "op. 9 no. 2"], edition: "NP 9")]), all)
                books.add(number: number)
                await go(60) { books.asked.isEmpty }
                for _ in 0..<200 where !books.asked.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
                say("  on the shelf: " + told(books, number))
            }
            let words = Catalogues { url in
                guard let own = there.first(where: { url.absoluteString.contains($0.0) }) else { throw URLError(.timedOut) }
                return Data(own.1.utf8)
            }
            say("  by words: " + ((await words.books(title: "Nocturnes op. 9 a"))?.map(Self.told).sorted().joined(separator: " || ") ?? "no answer") + " | by nothing: \((await words.books(title: "-"))?.count ?? -1)")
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
        /// Without the time that the Mac took.
        func say(_ text: String) { Log.lines = Log.lines.map { $0.replacing(#/ in \d+ ms/#, with: " in a moment") }; run.say(text) }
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
                say("\(own), the answer has \(name): " + told(books, number) + " · \(books[number]?.byHand ?? [])")
            }
        }
        // By typed words: the table first, the catalogues where it has nothing or for other editions.
        let data = Self.marc([Self.records[0], Self.records[1], Self.records[2], Self.records[0]]), books = Books(root, list, table, Catalogues { url in if url.absoluteString.contains("41SLSP") { return data }; throw URLError(.timedOut) })
        for (text, further) in [("nocturnes", false), ("nocturnes", true), ("ballades", false), ("abc", false), ("abc", true), (number, true), ("", true)] { say("searched “\(text)”\(further ? ", further" : ""): " + (await books.search(text, further: further)).map { "\($0.id) “\($0.title)”" }.joined(separator: ", ")) }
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
        if n % 17 != 0 { row["trains"] = [areas[n % 14]: 40 + n * 7 % 60, areas[(n + 4) % 14]: 30 + n * 11 % 70, areas[(n * 3 + 1) % 14]: 75 + n % 26] }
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
            for most in [12, 2] {
                let said = Log.lines.count, answer = await lookup.pieces("evening rain", most: most)
                // They answer side by side: which one is first differs from run to run.
                Log.lines[said...].sort()
                run.say("\(name), at most \(most): " + answer.pieces.map { "“\($0.title)” · \($0.composer) · \($0.library)" }.joined(separator: " | ") + " · silent \(answer.silent)")
            }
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

    // MARK: What is hard in a passage

    /// Chords as they are written, one after the other in bars of four quarters.
    private static func written(_ chords: [[Int]], _ unit: String) -> String {
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"], size = ["2": 2, "4": 4, "8": 8, "8t": 12, "16": 16][unit]!
        let all = chords.map { keys -> String in keys.isEmpty ? "r:\(unit)" : keys.map { "\(names[$0 % 12])\($0 / 12 - 1)" }.joined(separator: "+") + ":\(unit)" }
        return stride(from: 0, to: all.count, by: size).map { first -> String in
            let own = Array(all[first..<min(first + size, all.count)])
            return (own + Array(repeating: "r:\(unit)", count: size - own.count)).joined(separator: " ")
        }.joined(separator: " | ")
    }
    /// Steps over a first key, one chord after the other.
    private static let figures: [(name: String, chords: [[Int]])] = {
        func line(_ steps: [Int]) -> [[Int]] { steps.map { [$0] } }
        func twice(_ one: [[Int]], _ count: Int) -> [[Int]] { Array(repeating: one, count: count).flatMap { $0 } }
        let scale = [0, 2, 4, 5, 7, 9, 11, 12, 14]
        var out: [(name: String, chords: [[Int]])] = []
        for count in 4...8 { out += [("\(count) notes up", line(Array(scale.prefix(count)))), ("\(count) notes down", line(scale.prefix(count).reversed()))] }
        for count in 4...7 { out += [("\(count) half steps", line(Array(0..<count))), ("\(count) whole steps", line((0..<count).map { 2 * $0 }))] }
        out += [("up and down", line([0, 2, 4, 5, 4, 2, 0])), ("a scale with a gap", line([0, 2, 4, 7, 9, 11])), ("half and whole steps", line([0, 1, 3, 4, 6, 7]))]
        for count in [2, 3, 4] { out += [("a trill \(count) times", twice([[0], [2]], count)), ("a trill from above \(count) times", twice([[1], [0]], count)), ("a tremolo \(count) times", twice([[0], [4]], count)), ("octaves broken \(count) times", (0..<count).flatMap { [[2 * $0], [2 * $0 + 12]] })] }
        out += [("one note and one more", twice([[0], [2]], 2) + [[0]]), ("thirds that tremble", twice([[0, 4], [2, 5]], 3)), ("thirds that tremble far apart", twice([[0, 4], [5, 9]], 3)), ("a tremolo of chords", twice([[0, 4], [7, 12]], 3)), ("a tremolo that crosses", twice([[0, 7], [4, 9]], 3)), ("the same key and no other", twice([[0], [0]], 3))]
        out += [("octave after octave", line([0, 12, 24, 12, 0, 12])), ("octaves down", (0..<4).flatMap { [[12 - 2 * $0], [-2 * $0]] })]
        for count in 2...4 { out += [("\(count) octaves", (0..<count).map { [scale[$0], scale[$0] + 12] }), ("\(count) chords", (0..<count).map { [scale[$0], scale[$0] + 4, scale[$0] + 7] })] }
        out += [("one octave again and again", twice([[0, 12]], 4)), ("octaves with a note inside", [[0, 7, 12], [2, 9, 14], [4, 11, 16]]), ("ninths", [[0, 14], [2, 16], [4, 17]])]
        out += [("2 thirds", [[0, 4], [2, 5]]), ("3 thirds", [[0, 4], [2, 5], [4, 7]]), ("one third again and again", twice([[0, 4]], 3)), ("3 sixths", [[0, 9], [2, 11], [4, 12]]), ("2 sixths", [[0, 9], [2, 11]]), ("3 fourths", [[0, 5], [2, 7], [4, 9]]), ("thirds and a note", [[0, 4], [2], [4, 7], [5, 9]])]
        for count in 3...5 { out.append(("one key \(count) times", twice([[0]], count))) }
        for count in 1...3 { out += [("low high middle high \(count) times", twice(line([0, 7, 4, 7]), count)), ("root fifth tenth \(count) times", twice(line([0, 7, 16, 7]), count)), ("root fifth and minor tenth \(count) times", twice(line([0, 7, 15, 12]), count)), ("low high middle high over an octave \(count) times", twice(line([0, 14, 4, 14]), count))] }
        for (name, tones) in [("major", [0, 4, 7]), ("minor", [0, 3, 7]), ("diminished", [0, 3, 6]), ("augmented", [0, 4, 8]), ("seventh", [0, 4, 7, 10]), ("diminished seventh", [0, 3, 6, 9]), ("minor seventh", [0, 3, 7, 10]), ("major seventh", [0, 4, 7, 11]), ("half-diminished", [0, 3, 6, 10]), ("no chord", [0, 5, 11]), ("fifth", [0, 7])] {
            let wide = tones + tones.map { $0 + 12 }
            out += [("\(name) up", line(wide)), ("\(name) turned", line([0, 2, 1, 2, 0, 2, 1, 2].map { tones[min($0, tones.count - 1)] })), ("\(name) up and down", line(tones + [12] + tones.reversed()))]
        }
        out += [("two chords one after the other", line([0, 4, 7, 12, 5, 9, 12, 17])), ("a third note apart", line([0, 4, 7, 11, 14, 17])), ("three tones", line([0, 4, 7]))]
        for far in [11, 12, 13, 14, 24] { out += [("a leap of \(far)", line([0, far])), ("a leap of \(far) down", line([far, 0]))] }
        return out + [("a leap of chords", [[0, 4, 7], [14, 17, 21]]), ("a leap of the lowest one", [[0, 12], [14, 16]]), ("nothing", [[]]), ("one note", [[0]])]
    }()

    @Test func whatIsHardInAPassage() throws {
        var run = WholeRun()
        func told(_ found: [Find]) -> String {
            found.map { one -> String in "\(one.name) (\(one.material ?? "nothing")\(one.form.map { ", \($0)" } ?? "")\(one.repeats == 1 ? "" : ", each \(one.repeats) times"))" }.joined(separator: " · ")
        }
        func say(_ name: String, _ sheet: Sheet) { run.say("\(name): \(told(sheet.finds(0..<sheet.bars.count)))") }
        for figure in Self.figures {
            for unit in ["16", "8", "8t", "4", "2"] {
                for hand in 0...1 {
                    let chords = figure.chords.map { $0.map { $0 + (hand == 0 ? 60 : 45) } }
                    say("\(figure.name), \(unit), \(hand == 0 ? "right" : "left")", sheet([(hand, Self.written(chords, unit))]))
                }
            }
        }
        // In minor the exercises are others.
        for figure in Self.figures where !figure.name.contains("major") {
            var own = sheet([(1, Self.written(figure.chords.map { $0.map { $0 + 45 } }, "8"))])
            own.isMinor = true
            say("\(figure.name), in minor", own)
        }
        // Two hands against each other, and an inner voice that is held.
        let beats = ["r:4", "C4:4", "C4:8 D4:8", "r:8 D4:8", "C4:8t D4:8t E4:8t", "C4:4t D4:8t", "r:8t D4:8t E4:8t", "C4:16 D4:16 E4:16 F4:16", "r:16 D4:16 r:16 F4:16", "C4:8. F4:16", "C4:8 D4:8g E4:8"]
        for right in beats { for left in beats { say("“\(right)” against “\(left)”", sheet([(0, "\(right) r:4 r:2"), (1, "\(left.replacing("4:", with: "3:").replacing("r3:", with: "r:")) r:4 r:2")])) } }
        for (inside, name) in [("G4:1", "held"), ("G4:4 G4:4 G4:4 r:4", "struck anew"), ("C5:1", "at the edge"), ("E5:1", "outside"), ("r:4 G4:2.", "from the second one on")] { say("octaves over a note inside, \(name)", sheet([(0, "C4+C5:4 D4+D5:4 E4+E5:4 F4+F5:4"), (0, inside)])) }
        // A part of it counts alone.
        let long = sheet([(0, "C4:8 D4:8 E4:8 F4:8 G4:8 A4:8 B4:8 C5:8 | C4:4 r:4 r:2 | C4+C5:4 D4+D5:4 E4+E5:4 r:4"), (1, "r:1 | C3:8 G3:8 E3:8 G3:8 C3:8 G3:8 E3:8 G3:8 | r:1")])
        for first in 0..<3 { for end in first + 1...3 { run.say("bars \(first + 1) to \(end): \(told(long.finds(first..<end)))") } }
        try run.compare("shelf what is hard")
    }

    // MARK: A book that is a file

    private typealias Print = BookFile.Line
    private static func printed(_ text: String, _ x: Double, _ y: Double, _ width: Double = 0.2, high: Double = 0.013) -> Print { Print(text: text, box: CGRect(x: x, y: y, width: width, height: high)) }
    /// Pages with words at their places, in shares of the page from its upper left corner.
    private static func paper(_ pages: [[(text: String, x: Double, y: Double, size: Double)]], title: String? = nil) throws -> PDFDocument {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 600, height: 800)
        let context = try #require(CGDataConsumer(data: data).flatMap { CGContext(consumer: $0, mediaBox: &box, title.map { [kCGPDFContextTitle: $0] as CFDictionary }) })
        for page in pages {
            context.beginPDFPage(nil)
            for one in page {
                let font = CTFontCreateWithName("Helvetica" as CFString, one.size, nil)
                context.textPosition = CGPoint(x: 600 * one.x, y: 800 * (1 - one.y))
                CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: one.text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])), context)
            }
            context.endPDFPage()
        }
        context.closePDF()
        return try #require(PDFDocument(data: data as Data))
    }
    private static let songs = ["Blue lamp", "Cold tea", "Day train", "Even so", "Far out", "Giant waves", "Home again", "Just a line", "Keep it", "My old coat", "Night bus", "Over the hill"]

    @Test func aFileSaysItsPieces() throws {
        var run = WholeRun()
        func say(_ name: String, _ file: BookFile, known: [[String]] = []) {
            var file = file
            run.say("\(name): “\(file.title() ?? "no title")” · " + file.parts(known: known).map { "\($0.title) \($0.page + 1)–\($0.page + $0.count)" }.joined(separator: " | "))
        }
        // A file with print: how the contents are set, and how far the numbers on the pages are from those of the file.
        typealias Words = (text: String, x: Double, y: Double, size: Double)
        func contents(_ style: Int, _ songs: [String]) -> [Words] {
            songs.enumerated().flatMap { place, song -> [Words] in
                let y = 0.15 + 0.03 * Double(place), number = 2 * place + 1
                switch style {
                case 0: return [("\(song) ........... \(number)", 0.1, y, 12)]
                case 1: return [(song, 0.1, y, 12), ("\(number)", 0.85, y, 12)]
                case 2: return [("\(song)  \(number)", 0.1, y, 12)]
                case 3: return [("\(place + 1). \(song)", 0.1, y, 12)]
                case 4: return [("\(place + 1)) \(song)", place % 2 == 0 ? 0.1 : 0.55, 0.15 + 0.03 * Double(place / 2), 12)]
                case 5: return [("\(song) … \(number)", place < 6 ? 0.1 : 0.55, 0.15 + 0.03 * Double(place % 6), 12)]
                case 6: return [(place % 3 == 2 ? song : "\(song) ........ \(number)", 0.1, y, 12)]
                case 7: return [("\(song) ........ \(places(place))", 0.1, y, 12)]
                default: return [("(\(place + 7)) \(place + 1). \(song) (from somewhere)", 0.1, y, 12)]
                }
            }
        }
        // Some numbers read wrongly.
        func places(_ place: Int) -> String { place == 4 ? "71" : place == 7 ? "2, 3," : "\(2 * place + 1)" }
        for style in 0...8 {
            for (name, heads, own) in [("titles on the pages", true, true), ("no titles on the pages", false, true), ("no numbers on the pages", true, false)] {
                let songs = style < 3 ? Array(Self.songs.prefix(7)) : Self.songs
                var pages: [[Words]] = [[("My songs", 0.3, 0.3, 40), ("for piano", 0.3, 0.5, 14)], contents(style, songs) + [("Contents", 0.4, 0.08, 20)]]
                for page in 2..<2 + 2 * songs.count {
                    var words: [Words] = [("Words below the notes of page \(page)", 0.1, 0.6, 10)]
                    if heads, page % 2 == 0, page != 10 { words.append((songs[page / 2 - 1].uppercased(), 0.3, 0.1, 18)) }
                    if page % 2 == 0, style > 2 { words.append(("\(page / 2)", 0.1, 0.16, 12)) }
                    if own { words.append(("\(page - 1)", 0.5, 0.96, 10)) }
                    pages.append(words)
                }
                say("contents \(style), \(name)", BookFile(try Self.paper(pages)))
            }
        }
        // Names on the cover and in the file.
        for title in [nil, "Evening songs", "Microsoft Word - a.doc", "a.pdf", "Abc", "Untitled 3", "123 456", "  Songs of the sea "] as [String?] {
            for cover in [[("EVENING SONGS", 0.3, 40.0)], [("Evening", 0.2, 40), ("Songs", 0.3, 38), ("by Anna Corvin", 0.5, 16)], [("No. 12", 0.3, 40), ("Songs", 0.5, 20)], [], [("A & B", 0.2, 30), ("Two friends", 0.4, 30), ("play", 0.5, 30), ("the", 0.6, 30), ("piano", 0.7, 30)]] {
                var pages: [[Words]] = [cover.map { ($0.0, 0.1, $0.1, $0.2) }]
                for page in 1..<7 { pages.append([("Nothing but words, page \(page)", 0.1, 0.5, 10)]) }
                say("the file says \(title ?? "nothing"), the cover \(cover.map { $0.0 })", BookFile(try Self.paper(pages, title: title)))
            }
        }
        // A scan: what was read of its pages is given here.
        func scan(_ count: Int, _ contents: [Int: [Print]], shift: Int, every: Int = 1, heads: [Int: String] = [:]) -> BookFile {
            let document = PDFDocument()
            for page in 0..<count { document.insert(PDFPage(), at: page) }
            var read = [0: [Self.printed("MY SONGS", 0.3, 0.4, high: 0.05)]]
            for page in 1..<count { read[page] = (page % every == 0 ? [Self.printed("\(page - shift)", 0.9, page % 2 == 0 ? 0.03 : 0.95, 0.03)] : []) + (heads[page].map { [Self.printed($0, 0.3, 0.06, high: 0.03), Self.printed("words", 0.3, 0.12)] } ?? []) + [Self.printed("E-7", 0.1, 0.32, 0.04)] }
            for (page, lines) in contents { read[page] = lines }
            return BookFile(document, read: read)
        }
        func row(_ song: String, _ number: String, _ place: Int, x: Double = 0.1, tilt: Double = 0) -> [Print] { [Self.printed(song, x, 0.2 + 0.02 * Double(place)), Self.printed(number, x + 0.35, 0.2 + 0.02 * Double(place) + tilt, 0.04)].filter { !$0.text.isEmpty } }
        let loud = Self.songs.map { $0.uppercased() }, one = loud.enumerated().flatMap { place, song in row(song, "..\(2 * place + 1)", place) }
        let two = loud.enumerated().flatMap { place, song in row(song, "\(2 * place + 1)", place % 6, x: place < 6 ? 0.1 : 0.53) }
        let known = [Self.songs.map { "Anna Corvin: \($0)" }, ["Blue light", "Cold sea", "Day", "Even", "Far"]]
        for shift in [-3, 0, 2, 5] {
            say("a scan, numbers \(shift) away", scan(40, [1: one], shift: shift))
            say("a scan in two columns, numbers \(shift) away", scan(40, [1: two], shift: shift))
        }
        for every in [2, 3, 7, 13, 50] { say("a scan, a number on every page of \(every)", scan(40, [1: one], shift: 1, every: every)) }
        say("a scan with its contents on two pages", scan(44, [3: Array(one.prefix(12)), 4: Array(one.dropFirst(12))], shift: 4))
        say("a scan with its contents far behind", scan(44, [14: one], shift: 14))
        say("a scan with its contents too far behind", scan(44, [17: one], shift: 17))
        say("a scan with a second list at its end", scan(44, [1: one, 40: two], shift: 1))
        say("a scan, numbers a little lower", scan(40, [1: loud.enumerated().flatMap { place, song in row(song, "\(2 * place + 1)", place, tilt: 0.006) }], shift: 1))
        say("a scan, numbers far lower", scan(40, [1: loud.enumerated().flatMap { place, song in row(song, "\(2 * place + 1)", place, tilt: 0.0095) }], shift: 1))
        say("a scan without two titles", scan(40, [1: loud.enumerated().flatMap { place, song in row(place == 3 || place == 8 ? "" : song, "\(2 * place + 1)", place) }], shift: 1, heads: [8: "Even so", 18: "KEEP IT"]))
        say("a scan without two numbers", scan(40, [1: loud.enumerated().flatMap { place, song in row(song, place == 3 || place == 8 ? "" : "\(2 * place + 1)", place) }], shift: 1, heads: [8: "EVEN SO", 18: "Keep it"]))
        for (song, second, x) in [("LET US NOT TALK", "ABOUT THE WEATHER", 0.14), ("LET US NOT TALK", "ABOUT THE WEATHER", 0.1), ("LET US NOT TALK", "ABOUT THE WEATHER", 0.3)] {
            let lines = one + [Self.printed(song, 0.1, 0.46), Self.printed(second, x, 0.476), Self.printed("27", 0.45, 0.476, 0.04)]
            say("a scan, a title in two lines, the second at \(x)", scan(40, [1: lines], shift: 1))
        }
        say("a scan with specks", scan(40, [1: one + [Self.printed("-", 0.96, 0.25, 0.01), Self.printed("·", 0.02, 0.3, 0.01), Self.printed("'", 0.5, 0.31, 0.01)]], shift: 1))
        say("a scan of a book that is known", scan(40, [1: one], shift: 1), known: known)
        let wrong = ["BLUE LANP", "COLD TFA", "DAY TRAIN", "EVFN SO", "FAR OUT", "GLANT WAVES", "HOMF AGAIN", "XYZ ABC", "KEEP IT", "MY OLD COAT", "NICHT BUS", "OVER THE HILI"]
        say("a known book, read with wrong letters", scan(40, [1: wrong.enumerated().flatMap { place, song in row(song, "\(2 * place + 1)", place) }], shift: 1), known: known)
        say("no contents", scan(20, [:], shift: 1))
        say("an empty file", BookFile(PDFDocument()))
        // Titles as the list has them.
        let titles = [["BLUE LAMP", "COLD TEA", "DAY TRAIN", "SONATA IV", "OPUS II"], ["Blue lamp", "Cold tea", "Day train"], ["blue lmp", "cld tea", "day trn", "even so", "far uot"], ["BLUE LAMP"], [], ["BLUE LAMP", "Cold tea"], ["ÉTUDE", "ÜBUNG", "blue lamp", "cold tea", "day train"]]
        let lists = [[], known, [["Blue lamp (slow)", "Cold tea (Tè freddo)", "Day train", "Even so", "Far out"]], [["X: Blue lamp", "Y: Cold tea", "Z: Day train", "Étude", "Übung"]], [["Blue lamp", "Cold tea"]]]
        for own in titles { for (place, list) in lists.enumerated() { run.say("\(own) by list \(place): \(BookFile.named(own, list))") } }
        try run.compare("shelf books that are files")
    }

    // MARK: A piece by its notes

    /// Keys one after the other, 0.4 s each.
    private static func played(_ keys: [Int], step: Double = 0.4) -> [Identifier.Note] { keys.enumerated().map { .init(time: step * Double($0), key: $1, length: 0.3) } }
    private static let collected = [
        Searched(id: "veldmann-op9-1", composer: "Veldmann", title: "Evening piece", keys: Searched.tune(1)), Searched(id: "veldmann-op9-2", composer: "Veldmann", title: "Morning piece", keys: Searched.tune(2, 400)),
        Searched(composer: "Nobody", title: "First version", keys: Searched.tune(4)), Searched(composer: "Nobody", title: "Second version", source: 1, keys: Searched.tune(4)),
        Searched(id: "somebody-song", composer: "Somebody", title: "A song", source: 0, keys: Searched.tune(3, 90)), Searched(id: "corvin-op3", composer: "Corvin", title: "Three pieces", keys: Searched.tune(6, 500)), Searched(composer: "Tal", title: "Short", keys: Searched.tune(7, 12))
    ]
    private static let collectedList = made(composers: [["name": "Veldmann", "given": "Friedrich"], ["name": "Corvin", "given": "Anna"], ["name": "Van den Berg", "given": "Jan"], ["name": "Tal"]], works: [
        ["id": "veldmann-op9", "c": 0, "t": "Two Pieces", "n": "Op. 9"], ["id": "veldmann-op9-1", "c": 0, "t": "Evening Piece", "n": "Op. 9 No. 1", "of": "Two Pieces", "play": 4, "read": 3], ["id": "veldmann-op9-2", "c": 0, "t": "Morning Piece", "n": "Op. 9 No. 2", "of": "Two Pieces", "play": 7.5],
        ["id": "veldmann-op9-2-1", "c": 0, "t": "Morning Piece, first part", "n": "Op. 9 No. 2"], ["id": "corvin-op3", "c": 1, "t": "Three Pieces", "n": "Op. 3"], ["id": "corvin-op3-1", "c": 1, "t": "Piece in D", "n": "Op. 3 No. 1"], ["id": "corvin-op30", "c": 1, "t": "Sonata No. 2", "n": "Op. 30"],
        ["id": "corvin-bwv774", "c": 1, "t": "Invention", "n": "BWV 774"], ["id": "corvin-bwvanh114", "c": 1, "t": "Minuet", "n": "BWV Anh. 114"], ["id": "corvin-k545", "c": 1, "t": "Easy Sonata", "n": "K. 545"], ["id": "corvin-d899-2", "c": 1, "t": "Impromptu", "n": "D. 899 No. 2"], ["id": "corvin-hobxvi-35", "c": 1, "t": "Sonata in C", "n": "Hob. XVI:35"], ["id": "corvin-woo59", "c": 1, "t": "For Elsa", "n": "WoO 59"],
        ["id": "berg-op1", "c": 2, "t": "Sonata", "n": "Op. 1"], ["id": "tal-op5", "c": 3, "t": "Short", "n": "Op. 5"]
    ])

    @Test func wordsAboveTheMusicNameAPiece() throws {
        var run = WholeRun()
        let names = ["Friedrich Veldmann", "VELDMANN", "Anna Corvin (1870-1930)", "Jan van den Berg", "Tal", "Nobody at all"]
        let numbers = ["Op. 9 No. 1", "Op. 9, Nr. 2", "opus 9 n° 2", "Oeuvre 9", "op.9/2", "Op. 3", "Op: 3 No 1", "Sonata No. 2, Op. 30", "Op. 30 No. 2", "Op 3, 1", "BWV 774", "BWV Anh. 114", "bwv anh 114", "KV 545", "K.545", "k 545", "D. 899 No. 2", "D 899, 2", "D. 899", "Hob. XVI:35", "Hob XVI/35", "WoO 59", "woo. 59", "Op. 1", "Op. 5", "Op. 1234", "No. 2", ""]
        for name in names { for number in numbers { run.say("“\(name)” “\(number)”: \(Heading([name, number]).work(in: Self.collectedList)?.id ?? "nothing")") } }
        for lines in [["Veldmann", "Op. 9", "No. 1"], ["Veldmann", "Op. 9", "Nr. 2", "No. 1"], ["Veldmann", "Op. 9", "No. 3"], ["Corvin and Veldmann", "Op. 9 No. 1"], ["Corvin and Veldmann", "Op. 3"], [], ["Veldmann Op. 77 Op. 9"], ["VELDMANN", "ＯＰ. 9"], ["Véldmann", "Óp. 9 no. 1"]] { run.say("\(lines): \(Heading(lines).work(in: Self.collectedList)?.id ?? "nothing")") }
        try run.compare("shelf words above the music")
    }

    @Test func notesNameAPiece() throws {
        var run = WholeRun()
        let all = try #require(Identifier(Searched.file(Self.collected)))
        func say(_ name: String, _ notes: [Identifier.Note], isPage: Bool = false, shifts: [Int] = [0], known: [Identifier.Score] = []) {
            let found = all.find(notes, isPage: isPage, shifts: shifts, known: known), likely = Likelihood.likely(found, notes, isPage: isPage)
            run.say("\(name): \(likely) likely of \(found.count): " + found.prefix(5).map { one -> String in
                "\(all.line(one)), notes \(one.range.lowerBound)–\(one.range.upperBound), score \(String(format: "%.2f", one.score)), uneven \(String(format: "%.2f", one.unevenness)), shift \(one.shift)"
            }.joined(separator: " | "))
        }
        for (place, piece) in Self.collected.enumerated() {
            for count in [3, 8, 19, 20, 39, 40, 80, 200, 400, 401] where count <= piece.keys.count { say("\(count) notes of piece \(place)", Self.played(Array(piece.keys.prefix(count)))) }
            say("the end of piece \(place)", Self.played(Array(piece.keys.suffix(30)), step: 0.25))
        }
        let own = Searched.tune(2, 400)
        // One slip in so many notes, of each kind.
        for every in [3, 5, 8, 15] {
            say("a wrong key at every \(every)th note", Self.played(own[50..<110].enumerated().map { $0 % every == 0 ? $1 + 1 : $1 }))
            say("a key too many at every \(every)th note", Self.played(own[50..<110].enumerated().flatMap { $0 % every == 0 ? [$1, $1 + 2] : [$1] }))
            say("a key left out at every \(every)th note", Self.played(own[50..<110].enumerated().filter { $0.offset % every != 0 }.map(\.element)))
        }
        // In another key, as chords, in an uneven time, from two places, on a page, with a bass.
        for shift in [-6, -1, 3, 6, 7] { say("\(shift) half steps away", Self.played(own[0..<60].map { $0 + shift }), shifts: Array(-6...6)); say("\(shift) half steps away, in its own key only", Self.played(own[0..<60].map { $0 + shift })) }
        say("two places of one piece", Self.played(Array(own[0..<40]) + Array(own[200..<240])))
        say("two pieces", Self.played(Array(own[0..<30]) + Array(Searched.tune(6, 500)[0..<30])))
        say("in an uneven time", own[0..<60].enumerated().map { .init(time: 0.4 * Double($0) + ($0 % 3 == 0 ? 0.2 : 0), key: $1, length: 0.2) })
        say("with a bass", own[0..<60].enumerated().flatMap { place, key -> [Identifier.Note] in [.init(time: 0.4 * Double(place), key: key, length: 0.3)] + (place % 4 == 0 ? [.init(time: 0.4 * Double(place), key: 36, length: 1.5)] : []) })
        say("under a key that is held", [.init(time: 0, key: 100, length: 20)] + Self.played(Array(own[0..<40])).map { .init(time: $0.time + 0.1, key: $0.key, length: $0.length) })
        for count in [60, 130, 131, 250] { say("a page of \(count) notes", Self.played(Array(own.prefix(count))), isPage: true) }
        say("a page of another piece", Self.played(Searched.tune(9, 150)), isPage: true)
        say("a trill", Self.played((0..<60).map { 60 + $0 % 2 }))
        say("one key", Self.played([60]))
        say("nothing", [])
        let known = [Identifier.Score(Self.played(Searched.tune(11, 70))), Identifier.Score([]), Identifier.Score(Self.played(Searched.tune(12, 70), step: 0.2))]
        for number in [11, 12] { say("what was named before, \(number)", Self.played(Array(Searched.tune(number, 70)[10..<50])), known: known) }
        // What is heard of a passage.
        for (item, range) in [(0, 0..<5), (1, 395..<500), (6, 3..<3), (-1, 0..<4)] {
            run.say("heard of \(item): " + all.notes(.init(piece: item, score: 1, unevenness: 0, item: item, range: range, shift: 0), known: known).map { String(format: "%.2f:%d:%.2f", $0.time, $0.key, $0.length) }.joined(separator: " "))
        }
        run.say("typed: \((0..<7).filter(all.isTyped)), all of the last one \(all.notes(of: 6).count)")
        for data in [Data(), Data("IDN1".utf8), Data("IDN2".utf8) + Data(count: 40), Data("IDN1".utf8) + Data(count: 40), (try Data(contentsOf: Searched.file(Self.collected))).dropLast(30)] { run.say("a file of \(data.count > 50 ? "too few" : "\(data.count)") bytes: \(Identifier(try Scores.file(data, "a.notes")) == nil ? "not opened" : "opened")") }
        // What was played, in several goes.
        var heard = Heard()
        func told() -> String { heard.notes.map { String(format: "%.2f:%d:%.2f", $0.time, $0.key, $0.length) }.joined(separator: " ") }
        for (key, isDown, time) in [(60, false, 9.0), (60, true, 10), (64, true, 10.5), (60, false, 10.7), (64, true, 11), (64, false, 11.005), (67, true, 11.5)] { heard.key(key, isDown, time); run.say("\(key) \(isDown ? "down" : "up") at \(time): \(told())") }
        heard.begin(); heard.key(70, true, 50); run.say("again: \(told())")
        heard.end(); heard.key(70, false, 51); heard.key(72, true, 52); heard.key(72, false, 53); run.say("after an end: \(told())")
        try run.compare("shelf notes that name a piece")
    }

    /// Every button of the page, in the order in which they come to hand.
    @Test func whatIsThisPiece() async throws {
        var run = WholeRun(), lines: [String] = []
        // Its log says how long the Mac took.
        Log.on = false
        let known = URL.applicationSupportDirectory.appending(path: "known.json")
        try? FileManager.default.removeItem(at: known)
        defer { try? FileManager.default.removeItem(at: known) }
        let mine = Repertoire(root, Self.collectedList), search = PieceSearch(Searched.file(Self.collected), Self.collectedList), desk = IdentifyDesk(search, mine), player = Player()
        func say(_ what: String) {
            func row(_ row: IdentifyDesk.Row) -> String { "“\(row.title)” · \(row.more) · \(row.id)\(row.warning.map { " · \($0)" } ?? "")\(desk.state(row).map { " · \($0)" } ?? "")" }
            lines = ["\(what): \(search.phase), \(search.heard.notes.count) notes, \(desk.begin)\(desk.goesOn ? ", goes on" : "")\(search.hasNotes ? ", has notes" : "")\(desk.showsCamera ? ", camera" : "")\(desk.isNaming ? ", asks for a name" : "")\(desk.isTooFew ? ", too few" : "")\(desk.offersEveryKey ? ", offers every key" : "")\(desk.playing.map { ", plays \($0)" } ?? "")"]
            if let hint = desk.hint { lines.append("  hint: \(hint)") }
            if let problem = search.problem { lines.append("  problem: \(problem)") }
            if let heading = desk.heading { lines.append("  \(row(heading.row)) — \(heading.says)") }
            for part in [desk.likely, desk.others] { if let part { lines.append("  \(part.title): " + part.matches.prefix(4).map { row(desk.row($0)) }.joined(separator: " | ")) } }
            if let advice = desk.advice { lines.append("  \(advice)") }
            if let told = desk.told { lines.append("  on the list: \(told.title)") }
            if let opened = desk.opened { lines.append("  opened: \(opened)") }
            run.say(lines.joined(separator: "\n"))
        }
        func play(_ keys: [Int], more: Bool = false) async { desk.record(more: more, player); search.strike(keys); search.stop(); await search.found() }
        desk.appear()
        say("the page opens")
        search.stop(); search.key(60, true, 1); say("nothing is recorded yet")
        desk.record(more: false, player); say("record")
        search.strike(Array(Searched.tune(2)[0..<10])); say("10 keys")
        desk.keyboard(isGone: false); say("the keyboard is there")
        desk.keyboard(isGone: true); await search.found(); say("the keyboard is gone")
        await play(Array(Searched.tune(2, 400)[20..<80])); say("60 notes of a piece")
        if let match = search.matches.first { desk.play(match, player); say("it is heard"); desk.play(match, player); say("tapped again"); desk.play(match, player); await go(60); say("to its end"); desk.add(desk.row(match)); say("put on the list"); desk.open(); say("its page is opened"); desk.undo(); say("undone") }
        desk.record(more: false, player); search.strike(Array(Searched.tune(1)[0..<12])); search.stop(); await search.found(); say("12 notes")
        desk.record(more: true, player); search.strike(Array(Searched.tune(1)[12..<45]), from: 300); search.stop(); await search.found(); say("and 33 more")
        await play(Searched.tune(21, 50)); say("a tune that is not there")
        desk.everyKey(player); await search.found(); say("in every key")
        desk.askName(player); say("the name is asked")
        desk.name(nil, "My own tune", "Nobody"); await search.found(); say("it has a name")
        desk.undo(); await play(Array(Searched.tune(21, 50)[5..<45])); say("played again, it is found")
        desk.name(Self.collectedList["corvin-op30"], "", ""); await search.found(); say("it is a piece of the list")
        await play(Searched.tune(1).map { $0 + 2 }); say("a piece two half steps higher")
        desk.everyKey(player); await search.found(); say("in every key")
        await play(Array(Searched.tune(3, 90)[0..<50])); say("a piece whose name is not checked")
        if let match = search.matches.first { desk.add(desk.row(match)); say("put on the list") }
        // Pictures.
        func picture(_ keys: [Int], _ words: [String], fails: Bool = false) -> PieceSearch.Picture {
            let music = PieceSearch.sheet(keys)
            return .init(count: 2, words: { words }, sheet: { progress in
                _ = progress(0, 0.5)
                if fails { throw Sheet.Unfit("no music") }
                return music
            })
        }
        desk.photograph(player); say("the camera opens")
        for (name, keys, words, fails) in [("a page without words", Array(Searched.tune(1)), [], false), ("a page with its name", Searched.tune(1), ["Friedrich Veldmann", "Op. 9 No. 1"], false), ("a page with the name of the set", Searched.tune(2, 120), ["Veldmann", "Op. 9"], false), ("a page with the name of another piece", Searched.tune(1), ["Corvin", "Op. 30"], false),
            ("a name and a tune that nobody knows", Searched.tune(33, 60), ["Corvin", "Op. 3 No. 1"], false), ("no music", [], [], false), ("a page that is not read", [], ["Corvin", "Op. 3"], true)] as [(String, [Int], [String], Bool)] {
            desk.show(player) { picture(keys, words, fails: fails) }
            await search.found()
            say(name)
            if let heading = desk.heading { desk.add(heading.row); say("put on the list"); desk.undo() }
        }
        desk.isBelow = true; desk.disappear(player); say("a page lies above")
        desk.appear(); desk.disappear(player); say("the page is left")
        let bare = PieceSearch(nil, Self.collectedList); bare.record(more: false); bare.strike([60, 62, 64]); bare.stop(); await bare.found(); run.say("without a collection: \(bare.phase), \(bare.problem ?? "no problem")")
        for (title, composer) in [("", ""), ("Ev", "Veldmann"), (" Evening piece ", " "), ("piece", "Corvin"), ("Nothing like it", "")] { let name = PieceName(title: title, composer: composer); run.say("“\(title)” by “\(composer)”: \(name.written) \(name.found(in: Self.collectedList).map(\.id))") }
        run.say("kept: " + Known.read().map { "\($0.id) “\($0.title)” · \($0.composer) · \($0.notes.count) notes" }.joined(separator: " | "))
        try run.compare("shelf what is this piece")
    }

    // MARK: The pages of the books

    private static let answers: @Sendable (URL) async throws -> Data = { url in
        let text = url.absoluteString.removingPercentEncoding ?? ""
        if text.contains("silent") { throw URLError(.timedOut) }
        guard text.contains("openlibrary"), !text.contains("9799999") else { return Data("<x/>".utf8) }
        return try JSONSerialization.data(withJSONObject: ["docs": [["title": "Evening songs", "isbn": ["9790000000213"], "author_name": ["Anna Corvin"]], ["title": "Evening songs, second book", "isbn": ["9790000000220"], "author_name": ["Anna Corvin"]]]])
    }

    @Test func thePageOfTheBooks() async throws {
        var run = WholeRun()
        Log.on = false
        let table = BookTable(packed(["publishers": ["North Press"], "books": [
            ["n": ["9790000000015"], "p": 0, "e": "NP 1", "c": "Friedrich Veldmann", "t": "Two Pieces", "l": ["Evening Piece op. 9 no. 1", "Morning Piece op. 9 no. 2", "A tune that no list has"]], ["n": ["100200"], "p": 0, "c": "Anna Corvin", "t": "Evening pieces", "l": ["Three Pieces op. 3"]], ["n": ["100300"], "p": 0, "c": "Anna Corvin", "t": "Evening pieces for two", "l": []]
        ]]))
        let mine = Repertoire(root, Self.collectedList)
        Repertoire.shared = mine
        Originals.shared = Originals(root.appending(path: "originals"))
        Books.shared = Books(root, Self.collectedList, table, Catalogues(load: Self.answers))
        let books = Books.shared, desk = BooksDesk()
        /// Numbers that are drawn have a letter in their place.
        var drawn: [String] = []
        func name(_ id: String) -> String { guard id.hasPrefix("own-") else { return id }; if !drawn.contains(id) { drawn.append(id) }; return "own book \(drawn.firstIndex(of: id)! + 1)" }
        func all() -> String { books.all.map { "\(name($0.id)) “\($0.title)” · \($0.state) · \($0.loss)" }.joined(separator: " | ") }
        func say(_ what: String) { run.say("\(what): “\(desk.text)” finds \(desk.found.map { "“\($0.title)”\(desk.isMine($0) ? " (mine)" : "")" }.joined(separator: ", ")); below it \(desk.way.map { "\($0)" } ?? "nothing")\(desk.isAsking ? ", asks" : "")\(desk.hasAll ? ", has all" : "")\(desk.isTaking ? ", takes" : "")\(desk.problem.map { "; \($0)" } ?? "")\n  \(all())") }
        func type(_ text: String) async { desk.text = text; let search = Task { await desk.search() }; await go(1); await search.value }
        for text in ["", "ev", "evening", "two pieces", "zzzz", "silent song", "9790000000015", "100200", "9790000000213", "9799999000006", "100300"] { await type(text); say("typed"); desk.submit(); await go(1); await Scores.until { books.asked.isEmpty }; say("return") }
        await type("evening"); let more = desk.more(); say("more is asked"); await more.value; say("more"); let again = desk.more(); desk.text = "other"; await again.value; say("typed on meanwhile")
        desk.text = "A book of mine"; desk.addTitle(); await Scores.until { books.asked.isEmpty }; say("a book by its title")
        if let first = books.all.first { desk.put(first); await Scores.until { books.asked.isEmpty }; say("the same again") }
        let marks = [("Evening song", 1), ("Silent river", 3), ("The long road", 5)]
        let files = [try Scores.file(Scores.pages(6, marks: marks, title: "Songs of the river"), "Evening.pdf"), try Scores.file(Data("no pages".utf8), "Broken.pdf"), try Scores.file(Scores.pages(2), "Two_pages of it.pdf")]
        let taking = desk.take(files); say("files are taken"); await taking.value; say("files")
        desk.take(.failure(CocoaError(.fileNoSuchFile))); run.say("a file that is not there: \(desk.problem != nil)")
        for book in books.all { let question = desk.question(book); run.say("\(name(book.id)): \(question.word)? \(question.about)") }
        // A book that is a file.
        if let own = books.all.first(where: { $0.title == "Songs of the river" }), let pages = books.pages(of: own) {
            let page = BookFileDesk()
            func told(_ what: String) { let book = books[own.id]!; run.say("\(what): “\(book.title)” \(page.found(book).map { "\($0.title) \(BookFileDesk.numbers($0))" }); add “\(page.new)” at “\(page.page)”: \(page.canAdd(pages)); \(page.about(book)); open \(page.open.map { "\($0.title) \($0.chosen ?? [])" } ?? "nothing")") }
            told("its page")
            for text in ["river", "x", ""] { page.text = text; told("searched “\(text)”") }
            for (title, number) in [("", "1"), ("New one", ""), ("New one", "0"), ("New one", "7"), ("New one", "x"), ("New one", "2"), ("Last one", "6"), ("Another", "2")] { (page.new, page.page) = (title, number); told("typed"); page.add(to: books[own.id]!, pages); told("added") }
            for title in ["  ", " Songs of the sea "] { page.title = title; page.rename(books[own.id]!); told("its title is “\(title)”") }
            for part in (books[own.id]!.parts ?? []).prefix(2) { page.show(part.title, part.page, part.count, of: books[own.id]!, pages); told("opened") }
            page.show("", 0, 0, of: books[own.id]!, pages); told("the whole book")
            page.done(Scores.piece(Scores.twoBars)); told("notes were read"); await go(1); run.say("opens them: \(page.work != nil)")
            for part in books[own.id]!.parts ?? [] { page.takeOut(part, of: books[own.id]!); told("taken out") }
            books.change(own.id, title: "", parts: [.init(title: "B", page: 4, count: 9), .init(title: "A", page: 0, count: 0), .init(title: "C", page: 4, count: 1)]); told("other pieces")
            books.change("nobody", title: "x"); books.removeWithFile("nobody")
        }
        for book in books.all { desk.remove(book); say("removed") }
        run.say("files that are left: \(Originals.shared.all.count)")
        for hasCamera in [true, false] { run.say(BooksDesk.help(hasCamera: hasCamera)) }
        try run.compare("shelf the page of the books")
    }

    @Test func thePageOfABook() async throws {
        var run = WholeRun()
        Log.on = false
        let table = BookTable(packed(["publishers": ["North Press"], "books": [["n": ["9790000000015"], "p": 0, "e": "NP 1", "c": "Friedrich Veldmann", "t": "Two Pieces", "l": ["Evening Piece op. 9 no. 1", "Morning Piece op. 9 no. 2", "Anna Corvin: A tune that no list has"]], ["n": ["100200"], "p": 0, "c": "Anna Corvin", "t": "Evening pieces", "l": ["Three Pieces op. 3"]]]]))
        Repertoire.shared = Repertoire(root, Self.collectedList)
        Books.shared = Books(root, Self.collectedList, table, Catalogues(load: Self.answers))
        let books = Books.shared, mine = Repertoire.shared
        for book in [Book(id: "9790000000015"), Book(id: "9799999000006"), Book(id: "9799999000013", asked: Self.noon), Book(id: "555666"), Book(id: "own-1", title: "A book of mine"), Book(id: "9799999000020", title: "Known by its title", asked: Self.noon)] {
            if book.id == "9790000000015" { books.add(number: book.id) } else { books.put(book) }
            var news = [0, 3]
            let desk = BookDesk(book.id) { _, pages in pages.isEmpty ? 0 : news.removeFirst() }
            func say(_ what: String) {
                guard let book = desk.book else { return run.say("\(what): gone") }
                run.say("\(what): “\(book.title)” · \(desk.about(book)) · \(book.state)\(desk.isMissing(book) ? " · " + desk.lacks(book) : "")\(desk.canLookAgain ? " · can look again" : "")\(desk.asksTitle(book) ? " · asks for its title" : "")\(desk.isReading ? " · reads" : "")\(desk.isNew ? " · new" : "")\(desk.problem.map { " · \($0)" } ?? "")\n  others \(desk.others.map(\.title)); in it " + books.contents(book).map { "\($0.text) → \($0.works.map(\.id))\(desk.own($0.text, book) == nil ? "" : " (on the list)")" }.joined(separator: " | "))
            }
            say("book \(book.id)")
            for text in ["piece", "zzz", ""] { desk.text = text; await over { await desk.search() }; run.say("searched “\(text)”: " + desk.found.map { "\(desk.about($0)) \(desk.isInside($0, desk.book!))" }.joined(separator: " | ")) }
            for id in ["corvin-op3", "veldmann-op9-1", "corvin-op3"] { desk.turn(Self.collectedList[id]!, desk.book!); say("turned \(id)") }
            desk.turn(Self.collectedList["corvin-k545"]!, desk.book!); say("one put in by hand")
            for line in ["A tune that no list has", "Anna Corvin: A tune that no list has", "Nobody: one: two", String(repeating: "x", count: 41) + ": a title"] { desk.add(line, desk.book!); let parts = BookDesk.parts(line, desk.book!); run.say("added “\(parts.title)” by “\(parts.composer)”: \(mine.all.last.map { "\($0.title) · \($0.composer) · \($0.book ?? "no book")" } ?? "")") }
            run.say("no title is typed: \(desk.name(desk.book!) == nil)")
            desk.title = "Evening songs"; await desk.name(desk.book!)?.value; say("its title is typed")
            if let other = desk.others.first { desk.fill(other); say("filled with \(other.id)") }
            run.say("no pictures: \(desk.take(photos: []) == nil)")
            await desk.take(photos: [{ nil }, { Data("x".utf8) }])?.value; say("pictures that do not open")
            await desk.take(photos: [{ nil }, { Scores.picture().jpegData(compressionQuality: 1) }])?.value; say("a picture, nothing read"); desk.problem = nil
            desk.showsCamera = true; let reading = desk.read([Scores.picture()]); say("a picture is read"); await reading.value; say("3 pieces read")
            books.remove(book.id); say("removed")
        }
        // The camera for the barcodes.
        var sounds = 0
        let scan = ScanDesk { sounds += 1 }
        func told(_ what: String) { run.say("\(what): \(scan.all.map { "\($0.id) “\($0.title)”" }) \(scan.isReading ? "reads the number" : "") \(sounds) sounds") }
        var now = Self.noon
        for (kind, codes, lines) in [("a book", ["9790000000015"], []), ("the same", ["9790000000015"], []), ("another", ["9799999000006"], []), ("the first again", ["9790000000015"], []), ("a code of a shop", ["0073999173871"], []), ("print below it", [], ["100200"]), ("a code that is no book", ["4006381333931"], []), ("nothing", [], []), ("two at once", ["9799999000013", "4006381333931"], []), ("words", [], ["Evening", "NP 1", "ISBN 979-0-000-00001-5"])] as [(String, [String], [String])] {
            for _ in 0..<4 {
                now += 0.7
                if !codes.isEmpty || lines.isEmpty { scan.see(codes: codes.map { ("EAN13", $0) }, now) }
                if !lines.isEmpty { scan.see(print: lines, now) }
            }
            told(kind)
        }
        try run.compare("shelf the page of a book")
    }

    // MARK: The pages of the pieces

    @Test func thePageOfAPiece() async throws {
        var run = WholeRun()
        let player = Player(), course = try Scores.course()
        let songs: [(name: String, voices: [String], change: (inout Work) -> Void)] = [
            ("four bars", [Scores.fourBars, "C3:1 | G3:1 | C3:1 | G3:1"], { _ in }),
            ("one bar with a left hand of chords", ["C5:1", "C3:8 G3:8 E3:8 G3:8 C3:8 G3:8 E3:8 G3:8"], { $0.source = .picture }),
            ("in three", ["C4:4 D4:4 E4:4 | F4:2. | C4:4 D4:4 E4:4", "C3:4 E3+G3:4 E3+G3:4 | r:2. | C2:4 C6:4 C2:4"], { $0.sheet.bars[0].time = .init(beats: 3, unit: 4); $0.sheet.tempo = 132 }),
            ("in six eighths, with swing", ["C4:8 D4:8 E4:8 F4:8 G4:8 A4:8 | C4:2."], { $0.sheet.bars[0].time = .init(beats: 6, unit: 8); $0.turnSwing(); $0.sheet.bars[1].isFirst = true; $0.sheet.bars[1].signs = [.init(name: "metronome", number: 150, staff: 0, tick: 0, text: "quarter")] })
        ]
        for song in songs {
            let piece = Scores.piece(song.voices[0], song.voices.count > 1 ? song.voices[1] : "r:1", title: "A \(song.name) piece", composer: "Corvin", change: song.change), desk = PieceDesk(piece.id, course, player)
            func say(_ what: String) {
                guard let piece = desk.piece else { return run.say("\(what): gone, bars \(desk.bars), tempo \(desk.tempo)") }
                let went = piece.sheet.bars.indices.map { bar -> String in desk.went(bar, piece).map { "\($0)" } ?? "-" }.joined(separator: " ")
                var words = ["bars \(desk.bars)\(desk.chosen == nil ? "" : " chosen")", "\(desk.tempo): \(desk.shown(desk.tempo))", "went \(went)"]
                if desk.rests { words.append("rests") }
                if let fastest = desk.fastest(piece) { words.append(fastest) }
                if let lacks = desk.lacksWords(piece) { words.append(lacks) }
                words.append("button \(desk.playWord(true)) \(desk.canPlay(piece, true)) / \(desk.playWord(false)) \(desk.canPlay(piece, false))")
                if let own = desk.accompaniment { words.append("its left hand can go under chords, \(own.ticks) ticks") }
                words.append("in every key \(desk.isPractised(piece)), its theme \([0, 1, 2].map { desk.canPractise(piece, $0) })")
                if let part = desk.part { words.append("plays \(part.bars) at \(part.tempo), hand \(part.hand ?? 2), sharps \(part.sharps ?? 99)\(part.isFree ? ", free" : "")\(part.pushes ? ", faster" : "")\(part.repeats ? ", again" : "")\(part.anyway ? ", anyway" : "")\(part.asPrinted ? ", as printed" : "")") }
                if let listening = desk.listening { words.append("sounds \(listening.bars) from \(String(format: "%.2f", listening.start))") }
                if let message = desk.message { words.append(message) }
                run.say("\(what): \(words.joined(separator: " · "))")
            }
            say(song.name)
            for bars in [0..<1, 1..<3, 2..<9, nil] as [Range<Int>?] { desk.choose(bars); say("chosen \(bars.map { "\($0)" } ?? "nothing")") }
            for (tempo, hand, sharps) in [(100, 2, nil), (50, 0, nil), (150, 1, 3), (5, 2, -2), (80, 2, 0)] as [(Int, Int, Int?)] {
                Store.shared.settings.playing.tempo = tempo
                (desk.hand, desk.sharps) = (hand, sharps)
                desk.play(true); say("plays at \(tempo) %, hand \(hand), sharps \(sharps ?? 99)")
                desk.part = nil
                desk.listen(desk.piece!); say("listens")
                let begins = desk.piece!.sheet.bars.indices.reduce(into: [0]) { $0.append($0.last! + desk.piece!.sheet.ticks(of: $1)) }
                for _ in 0..<4 { await go(1.7); run.say("  the music is at \(desk.position(begins).map { "\(Int($0))" } ?? "nothing")") }
                desk.hush(); say("hushed")
            }
            Store.shared.settings.playing.tempo = 100
            (desk.hand, desk.sharps) = (2, nil)
            desk.play(false); say("without a keyboard")
            for change in [{ $0.isFree = true }, { $0.isFree = false; $0.pushes = true }, { $0.repeats = true }, { $0.asPrinted = true }, { $0 = Settings().playing }] as [(inout Playing) -> Void] { change(&Store.shared.settings.playing); desk.play(true); say("another setting"); desk.part = nil }
            for open in ["options", "settings", "print", "pages", "scores", "nothing"] { (desk.showsOptions, desk.showsSettings, desk.prints, desk.showsPages, desk.showsScores) = (open == "options", open == "settings", open == "print", open == "pages", open == "scores"); desk.pedal(true); run.say("the pedal under \(open): \(desk.part != nil)"); desk.part = nil }
            desk.choose(0..<1); desk.practise(desk.piece!); say("bar 1 in every key"); desk.practise(desk.piece!, 1); say("its theme too")
            if let own = desk.accompaniment { desk.use(own); say("its left hand under chords") }
            desk.choose(1..<2); if let own = desk.accompaniment { desk.use(own); say("another left hand under chords") }
            desk.turnSwing(desk.piece!); run.say("swing: \(desk.piece!.sheet.bars.map { $0.swing ?? -1 })"); desk.turnSwing(desk.piece!)
            desk.train("major", .run, 2); run.say("an exercise: \(desk.drill.map { "\($0.settings.technique.materials) \($0.settings.technique.forms) \($0.settings.technique.drill.repeats) \($0.settings.autoTechnique)" } ?? "")")
            desk.change(desk.piece!); run.say("the editor at \(desk.draft?.bars.map { "\($0)" } ?? "nothing"), picture \(desk.picture != nil)"); desk.pedal(true); desk.draft = nil
            // How it went: last three plays of a bar.
            for plays in [[], [1.0], [0.97, 0.94], [0.5, 1, 1], [0.2, 0.3, 1, 1, 1], [1, 1, 0.6], [0.74], [0.75], [0.95]] as [[Double]] {
                for isSlow in [false, true] { var piece = desk.piece!; piece.plays = [0: plays.map { .init(share: $0, isSlow: isSlow, day: nil) }]; run.say("plays \(plays)\(isSlow ? ", slow" : ""): \(desk.went(0, piece).map { "\($0)" } ?? "nothing")") }
            }
            // A keyboard with few keys.
            for keys in [25, 37, 49, 61, 88] { Store.shared.settings.keyCount = keys; desk.choose(nil); say("\(keys) keys"); desk.hand = 1; say("the left hand of it"); desk.sharps = 5; say("in B major"); (desk.hand, desk.sharps) = (2, nil) }
            let speeds = desk.part(at: desk.tempo).movements(of: desk.piece!.sheet)
            Kept.set(Dictionary(uniqueKeysWithValues: speeds.map { ("\($0.speed):0", Speeds.Last(tempo: 80, day: Date.days(since: 2026), isOver: true)) }), "lastSpeeds")
            Kept.set(Dictionary(uniqueKeysWithValues: speeds.map { ("\($0.speed):0", Speeds.Best(tempo: 96, at: Self.noon)) }), "speeds")
            Speeds.shared = Speeds(); Store.shared.settings.playing.pushes = true
            say("pushed to its limit today"); desk.play(true); say("played anyway"); Store.shared.settings.playing.pushes = false
            let other = Scores.piece(Scores.twoBars); desk.show(other); run.say("other notes open: \(desk.other != nil)"); desk.show(desk.piece!)
            for missing in [[], [0], [1], [0, 1]] as [Set<Int>] { run.say("missing \(missing.sorted()): \(PieceDesk.missing(missing, of: desk.piece!) ?? "nothing")") }
            Pieces.shared.delete(piece.id); desk.play(true); desk.pedal(true); say("deleted")
        }
        try run.compare("shelf the page of a piece")
    }

    @Test func thePageOfThePieces() async throws {
        var run = WholeRun()
        Log.on = false
        for piece in Pieces.shared.all { Pieces.shared.delete(piece.id) }
        let course = try Scores.course(), desk = PiecesDesk(course)
        func say(_ what: String) {
            let open = [("files", desk.showsFiles), ("camera", desk.showsCamera), ("chords", desk.showsChords), ("a draft", desk.draft != nil), ("pages", desk.pages != nil), ("a shelf", desk.shelf != nil), ("a picture", desk.page != nil)].filter { $0.1 }.map { $0.0 }
            run.say("\(what): \(desk.help) · \(desk.note ?? "no note") · empty \(desk.isEmpty) · course \(desk.hasCourse) · passages \(desk.hasPassages) · open \(open) covered \(desk.isCovered) · \(desk.calls) calls\(desk.problem.map { " · \($0)" } ?? "")\(desk.opened == nil ? "" : " · opens one")\n  " + Pieces.shared.listed.map { piece in "“\(piece.title)” \(desk.about(piece))\(desk.weak(piece).map { " · \($0)" } ?? "")" + piece.excerpts.map { " [\($0.isOn ? "on" : "off"): \(desk.about($0, of: piece))]" }.joined() }.joined(separator: " | "))
            desk.problem = nil
        }
        desk.appear(); say("no piece")
        desk.write(); say("a new one is written"); desk.draft = nil
        let one = Scores.piece(Scores.fourBars, "C3:1 | G3:1 | C3:1 | G3:1", title: "First", composer: "Corvin"), two = Scores.piece(Scores.twoBars, title: "Second")
        for (piece, bars) in [(one, 0..<2), (one, 2..<4), (two, 0..<1)] { Pieces.shared.add(bars, of: piece.id); desk.adopt() }
        say("two pieces, three passages")
        func now(_ id: String) -> Work { Pieces.shared[id]! }
        desk.turn(now(one.id).excerpts[0], of: now(one.id), false); say("one passage off")
        desk.turn(now(one.id).excerpts[0], of: now(one.id), true); say("and on")
        desk.delete(now(one.id).excerpts[1], of: now(one.id)); say("one passage deleted")
        for keys in [25, 49, 88] { Store.shared.settings.keyCount = keys; say("\(keys) keys") }
        desk.delete(now(two.id)); say("a piece deleted")
        for (name, data) in [("Song.musicxml", Scores.notes(title: "A song", composer: "Tal")), ("Bare.xml", Scores.notes()), ("Pages.pdf", Scores.pages(3)), ("Broken.pdf", Data("no pages".utf8)), ("Broken.musicxml", Data("no music".utf8)), ("Nothing.txt", Data()), ("Picture.jpg", Scores.picture().jpegData(compressionQuality: 1)!)] {
            desk.take(.success(try Scores.file(data, name))); say("taken \(name)"); (desk.pages, desk.page) = (nil, nil)
            Inbox.shared.file = try Scores.file(data, name, in: "Inbox"); let file = Inbox.shared.file!; desk.takeInbox(); say("from another app \(name)"); run.say("  its copy is gone: \(!FileManager.default.fileExists(atPath: file.path))"); (desk.pages, desk.page) = (nil, nil)
        }
        desk.takeInbox(); desk.take(.failure(CocoaError(.userCancelled))); run.say("not opened: \(desk.problem != nil)"); desk.problem = nil
        await desk.take { Scores.picture().jpegData(compressionQuality: 1) }; say("a photo"); await desk.take { nil }; run.say("no photo: \(desk.problem != nil)"); desk.problem = nil
        let shelf = try Scores.shelf("Own", "My scores", [.init(id: "s1", title: "Alder", composer: "Tal"), .init(id: "s2", title: "Birch", composer: "Corvin", group: "Trees"), .init(id: "s3", title: "Broken", text: Data("no music".utf8)), .init(id: "s4", title: "Scale", composer: "Corvin", group: "Exercises", whole: true)])
        let other = try Scores.shelf("Studies", "Studies", [.init(id: "t1", title: "Alder", composer: "Tal"), .init(id: "t2", title: "Birch", composer: "Corvin", group: "Trees"), .init(id: "t3", title: "Cedar", composer: "Tal"), .init(id: "t4", title: "Oak", composer: "Corvin", group: "Trees")])
        for own in [shelf, other] { for text in ["", "tal", "trees", "b", "zzz"] { run.say("\(own.title) “\(text)”: " + own.parts(text).map { part in "\(part.heading ?? "all"): " + part.entries.map { "\($0.title) (\(own.beside($0)))" }.joined(separator: ", ") }.joined(separator: " | ")) } }
        for entry in shelf.entries { desk.open(entry, of: shelf); say("opened \(entry.title)") }
        var exercise = Work(id: "ab12", sheet: sheet([(0, Scores.twoBars)], title: "My exercise"), source: .hand)
        exercise.isExercise = true; exercise.excerpts = [Excerpt(id: "ab12/1", bars: 0..<2)]; Pieces.shared.save(exercise)
        for starts in [false, true] { desk.keep(Pieces.shared["ab12"]!, starts); await go(1); say("an exercise of the user's own, \(starts ? "begun at once" : "kept")") }
        desk.keep(now(one.id), true); await go(1); say("a piece is kept")
        desk.done(now(one.id)); await go(1); say("notes were read")
        let original = Originals.shared.all.first { $0.kind == .pages }; run.say("about pages: \(original.map { desk.about($0) } ?? "nothing")")
        for piece in Pieces.shared.all { Pieces.shared.delete(piece.id) }
        try run.compare("shelf the page of the pieces")
    }

    // MARK: The page of the repertoire

    @Test func thePageOfTheRepertoire() async throws {
        var run = WholeRun()
        Log.on = false
        let list = Self.graded()
        emptied(list)
        let mine = Repertoire.shared, courses = Courses(Settings(), root)
        func library(_ titles: [(String, String, String)]?) -> PieceLookup { RepertoireDeskTests.library(titles.map { $0.map { (title: $0.0, composer: $0.1, book: $0.2) } }) }
        for hasList in [false, true] {
            let desk = RepertoireDesk(hasList: hasList, library([]))
            desk.choose(courses); await desk.choosing?.value
            run.say("\(hasList ? "with" : "without") a list: \(desk.picks.count) pieces, \(desk.without ?? "no word")")
        }
        let desk = RepertoireDesk(hasList: true, library([("Evening rain", "Corvin, Anna", ""), ("Evening sun", "", "Album of evenings")]))
        func say(_ what: String) async {
            desk.choose(courses); await desk.choosing?.value
            var lines = ["\(what): level \(desk.centre.map { String(format: "%.1f", $0) } ?? "none"), \(desk.without ?? "\(desk.picks.count) pieces")"]
            lines += desk.picks.map { pick in "  \(pick.area.map { "\($0)" } ?? "to read"): \(pick.id) · \(desk.line(pick)) · " + desk.marks(pick).map { "\($0.likes ? "+" : "-")\($0.tag.id)" }.joined(separator: " ") }
            lines += desk.groups.map { group in "  \(group.state.rawValue): " + group.pieces.map { "\($0.title) · \(desk.line($0))" }.joined(separator: " | ") }
            if let back = desk.back { lines.append("  comes back: \(back.now.map(\.title)), \(back.rest ?? "nothing else")") }
            lines.append("  left out \(desk.leftOut.map(\.rawValue)), paused \(desk.paused.map(\.id))\(desk.isNew ? ", new" : "")\(desk.message.map { ", \($0)" } ?? "")\(desk.told.map { ", added \($0.title)" } ?? "")\(desk.opened.map { ", opened \($0)" } ?? "")")
            run.say(lines.joined(separator: "\n"))
        }
        await say("a new page")
        for (place, work) in list.works.enumerated() where place % 17 == 3 { mine.add(work, [OwnPiece.State.learning, .want, .can, .once][place % 4]) }
        await say("some pieces on the list")
        if let pick = desk.picks.first { desk.refuse(pick, courses); await desk.choosing?.value; await say("one is refused") }
        for area in Trained.allCases.prefix(3) { var wish = NextPieces.Wish(); wish[area] = true; Wishes.shared.wish = wish; await say("only \(area.rawValue), “\(wish.chosen)”"); wish[area] = false; run.say("  again “\(wish.chosen)”") }
        for id in (list.styles + list.otherKinds).prefix(4) { guard let aim = PieceAim(id: id) ?? PieceAim(id: "kind:" + id) else { run.say("no aim \(id)"); continue }; var wish = NextPieces.Wish(); wish[aim] = true; Wishes.shared.wish = wish; await say("\(aim.name), “\(wish.chosen)”"); wish[aim] = false; run.say("  again “\(wish.chosen)”") }
        run.say("styles \(list.styles), others \(list.otherKinds)")
        var wish = NextPieces.Wish(); wish.fromBooks = true; Wishes.shared.wish = wish; await say("only from books"); wish.takeWeakest(); wish.fromBooks = nil; Wishes.shared.wish = wish
        for area in Trained.allCases.prefix(2) { mine.taste.choices[PieceTag(.trains, area.rawValue).id] = .paused }; await say("two areas are left out")
        desk.bringBack(Trained.allCases[0]); if let tag = desk.paused.first { desk.bringBack(tag) }; await say("they are back")
        // The search, here and in the libraries.
        for text in ["", "piece", "study 12", "evening rain", "zzz qqq", "x", "12"] {
            desk.text = text; await over { await desk.search() }
            let works = desk.found.works.prefix(5).map { work in "\(work.title) · \(desk.line(work)) · \(desk.state(work.id) ?? "not mine")" }.joined(separator: " | ")
            let bare = desk.found.bare.prefix(5).map { one in "\(one.title) · \(desk.line(one))" }.joined(separator: " | ")
            let online = desk.online?.pieces.map { piece in "\(piece.title) · \(desk.line(piece))" }.joined(separator: " | ") ?? "not asked"
            let nothing = desk.nothing.map { own in "\(own.says ?? "no word") “\(own.text)”" } ?? "something"
            run.say("“\(text)”: \(works) / \(bare) / \(desk.found.isSure ? "sure" : "not sure") / \(online) / \(nothing)")
            if let first = desk.found.works.first { desk.add(first); run.say("  added: \(desk.state(first.id) ?? "no")") }
            if let first = desk.found.bare.first { desk.add(first); run.say("  added a title: \(mine.all.last?.title ?? "")") }
            if let first = desk.online?.pieces.first { desk.add(first); run.say("  added from a library: \(desk.told?.title ?? "nothing"), “\(desk.text)”") }
        }
        for (name, lookup) in [("no library answers", library(nil)), ("no library has it", library([]))] { let other = RepertoireDesk(hasList: true, lookup); other.text = "zzz qqq"; await over { await other.search() }; run.say("\(name): \(other.nothing.map { $0.says ?? "no word" } ?? "something")") }
        desk.hand("By hand", "Nobody", Guess(level: 4.4, span: [3, 6])); await say("by hand"); desk.open(); await say("its page"); desk.hand("By hand too", ""); desk.undo(); await say("undone")
        if let own = mine.all.first { desk.remove(own); await say("one goes") }
        // Files go out and come in.
        for whole in [true, false] { desk.give(whole: whole); run.say("given out: \(desk.gives.map { "\($0.type.preferredFilenameExtension ?? "")\(whole ? "" : "\n" + String(decoding: $0.data, as: UTF8.self))" } ?? "nothing")") }
        desk.given(.failure(CocoaError(.fileWriteNoPermission))); run.say("not saved: \(desk.message != nil)"); desk.message = nil; desk.given(.success(root))
        for (name, text) in [("lines", "Piece 3\nStudy 4, learned\nNothing like it\nPiece"), ("nothing", ""), ("table", "title;composer;state\nPiece 5;Alder;learning"), ("own file", (desk.gives.map { String(decoding: $0.data, as: UTF8.self) } ?? ""))] {
            desk.take(.success(try Scores.file(Data(text.utf8), "list.csv")), courses); await desk.choosing?.value
            run.say("taken \(name): unclear " + desk.unclear.map { "“\($0.line)” \($0.state?.rawValue ?? "-") \($0.found.prefix(3).map(\.id))" }.joined(separator: " | ") + " · \(desk.unclear.isEmpty ? "" : desk.asksToLeave) · \(desk.message ?? "no word") · \(Notices.shared.open?.text ?? "no notice")")
            desk.message = nil; Notices.shared.dismiss()
            if let first = desk.unclear.first { desk.settle(first, first.found.first); run.say("  settled: \(mine.all.last.map { "\($0.title) \($0.state.rawValue)" } ?? "")") }
            if let first = desk.unclear.first { desk.settle(first, nil); run.say("  as it is written: \(mine.all.last.map { "\($0.title) \($0.state.rawValue)" } ?? "")") }
            desk.leaveOutAll(); run.say("  left: \(desk.unclear.count)")
        }
        desk.take(.failure(CocoaError(.fileNoSuchFile)), courses); run.say("not opened: \(desk.message != nil)"); desk.message = nil
        await say("at the end")
        try run.compare("shelf the page of the repertoire")
    }

    // MARK: The way to a score

    @Test func theWordsForAScore() throws {
        var run = WholeRun()
        for (title, composer) in [("Nocturne in E-flat major, Op. 9 No. 2", "Anna Corvin"), ("Sonata in C♯ minor, Op. 27, No. 2 (Evening)", "Johann Veldmann II"), ("Songs pour piano", "A. B. Tal"), ("Op. 5", "Tal"), ("", "Tal"), ("Evening", ""), ("Prelude BWV 846 for piano solo", "J. S. Corvin"), ("Hob. XVI:35", "Veldmann"), ("Op. posth.", "Corvin"), ("Waltz in A minor op 34/2", "Corvin Jr."), ("für das Klavier", "II"), ("Album “for the young”, K 9", "Corvin")] {
            let words = ScoreWords(title: title, composer: composer)
            run.say("“\(title)” by “\(composer)”: \(words.ways) · plain “\(words.plain)” · surname “\(words.surname)” · opus \(words.opus ?? "none") · after them " + (words.ways + ["x"]).map { words.next(after: $0) ?? "nothing" }.joined(separator: " | "))
        }
        for place in ScorePlace.allCases {
            run.say("\(place.id.rawValue): \(place.about)")
            for text in ["evening corvin", "é & ü", "example.org/a.pdf", "https://example.org", "example", "a b.c"] { run.say("  “\(text)” \(place.search(text)?.absoluteString ?? "no page")") }
            for page in ["No results for x", "there are results", "no matches were found", "There were no results matching the query"] { run.say("  “\(page)” \(place.isVain(page))") }
        }
        for (type, name) in [("application/pdf", "a"), ("application/vnd.recordare.musicxml", "a.mxl"), ("text/html", "a.html"), ("text/plain", "a.PDF"), ("audio/midi", "a.mid"), ("application/zip", "a.zip")] { for isMain in [true, false] { for canShow in [true, false] { run.say("\(type) \(name) main \(isMain) shown \(canShow): \(FinderDesk.takes(type, name, isMain: isMain, canShow: canShow))") } } }
        for error in [NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled), NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut), NSError(domain: "WebKitErrorDomain", code: 102)] { run.say("\(error.domain) \(error.code): \(FinderDesk.isFault(error))") }
        try run.compare("shelf words for a score")
    }

    @Test func theWayToAScore() async throws {
        var run = WholeRun()
        Log.on = false
        let list = made(composers: [["name": "Veldmann", "given": "Friedrich"], ["name": "Corvin", "given": "Anna"]], works: (1...25).map { ["id": "corvin-\($0)", "c": 1, "t": "Evening \($0)", "scores": [["imslp", "Evening \($0) (Corvin, Anna)"]]] as [String: Any] } + [["id": "veldmann-op9-2", "c": 0, "t": "Morning Piece", "n": "Op. 9 No. 2", "scores": [["imslp", "Two Pieces, Op.9 (Veldmann, Friedrich)"]]]])
        Repertoire.shared = Repertoire(root, list)
        /// What the archive answers: its list, the files of an entry, and a file.
        let archive = InternetArchive { url in
            let text = url.absoluteString.removingPercentEncoding ?? ""
            if text.contains("silent") || text.contains("lost") { throw URLError(.timedOut) }
            if text.contains("/metadata/") {
                let id = url.deletingLastPathComponent().lastPathComponent, names: [String] = id == "imslp-a" ? ["a.pdf"] : id == "b" ? ["Corvin evening.pdf", "b_text.pdf", "b.PDF", "b.txt"] : ["c.pdf", "d.pdf"]
                return try JSONSerialization.data(withJSONObject: ["result": names.map { ["name": $0, "size": "1200"] } + [["name": "no size.pdf"]].prefix(id == "b" ? 1 : 0)])
            }
            if text.contains("/download/") { return text.contains("d.pdf") ? Data("no pages".utf8) : await Scores.pages(2) }
            guard !text.contains("nothing") else { return Data(#"{"response":{"docs":[]}}"#.utf8) }
            return Data(#"{"response":{"docs":[{"identifier":"b","title":["Morning pieces op. 9","x"],"creator":"Veldmann","year":1901,"imagecount":"12"},{"identifier":"imslp-a","title":"Morning Piece, Op.9","creator":["Veldmann, Friedrich"]},{"identifier":"c","title":"Morning songs op. 12"},{"identifier":"lost","year":"1900"}]}}"#.utf8)
        }
        var loaded: [String] = []
        func say(_ what: String, _ desk: FinderDesk) {
            let state = switch desk.archive.state { case .asking: "asking"; case .failed(let why): why.contains("did not answer") ? "no answer" : why; case .found(let all): all.map { "\($0.id) “\($0.title)” \($0.composer) \($0.year) \($0.pages.map(String.init) ?? "-") \($0.files?.map { "\($0.name) \($0.size ?? -1)" } ?? [])\($0.other.map { " other \($0)" } ?? "")" }.joined(separator: " | ") }
            run.say("\(what): \(desk.place.rawValue) “\(desk.text)” asked “\(desk.asked)” vain \(desk.vain) · \(desk.failed ?? "no word") · shows \(desk.address?.absoluteString ?? "the list") · \(loaded.count) pages opened · IMSLP \(desk.known.count) \(desk.known.prefix(3).map(\.page))\(desk.problem.map { " · \($0)" } ?? "")\(desk.pages.map { " · pages \($0.title) \($0.count ?? 0) from \($0.place)" } ?? "")\(desk.place == .archive ? " · archive \(state), \(desk.archive.count.map(String.init) ?? "-"), opened \(desk.archive.opened?.id ?? "-") \(desk.archive.files.map(\.name)), loading \(desk.archive.loading ?? "-")" : "")")
        }
        let pieces = [ScorePiece(id: "veldmann-op9-2", title: "Morning Piece, Op. 9 No. 2", composer: "Friedrich Veldmann"), ScorePiece(id: "veldmann-op9-2", title: "Morning Piece, Op. 9 No. 2", composer: "Friedrich Veldmann", page: "Two Pieces, Op.9 (Veldmann, Friedrich)", museScore: "https://example.org/1"), ScorePiece(title: "Evening", composer: "Anna Corvin", museScore: ""), ScorePiece(title: "", composer: "")]
        for (number, piece) in pieces.enumerated() {
            for place in ScorePlace.allCases {
                let desk = FinderDesk(piece, at: place) { loaded.append($0.absoluteString) }
                desk.archive.library = archive
                desk.appear()
                if place == .imslp, piece.page == nil { await Scores.until { !desk.known.isEmpty || number == 3 } }
                if place == .archive, number < 3 { await Scores.until { if case .found(let all) = desk.archive.state { all.filter { $0.files != nil }.count >= 3 } else { false } } }
                say("piece \(number)", desk)
                desk.seen("No results", at: desk.address); desk.seen("no matches were found", at: desk.address); desk.seen("There were no results matching the query", at: desk.address); say("it is not there", desk)
                desk.appear()
            }
        }
        let desk = FinderDesk(pieces[0], at: .mutopia) { loaded.append($0.absoluteString) }
        desk.archive.library = archive
        desk.appear()
        for _ in 0..<4 { desk.seen("no matches were found", at: URL(string: "https://example.org/other")); desk.seen("no matches were found", at: desk.address); say("nothing was found", desk) }
        for text in ["  morning  ", " ", "é & ü"] { desk.search(text); say("searched “\(text)”", desk) }
        for place in [ScorePlace.web, .imslp, .museScore, .archive] { desk.place = place; desk.begin(); await Scores.until { place != .archive || { if case .asking = desk.archive.state { false } else { true } }() }; if place != .archive { say("another place", desk) } }
        // What the archive has.
        for text in ["silent", "nothing at all"] { desk.search(text); await Scores.until { if case .asking = desk.archive.state { false } else { true } }; say("“\(text)”", desk) }
        desk.search("morning piece"); await Scores.until { if case .found(let all) = desk.archive.state { all.filter { $0.files != nil }.count >= 3 } else { false } }; say("the archive", desk)
        if case .found(let all) = desk.archive.state {
            for entry in all {
                var only: String?
                desk.archive.open(entry) { only = $0.name }; say("\(entry.id) is opened", desk)
                await Scores.until { desk.archive.loading == nil }; say("its files, at once \(only ?? "none")", desk)
                for file in desk.archive.files.prefix(2) where entry.id != "lost" { (desk.pages, desk.problem) = (nil, nil); desk.load(file, of: entry); await Scores.until { desk.archive.loading == nil }; say("\(file.name) is loaded", desk) }
            }
        }
        (desk.pages, desk.problem) = (nil, nil)
        for (name, data) in [("a.pdf", Scores.pages(2)), ("b.musicxml", Scores.notes(title: "x")), ("c.mscz", Data("x".utf8)), ("d.mid", Data("x".utf8)), ("e.html", Data("x".utf8)), ("f.pdf", Data("%PDF-broken".utf8)), ("g.pdf", Data())] {
            let work = desk.take(try Scores.file(data, name)); say("the browser loaded \(name), \(work.map { "a piece “\($0.title)” · \($0.sheet.composer)" } ?? "no piece")", desk); (desk.pages, desk.problem) = (nil, nil)
        }
        run.say("a file that is not there: \(desk.take(root.appending(path: "x/none.mid")) == nil), \(desk.problem != nil)")
        try run.compare("shelf the way to a score")
    }

    @Test func whatCameInIsKept() async throws {
        var run = WholeRun()
        Log.on = false
        let folder = root.appending(path: "originals")
        var all = Originals(folder)
        let song = ScorePiece(id: "corvin-op3", title: "Three Pieces", composer: "Corvin"), same = ScorePiece(title: "Three pieces!", composer: "corvin"), other = ScorePiece(title: "Other", composer: "")
        func told(_ one: Taken) -> String { "\(one.kind.rawValue) “\(one.title)” · \(one.composer) · \(one.place) · \(one.name) · \(one.count.map(String.init) ?? "-") pages \(one.chosen.map { "\($0)" } ?? "")\(one.isBook == true ? " · a book" : "")\(one.work == nil ? "" : " · with notes")\(one.from == nil ? "" : " · read")" }
        func say(_ what: String) {
            Originals.shared = all
            run.say("\(what): " + all.all.map(told).joined(separator: " | ") + "\n  loose \(all.loose.map(\.title))" + [song, same, other].map { piece in "\n  of \(piece.title): \(all.of(piece).map(\.name)), earlier \(all.earlier(piece, nil).map(told)), in use \(all.use(of: piece, nil).flatMap { Pieces.shared[$0]?.title } ?? "nothing")" }.joined())
        }
        say("nothing")
        let pages = Scores.pages(3), one = try all.take(pages: pages, "a.pdf", from: "Files", for: song); say("pages")
        _ = try all.take(pages: pages, "again.pdf", from: "Files", for: same); say("the same again"); _ = try all.take(pages: Scores.pages(4), "b.pdf", from: "IMSLP", for: same); say("other pages"); _ = try all.take(pages: pages, "c.pdf", from: "Files", for: other); say("for another piece")
        for data in [Data(), Data("x".utf8)] { run.say("no pages: \((try? all.take(pages: data, "x.pdf", from: "Files", for: song)) == nil)") }
        let read = Scores.piece(Scores.twoBars, title: "Three Pieces", composer: "Corvin", source: .picture); say("notes of an earlier time"); all.read(read, from: one); say("notes read from the pages")
        run.say("read before: \(all.reading(of: one, "a.pdf") != nil) \(all.reading(of: one, "b") != nil), its pages \(all.pages(of: read).map(told) ?? "none")")
        let notes = try all.take(notes: Scores.notes(title: "Own title", composer: "Tal"), "n.musicxml", from: "MuseScore", for: song); say("a file with notes"); let bare = try all.take(notes: Scores.notes(title: "Own title", composer: "Tal"), "n.musicxml", from: "Files", for: other); say("one for a piece without a number: \(bare.title) · \(bare.sheet.composer)")
        _ = try all.take(notes: Scores.notes(), "n.musicxml", from: "Files", for: other); all.use(read.id, for: "corvin-op3"); say("other notes in use"); run.say("the user's own first: \(all.use(of: song, notes.id) == notes.id) \(all.use(of: song, "gone") == read.id)")
        for chosen in [[0, 1], [0, 1], nil] as [[Int]?] { all.choose(chosen, of: one); run.say("chosen: \(all.all.first { $0.id == one.id }?.chosen ?? [])") }; all.choose([1], of: Scores.taken(2))
        let book = try Scores.file(Scores.pages(5), "My_book of songs.pdf"); let taken = try await all.take(book: book, moves: false); _ = try await all.take(book: book, moves: true); say("a book, twice"); run.say("its file was moved: \(!FileManager.default.fileExists(atPath: book.path))")
        run.say("no book: \((try? await all.take(book: Scores.file(Data("x".utf8), "x.pdf"), moves: true)) == nil)")
        var ofBook = taken; (ofBook.title, ofBook.chosen) = ("Second song", [2, 3]); let second = Scores.piece(Scores.twoBars, title: "Second song"); all.read(second, from: ofBook); run.say("pages of the book: \(all.pages(of: second).map(told) ?? "none")")
        for (width, height) in [(100, 140), (100, 280), (100, 420), (140, 100)] { run.say("a picture of \(width) x \(height): \(Originals.parted(Scores.picture(width, height)).map { "\(Int($0.size.width)) x \(Int($0.size.height))" })") }
        let pictures = try all.take(pictures: [Scores.picture(), Scores.picture(80, 60)], from: "Camera", for: other); say("pictures"); run.say("as pages: " + (all.url(of: pictures).flatMap(PDFDocument.init).map { document in (0..<document.pageCount).map { "\(document.page(at: $0)!.bounds(for: .mediaBox))" }.joined(separator: " ") } ?? "none"))
        Pieces.shared.save(picture: Scores.picture(100, 280).jpegData(compressionQuality: 0.9)!, of: second.id); let old = Scores.piece(Scores.twoBars, title: "Old one", source: .picture); Pieces.shared.save(picture: Scores.picture(100, 280).jpegData(compressionQuality: 0.9)!, of: old.id)
        let kept = all.pages(of: old); run.say("as the app kept them: \(kept.map(told) ?? "none"), \(kept.flatMap { all.url(of: $0) }.flatMap(PDFDocument.init)?.pageCount ?? 0) pages, and again \(kept.flatMap { all.url(of: $0) } != nil)")
        all = Originals(folder); say("read again")
        for one in all.all { all.delete(one); run.say("deleted \(one.name): \(all.all.count) left, its notes \(one.work.map { Pieces.shared[$0] == nil ? "gone" : "there" } ?? "none")") }
        try Data("damaged".utf8).write(to: folder.appending(path: "originals.json")); all = Originals(folder); say("a damaged list")
        try run.compare("shelf what came in")
    }

    // MARK: The pages of a score

    @Test func thePagesOfAScore() async throws {
        var run = WholeRun()
        Log.on = false
        let song = ScorePiece(id: "corvin-op3", title: "Three Pieces", composer: "Corvin")
        for (name, data) in [("one page", Scores.pages(1)), ("five pages", Scores.pages(5)), ("yellow pages", Scores.pages(3, isYellow: true)), ("a volume", Scores.pages(20)), ("pages with notes", try Scores.engraved([[0, 2, 4, 6], [1, 3, 5, 7]]))] {
            let taken = try Originals.shared.take(pages: data, name + ".pdf", from: "Files", for: song), desk = PagesDesk(taken)
            func say(_ what: String) {
                run.say("\(what): chosen \(desk.chosen) “\(desk.written)”\(desk.isChoosing ? ", chooses" : "")\(desk.mustChoose ? ", must choose" : "")\(desk.canChoose ? ", can choose" : "")\(desk.isWhole ? ", whole" : "")\(desk.isStained ? ", stained" : "")\(desk.isMaking ? ", makes" : "")\(desk.canDelete ? ", can be deleted" : "")\(desk.hasNotes ? ", has notes" : "")\(desk.problem.map { ", \($0)" } ?? "") · " + PrintedScore.Paper.allCases.map { "\($0.rawValue): \(desk.note($0))" }.joined(separator: " / ") + (desk.engraved.isEmpty ? "" : " · \(desk.engravedNote)"))
            }
            say(name); desk.open(); say("opened"); desk.open()
            await over { await desk.prepare(cleans: true) }; run.say("prepared: cleaning \(desk.isCleaning(true)) \(desk.isCleaning(false)), clean \(desk.shown(cleans: true)?.pageCount ?? 0) \(desk.shown(cleans: false) == nil)"); say("prepared")
            for text in ["2", "1-3", "3-1", "2, 4", "9", "0", "x", "", "1-99", "1,1,2"] { desk.written = text; desk.submit(); say("written “\(text)”") }
            for number in [0, 2, 1, 4, 4] { desk.tap(number); say("tapped \(number)") }
            desk.takeAll(); say("all"); desk.isChoosing = false; desk.take([]); say("none")
            for paper in PrintedScore.Paper.allCases { for cleans in [false, true] { var printed = "nothing"; await desk.printOut(paper, cleans: cleans) { data, title, sides in printed = "“\(title)” \(sides) sides, \(PDFDocument(data: data)?.pageCount ?? 0) pages"; return cleans ? "The printer is off." : nil }?.value; run.say("printed on \(paper.rawValue)\(cleans ? ", cleaned" : ""): \(printed), \(desk.problem ?? "no problem")"); desk.problem = nil } }
            for one in desk.engraved { var done: Work?; await desk.use(one) { done = $0 }?.value; run.say("its notes, page \(one.page): \(done.map { "“\($0.title)” \($0.sheet.bars.map(\.notes))" } ?? "looked at first: \(desk.draft != nil)")"); desk.draft = nil; desk.use(one) { run.say("again the same: \($0.id == done?.id)") } }
            desk.stop(); desk.leave(); run.say("nothing was read: \(desk.confirm() == nil)")
            Originals.shared.delete(taken); run.say("deleted: \(desk.canDelete)")
        }
        let gone = PagesDesk(Scores.taken(2)); gone.open(); run.say("its file is gone: \(gone.problem ?? "")"); await over { await gone.prepare(cleans: true) }; run.say("nothing is printed: \(gone.printOut(.a4, cleans: true) { _, _, _ in nil } == nil)")
        try run.compare("shelf the pages of a score")
    }

    // MARK: A few bars of a page

    /// A page of lines of music drawn by hand: staves, bar lines, a square for each note. `far`: of the bars, in points.
    private static func drawn(_ lines: [(top: Double, ends: [Double], notes: Bool)], size: CGSize = CGSize(width: 900, height: 700), space: Double = 8, lean: Double = 0, faint: Set<Int> = []) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (1, true)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill(); context.fill(CGRect(origin: .zero, size: size))
            context.cgContext.concatenate(CGAffineTransform(a: 1, b: lean, c: 0, d: 1, tx: 0, ty: 0))
            for (number, line) in lines.enumerated() {
                guard let first = line.ends.first, let last = line.ends.last else { continue }
                UIColor.black.setFill()
                for staff in [0.0, 10] { for step in 0..<5 { context.fill(CGRect(x: first, y: line.top + (staff + Double(step)) * space, width: last - first, height: 1)) } }
                for (place, end) in line.ends.enumerated() {
                    if faint.contains(10 * number + place) { context.cgContext.setFillColor(gray: 0.85, alpha: 1) } else { context.cgContext.setFillColor(gray: 0, alpha: 1) }
                    context.fill(CGRect(x: end - 1, y: line.top, width: 2, height: 14 * space))
                }
                context.cgContext.setFillColor(gray: 0, alpha: 1)
                if line.notes { for (from, to) in zip(line.ends, line.ends.dropFirst()) { for step in 1...3 { context.fill(CGRect(x: from + (to - from) * Double(step) / 4, y: line.top + 1.5 * space + Double(step) * space / 2, width: 1.3 * space, height: space)) } } }
            }
        }
    }
    private static func told(_ bars: PictureBars) -> String {
        bars.lines.map { line in "[\(Int(line.frame.minX)) \(Int(line.frame.minY)) \(Int(line.frame.width)) x \(Int(line.frame.height)), space \(Int(line.space.rounded())): " + line.bars.map { "\(Int($0.lowerBound))–\(Int($0.upperBound))" }.joined(separator: " ") + "]" }.joined(separator: " ")
    }

    @Test func theBarsOfAPicture() throws {
        var run = WholeRun()
        typealias Lines = [(top: Double, ends: [Double], notes: Bool)]
        let even = [60.0, 260, 460, 660, 860]
        let pages: [(name: String, lines: Lines, lean: Double, faint: Set<Int>)] = [
            ("nothing", [], 0, []), ("one line", [(100, even, true)], 0, []), ("two lines", [(80, even, true), (300, even, true)], 0, []), ("three lines, the first one indented", [(60, [140, 400, 860], true), (280, even, true), (500, even, true)], 0, []),
            ("one bar in a line", [(100, [60, 860], true), (300, even, true)], 0, []), ("a short last line", [(100, even, true), (300, [60, 200, 340], true)], 0, []), ("a page that leans", [(80, even, true), (300, even, true)], 0.02, []), ("a page that leans the other way", [(120, even, true), (340, even, true)], -0.03, []),
            ("a double line", [(100, [60, 260, 660, 668, 860], true)], 0, []), ("no first line", [(80, [60, 260, 460, 660, 860], true), (300, [260, 460, 660, 860], true)], 0, []), ("no last line", [(80, even, true), (300, [60, 260, 460, 660], true)], 0, []), ("a bar line that is only a shadow", [(80, even, true), (300, even, true)], 0, [2, 13]), ("without notes", [(80, even, false), (300, even, false)], 0, [])
        ]
        for page in pages {
            let picture = Self.drawn(page.lines, lean: page.lean, faint: page.faint), bars = picture.cgImage.map { PictureBars($0) } ?? PictureBars()
            run.say("\(page.name): \(bars.count) bars \(Self.told(bars))")
            if page.lines.count == 2, let image = picture.cgImage { for boxes in [[], [CGRect(x: 0, y: 0, width: 900, height: 700)], [CGRect(x: 0, y: 0, width: 900, height: 240), CGRect(x: 0, y: 240, width: 900, height: 460)], [CGRect(x: 0, y: 0, width: 900, height: 690), CGRect(x: 0, y: 690, width: 900, height: 10)]] { let own = PictureBars(image, pages: boxes); run.say("  as \(boxes.count) pages: \(Self.told(own)), empty \(own.empty(of: boxes))") } }
        }
        // Where a finger means, what is cut out, and what was read of it.
        typealias Line = PictureBars.Line
        let all = PictureBars(lines: [Line(frame: CGRect(x: 120, y: 60, width: 280, height: 64), bars: [120...200, 200...300, 300...400], space: 4), Line(frame: CGRect(x: 40, y: 200, width: 360, height: 64), bars: [40...160, 160...280, 280...400], space: 4), Line(frame: CGRect(x: 40, y: 280, width: 360, height: 64), bars: [40...400], space: 4), Line(frame: CGRect(x: 40, y: 500, width: 200, height: 64), bars: [], space: 4)])
        for bars in [all, PictureBars(), all.scaled(by: 2.5)] {
            for y in stride(from: 0, through: 600, by: 60) { run.say("at \(y): " + stride(from: 0, through: 440, by: 55).map { x in bars.bar(at: CGPoint(x: Double(x), y: Double(y))).map(String.init) ?? "-" }.joined(separator: " ")) }
            for bar in 0..<bars.count { run.say("  bar \(bar): \(bars.box(bar))") }
            for first in 0..<bars.count { for end in first + 1...bars.count where end - first < 4 { let size = CGSize(width: 420, height: 600); run.say("  bars \(first)–\(end) cut \(bars.cut(first..<end, in: size)) head \(bars.head(for: first..<end, in: size).map { "\($0)" } ?? "none")") } }
        }
        var read = sheet([(0, Array(repeating: "C4:2 D4:2", count: 6).joined(separator: " | "))])
        let spots = [[(150, 80), (190, 80)], [(210, 80), (290, 90)], [(310, 80), (250, 80)], [(60, 230), (100, 230)], [(170, 230), (180, 230)], [(0, 0), (0, 0)]]
        for bar in spots.indices { for event in 0..<2 { read.bars[bar].voices[0].events[event].spot = spots[bar][event].0 == 0 ? nil : CGPoint(x: spots[bar][event].0, y: spots[bar][event].1) } }
        for chosen in [0..<1, 0..<2, 1..<4, 3..<5, 5..<6, 0..<7] { run.say("read \(chosen): \(all.read(chosen, of: read, from: .zero, scale: 1).map { "\($0)" } ?? "nothing"), half as large \(all.read(chosen, of: read, from: CGPoint(x: 20, y: 30), scale: 0.5).map { "\($0)" } ?? "nothing"), below a head \(all.read(chosen, of: read, from: .zero, scale: 1, below: 100).map { "\($0)" } ?? "nothing")") }
        run.say("by the notes: \(Self.told(PictureBars(read, in: CGSize(width: 420, height: 600))))")
        for range in [0..<1, 1..<3, 2..<6] { let few = read.few(range, ScanFixes()); run.say("few \(range): \(few.sheet.bars.map(\.notes)), time \(few.sheet.bars[0].time.map { "\($0.beats)/\($0.unit)" } ?? "none")") }
        let piece = Scores.piece(Scores.fourBars, title: "A tune"); for range in [0..<1, 1..<3, 0..<4] { let own = piece.exercise(range); run.say("an exercise: “\(own.title)” \(own.sheet.bars.count) bars \(own.excerpts.map { "\($0.bars)" })") }
        try run.compare("shelf bars of a picture")
    }

    @Test func aFewBarsAreChosen() async throws {
        var run = WholeRun()
        Log.on = false
        for piece in Pieces.shared.all { Pieces.shared.delete(piece.id) }
        defer { PhotoReader.reader = nil; for piece in Pieces.shared.all { Pieces.shared.delete(piece.id) } }
        let even = [60.0, 260, 460, 660, 860], picture = Self.drawn([(120, even, true), (360, even, true)])
        var drafts: [Draft] = []
        for (name, picture, hasWhole) in [("a page", picture, false), ("a page that may be taken whole", picture, true), ("an empty page", Self.drawn([]), true)] {
            for reads in ["nothing", "the notes", "no music"] {
                PhotoReader.reader = reads == "nothing" ? nil : { given, _, _, progress in
                    guard progress(0.5) else { throw CancellationError() }
                    if reads == "no music" { throw Sheet.Unfit("no music") }
                    var own = sheet([(0, "C4:1 | D4:1 | E4:1 | F4:1")])
                    let size = given.size
                    for bar in 0..<4 { own.bars[bar].voices[0].events[0].spot = CGPoint(x: size.width * (0.14 + 0.24 * Double(bar)), y: size.height / 2) }
                    return (own, ScanFixes(), [], "")
                }
                let desk = PageDesk(picture, SeenPage(), hasWhole: hasWhole) { drafts.append($0) }
                func say(_ what: String) {
                    let last = drafts.last.map { draft in "“\(draft.work.title.replacing(#/\d+ [A-Z][a-z]+/#, with: "a day"))” \(draft.work.sheet.bars.map(\.notes)), picture \(draft.picture != nil)" } ?? "nothing"
                    run.say("  \(what): “\(desk.title)” \(desk.row) · \(desk.bars?.count ?? -1) bars · \(desk.empty ?? "no empty page")\(desk.progress == nil ? "" : " · reads")\(desk.isAsked ? " · asked" : "")\(desk.isFew ? " · only some" : "")\(desk.problem == nil ? "" : " · \(desk.problem!)") · \(drafts.count) drafts, the last one \(last)")
                }
                drafts = []
                run.say("\(name), the reader finds \(reads)")
                say("opens"); await over { await desk.look() }; say("looked at"); await desk.look()
                desk.isFew = true; say("only some bars"); desk.isFew = false
                guard desk.bars?.count ?? 0 > 2 else { desk.writeByHand(); say("written by hand"); continue }
                for (chosen, asksFirst) in [(1..<3, false), (0..<1, true), (2..<4, false)] {
                    desk.chosen = chosen; say("chosen \(chosen)")
                    if asksFirst { desk.ask(); say("asked at once") }
                    await over { await desk.prepare() }; if let reading = desk.reading { await reading.task.value }; say("a moment later")
                    desk.ask(); if let reading = desk.reading { await reading.task.value }; say("asked"); desk.problem = nil
                }
                desk.chosen = nil; await over { await desk.prepare() }; say("none chosen"); desk.stop(); say("stopped")
            }
        }
        // The ways in.
        let own = Scores.piece(Scores.fourBars, title: "A tune", composer: "Corvin"); Scores.piece(Scores.twoBars, title: "Song")
        for text in ["", "corvin", "song", "x"] { run.say("pieces for “\(text)”: \(FewBarsDesk.pieces(text).map { "\($0.title) · \(FewBarsDesk.about($0))" })") }
        for source in [BarSource.picture(picture), .pieces, .hand] {
            let desk = FewBarsDesk(source), kind = switch source { case .picture: "a picture"; case .pieces: "the pieces"; case .draft: "by hand" }
            run.say("from \(kind): a draft \(desk.draft != nil), leaves without saving \(desk.leaves(nil))")
            desk.takeWhole(picture); run.say("  the whole page: new \(desk.draft?.isNew ?? false), leaves \(desk.leaves(nil)), a draft \(desk.draft != nil)")
            desk.draft = Draft(own.exercise(0..<2), isNew: true); run.say("  an exercise: leaves with it \(desk.leaves(own)), without \(desk.leaves(nil)), a draft \(desk.draft != nil)")
        }
        // Exercises from the user's own music.
        let exercises = OwnExercises(), course = try Scores.course()
        func say(_ what: String) { run.say("\(what): covered \(exercises.isCovered), source \(exercises.source != nil), changed \(exercises.changed != nil), plays \(exercises.plays)\(exercises.anyway ? " anyway" : ""), \(exercises.problem == nil ? "no problem" : "a problem"); \(Pieces.shared.exercises.map { work in "\(work.title) \(work.excerpts.map { OwnExercises.about($0, of: work, course) })" })") }
        let work = own.exercise(1..<3); Pieces.shared.save(work)
        exercises.appear(course, Store.shared.settings); say("the page opens"); run.say("names: “\(BarSource.alone("Song"))” “\(BarSource.alone(work.title))”")
        for starts in [false, true] { exercises.keep(work, starts, course, Store.shared.settings); await go(1); say("kept\(starts ? " and begun" : "")"); exercises.plays = false }
        exercises.begin(work.excerpts[0].id, course, anyway: true); say("begun anyway"); exercises.plays = false
        exercises.change(work); say("changed"); exercises.changed = nil
        await exercises.take { Scores.picture().jpegData(compressionQuality: 1) }; say("a photo"); exercises.source = nil; await exercises.take { nil }; say("no photo"); exercises.problem = nil
        Draft.keep(own.exercise(0..<1), isNew: true); exercises.appear(course, Store.shared.settings); say("an exercise that was not confirmed"); Draft.forget(); exercises.source = nil
        exercises.delete(work, course, Store.shared.settings); say("deleted")
        try run.compare("shelf a few bars")
    }

    // MARK: Pictures that are read

    @Test func picturesAreRead() async throws {
        var run = WholeRun()
        Log.on = false
        defer { PhotoReader.reader = nil }
        func finds(_ bars: [String?]) {
            PhotoReader.reader = { picture, page, _, progress in
                guard progress(0.5) else { throw CancellationError() }
                guard let text = bars[page - 1] else { throw Sheet.Unfit("no music") }
                var own = sheet([(0, text)], title: "Page \(page)")
                own.bars[0].voices[0].events[0].spot = CGPoint(x: 10, y: 20)
                return (own, ScanFixes(), [Sheet.Place(bar: 0, voice: 0, event: 0)], "")
            }
        }
        for (name, bars) in [("one page", ["C4:1"]), ("three pages", ["C4:1 | D4:1", "E4:1", "F4:1"]), ("one of them is empty", ["C4:1", nil, "F4:1"]), ("all are empty", [nil, nil])] as [(String, [String?])] {
            for keeps in [false, true] {
                finds(bars)
                let found = try? await PhotoReader.read(bars.count, from: "a test", keepsEmpty: keeps, progress: { _, _ in true }, page: { Scores.picture(60, 80 + 10 * $0) })
                run.say("\(name)\(keeps ? ", empty ones stay" : ""): " + (found.map { "\($0.sheet.bars.count) bars \($0.sheet.bars.map { bar in bar.voices[0].events[0].spot.map { "\(Int($0.y))" } ?? "-" }), \($0.pages.count) pictures, empty \($0.empty), unclear \($0.unclear.map(\.bar)), names \($0.names.count)" } ?? "nothing"))
            }
        }
        finds(["C4:1", "D4:1"])
        for (name, last) in [("given up at once", -1.0), ("given up in the middle of a page", 0.2)] { let found = try? await PhotoReader.read(2, from: "a test", progress: { _, share in share <= last }, page: { _ in Scores.picture() }); run.say("\(name): \(found == nil)") }
        let missing = try? await PhotoReader.read(2, from: "a test", progress: { _, _ in true }, page: { $0 == 0 ? nil : Scores.picture() }); run.say("one picture is missing: \(missing?.sheet.bars.count ?? 0) bars")
        for goesOn in [true, false] { var asked: [Int] = []; let found = try? await PhotoReader.read(2, from: "a test", blurred: { asked.append($0); return goesOn }, progress: { _, _ in true }, page: { _ in Scores.picture() }); run.say("pages that are not sharp: asked \(asked), \(goesOn ? "read" : "not read"): \(found?.sheet.bars.count ?? 0) bars") }
        for (width, height, most) in [(60, 80, 3000.0), (60, 80, 40), (200, 100, 50), (1, 1, 10)] { let own = PhotoReader.upright(Scores.picture(width, height), most: most); run.say("\(width) x \(height) at most \(Int(most)): \(Int(own.size.width)) x \(Int(own.size.height))") }
        for count in [1, 5, 6, 8, 10, 20] { run.say("\(count) pages: each \(Int(PhotoReader.height(of: count))) high") }
        for sizes in [[(60, 80)], [(60, 80), (80, 50)], [(60, 80), (80, 50), (10, 200)]] { let own = PhotoReader.joined(sizes.map { Scores.picture($0.0, $0.1) }); run.say("joined \(sizes.count): \(Int(own.size.width)) x \(Int(own.size.height)), pages \(own.pageBoxes.map { "\(Int($0.minY))+\(Int($0.height))" }), apart again \(PhotoReader.pages(of: own).map { "\(Int($0.size.width)) x \(Int($0.size.height))" })") }
        try run.compare("shelf pictures that are read")
    }

    // MARK: A library of extracts

    /// Bars of quarters for one or two hands, as the files of extracts have them: each note with its key.
    private static func extract(_ right: [[Int]], _ left: [[Int]], beats: Int = 4, fifths: Int = 0, type: String = "quarter", more: String = "") -> String {
        let letters = ["C", "C", "D", "D", "E", "F", "F", "G", "G", "A", "A", "B"]
        func notes(_ hand: [[Int]], _ staff: Int) -> String {
            hand.map { keys -> String in
                if keys.isEmpty { return "<note><rest/><duration>1</duration><voice>\(staff)</voice><type>\(type)</type><staff>\(staff)</staff></note>" }
                return keys.enumerated().map { place, key -> String in
                    let alter = [1, 3, 6, 8, 10].contains(key % 12) ? "<alter>1</alter>" : ""
                    return "<note key=\"\(key)\">\(place > 0 ? "<chord/>" : "")<pitch><step>\(letters[key % 12])</step>\(alter)<octave>\(key / 12 - 1)</octave></pitch><duration>1</duration><voice>\(staff)</voice><type>\(type)</type><staff>\(staff)</staff></note>"
                }.joined()
            }.joined()
        }
        let bars = stride(from: 0, to: max(right.count, left.count), by: beats).enumerated().map { number, first -> String in
            let head = number == 0 ? "<attributes><divisions>1</divisions><key><fifths>\(fifths)</fifths></key><time><beats>\(beats)</beats><beat-type>4</beat-type></time><staves>2</staves><clef number=\"1\"><sign>G</sign><line>2</line></clef><clef number=\"2\"><sign>F</sign><line>4</line></clef></attributes>" : ""
            let one = Array(right.dropFirst(first).prefix(beats)), two = Array(left.dropFirst(first).prefix(beats))
            return "<measure number=\"\(number + 1)\">\(head)\(notes(one, 1))<backup><duration>\(one.count)</duration></backup>\(notes(two, 2))\(more)</measure>"
        }.joined()
        return "<score-partwise><part-list><score-part id=\"P1\"><part-name/></score-part></part-list><part id=\"P1\">\(bars)</part></score-partwise>"
    }

    private struct Held { let id: String, style: String, composer: String, collection: String, kind: String; var lines: [(text: String, level: Int, marks: [String], swing: Int, isMinor: Bool, beats: Int, changes: Bool)] }
    private static let held: [Held] = {
        func line(_ keys: [Int]) -> [[Int]] { keys.map { [$0] } }
        let five = line([60, 62, 64, 65, 67, 65, 64, 62]), low = line([48, 50, 52, 53, 55, 53, 52, 50]), rests = Array(repeating: [Int](), count: 8)
        let chords = [[48, 52, 55], [48, 53, 57], [47, 50, 55], [48, 52, 55], [48, 52, 55], [48, 53, 57], [47, 50, 55], [48, 52, 55]]
        return [
            Held(id: "a", style: "Folk", composer: "Trad.", collection: "Songs", kind: "Song", lines: [(extract(five, rests), 10, [], 0, false, 4, false), (extract(five, low), 15, [], 0, false, 4, false), (extract(line([57, 59, 60, 62, 64, 62, 60, 59]), low), 20, ["accidentals"], 0, true, 4, false)]),
            Held(id: "b", style: "Folk", composer: "Corvin", collection: "Songs", kind: "Accompaniment", lines: [(extract(five, chords), 30, ["chords"], 1, false, 4, false), (extract(line([60, 72, 64, 79, 84, 72, 60, 55]), chords, fifths: 1), 45, ["chords", "leaps"], 2, false, 4, false)]),
            Held(id: "c", style: "Baroque", composer: "Veldmann", collection: "Suites", kind: "Dance", lines: [(extract(line([60, 62, 64, 65, 67, 69]), line([48, 50, 52, 53, 55, 57]), beats: 3), 35, [], 0, false, 3, false), (extract(line([96, 98, 100, 101, 103, 101, 100, 98]), line([24, 26, 28, 29, 31, 29, 28, 26])), 70, ["ledger lines"], 0, false, 4, false), (extract(five, low), 75, [], 3, false, 4, true)]),
            Held(id: "d", style: "Baroque", composer: "Tal", collection: "Studies", kind: "Study", lines: [(extract([[60, 64], [62, 65], [64, 67], [65, 69]], line([48, 48, 48, 48])), 50, ["chords", "two parts in one hand"], 0, false, 4, false)]),
            Held(id: "e", style: "Four parts", composer: "Tal", collection: "Hymns", kind: "Hymn", lines: [(extract([[60, 64], [62, 65], [64, 67], [60, 64]], [[48, 55], [47, 55], [48, 55], [48, 52]]), 55, ["chords"], 0, false, 4, false)]),
            Held(id: "f", style: "Hymns", composer: "Trad.", collection: "Hymns", kind: "Hymn", lines: [(extract([[60, 64], [62, 65], [64, 67], [60, 64]], chords), 25, ["chords"], 0, false, 4, false), ("no music", 95, [], 0, false, 4, false)])
        ]
    }()
    /// A file as the app reads it.
    private static func library(_ held: [Held], halves: [String] = []) throws -> Library {
        func short(_ value: Int) -> [UInt8] { [UInt8(value % 256), UInt8(value / 256)] }
        func long(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(value).littleEndian) { Data($0) } }
        var rows = Data(), works: [[String: Any]] = [], texts: [Data] = []
        for (number, one) in held.enumerated() {
            texts.append(try (Data(one.lines.map(\.text).joined(separator: "\n").utf8) as NSData).compressed(using: .lzma) as Data)
            for (place, line) in one.lines.enumerated() {
                let bits = Library.bits(Set(line.marks)) | line.swing << 13 | (line.changes ? 1 << 15 : 0)
                rows += short(number) + short(4 * place + 1) + short(bits) + short(place)
                rows += [UInt8(place == 2 ? 1 : 2), line.isMinor ? 1 : 0, 0, UInt8(line.beats), 4] + (0..<15).map { UInt8(min(250, line.level * 5 / 2 + abs($0 - 7) * 5)) }
            }
        }
        // The texts stand behind the list, whose own length depends on where they are: each place has the same number of digits.
        func list(_ first: Int) throws -> Data {
            var at = first
            works = zip(held, texts).map { one, text in
                defer { at += text.count }
                return ["id": one.id, "title": "Piece \(one.id)", "composer": one.composer, "style": one.style, "collection": one.collection, "kind": one.kind, "source": "", "licence": "", "offset": at, "length": text.count]
            }
            return try (JSONSerialization.data(withJSONObject: works, options: .sortedKeys) as NSData).compressed(using: .lzma) as Data
        }
        let begins = 16 + rows.count, place = begins + 20_000
        var names = try list(place)
        let size = names.count
        names += Data(count: 20_000 - names.count)
        let data = Data("SRB3".utf8) + long(rows.count / 28) + long(begins) + long(size) + rows + names + texts.joined()
        let lists = try Scores.file(Data(halves.joined(separator: "\n").utf8), "Own.list")
        return Library([try Scores.file(data, "Own.scores")], halves: lists)
    }

    /// All that may come of a draw.
    private static func each(_ draw: () -> String?) -> String { Set((0..<200).map { _ in draw() ?? "nothing" }).sorted().joined(separator: " or ") }

    @Test func extractsAreChosen() async throws {
        var run = WholeRun()
        Log.on = false
        let library = try Self.library(Self.held, halves: ["a:1-2"])
        library.measure(root)
        await Scores.until { library.isMeasured }
        func name(_ index: Int?) -> String { index.map(library.id) ?? "nothing" }
        for index in library.extracts.indices {
            let own = library.extracts[index], reach = library.reach(index)
            run.say("\(library.title(index)) · \(library.id(index)) · \(own.metre)\(own.isMinor ? " minor" : "")\(own.changes ? " changes" : "") · swing \(own.swing) · marks \(Library.difficulties.indices.filter { own.marks >> $0 & 1 == 1 }.map { Library.difficulties[$0] }) · levels \([-7, 0, 3, 7].map { library.level(index, sharps: $0) }) · right \(reach.right) left \(reach.left) in \(reach.sharps)")
            for hands in [[0], [1], [0, 1]] { for inPlace in [false, true] where library.isLine(index, hands, inPlace: inPlace) { run.say("  a line in \(hands)\(inPlace ? ", under five fingers" : "")") } }
            let fits = [25, 37, 49, 61, 76, 88].map { keys in [nil, 0, 1].map { hand in reach.fits(Room(keys: keys), sharps: 2, by: 3, hand: hand) ? "x" : "-" }.joined() }
            run.say("  fits on 25 to 88 keys, both hands, right, left: \(fits.joined(separator: " "))")
            for (sharps, hand) in [(0, nil), (2, 0), (-3, 1)] as [(Int, Int?)] where own.layout == .two {
                let text = (try? library.sheet(index, in: MusicKey(rawValue: sharps + 7), alone: hand)).map { sheet in sheet.bars.map { "\($0.notes)" }.joined(separator: " / ") } ?? "not read"
                run.say("  in \(sharps), hand \(hand ?? 2): \(text)")
            }
        }
        // What may be read.
        var readings: [(name: String, reading: Reading)] = [("everything", Reading())]
        func add(_ name: String, _ change: (inout Reading) -> Void) { var own = Reading(); change(&own); readings.append((name, own)) }
        add("songs") { $0.chosen = ["Folk/Trad./Songs"] }; add("a style") { $0.chosen = ["Folk/Trad./Songs", "Folk/Corvin/Songs"] }; add("nothing") { $0.chosen = [] }; add("a book") { $0.chosen = [Reading.book] }
        add("dances") { $0.kinds = ["Dance"] }; add("in three") { $0.metres = ["3/4"] }; add("with chords") { $0.marks = ["chords"] }; add("with leaps or ledger lines") { $0.marks = ["leaps", "ledger lines"] }; add("by amount") { $0.byAmount = true }; add("dances in four with chords") { ($0.kinds, $0.metres, $0.marks) = (["Dance"], ["4/4"], ["chords"]) }
        add("many places") { $0.chosen = ["Folk/Trad./Songs", "Baroque/Veldmann/Suites", "Four parts/Tal/Hymns", "Hymns/Trad./Hymns", "New/A/B", "New/C/D", "Other/E/F"] }
        let places = library.works.map(\.place) + ["New/A/B", "New/C/D", "New/G/H", "Other/E/F", "Other/I/J"]
        for (name, reading) in readings {
            run.say("\(name): “\(reading.name(["My choice": readings[1].reading], of: places))” · " + reading.extracts(of: library).sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.map(library.id))" }.joined(separator: " · "))
            for hasBook in [false, true] {
                var shelf = Shelf(reading, library, hasBook: hasBook, seen: ["a:1-2"])
                run.say("  \(hasBook ? "with" : "without") the book: empty \(shelf.isEmpty), only the book \(shelf.hasOnlyBook), styles \(shelf.styles.sorted())")
                guard !shelf.isEmpty else { continue }
                let turns = shelf.styles.count + (hasBook && reading.hasBook && reading.byAmount ? 14 : 0)
                for _ in 0..<2 { run.say("  \(turns) turns: \((0..<turns).map { _ in shelf.style() }.sorted())") }
            }
        }
        // Extracts come one after the other, each with the music and keys that a session may ask for.
        for (name, change) in [("as they are", { _ in }), ("in three", { $0.metre = "3/4" }), ("swung", { $0.swing = 1 }), ("with leaps", { $0.favour([Ability(id: "r.leap.5"), Ability(id: "r.ledger.1.up"), Ability(id: "r.right")]) }), ("on 49 keys", { $0.room = Room(keys: 49) }), ("harder for this reader", { $0.fit = Fit([.init(id: "a:1-2", marks: 0, sharps: 0, off: 1.5), .init(id: "b:1-2", marks: 4, sharps: 3, off: -1)], size: Library.difficulties.count) })] as [(String, (inout Shelf) -> Void)] {
            var shelf = Shelf(Reading(), library, hasBook: false, seen: ["a:1-2", "c:1-2"])
            change(&shelf)
            for style in library.styles.keys.sorted() {
                for search in Shelf.Search.allCases {
                    for (key, level) in [(MusicKey(rawValue: 7), 1.0...2), (MusicKey(rawValue: 9), 3...5), (MusicKey(rawValue: 22), 1...3), (MusicKey(rawValue: 7), 9...10)] {
                        let found = Self.each {
                            var own = shelf
                            return own.pop(style, key: key, level: level, slack: 0.5, search).map { String(format: "\(library.id($0)) %.2f", own.level($0, sharps: key.sharps, isKnown: true)) + (own.fits($0, key: key, hand: nil) ? "" : " too wide") }
                        }
                        run.say("\(name), \(style), \(search), key \(key.rawValue), \(level): \(found)")
                    }
                }
                // One after the other, until none is left.
                for search in [Shelf.Search.new, .far] {
                    var own = shelf, all: [Int] = []
                    while let next = own.pop(style, key: MusicKey(rawValue: 7), level: 1...10, slack: 0, search) { all.append(next) }
                    run.say("\(name), \(style), all \(search): none twice \(Set(all).count == all.count), none of the same piece after another \(zip(all, all.dropFirst()).allSatisfy { library.extracts[$0].work != library.extracts[$1].work }), any \(!all.isEmpty)")
                }
            }
            let hard = Library.bits(["leaps", "ledger lines"])
            run.say("\(name): those with leaps come oftener \((0..<400).count { _ in var own = shelf; return own.pop("Folk", key: MusicKey(rawValue: 7), level: 1...10, slack: 0, .any).map { library.extracts[$0].marks & hard != 0 } ?? false } > 200)")
        }
        // What a step of Transposition takes.
        for step in Transposing.steps { let shelf = Shelf(step, library, seen: []); run.say("\(step.name): \(library.extracts.indices.filter { step.takes($0, of: library) }.map(library.id)), styles \(shelf.styles.sorted())") }
        let broken = Library([try Scores.file(Data("SRB2 no file".utf8), "x.scores")], halves: nil); run.say("a file of another kind: \(broken.extracts.count)")
        for text in ["", "<note key=\"60\">", "<fifths>-3</fifths><note key=\"60\"><staff>2</staff><note key=\"200\"><staff>1</staff><fifths>4</fifths>", "<note key=\"5"] { let reach = Library.Reach(text.utf8); run.say("“\(text)”: \(reach.sharps) right \(reach.right) left \(reach.left)") }
        try run.compare("shelf extracts")
    }

    @Test func theReachOfAllExtractsIsKept() async throws {
        var run = WholeRun()
        Log.on = false
        let folder = root.appending(path: "caches")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for time in ["measured", "read", "damaged"] {
            if time == "damaged" { for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) { try Data("x".utf8).write(to: file) } }
            let library = try Self.library(Self.held)
            run.say("\(time): known before \(library.isMeasured) \(library.knows(0))"); _ = library.reach(0); run.say("  one alone \(library.knows(0)) \(library.knows(1))")
            // Asked for while it only looks whether they stand there: then it measures.
            library.measure(folder, again: false); library.measure(folder)
            await Scores.until { library.isMeasured }
            library.measure(folder)
            run.say("  after it: " + library.extracts.indices.map { let own = library.reach($0); return "\(own.right.low)–\(own.right.high) \(own.left.low)–\(own.left.high)" }.joined(separator: " | "))
            var shelf = Shelf(Reading(), library, hasBook: false, seen: []); shelf.room = Room(keys: 25)
            run.say("  on 25 keys: " + library.styles.keys.sorted().map { style in "\(style) \(Self.each { var own = shelf; return own.pop(style, key: MusicKey(rawValue: 7), level: 1...10, slack: 0, .new, hand: 0).map(library.id) })" }.joined(separator: " · "))
        }
        try run.compare("shelf the reach of extracts")
    }

    // MARK: Rhythms in pieces

    @Test func rhythmsInPieces() throws {
        var run = WholeRun()
        Log.on = false
        let library = try Self.library(Self.held)
        let rows: [String: [[Any]]] = [
            "eighths": [["a:1-2", 1.5, 1, 1, 0, 2], ["a:5-2", 2.0, 3, 0, 0, 2], ["b:1-2", 4.0, 2, 1, 0, 4, 240, [[0, "rit."], [960, "a tempo"], [1920]]], ["c:1-2", 3.0, 3, 1, 2, 3], ["nobody:1-2", 2.0, 1, 1, 0, 2], ["e:1-2", 2.5, 1, 1, 0, 2]],
            "3:2": [["d:1-2", 5.0, 3, 1, 0, 6], ["a:1-2", 1.0, 3, 1, 1, 3]], "sixteenths": [["a:1-2"], ["b:5-2", 6.0, 1, 0, 1, 4, 480, [[0, "accel."], [5000, "rit."], [9000, ""]]]]
        ]
        let file = try Scores.file((JSONSerialization.data(withJSONObject: rows) as NSData).compressed(using: .lzma) as Data, "Own.rhythms"), other = try Scores.file(Data("x".utf8), "Other.rhythms"), book = RhythmBook([file, other], library)
        for thing in rows.keys.sorted() + ["nothing"] {
            run.say("\(thing): " + book.all(thing).map { "\($0.id) level \($0.level) hands \($0.hands)\($0.isPlain ? " plain" : "") key \($0.key.rawValue) \($0.metre) \($0.density) notes\($0.isUneven ? " uneven" : "") \($0.changes.map { "\($0.tick) \($0.name)" })" }.joined(separator: " | "))
            for level in [0.5, 2, 3.5, 9] {
                for hand in [nil, 0, 1] as [Int?] {
                    for (name, keys, metres, last) in [("any", [], [], nil), ("in G", [MusicKey(rawValue: 8)], [], nil), ("in three", [], [Metre([3], 4)], nil), ("another one", [], [], "a:1-2")] as [(String, Set<MusicKey>, Set<Metre>, String?)] {
                        run.say("  level \(level), hand \(hand ?? 2), \(name): \(Self.each { book.row(thing, level, in: keys, hand: hand, metres: metres, not: last)?.id })")
                    }
                }
            }
            run.say("  that fits nothing: \(Self.each { book.row(thing, 3, fits: { _ in false })?.id }), only d: \(Self.each { book.row(thing, 3, fits: { $0.id.hasPrefix("d") })?.id })")
        }
        for changes in [[], [(0, "rit."), (1920, "")], [(0, "rit."), (3840, "")], [(0, "accel."), (960, "rit."), (1920, "")], [(0, "accel."), (4800, "")], [(0, "accel."), (960, "a tempo"), (1920, "rit."), (2400, "")], [(0, "rit."), (960, "accel."), (1920, "")]] as [[(Int, String)]] {
            let own = Rhythm.bends(changes.map { (tick: $0.0, name: $0.1) }); run.say("\(changes.map { "\($0.0) \($0.1)" }): \(own.bends.map { "\($0.start)–\($0.end) from \($0.from) to \($0.to)" }) \(own.words.map { "\($0.tick) \($0.name) \($0.part ?? 0)" })")
        }
        for isRatio in [true, false] { run.say("simple notes: \(Rhythm.simple(isRatio))") }
        try run.compare("shelf rhythms in pieces")
    }

    // MARK: Passages that Theory asks about

    @Test func passagesOfPieces() throws {
        var run = WholeRun()
        /// Without the time that the Mac took.
        func write(_ text: String) { Log.lines = Log.lines.map { $0.replacing(#/ in \d+ ms/#, with: " in a moment") }; run.say(text) }
        Log.on = true
        let library = try Self.library(Self.held)
        // The extract, its level, whether its key is minor, from where to where; then what its kind has.
        func chord(_ id: String, _ level: Double, _ name: String, _ isMinor: Bool, _ tonic: (Int, Int)) -> [Any] { [id, level, isMinor, 0, 960, 4, 7, "7", 0, name, 0, 0, tonic.0, tonic.1, isMinor ? 1 : 0, 0, 2] }
        func lead(_ id: String, _ level: Double, _ name: String, _ isMinor: Bool) -> [Any] { [id, level, isMinor, 480, 960, 0, 0, "", name, 0, 1920, 0, 0, isMinor ? 1 : 0] }
        func move(_ id: String, _ level: Double, _ to: (Int, Int), _ isMinor: Bool, from: (Int, Int), _ wasMinor: Bool) -> [Any] { [id, level, wasMinor, 0, 1920, to.0, to.1, isMinor ? 1 : 0, 0, from.0, from.1, wasMinor ? 1 : 0] }
        let rows: [String: [[Any]]] = [
            "chord": [chord("a:1-2", 1.5, "V7", false, (0, 0)), chord("a:5-2", 2.5, "V7", false, (0, 0)), chord("b:1-2", 3.5, "V7", false, (4, 7)), chord("b:5-2", 4.5, "V7", false, (0, 0)), chord("c:1-2", 5, "V7", false, (0, 0)), chord("c:5-2", 6, "V7", false, (0, 0)), chord("d:1-2", 7, "V7", false, (0, 0)),
                      chord("e:1-2", 8, "V7", false, (0, 0)), chord("nobody:1-1", 1, "V7", false, (0, 0)), chord("a:9-1", 2, "V7", true, (5, 9)), ["a:1-2", 1], ["a:1-2", "x", true, 0, 1, 2, 3]],
            "lead": [lead("a:1-2", 2, "V7", false), lead("a:5-2", 3, "V7/V", false), lead("a:9-1", 2, "vii°7", true)],
            "key": [["a:1-2", 1, false, 0, 1920, 0, 0, 0, 0], ["a:9-1", 2, true, 0, 960, 5, 9, 1, 0], ["b:1-2", 2, false, 0, 960, 4, 7, 0, 1], ["b:5-2", 3, true, 0, 960, 4, 7, 1, 1]],
            "cadence": ["PAC", "IAC", "HC", "DC", "PC", "none"].enumerated().map { ["a:5-2", 1 + $0.offset, false, 960, 1920, 0, 0, 0, $0.element] }, "note": [["a:1-2", 1, false, 480, 960, "passing"], ["b:1-2", 2, false, 480, 960, "suspension"], ["b:5-2", 2.5, false, 0, 480, "passing"]],
            "move": [move("a:1-2", 1, (4, 7), false, from: (0, 0), false), move("a:5-2", 2, (5, 9), true, from: (0, 0), false), move("b:1-2", 3, (2, 3), false, from: (0, 0), true), move("b:5-2", 3, (3, 6), false, from: (0, 0), false), move("c:1-2", 4, (1, 1), false, from: (0, 0), false), move("c:5-2", 4, (6, 11), true, from: (6, 11), true)],
            "other": [["a:1-2", 1, false, 0, 1, 2]]
        ]
        let file = try Scores.file((JSONSerialization.data(withJSONObject: rows) as NSData).compressed(using: .lzma) as Data, "Own.passages"), other = try Scores.file(Data("x".utf8), "Other.passages"), book = ExampleBook([file, other], library)
        for item in ["made:major:V7", "made:minor:V7", "made:major:I", "leads:major:V7", "leads:major:V7/V", "leads:minor:vii°7", "home:major", "home:minor", "home:major:away", "home:minor:away", "ending:perfect", "ending:imperfect", "ending:half", "ending:deceptive", "ending:plagal", "foreign:passing", "foreign:suspension", "moved:major:V", "moved:major:vi", "moved:minor:♭III", "moved:major:♯IV", "moved:major:♭II", "moved:minor:i", "none:1", ""] {
            write("\(item): \(book.count(item))")
            guard let kind = Quiz.kind(item) else { continue }
            func say(_ row: (row: ExampleBook.Row, extract: Int?, sharps: Int)) -> String { "\(row.row.id) level \(row.row.level)\(row.row.isMinor ? " minor" : "") \(row.row.from)–\(row.row.to), \(row.extract.map(library.id) ?? "no extract") with \(row.sharps)" }
            for level in [1.0, 3.5, 9] { write("  at most \(level): " + Self.each { book.row(kind, Quiz.rest(item), most: level) { $0.isMinor ? -3 : 1 }.map(say) }) }
            write("  with few signs: " + Self.each { book.row(kind, Quiz.rest(item), most: 9) { Int($0.level) + 3 }.map(say) } + "; at the beginning: " + Self.each { book.row(kind, Quiz.rest(item), most: 9, sharps: { _ in 0 }) { $0.from == 0 }.map(say) })
        }
        try run.compare("shelf passages of pieces")
    }

    // MARK: The scores of a piece

    @Test func theScoresOfAPiece() async throws {
        var run = WholeRun()
        Log.on = false
        for piece in Pieces.shared.all { Pieces.shared.delete(piece.id) }
        defer { (Pieces.shared.shelves, Pieces.shared.scores) = ([], nil); for piece in Pieces.shared.all { Pieces.shared.delete(piece.id) } }
        let list = made(composers: [["name": "Corvin", "given": "Anna"]], works: [["id": "corvin-1", "c": 0, "t": "Evening", "scores": [["typed"], ["imslp", "Evening (Corvin, Anna)"], ["musescore", "https://example.org/1"]]], ["id": "corvin-2", "c": 0, "t": "Morning", "scores": [["own", "mine"]]], ["id": "corvin-3", "c": 0, "t": "Noon", "scores": [["musescore", "https://example.org/3"]]], ["id": "corvin-4", "c": 0, "t": "Night"]])
        Repertoire.shared = Repertoire(root, list)
        for hasFiles in [false, true] {
            if hasFiles { Pieces.shared.scores = try Scores.shelf("Repertoire", "Repertoire", [.init(id: "corvin-1", title: "Evening", composer: "Anna Corvin", source: "a free score"), .init(id: "corvin-4", title: "Night", text: Data("no music".utf8))]); Pieces.shared.shelves = [try Scores.shelf("Own", "My scores", [.init(id: "mine", title: "My morning", composer: "Corvin")])] }
            for number in 1...4 {
                let work = list["corvin-\(number)"]!, desk = ScoreDesk(), piece = ScorePiece(id: work.id, title: work.title, composer: "Anna Corvin", page: work.page, museScore: work.museScore)
                var used: [String] = []
                func say(_ what: String, hasParts: Bool = false) {
                    let own = ScoreList(desk: desk, piece: piece, listed: work, hasParts: hasParts, own: used.last) { used.append($0) }
                    for one in own.all { run.hides[one.added.formatted(date: .abbreviated, time: .shortened)] = "its day" }
                    run.say("\(work.title), \(what): ready \(own.readyID ?? "none") “\(own.readyDetail)” used \(own.used == nil ? "none" : Pieces.shared[own.used!]?.title ?? "gone") \(own.usesReady ? "(the ready one)" : "") · \(own.all.map { one in own.detail(one) }) · its pages \(own.original?.name ?? "none") · \(own.advice.prefix(90)) · \(own.archived)\(desk.pages.map { " · open: \($0.name) \($0.count ?? 0)" } ?? "")\(desk.problem.map { " · \($0)" } ?? "")\(desk.showsCamera ? " · camera" : "")\(desk.printed == nil ? "" : " · prints")")
                    (desk.pages, desk.problem, desk.printed) = (nil, nil, nil)
                }
                let scores = ScoreList(desk: desk, piece: piece, listed: work, own: nil) { used.append($0) }
                say("at first"); say("with parts", hasParts: true); scores.printOut(); say("printed"); scores.chooseReady(); say("the ready one is chosen"); scores.printOut(); say("printed again")
                desk.showsCamera = true; desk.take([Scores.picture(), Scores.picture(80, 60)], from: "Camera", for: piece); say("two pictures"); desk.take([], from: "Camera", for: piece); say("no picture")
                await desk.take(photos: [{ nil }, { Scores.picture().jpegData(compressionQuality: 1) }], for: piece); say("a photo")
                for (name, data) in [("a.pdf", Scores.pages(2)), ("b.jpg", Scores.picture().jpegData(compressionQuality: 1)!), ("c.musicxml", Scores.notes()), ("d.txt", Data("x".utf8)), ("e.pdf", Data())] { var done: [Work] = []; desk.take(.success(try Scores.file(data, name)), for: piece) { done.append($0) }; say("file \(name), notes \(done.count)"); if let first = done.first { scores.choose(first.id); say("its notes are used") } }
                desk.take(.failure(CocoaError(.fileNoSuchFile)), for: piece) { _ in }; run.say("no file: \(desk.problem != nil)"); desk.problem = nil
                // The page of its notes knows whose they are.
                for notes in Pieces.shared.all.prefix(3) {
                    for onList in [false, true] {
                        if onList { Repertoire.shared.add(work) }
                        let owner = ScoreOwner(piece: notes), asked = owner.asked
                        owner.use(notes.id)
                        run.say("  “\(notes.title)”\(onList ? ", on the list" : ""): belongs to \(owner.belongs ?? "nothing"), asked as “\(asked.title)” · \(asked.composer) · \(asked.page ?? "no page") · \(asked.museScore ?? "no version"); its own notes \(owner.own == notes.id); opens \(owner.open(notes.id, on: desk)?.title ?? "nothing"), the ready one \(owner.open(nil, on: desk)?.title ?? desk.problem ?? "nothing")")
                        desk.problem = nil
                    }
                    Repertoire.shared.remove(work.id)
                }
                for one in Originals.shared.all { Originals.shared.delete(one) }
                for piece in Pieces.shared.all { Pieces.shared.delete(piece.id) }
            }
        }
        try run.compare("shelf the scores of a piece")
    }
}
