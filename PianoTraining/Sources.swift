/// Where each thing that the app teaches was looked up (SourcesTests.swift), to read on from the history (HistoryDesk.swift). A line: its place, the mark of what the app says, its sources by name, several with a semicolon between them.
enum Sources {
    static let lines: [(place: String, mark: String, sources: [String])] = table.split(separator: "\n").map { line in
        let parts = line.components(separatedBy: " | ")
        return (parts[0], parts.count > 1 ? parts[1] : "", parts.count > 2 ? parts[2].components(separatedBy: "; ") : [])
    }

    /// The sources of a place by name; nothing where none was needed.
    static func of(_ place: String) -> [String] { byPlace[place] ?? [] }
    private static let byPlace = Dictionary(lines.map { ($0.place, $0.sources.filter { named[$0] != nil }) }) { first, _ in first }
    /// A name as a reader knows it.
    static func title(_ name: String) -> String {
        for (short, long) in [("OMT ", "Open Music Theory: "), ("Wikipedia ", "Wikipedia: "), ("Puget Sound ", "University of Puget Sound: ")] where name.hasPrefix(short) { return long + name.dropFirst(short.count) }
        return named[name].flatMap { $0.hasPrefix("book: ") ? String($0.dropFirst(6)) : nil } ?? name
    }

    /// An address, or a book that has none.
    static let named = [
        "ABRSM piano syllabus 2025": "https://www.abrsm.org/sites/default/files/2024-06/Piano%202025%20&%202026%20Prac%20syllabus%2020240524_access.pdf",
        "BAPAM health guide": "https://www.bapam.org.uk/wp-content/uploads/2021/03/BAPAM-Factsheet_Performance-Health-Guide-for-Instrumentalists.pdf",
        "Baylor, five fingers": "https://openbooks.library.baylor.edu/pianobasics/chapter/major-five-finger-patterns/",
        "Baylor, piano basics": "https://openbooks.library.baylor.edu/pianobasics/chapter/triad-inversions/",
        "Bulletproof Musician, fast practice": "https://bulletproofmusician.com/jason-sulliman-on-why-fast-practice-can-be-more-efficient-and-effective-than-slow-practice/",
        "C. P. E. Bach": "https://iment.com/maida/familytree/henry/music/bachnotation.htm",
        "Chappell": "https://jeffreychappell.com/pianist/q_a06.php",
        "Dan Piano Studio, pedal": "https://www.danpianostudio.com/post/piano-pedalling-techniques",
        "Dolmetsch articulation": "https://www.dolmetsch.com/musictheory21.htm",
        "Dolmetsch ornaments": "https://www.dolmetsch.com/musictheory23.htm",
        "Dolmetsch repeats": "https://www.dolmetsch.com/musictheory24.htm",
        "Flossmann, errors of pianists": "https://www.cp.jku.at/research/papers/flossmann_etal_jnmr_2010.pdf",
        "Foundations of Aural Skills": "https://uen.pressbooks.pub/auralskills/chapter/playing-back-pitches/",
        "Frontiers, breath of singers and pianists": "https://www.frontiersin.org/journals/psychology/articles/10.3389/fpsyg.2026.1888535/full",
        "Frontiers, how close ensembles are": "https://www.frontiersin.org/articles/10.3389/fnhum.2013.00253",
        "Gerou and Lusk": "https://musescore.org/sites/musescore.org/files/2022-02/EssentialDictionaryOfMusicNotation_0.pdf",
        "Golandsky Institute": "https://www.golandskyinstitute.org/resources/",
        "Hanon, Digital Greenhouse": "https://digitalgreenhouse.com.au/music/hanon-exercises",
        "Hanon, Mutopia": "https://www.mutopiaproject.org/ftp/HanonCL/virtuoso-pianist-pt1/",
        "Heacox": "https://archive.org/details/keyboardtraining00heacuoft",
        "Keyboard Skills": "https://api.pageplace.de/preview/DT0400.9781000537499_A42429730/preview-9781000537499_A42429730.pdf",
        "Manhattan Music, drum beats": "https://www.manhattanmusic.com.au/blog/easy-drum-beats-beginners/",
        "Melissa Harris, hands together": "https://www.melissaharrispianostudio.com/post/how-to-get-the-hands-to-work-together",
        "Milne, circle of fifths": "https://milnepublishing.geneseo.edu/fundamentals-function-form/chapter/10-the-circle-of-fifths-2/",
        "Moyse, grouping": "https://s9.imslp.org/files/imglnks/usimg/2/28/IMSLP285031-PMLP462683-ME_Bk3_Sax_Complete.pdf",
        "Mulholland and Hojnacki": "book: Joe Mulholland, Tom Hojnacki, Harmony 2, Berklee, 3rd edition",
        "MusicRadar, samba": "https://www.musicradar.com/how-to/how-to-play-samba-piano",
        "MusicXML": "https://www.w3.org/2021/06/musicxml40/musicxml-reference/elements/",
        "Nakamura, fingerings compared": "https://arxiv.org/pdf/1904.10237",
        "Nashville numbers, Premier Guitar": "https://www.premierguitar.com/lessons/chords/nashville-number-system",
        "Natalya Plays Piano, with a singer": "https://natalyaplayspiano.com/2025/03/15/how-to-play-with-a-singer-or-ensemble-tips-for-collaborative-pianists/",
        "Nathaniel School, country": "https://www.nathanielschool.com/lessons/3-old-school-country-piano-rhythms-for-beginners/",
        "OMT V7": "https://viva.pressbooks.pub/openmusictheory/chapter/strengthening-endings-with-v7/",
        "OMT altered dominants": "https://viva.pressbooks.pub/openmusictheory/chapter/altered-and-extended-dominant-chords/",
        "OMT asymmetry": "https://viva.pressbooks.pub/openmusictheory/chapter/twentieth-century-rhythmic-techniques/",
        "OMT augmented sixths": "https://viva.pressbooks.pub/openmusictheory/chapter/augmented-sixth-chords/",
        "OMT blues harmony": "https://viva.pressbooks.pub/openmusictheory/chapter/blues-harmony/",
        "OMT blues scale": "https://viva.pressbooks.pub/openmusictheory/chapter/blues-melodies-and-the-blues-scale/",
        "OMT blues schemas": "https://viva.pressbooks.pub/openmusictheory/chapter/blues-based-schemas/",
        "OMT cadences": "https://viva.pressbooks.pub/openmusictheory/chapter/intro-to-harmony/",
        "OMT cadential 6/4": "https://viva.pressbooks.pub/openmusictheory/chapter/cadential-64/",
        "OMT chord scales": "https://viva.pressbooks.pub/openmusictheory/chapter/chord-scale-theory/",
        "OMT chord symbols": "https://viva.pressbooks.pub/openmusictheory/chapter/chord-symbols/",
        "OMT chromatic scale": "https://viva.pressbooks.pub/openmusictheory/chapter/intro-to-diatonic-modes-and-the-chromatic-scale/",
        "OMT classical schemas": "https://viva.pressbooks.pub/openmusictheory/chapter/classical-schemas/",
        "OMT clefs": "https://viva.pressbooks.pub/openmusictheory/chapter/notation-of-notes-clefs-and-ledger-lines/",
        "OMT collections": "https://viva.pressbooks.pub/openmusictheory/chapter/collections/",
        "OMT compound metre": "https://viva.pressbooks.pub/openmusictheory/chapter/compound-meter/",
        "OMT dissonance": "https://viva.pressbooks.pub/openmusictheory/chapter/metrical-dissonance/",
        "OMT embellishing tones": "https://viva.pressbooks.pub/openmusictheory/chapter/embellishing-tones/",
        "OMT figured bass": "https://viva.pressbooks.pub/openmusictheory/chapter/figured-bass/",
        "OMT four chords": "https://viva.pressbooks.pub/openmusictheory/chapter/4-chord-schemas/",
        "OMT half steps": "https://viva.pressbooks.pub/openmusictheory/chapter/half-and-whole-steps/",
        "OMT ii V I": "https://viva.pressbooks.pub/openmusictheory/chapter/ii-v-i/",
        "OMT intervals": "https://viva.pressbooks.pub/openmusictheory/chapter/intervals/",
        "OMT inversion": "https://viva.pressbooks.pub/openmusictheory/chapter/inversion/",
        "OMT jazz voicings": "https://viva.pressbooks.pub/openmusictheory/chapter/jazz-voicings/",
        "Siskind, Solo Jazz Piano, B": "https://jeremysiskind.com/wp-content/uploads/2022/12/Chapter-B-1.pdf",
        "Smith, Jazz Theory": "https://www.saxonline.it/wordpress/wp-content/uploads/2011/10/JazzTheory.pdf",
        "bass range, Jazzify": "https://en.jazzify.jp/blog/jazz-piano-left-hand-bass/",
        "bass leaps, Texas": "https://oertx.highered.texas.gov/courseware/lesson/2232/student-old/?task=10",
        "part writing, Smey": "https://davesmey.com/theory/partwritingrules.pdf",
        "OMT leading-tone chord": "https://viva.pressbooks.pub/openmusictheory/chapter/leading-tone-chord/",
        "OMT minor scales": "https://viva.pressbooks.pub/openmusictheory/chapter/minor-scales/",
        "OMT modal mixture": "https://viva.pressbooks.pub/openmusictheory/chapter/modal-mixture/",
        "OMT modal schemas": "https://viva.pressbooks.pub/openmusictheory/chapter/modal-schemas/",
        "OMT modes": "https://viva.pressbooks.pub/openmusictheory/chapter/diatonic-modes/",
        "OMT modulation": "https://viva.pressbooks.pub/openmusictheory/chapter/extended-tonicization-and-modulation-to-closely-related-keys/",
        "OMT notating rhythm": "https://viva.pressbooks.pub/openmusictheory/chapter/notating-rhythm/",
        "OMT notation": "https://viva.pressbooks.pub/openmusictheory/chapter/other-aspects-of-notation/",
        "OMT other rhythm": "https://viva.pressbooks.pub/openmusictheory/chapter/other-rhythmic-essentials/",
        "OMT roman numerals": "https://viva.pressbooks.pub/openmusictheory/chapter/roman-numerals/",
        "OMT scales": "https://viva.pressbooks.pub/openmusictheory/chapter/scales-and-scale-degrees/",
        "OMT seventh chords": "https://viva.pressbooks.pub/openmusictheory/chapter/seventh-chords/",
        "OMT simple metre": "https://viva.pressbooks.pub/openmusictheory/chapter/simple-meter-and-time-signatures/",
        "OMT substitutions": "https://viva.pressbooks.pub/openmusictheory/chapter/substitutions/",
        "OMT swing": "https://viva.pressbooks.pub/openmusictheory/chapter/swing-rhythms/",
        "OMT tonicization": "https://viva.pressbooks.pub/openmusictheory/chapter/tonicization/",
        "OMT triads": "https://viva.pressbooks.pub/openmusictheory/chapter/triads/",
        "Pract, accompanying a singer": "https://pract.is/blog/how-to-accompany-a-singer-when-you-are-a-pianist",
        "Pract, performance": "https://pract.is/blog/practice-for-performance-not-just-practice-room",
        "Puget Sound AABA form": "https://musictheory.pugetsound.edu/mt21c/AABAForm.html",
        "Puget Sound ABAC form": "https://musictheory.pugetsound.edu/mt21c/ABACForm.html",
        "Puget Sound V7 to I": "https://musictheory.pugetsound.edu/mt21c/V7toIVoiceLeading.html",
        "Puget Sound chord and scale": "https://musictheory.pugetsound.edu/mt21c/HowToDetermineChord-ScaleRelationships.html",
        "Puget Sound jazz chords": "https://musictheory.pugetsound.edu/mt21c/JazzChordBasics.html",
        "Puget Sound jazz scales": "https://musictheory.pugetsound.edu/mt21c/JazzScales.html",
        "Puget Sound jazz voicings": "https://musictheory.pugetsound.edu/mt21c/JazzChordVoicings.html",
        "Puget Sound lead sheets": "https://musictheory.pugetsound.edu/mt21c/LeadSheetSymbols.html",
        "Puget Sound major signatures": "https://musictheory.pugetsound.edu/mt21c/MajorKeySignatures.html",
        "Puget Sound minor chords": "https://musictheory.pugetsound.edu/mt21c/DiatonicChordsInMinor.html",
        "Puget Sound minor signatures": "https://musictheory.pugetsound.edu/mt21c/MinorKeySignatures.html",
        "Puget Sound passing notes": "https://musictheory.pugetsound.edu/mt21c/PassingTones.html",
        "Puget Sound suspension": "https://musictheory.pugetsound.edu/mt21c/Suspension.html",
        "Puget Sound verse and chorus": "https://musictheory.pugetsound.edu/mt21c/VerseChorusForm.html",
        "Puget Sound vii°7": "https://musictheory.pugetsound.edu/mt21c/SpecialResolutionOfVII7.html",
        "Puget Sound voice leading": "https://musictheory.pugetsound.edu/mt21c/VoiceLeadingFourPartsRootPosition.html",
        "Puget Sound wide intervals": "https://musictheory.pugetsound.edu/mt21c/AugmentedAndDiminishedIntervals.html",
        "RCM syllabus 2022": "https://teacherportal.rcmusic.com/getattachment/57f3734d-97e5-4777-b67e-4b1111ee31a3/piano-syllabus-2022-edition.pdf",
        "Rapp on Jazz, trading fours": "https://www.southcarolinapublicradio.org/show/rapp-on-jazz/2025-06-25/rapp-on-jazz-trading-fours",
        "Ring 653": "https://ianring.com/musictheory/scales/653",
        "Ring 681": "https://ianring.com/musictheory/scales/681",
        "SMuFL names": "https://raw.githubusercontent.com/w3c/smufl/gh-pages/metadata/glyphnames.json",
        "Salsa Timing": "https://salsatiming.github.io/salsa-rhythm/",
        "Stannard, fingering": "https://www.pianotechniques.org/2013/07/fingering-repost.html",
        "Stannard, fourth finger": "https://www.pianotechniques.org/2026/12/weak-fourth-finger-and-what-about.html",
        "Stannard, grouping": "https://www.pianotechniques.org/2011/07/on-grouping-notes.html",
        "Stannard, kinds of grouping": "https://www.pianotechniques.org/2022/04/birds-of-feather-technical-grouping-of.html",
        "Stannard, leaps": "https://www.pianotechniques.org/search?q=leaps&max-results=20",
        "Stannard, speed": "https://www.pianotechniques.org/2015/07/speed-at-piano.html",
        "Taubman, basic principles": "https://static1.squarespace.com/static/5bce3b37755be226157218fc/t/625cfb936748d17246ec1564/1650260883971/Taubman+Technique:+Basic+Principles+(Handout.English).2022_ASOTA.pdf",
        "Tissimo, duet": "https://tissimo.co/music-dictionary/duet",
        "Tissimo, syncopation": "https://tissimo.co/articles/syncopation-explained-playing-off-the-beat",
        "Tshepho, gospel bass": "https://tshephopiano.co.za/resources/the-left-hand-preacher-gospel-piano-basslines-walk-ups/",
        "University of Washington, piano class": "https://music.washington.edu/sites/music/files/documents/235_piano.pdf",
        "Wikipedia Alberti bass": "https://en.wikipedia.org/wiki/Alberti_bass",
        "Wikipedia Andalusian cadence": "https://en.wikipedia.org/wiki/Andalusian_cadence",
        "Wikipedia Coltrane changes": "https://en.wikipedia.org/wiki/Coltrane_changes",
        "Wikipedia Hirajoshi": "https://en.wikipedia.org/wiki/Hirajoshi_scale",
        "Wikipedia Nashville numbers": "https://en.wikipedia.org/wiki/Nashville_Number_System",
        "Wikipedia Pachelbel": "https://en.wikipedia.org/wiki/Pachelbel%27s_Canon",
        "Wikipedia accent": "https://en.wikipedia.org/wiki/Accent_(music)",
        "Wikipedia accidental": "https://en.wikipedia.org/wiki/Accidental_(music)",
        "Wikipedia altered chord": "https://en.wikipedia.org/wiki/Altered_chord",
        "Wikipedia altered scale": "https://en.wikipedia.org/wiki/Altered_scale",
        "Wikipedia arpeggio": "https://en.wikipedia.org/wiki/Arpeggio",
        "Wikipedia backdoor": "https://en.wikipedia.org/wiki/Backdoor_progression",
        "Wikipedia bar": "https://en.wikipedia.org/wiki/Bar_(music)",
        "Wikipedia beam": "https://en.wikipedia.org/wiki/Beam_(music)",
        "Wikipedia bebop scale": "https://en.wikipedia.org/wiki/Bebop_scale",
        "Wikipedia blue note": "https://en.wikipedia.org/wiki/Blue_note",
        "Wikipedia blues scale": "https://en.wikipedia.org/wiki/Blues_scale",
        "Wikipedia bossa nova": "https://en.wikipedia.org/wiki/Bossa_nova",
        "Wikipedia breath mark": "https://en.wikipedia.org/wiki/Breath_mark",
        "Wikipedia bridge": "https://en.wikipedia.org/wiki/Bridge_(music)",
        "Wikipedia cadence": "https://en.wikipedia.org/wiki/Cadence",
        "Wikipedia caesura": "https://en.wikipedia.org/wiki/Caesura",
        "Wikipedia chord notation": "https://en.wikipedia.org/wiki/Chord_notation",
        "Wikipedia cinquillo": "https://en.wikipedia.org/wiki/Cinquillo",
        "Wikipedia circle progression": "https://en.wikipedia.org/wiki/Vi%E2%80%93ii%E2%80%93V%E2%80%93I",
        "Wikipedia clave": "https://en.wikipedia.org/wiki/Clave_(rhythm)",
        "Wikipedia clef": "https://en.wikipedia.org/wiki/Clef",
        "Wikipedia coda": "https://en.wikipedia.org/wiki/Coda_(music)",
        "Wikipedia common progression": "https://en.wikipedia.org/wiki/Circle_of_fifths",
        "Wikipedia cue note": "https://en.wikipedia.org/wiki/Cue_note",
        "Wikipedia da capo": "https://en.wikipedia.org/wiki/Da_capo",
        "Wikipedia dal segno": "https://en.wikipedia.org/wiki/Dal_segno",
        "Wikipedia diminished seventh": "https://en.wikipedia.org/wiki/Diminished_seventh_chord",
        "Wikipedia drum beat": "https://en.wikipedia.org/wiki/Drum_beat",
        "Wikipedia dynamics": "https://en.wikipedia.org/wiki/Dynamics_(music)",
        "Wikipedia fermata": "https://en.wikipedia.org/wiki/Fermata",
        "Wikipedia fifties": "https://en.wikipedia.org/wiki/%2750s_progression",
        "Wikipedia fingering": "https://en.wikipedia.org/wiki/Fingering_(music)",
        "Wikipedia fugue": "https://en.wikipedia.org/wiki/Fugue",
        "Wikipedia funk": "https://en.wikipedia.org/wiki/Funk",
        "Wikipedia glissando": "https://en.wikipedia.org/wiki/Glissando",
        "Wikipedia grace note": "https://en.wikipedia.org/wiki/Grace_note",
        "Wikipedia guajeo": "https://en.wikipedia.org/wiki/Guajeo",
        "Wikipedia harmonization": "https://en.wikipedia.org/wiki/Harmonization",
        "Wikipedia hemiola": "https://en.wikipedia.org/wiki/Hemiola",
        "Wikipedia hexatonic scale": "https://en.wikipedia.org/wiki/Hexatonic_scale",
        "Wikipedia improvisation": "https://en.wikipedia.org/wiki/Jazz_improvisation",
        "Wikipedia key signature": "https://en.wikipedia.org/wiki/Key_signature",
        "Wikipedia lead sheet": "https://en.wikipedia.org/wiki/Lead_sheet",
        "Wikipedia ledger line": "https://en.wikipedia.org/wiki/Ledger_line",
        "Wikipedia legato": "https://en.wikipedia.org/wiki/Legato",
        "Wikipedia line cliché": "https://en.wikipedia.org/wiki/Line_clich%C3%A9",
        "Wikipedia locked hands": "https://en.wikipedia.org/wiki/Locked_hands_style",
        "Wikipedia marcato": "https://en.wikipedia.org/wiki/Marcato",
        "Wikipedia metronome": "https://en.wikipedia.org/wiki/Metronome",
        "Wikipedia modulation": "https://en.wikipedia.org/wiki/Modulation_(music)",
        "Wikipedia mordent": "https://en.wikipedia.org/wiki/Mordent",
        "Wikipedia motif": "https://en.wikipedia.org/wiki/Motif_(music)",
        "Wikipedia musical terms": "https://en.wikipedia.org/wiki/Glossary_of_music_terminology",
        "Wikipedia note value": "https://en.wikipedia.org/wiki/Note_value",
        "Wikipedia octatonic scale": "https://en.wikipedia.org/wiki/Octatonic_scale",
        "Wikipedia octave": "https://en.wikipedia.org/wiki/Octave",
        "Wikipedia one drop": "https://en.wikipedia.org/wiki/One_drop_rhythm",
        "Wikipedia ornaments": "https://en.wikipedia.org/wiki/Ornament_(music)",
        "Wikipedia pedals": "https://en.wikipedia.org/wiki/Piano_pedals",
        "Wikipedia pentatonic scale": "https://en.wikipedia.org/wiki/Pentatonic_scale",
        "Wikipedia polyrhythm": "https://en.wikipedia.org/wiki/Polyrhythm",
        "Wikipedia portato": "https://en.wikipedia.org/wiki/Portato",
        "Wikipedia power chord": "https://en.wikipedia.org/wiki/Power_chord",
        "Wikipedia progressions": "https://en.wikipedia.org/wiki/List_of_chord_progressions",
        "Wikipedia quartal harmony": "https://en.wikipedia.org/wiki/Quartal_and_quintal_harmony",
        "Wikipedia reggae": "https://en.wikipedia.org/wiki/Reggae",
        "Wikipedia rehearsal letter": "https://en.wikipedia.org/wiki/Rehearsal_letter",
        "Wikipedia repeat sign": "https://en.wikipedia.org/wiki/Repeat_sign",
        "Wikipedia rhythm changes": "https://en.wikipedia.org/wiki/Rhythm_changes",
        "Wikipedia semitone": "https://en.wikipedia.org/wiki/Semitone",
        "Wikipedia sequence": "https://en.wikipedia.org/wiki/Sequence_(music)",
        "Wikipedia shout": "https://en.wikipedia.org/wiki/Shout_(Black_gospel_music)",
        "Wikipedia siciliana": "https://en.wikipedia.org/wiki/Siciliana",
        "Wikipedia sight-reading": "https://en.wikipedia.org/wiki/Sight-reading",
        "Wikipedia slur": "https://en.wikipedia.org/wiki/Slur_(music)",
        "Wikipedia sonata form": "https://en.wikipedia.org/wiki/Sonata_form",
        "Wikipedia staccato": "https://en.wikipedia.org/wiki/Staccato",
        "Wikipedia stop-time": "https://en.wikipedia.org/wiki/Stop-time",
        "Wikipedia stride": "https://en.wikipedia.org/wiki/Stride_(music)",
        "Wikipedia suspended chord": "https://en.wikipedia.org/wiki/Suspended_chord",
        "Wikipedia sustain pedal": "https://en.wikipedia.org/wiki/Sustain_pedal",
        "Wikipedia tempo": "https://en.wikipedia.org/wiki/Tempo",
        "Wikipedia tenuto": "https://en.wikipedia.org/wiki/Tenuto",
        "Wikipedia tie": "https://en.wikipedia.org/wiki/Tie_(music)",
        "Wikipedia time signature": "https://en.wikipedia.org/wiki/Time_signature",
        "Wikipedia tone cluster": "https://en.wikipedia.org/wiki/Tone_cluster",
        "Wikipedia transposition": "https://en.wikipedia.org/wiki/Transposition_(music)",
        "Wikipedia tremolo": "https://en.wikipedia.org/wiki/Tremolo",
        "Wikipedia tresillo": "https://en.wikipedia.org/wiki/Tresillo_(rhythm)",
        "Wikipedia trill": "https://en.wikipedia.org/wiki/Trill_(music)",
        "Wikipedia tritone substitution": "https://en.wikipedia.org/wiki/Tritone_substitution",
        "Wikipedia tuplet": "https://en.wikipedia.org/wiki/Tuplet",
        "Wikipedia turnaround": "https://en.wikipedia.org/wiki/Turnaround_(music)",
        "Wikipedia twelve bars": "https://en.wikipedia.org/wiki/Twelve-bar_blues",
        "Wikipedia upper structure": "https://en.wikipedia.org/wiki/Upper_structure",
        "Wikipedia vamp": "https://en.wikipedia.org/wiki/Ostinato",
        "Wikipedia voicing": "https://en.wikipedia.org/wiki/Voicing_(music)",
        "Wikipedia walking bass": "https://en.wikipedia.org/wiki/Bassline",
        "Wikipedia waltz": "https://en.wikipedia.org/wiki/Waltz_(music)",
        "Wikipedia whole-tone scale": "https://en.wikipedia.org/wiki/Whole-tone_scale",
        "Wiktionary legatissimo": "https://en.wiktionary.org/wiki/legatissimo",
        "Winterreise, nine recordings": "https://zenodo.org/records/10839767",
        "accompaniment, Omnes": "https://www.omnesmusic.com/blog/piano-accompaniment-patterns/",
        "boogie, Study Bass": "https://www.studybass.com/lessons/blues-bass/the-boogie-woogie-blues-pattern/",
        "comping guide, Piano With Jonny": "https://pianowithjonny.com/piano-lessons/jazz-piano-comping-guide-beginner-to-pro/",
        "comping, Artissimo": "https://artissimo.co/music-dictionary/comping",
        "copying, Jazzadvice": "https://www.jazzadvice.com/lessons/clark-terrys-3-steps-to-learning-improvisation/",
        "invention, Playable Book": "https://playablebook.com/applied-counterpoint/sections/07-chapter-v-the-two-voice-invention/",
        "leaps, Rebecca Bogart": "https://rebeccabogartpiano.com/how-to-stop-missing-leaps-at-the-piano/",
        "pianowithmelanie, tenth": "https://pianowithmelanie.com/lessons/easy-left-hand-pattern/",
        "quartal voicings, Jazzify": "https://en.jazzify.jp/blog/jazz-piano-quartal-voicings",
        "rootless voicings, Piano With Jonny": "https://pianowithjonny.com/piano-lessons/rootless-voicings-for-piano-the-complete-guide/",
        "shell voicings, Jazz Piano Master": "https://jazzpianomaster.com/blog/shell-voicings",
        "six-eight, Tunable": "https://tunableapp.com/time-signature/12-8/",
        "trading, Columbia": "https://ccnmtl.columbia.edu/projects/jazzglossary/t/trading_eights.html",
        "two-hand voicings, Learn Jazz Standards": "https://www.learnjazzstandards.com/blog/2-begining-jazz-piano-voicings/",
        "variations, Piano Street": "https://www.pianostreet.com/mozart-sheet-music/variations/",
        "walking bass, Harmonikeys": "https://harmonikeys.com/blog/en/walking-bass-left-hand-piano",
        "Skoove, circle": "https://www.skoove.com/en/tools/circle-of-fifths",
        "chords.lol, circle": "https://www.chords.lol/circle-of-fifths",
    ]

    private static let table = """
    about fingers, From easy to hard | 0fabf58f | none: an order of the app
    about fingers, What it is good for | 9a28bae3 | Stannard, fingering; Stannard, speed
    about others, From easy to hard | cbd72f7b | none: an order of the app
    about others, The free singer | 06d6fd5c | Winterreise, nine recordings
    about others, What counts | 6e90c228 | Frontiers, how close ensembles are; none: the limits of the first steps are the app's own
    about others, What it is good for | 1e1fe298 | none: says what the training is for
    about performing, A stop | 9d926541 | Wikipedia fermata; none: the seconds are the app's own
    about performing, The steps | ad4d7b96 | Pract, performance; none: the order is the app's own
    about performing, What it is good for | 07120b9d | ABRSM piano syllabus 2025; Pract, performance
    answers above | 6ac1f49e | OMT intervals; Puget Sound wide intervals
    answers bass | 12960a42 | OMT roman numerals; OMT figured bass
    answers cadence | ccdce1ef | Wikipedia cadence; OMT cadences
    answers chord | 2f6f4c20 | OMT triads; OMT seventh chords; OMT figured bass
    answers circle | ffe292dc | Wikipedia common progression; Milne, circle of fifths; OMT minor scales
    answers clef | b500be4a | Wikipedia clef
    answers degree | e273ab02 | OMT scales; OMT minor scales
    answers ending | 398a5d9a | Wikipedia cadence; OMT cadences
    answers far | f799bf2e | OMT clefs
    answers figures | 56fff63e | OMT figured bass; Puget Sound suspension
    answers foreign | 8716436d | OMT embellishing tones; Puget Sound passing notes
    answers home | 49e688f5 | Puget Sound major signatures; Puget Sound minor signatures
    answers interval | 5cc05479 | OMT intervals
    answers leads | 8c86b5bd | OMT V7; OMT leading-tone chord
    answers made | fc6fb686 | OMT triads; OMT seventh chords; OMT figured bass
    answers melody | ddef4ac4 | RCM syllabus 2022
    answers mode | e9b55f3a | OMT modes; OMT minor scales; Wikipedia blue note; Puget Sound jazz scales; Wikipedia Hirajoshi
    answers moved | 0799f2ea | OMT modulation
    answers name | 37198865 | OMT half steps
    answers numeral | 520cf1f4 | OMT roman numerals; OMT tonicization; OMT augmented sixths; OMT cadential 6/4
    answers place | d1429d2e | OMT scales; OMT minor scales
    answers progression | 6517a0e0 | OMT roman numerals; OMT figured bass
    answers scale | ce86603a | OMT modes; OMT minor scales; Wikipedia blue note; Puget Sound jazz scales; Wikipedia Hirajoshi
    answers side | 642d91c1 | none: higher, lower and the same are what the words mean
    answers signature | a71be48b | Puget Sound major signatures; Puget Sound minor signatures
    answers staff | 82f4525c | OMT clefs
    answers tones | 32776941 | Puget Sound jazz voicings; Puget Sound minor signatures; Wikipedia tritone substitution
    answers tune | 0e400a62 | Wikipedia harmonization; OMT modal mixture
    answers voices | d711b1ea | OMT intervals
    answers aims | 75e853c7 | OMT ii V I; OMT roman numerals
    answers backed | 11a699cc | Foundations of Aural Skills; OMT chord symbols; OMT jazz voicings
    answers between | d019f2a3 | OMT tonicization
    answers built | 068e373c | Puget Sound AABA form; Puget Sound ABAC form; Wikipedia twelve bars
    answers carry | 3c97c1fe | Wikipedia sequence; Wikipedia circle progression
    answers chain | d1c56adb | Wikipedia circle progression; Wikipedia vamp
    answers chart | a4eb314e | OMT roman numerals; OMT tonicization
    answers goes | b6b18ba1 | Puget Sound V7 to I; Puget Sound vii°7
    answers hands | 9c3d2696 | Foundations of Aural Skills
    answers long | 80d97b58 | Wikipedia sonata form; variations, Piano Street
    answers modal | 87c14d56 | OMT modes
    answers modern | c1a289dd | Wikipedia tone cluster; Wikipedia quartal harmony; Wikipedia whole-tone scale
    answers onward | 214f1195 | OMT ii V I; OMT roman numerals
    answers ornament | 8dc51fac | Wikipedia ornaments; Wikipedia mordent; Dolmetsch ornaments
    answers pattern | 45308cdb | Wikipedia sequence
    answers repeats | 65f3df06 | Wikipedia repeat sign; Wikipedia da capo; Wikipedia dal segno; Dolmetsch repeats
    answers returns | 4ab6b7f5 | Wikipedia bridge; Puget Sound verse and chorus
    answers roots | 1bf9b60b | Foundations of Aural Skills; OMT chord symbols; OMT jazz voicings
    answers section | 05191eed | Wikipedia bridge; Puget Sound verse and chorus
    answers sign | 9e643abd | Dolmetsch articulation; Wikipedia octave; Wikipedia dynamics
    answers subject | a656284a | Wikipedia fugue; invention, Playable Book
    answers suits | d2dc0220 | Puget Sound chord and scale; OMT chord scales
    answers swap | 8079ef00 | Wikipedia tritone substitution; Wikipedia backdoor; OMT modal mixture; OMT substitutions
    answers whole | a4ff1a9d | Foundations of Aural Skills
    answers word | 35961e16 | Wikipedia musical terms
    changes blues | 47dca691 | OMT blues harmony; Wikipedia twelve bars
    changes cadence | bddca523 | OMT cadences; OMT V7
    changes cadenceMinor | a0680f3b | OMT cadences; OMT V7
    changes canon | ef1f9c73 | Wikipedia Pachelbel
    changes fifties | 75feaa78 | Wikipedia fifties; OMT four chords
    changes twoFive | c50904a6 | OMT ii V I
    changes twoFiveMinor | 4f318b02 | OMT ii V I
    chart chords of major | 9934246d | OMT roman numerals; OMT seventh chords
    chart chords of minor | 55253478 | OMT roman numerals; OMT seventh chords; Puget Sound minor chords
    chart circle | 597e5c6d | chords.lol, circle; Skoove, circle
    chart intervals | 4b47c460 | OMT intervals
    chord  | 00786f2e | OMT chord symbols; Puget Sound lead sheets
    chord (♭5) | 017870c1 | OMT chord symbols; Puget Sound lead sheets
    chord 11 | b469d49f | Puget Sound jazz chords; Wikipedia chord notation
    chord 13 | 8540f418 | Puget Sound jazz chords; Wikipedia chord notation
    chord 13♯11 | 69a65ec8 | Puget Sound jazz chords; Wikipedia chord notation
    chord 13♭5 | 321c4893 | Puget Sound jazz chords; Wikipedia chord notation
    chord 13♭9 | 57db5845 | Puget Sound jazz chords; Wikipedia chord notation
    chord 13♯9 | 5d46d747 | Puget Sound jazz chords; Wikipedia chord notation
    chord 13♭9♯11 | 5f3cb92d | Puget Sound jazz chords; Wikipedia chord notation
    chord 13♭9sus4 | cacffc8f | OMT chord symbols; Wikipedia suspended chord
    chord 13sus4 | 183aee5e | OMT chord symbols; Wikipedia suspended chord
    chord 5 | 308ef7e6 | Wikipedia power chord
    chord 6 | ef601f96 | OMT chord symbols; Puget Sound lead sheets
    chord 6/9 | 643ffb11 | Puget Sound jazz chords; Wikipedia chord notation
    chord 7 | bfeb16e7 | OMT seventh chords; Puget Sound jazz chords
    chord 7♯11 | 37a59cdf | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♭13 | 1e37e7b2 | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♭13sus4 | 3972757c | OMT chord symbols; Wikipedia suspended chord
    chord 7♯5 | 165a5af8 | OMT seventh chords; Puget Sound jazz chords
    chord 7♭5 | 97e1b052 | OMT seventh chords; Puget Sound jazz chords
    chord 7♯9 | b8cbbac1 | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♭9 | bacbbde7 | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♯9♯11 | 3f2d4949 | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♭9♯11 | 70490bdf | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♭9♭13 | 56db56b2 | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♯9♭13 | 5c46d5b4 | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♭9♭5 | 08089dd0 | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♯9♭5 | 0e08a742 | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♭9♯5 | 1c0d5546 | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♯9♯5 | 1e0d586c | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♭9♯9 | 113befc1 | Puget Sound jazz chords; Wikipedia chord notation
    chord 7♭9sus4 | 35d32119 | OMT chord symbols; Wikipedia suspended chord
    chord 7alt | 1e0d586c | Wikipedia altered chord; OMT altered dominants
    chord 7sus2 | 467f7834 | OMT chord symbols; Wikipedia suspended chord
    chord 7sus4 | 48190f99 | OMT chord symbols; Wikipedia suspended chord
    chord 9 | b7cbb92e | Puget Sound jazz chords; Wikipedia chord notation
    chord 9♯11 | b969dc7e | Puget Sound jazz chords; Wikipedia chord notation
    chord 9♭13 | 8640f5ab | Puget Sound jazz chords; Wikipedia chord notation
    chord 9♭5 | 0f08a8d5 | Puget Sound jazz chords; Wikipedia chord notation
    chord 9♯5 | 1f0d59ff | Puget Sound jazz chords; Wikipedia chord notation
    chord 9sus4 | 36d322ac | OMT chord symbols; Wikipedia suspended chord
    chord add11 | 7600da9f | Puget Sound jazz chords; Wikipedia chord notation
    chord add♯11 | 7b00e27e | Puget Sound jazz chords; Wikipedia chord notation
    chord add9 | 02abe4d9 | Puget Sound jazz chords; Wikipedia chord notation
    chord aug | fb78674f | OMT chord symbols; Puget Sound lead sheets
    chord dim | d79ec66c | OMT chord symbols; Puget Sound lead sheets
    chord dim(maj7) | c3327432 | OMT seventh chords; Puget Sound jazz chords
    chord dim7 | b6e195df | OMT seventh chords; Puget Sound jazz chords
    chord m | d89ec7ff | OMT chord symbols; Puget Sound lead sheets
    chord m(♯5) | dd9ecfde | OMT chord symbols; Puget Sound lead sheets
    chord m(add11) | 1717c606 | Puget Sound jazz chords; Wikipedia chord notation
    chord m(add9) | 7d9fa656 | Puget Sound jazz chords; Wikipedia chord notation
    chord m(maj7) | 816d795b | OMT seventh chords; Puget Sound jazz chords
    chord m(maj9) | 5f268c0a | Puget Sound jazz chords; Wikipedia chord notation
    chord m11 | a1333556 | Puget Sound jazz chords; Wikipedia chord notation
    chord m11♭5 | cf43af65 | Puget Sound jazz chords; Wikipedia chord notation
    chord m13 | 9631059d | Puget Sound jazz chords; Wikipedia chord notation
    chord m♭6 | 27772004 | OMT chord symbols; Puget Sound lead sheets
    chord m6 | 28772197 | OMT chord symbols; Puget Sound lead sheets
    chord m6/9 | a4bc787e | Puget Sound jazz chords; Wikipedia chord notation
    chord m7 | 806d77c8 | OMT seventh chords; Puget Sound jazz chords
    chord m7♭5 | c43275c5 | OMT seventh chords; Puget Sound jazz chords
    chord m7♯5 | f2ebb2b7 | OMT seventh chords; Puget Sound jazz chords
    chord m7♭9 | 37aa2af6 | Puget Sound jazz chords; Wikipedia chord notation
    chord m9 | 3aaa2faf | Puget Sound jazz chords; Wikipedia chord notation
    chord m9♭5 | ea4633d0 | Puget Sound jazz chords; Wikipedia chord notation
    chord maj11 | 024f3baa | Puget Sound jazz chords; Wikipedia chord notation
    chord maj13 | cf4cccf9 | Puget Sound jazz chords; Wikipedia chord notation
    chord maj13♯11 | 705f5899 | Puget Sound jazz chords; Wikipedia chord notation
    chord maj7 | beeb1554 | OMT seventh chords; Puget Sound jazz chords
    chord maj7♯11 | 093b1494 | Puget Sound jazz chords; Wikipedia chord notation
    chord maj7♯5 | 175a5c8b | OMT seventh chords; Puget Sound jazz chords
    chord maj7♭5 | 98e1b1e5 | OMT seventh chords; Puget Sound jazz chords
    chord maj7sus2 | 477f79c7 | OMT chord symbols; Wikipedia suspended chord
    chord maj7sus4 | 47190e06 | OMT chord symbols; Wikipedia suspended chord
    chord maj9 | bd208413 | Puget Sound jazz chords; Wikipedia chord notation
    chord maj9♯11 | f54f2733 | Puget Sound jazz chords; Wikipedia chord notation
    chord maj9♯5 | 573ce81a | Puget Sound jazz chords; Wikipedia chord notation
    chord sus2 | cb6ec9c3 | OMT chord symbols; Wikipedia suspended chord
    chord sus4 | 8b1b62f8 | OMT chord symbols; Wikipedia suspended chord
    form Alberti bass | 7e754426 | Wikipedia Alberti bass
    form Bass notes held by the pedal | 65c57675 | Wikipedia sustain pedal
    form Block chords | e3b28db0 | University of Washington, piano class; Baylor, piano basics
    form Boogie | 1a4e589a | boogie, Study Bass
    form Broken against the direction | 8d4f34a2 | University of Washington, piano class; Baylor, piano basics
    form Broken chords | 267f87bf | University of Washington, piano class; Baylor, piano basics
    form Broken chords in the pedal | bbc9d452 | University of Washington, piano class; Baylor, piano basics
    form Broken octaves | 420885a7 | Hanon, Digital Greenhouse
    form Broken tenths | a157b558 | Wikipedia stride
    form Chords joined by the pedal | 27f2a043 | Wikipedia sustain pedal
    form Chords with the octave | e753c15f | RCM syllabus 2022
    form Finger patterns | 0bc0c725 | Hanon, Digital Greenhouse
    form Five fingers in one place | 1a897205 | Baylor, five fingers
    form Four notes in every order | b5398a51 | none: the 24 orders of four notes are counted
    form Fourths | 9dde76b5 | OMT intervals
    form Growing leaps | 67cc07fd | Chappell
    form Leaps, without a look at the keys | 27b2ab82 | Chappell
    form Locked hands | ea865681 | Wikipedia locked hands
    form Lower notes, then the highest | 5519547a | RCM syllabus 2022
    form Lowest note, then the others | 5519547a | RCM syllabus 2022
    form Octaves | dde5f165 | Hanon, Digital Greenhouse
    form Octaves with held notes inside | 001530c3 | Hanon, Digital Greenhouse
    form One key, other fingers | d9d64856 | Hanon, Digital Greenhouse
    form One note held | fd1527cf | Hanon, Digital Greenhouse
    form Open position | 09c0e949 | Wikipedia voicing
    form Outer notes, then the middle | 5519547a | RCM syllabus 2022
    form Scale or arpeggio | 022e0234 | Hanon, Digital Greenhouse
    form Sixths | 0bdb4b73 | Hanon, Digital Greenhouse
    form Stride | 0fa82c04 | Wikipedia stride
    form Thirds | ab7afe70 | Hanon, Digital Greenhouse
    form Tremolo | 20e764d9 | Hanon, Digital Greenhouse
    form Trills | e435dff7 | Wikipedia trill
    form Trills in thirds | 54ff1616 | Hanon, Digital Greenhouse
    form Turns | 5d197599 | Wikipedia ornaments
    form Walking bass | 077a1630 | walking bass, Harmonikeys
    form Waltz | 0a5eba69 | Wikipedia waltz
    form Without the middle note | 6c8031d1 | RCM syllabus 2022
    guide byEar, The level | 8e8a1037 | none: the app's own scale, held against the grades of ABRSM
    guide chords, Chord symbols | 5cba87d8 | OMT chord symbols; Puget Sound jazz chords; Puget Sound lead sheets
    guide chords, From easy to hard | e0dfddd5 | RCM syllabus 2022
    guide chords, Level | 018d8de1 | none: the app's own scale, held against the grades of ABRSM
    guide chords, What may be added | 5d02152f | OMT jazz voicings; Puget Sound jazz voicings
    guide chords, What may be missing | e0a7aafd | OMT jazz voicings; Puget Sound jazz voicings
    guide fingers, 3. Look | 17df575d | Nakamura, fingerings compared
    guide fingers, 4. Play both | 229521a3 | none: a trial of the app, and where both ways are as good the player's own stays
    guide fingers, If it hurts | 8fb83211 | BAPAM health guide
    guide fingers, In which order | 9fbdc6c7 | none: an order of the app
    guide harmony, Chord symbols | 31ad08c2 | OMT chord symbols; Puget Sound jazz chords; Puget Sound lead sheets
    guide harmony, From easy to hard | 4f71ca28 | shell voicings, Jazz Piano Master; comping guide, Piano With Jonny
    guide harmony, the numerals | ceaca7f7 | OMT roman numerals; Wikipedia circle progression
    guide harmony, In C major | ff59291c | Keyboard Skills; OMT inversion; OMT chord symbols
    guide harmony, From chord to chord | ef177399 | Keyboard Skills; Heacox; Puget Sound voice leading
    guide harmony, Where the bass note lies | 4e708727 | Siskind, Solo Jazz Piano, B; Smith, Jazz Theory; bass range, Jazzify; bass leaps, Texas; part writing, Smey
    guide keys, Even or swung | 4dea7686 | OMT swing
    guide keys, In another key | e95eb3a6 | Wikipedia transposition
    guide keys, “Swing” over the music | ab7ec368 | OMT swing
    guide keys, What helps | 7d4ec2df | Wikipedia sight-reading
    guide leads, Chord symbols | fa699569 | OMT chord symbols; Puget Sound jazz chords; Puget Sound lead sheets
    guide leads, Even or swung | 6e6072fc | OMT swing
    guide leads, From chord to chord | 051e11c6 | Keyboard Skills; Heacox; Puget Sound voice leading
    guide leads, From easy to hard | f8563f4a | shell voicings, Jazz Piano Master; comping guide, Piano With Jonny
    guide leads, In C major | d344e498 | Keyboard Skills; OMT inversion; OMT chord symbols
    guide leads, Patterns to begin with | 4782a5ab | accompaniment, Omnes
    guide leads, The styles that the app knows | ff287706 | accompaniment, Omnes; six-eight, Tunable
    guide leads, What a lead sheet is | e8ad6475 | Wikipedia lead sheet
    guide leads, What a number chart is | 42f303e1 | Wikipedia Nashville numbers; Nashville numbers, Premier Guitar
    guide leads, What helps | 7b5f199d | Wikipedia Nashville numbers; Nashville numbers, Premier Guitar
    guide leads, What is never wrong | 421efaae | OMT jazz voicings; walking bass, Harmonikeys
    guide leads, What the signs mean | f5df03fc | Wikipedia Nashville numbers; Nashville numbers, Premier Guitar
    guide leads, Which styles come | 0a09e8e6 | none: an order of the app
    guide leads, “Swing” over the music | 32e320ae | OMT swing
    guide leads, Where the bass note lies | 5c0aeab4 | Siskind, Solo Jazz Piano, B; Smith, Jazz Theory; bass range, Jazzify; bass leaps, Texas; part writing, Smey
    guide mistakes, From easy to hard | b82dc220 | Flossmann, errors of pianists; none: an order of the app
    guide mistakes, The kinds of mistakes | 78818546 | Flossmann, errors of pianists; Dan Piano Studio, pedal; none: names of the app for what is heard
    guide mistakes, What it is good for | cf6d9c81 | none: says what the training is for
    guide notes, From easy to hard | 4232da1b | none: syllabi ask for intervals and melodies from a given note, not for single notes: an order of the app
    guide notes, What helps | 89cbc5ca | Foundations of Aural Skills
    guide notes, After a mistake | 84e35305 | none: it says what the app does next
    guide others, Getting back in | e0bb03a8 | Tissimo, duet
    guide others, How to follow | 70db8ae8 | Pract, accompanying a singer; Wikipedia tempo
    guide others, How to lead | 72a105b5 | Natalya Plays Piano, with a singer; Wikipedia tempo
    guide others, Pushes and stops | 422c9d88 | Tissimo, syncopation; Wikipedia stop-time
    guide others, The breath | 157cf331 | Frontiers, breath of singers and pianists; Pract, accompanying a singer
    guide others, What costs nothing | 2c3cfd6d | none: a rule of the app on what it judges
    guide others, Your own four bars | 51093dd7 | Rapp on Jazz, trading fours
    guide others, “Swing” over the music | ab7ec368 | OMT swing
    guide passages, Even or swung | 4dea7686 | OMT swing
    guide passages, “Swing” over the music | ab7ec368 | OMT swing
    guide passages, What it is | 0cb5308d | none: it names what stands on the page
    guide rhythm, In which order | 0c892a45 | none: an order, by the app's count of rhythms in piano pieces, and ABRSM asks for nearly the same one
    guide rhythm, Swing | 80cf69bb | OMT swing
    guide rhythm, The letters under the title | 1a646825 | Wikipedia polyrhythm
    guide rhythm, The tempo | b5975a6e | OMT notation; Wikipedia musical terms
    guide rhythm, Accents | 3764c229 | Wikipedia accent
    guide solo, Chord symbols | 5cba87d8 | OMT chord symbols; Puget Sound jazz chords; Puget Sound lead sheets
    guide solo, From easy to hard | 586b51de | OMT chord scales
    guide solo, What it is | 9cba1a51 | Mulholland and Hojnacki
    guide solo, Which notes | 4a20d57a | OMT chord scales; OMT blues scale; Mulholland and Hojnacki
    guide solo, Where the ideas come from | 6381c20a | none: an order of the app
    guide solo, How many notes | f5bdf0a0 | none: an order of the app
    guide solo, 2. Your turn | 6bcf4fe5 | copying, Jazzadvice
    guide solo, How long | 76f218dd | none: an order of the app
    guide technique, How fast | 5912bcff | RCM syllabus 2022
    guide technique, Where to look | 82b303e8 | Chappell; leaps, Rebecca Bogart
    guide theory, The level | 8e8a1037 | none: the app's own scale, held against the grades of ABRSM
    guide transposing, A way to do it | 50dc6c02 | Wikipedia transposition; OMT clefs
    guide transposing, From easy to hard | 3dd4c9df | none: an order, by the app's count of the keys that music is in
    lead bass | 34f947ab | Wikipedia lead sheet; OMT jazz voicings
    lead block | b194699f | Wikipedia lead sheet; OMT jazz voicings
    lead fills | 916febfe | Wikipedia lead sheet; OMT jazz voicings
    lead guide | 9600e8b5 | OMT jazz voicings; Mulholland and Hojnacki
    lead left | e0faf9c7 | Wikipedia lead sheet; OMT jazz voicings
    lead position | bf4cb055 | Wikipedia lead sheet; OMT jazz voicings
    lead rootless | 9210b866 | rootless voicings, Piano With Jonny; Mulholland and Hojnacki
    lead roots | 79297baf | Wikipedia lead sheet; OMT jazz voicings
    lead shell | 774be4aa | shell voicings, Jazz Piano Master
    lead spread | 1a5dfbc8 | two-hand voicings, Learn Jazz Standards; Mulholland and Hojnacki
    lead stride | c3e25072 | Wikipedia stride
    lead under | bb257a8c | Wikipedia lead sheet; OMT jazz voicings
    lead walking | 2bc2660e | walking bass, Harmonikeys
    lead yours | fcc9cf45 | Wikipedia lead sheet; OMT jazz voicings
    lead whole | c3df7716 | Wikipedia lead sheet; OMT jazz voicings
    lead heart | f76c209d | Wikipedia lead sheet; OMT jazz voicings
    lead chart | 2eb033e2 | Nashville numbers, Premier Guitar; Wikipedia Nashville numbers
    lead named | a4da7a7e | accompaniment, Omnes
    lead choice | b1b9c2fc | accompaniment, Omnes
    material 6 | 5ac154bd | OMT chord symbols; OMT seventh chords
    material 7 | b370c430 | OMT chord symbols; OMT seventh chords
    material 9 | 9f50a566 | OMT chord symbols; OMT seventh chords
    material altered | 6e630b63 | Puget Sound jazz scales; Wikipedia altered scale
    material aug | a32adb7c | OMT chord symbols; OMT seventh chords
    material augmentedScale | 5f3306e0 | Wikipedia hexatonic scale
    material bebop | 6c177dfa | Wikipedia bebop scale
    material blues | 2d89a5f9 | OMT chord symbols; OMT seventh chords
    material cadence | 6bfba814 | OMT chord symbols; OMT seventh chords
    material cadenceMinor | d252e0e3 | OMT chord symbols; OMT seventh chords
    material canon | 76fc2a9d | OMT chord symbols; OMT seventh chords
    material chromatic | 70cb2dd4 | OMT chromatic scale
    material dim | 1f8c599d | OMT chord symbols; OMT seventh chords
    material dim7 | d3cbdf27 | OMT chord symbols; OMT seventh chords
    material dorian | a17c3566 | OMT modes
    material fifties | 393743f4 | OMT chord symbols; OMT seventh chords
    material halfWhole | 75d380d5 | Wikipedia octatonic scale
    material harmonic | 3ec126d4 | OMT minor scales
    material hirajoshi | 7b931ab2 | Wikipedia Hirajoshi
    material jazz | 1093b54a | Wikipedia bebop scale; Puget Sound jazz scales
    material kumoi | 8c647f4a | Ring 653
    material locrian | 67ac8c0c | OMT modes
    material locrian2 | d276e9d9 | Puget Sound jazz scales; Wikipedia altered scale
    material lydian | 31ec5a54 | OMT modes
    material lydianDominant | 8e24facc | Puget Sound jazz scales; Wikipedia altered scale
    material M | 63ed1f0b | OMT chord symbols; OMT seventh chords
    material m | d7250040 | OMT chord symbols; OMT seventh chords
    material m6 | 0e7b1d9a | OMT chord symbols; OMT seventh chords
    material m7 | 1034daa4 | OMT chord symbols; OMT seventh chords
    material m7b5 | 558d4ef3 | OMT chord symbols; OMT seventh chords
    material m9 | ed7e26ce | OMT chord symbols; OMT seventh chords
    material maj7 | cb2e79d1 | OMT chord symbols; OMT seventh chords
    material maj9 | c54ac70f | OMT chord symbols; OMT seventh chords
    material major | 716558ac | OMT scales
    material majorBlues | 47d0dd8c | OMT blues scale; Wikipedia blues scale
    material majorPentatonic | 2b7caf72 | Wikipedia pentatonic scale
    material melodic | 9bbf3934 | OMT minor scales
    material minor | d794cca4 | OMT minor scales
    material minor6Pentatonic | b9b264f3 | Ring 681
    material minorBlues | 8a8b28e9 | OMT blues scale; Wikipedia blues scale
    material minorPentatonic | 0b777100 | Wikipedia pentatonic scale
    material minorSixthDiminished | e28c833a | Wikipedia bebop scale
    material mixolydian | 83f2d4d0 | OMT modes
    material mMaj7 | 036dbcaf | OMT chord symbols; OMT seventh chords
    material phrygian | e5da339d | OMT modes
    material sixthDiminished | 8e4680cb | Wikipedia bebop scale
    material twoFive | 08a7174d | OMT chord symbols; OMT seventh chords
    material twoFiveMinor | 3af17ec2 | OMT chord symbols; OMT seventh chords
    material wholeHalf | 323f2825 | Wikipedia octatonic scale
    material wholeTone | 90533af6 | Wikipedia hexatonic scale
    metre 12/8 (3+3+2+2+2) | f3274491 | Wikipedia time signature; OMT asymmetry
    metre 12/8 | 5e7e5593 | OMT compound metre
    metre 2/2 | 74641471 | OMT simple metre
    metre 2/4 | f9cc0f4f | OMT simple metre
    metre 3/4 | ca33f593 | OMT simple metre
    metre 3/8 | 8d385fda | Wikipedia time signature; OMT asymmetry
    metre 4/4 | ae3aaedf | OMT simple metre
    metre 5/4 (2+3) | 9d3e6ae8 | Wikipedia time signature; OMT asymmetry
    metre 5/4 (3+2) | 1e0876ac | Wikipedia time signature; OMT asymmetry
    metre 5/8 (2+3) | 99257556 | Wikipedia time signature; OMT asymmetry
    metre 5/8 (3+2) | e16bbe4c | Wikipedia time signature; OMT asymmetry
    metre 6/8 | 65ca18a1 | OMT compound metre
    metre 7/8 (2+2+3) | 00cf09aa | Wikipedia time signature; OMT asymmetry
    metre 7/8 (2+3+2) | 5150ee60 | Wikipedia time signature; OMT asymmetry
    metre 7/8 (3+2+2) | 52658152 | Wikipedia time signature; OMT asymmetry
    metre 8/8 (3+3+2) | 91c05b71 | Wikipedia time signature; OMT asymmetry
    metre 9/8 (2+2+2+3) | 1927d866 | Wikipedia time signature; OMT asymmetry
    metre 9/8 | 3be21f70 | OMT compound metre
    pattern h1 | 82a10577 | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h10 | c2dba245 | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h11 | d31bab61 | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h12 | 0355e70d | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h13 | 60e222fc | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h14 | 1577287b | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h15 | 6a5b7cf8 | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h16 | 2a31bd57 | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h17 | 9d769ddb | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h18 | af44c8ad | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h19 | aa39e58c | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h2 | 0c4ec4cb | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h20 | 618aac4c | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h21 | ca55ccaf | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h22 | 49a99aa8 | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h23 | b3bba52b | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h24 | c7cd725e | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h25 | 98bf1f17 | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h26 | 404de5b0 | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h27 | c28a003d | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h28 | 8c0e4e98 | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h29 | df726ddd | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h3 | 3f5231e2 | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h30 | a1aaed2d | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h4 | 56a00a99 | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h5 | 6a48a682 | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h6 | 8031be9c | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h7 | 5888bf8f | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h8 | 767aaaea | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern h9 | ea31242f | Hanon, Digital Greenhouse; Hanon, Mutopia
    pattern p12131415 | 6948b91c | OMT intervals
    pattern p123 | ab2e5fb0 | OMT intervals
    pattern p1234 | a77cc684 | OMT intervals
    pattern p1235 | 3cd6cbe3 | OMT intervals
    pattern p13 | 379c7291 | OMT intervals
    pattern p1324 | 02c7cef0 | OMT intervals
    pattern p1353 | 90dbc3dc | OMT intervals
    pattern p14 | 8d63c9f6 | OMT intervals
    pattern p16 | 206443e6 | OMT intervals
    progression i-i(maj7)-i7-i6 | ac22798f | Wikipedia line cliché
    progression I-I/3-IV-V | 624f96a2 | OMT classical schemas; OMT figured bass
    progression I-I7/3-IV-♯iv°7-I/5-VI7-ii7-V7 | 3ad9d343 | Wikipedia diminished seventh
    progression i-i7/7-♭VI-V | 9aaee019 | OMT classical schemas; OMT figured bass
    progression I-iii-IV-V | d093cf5a | Wikipedia progressions; OMT modal schemas
    progression i-♭III-♭VII-♭VI | 58d8d442 | Wikipedia progressions; OMT modal schemas
    progression I-Imaj7/7-vi*2 | 1dd5f14d | OMT classical schemas; OMT figured bass
    progression I-IV-I-III7-vi*2 | 7dd53be4 | OMT modulation; Wikipedia modulation
    progression I-IV-I-V | efe0506a | Wikipedia progressions; OMT modal schemas
    progression i-iv-i-♭VII7-♭III*2 | 4a1f581f | OMT modulation; Wikipedia modulation
    progression I-IV-V-I | c38e6a02 | Wikipedia progressions; OMT modal schemas
    progression i-iv-V-i | fb0d0482 | Wikipedia progressions; OMT modal schemas
    progression I-IV-V-I-vi-II7-V*2 | 37f0d6a5 | OMT modulation; Wikipedia modulation
    progression I-IV-V-VI7-II*2 | 3d570e3a | OMT modulation; Wikipedia modulation
    progression I-IV-V-♭VI7-♭II*2 | a647bc14 | OMT modulation; Wikipedia modulation
    progression I-IV-V7/7-I/3 | 4c7ed139 | OMT classical schemas; OMT figured bass
    progression I-IV-vi-V | 7d6cf66e | Wikipedia progressions; OMT modal schemas
    progression i-iv-♭VII-♭III | 378e94fa | Wikipedia circle progression
    progression i-iv-♭VII-♭III-♭VI-ii°-V-i | 6fb5b1c5 | Wikipedia circle progression
    progression I-V-I-I7-IV*2 | 0036ef10 | OMT modulation; Wikipedia modulation
    progression I-V-ii-IV | b9677637 | Wikipedia progressions; OMT modal schemas
    progression I-V-IV-I | 05aac96a | Wikipedia progressions; OMT modal schemas
    progression I-V-vi-iii-IV-I-IV-V | 8b04b4ce | Wikipedia Pachelbel
    progression I-V-vi-IV | 85f00083 | OMT four chords
    progression i-v/3-iv/3-V | 093819af | OMT classical schemas; OMT figured bass
    progression I-V/3-vi-I/5-IV-I/3-ii-V | dca0f4d0 | OMT classical schemas; OMT figured bass
    progression I-V/3-vi-IV | 84d014f8 | OMT classical schemas; OMT figured bass
    progression I-V/3-vi-V | d9aea3cf | OMT classical schemas; OMT figured bass
    progression I-vi-ii-V | 9c697ccf | OMT four chords; Wikipedia fifties
    progression i-♭VI-♭III-♭VII | 4cf465ee | Wikipedia progressions; OMT modal schemas
    progression i-♭VI-iv-V | 31aa9786 | Wikipedia progressions; OMT modal schemas
    progression I-vi-IV-V | 32f1f3d8 | OMT four chords; Wikipedia fifties
    progression i-♭VI-♭VII-i | f7fa3278 | Wikipedia progressions; OMT modal schemas
    progression I-♭VII-IV-I | dc3b0a48 | Wikipedia progressions; OMT modal schemas
    progression i-♭VII-♭VI-V | 26aacc02 | Wikipedia Andalusian cadence
    progression i-♭VII-♭VI-♭VII | 991ca33b | Wikipedia progressions; OMT modal schemas
    progression i-♭VII/3-♭III*2 | 96c61443 | OMT classical schemas; OMT figured bass
    progression I*2 | 1bb26322 | OMT four chords
    progression i*2 | b95affc5 | OMT four chords
    progression I*2-IV*2 | 599488f8 | OMT four chords
    progression i*2-iv*2 | 5cd42afb | OMT four chords
    progression I*2-V*2 | 8b70dfcf | OMT four chords
    progression I6*½-VI7*½-ii7*½-V7*½-iii7*½-VI7*½-ii7*½-V7*½ | 364a51ec | Wikipedia rhythm changes
    progression i7-IV7 | afc4e114 | OMT modal schemas
    progression I7-IV7-I7*2-IV7*2-I7-VI7-ii7-V7-I7*½-VI7*½-ii7*½-V7*½ | 7b1c6cc1 | OMT blues harmony; Wikipedia twelve bars
    progression I7-IV7-I7*2-IV7*2-I7*2-V7-IV7-I7-V7 | 21dd51b2 | OMT blues harmony; Wikipedia twelve bars
    progression i7-viø7-iiø7-V7♭9 | 4bd4e904 | Mulholland and Hojnacki
    progression I7*4-IV7*2-I7*2-V7-IV7-I7-V7 | 819d0500 | OMT blues harmony; Wikipedia twelve bars
    progression i7*4-iv7*2-i7*2-♭VI7-V7-i7-V7 | 424ee325 | OMT blues harmony; Wikipedia twelve bars
    progression ii7-♭II7-Imaj7*2 | a16fd1a5 | Wikipedia tritone substitution
    progression ii7-V7-Imaj7-iv7-♭VII7-♭IIImaj7*2 | f276c572 | OMT ii V I
    progression ii7-V7-Imaj7*2 | 3f020469 | OMT ii V I
    progression ii7*½-V7*½-Imaj7 | 15240b52 | OMT ii V I
    progression II7*2-ii7-V7-Imaj7*2 | 11010630 | Mulholland and Hojnacki
    progression iii7-VI7-ii7-V7 | 191d3b95 | OMT ii V I; Wikipedia turnaround
    progression III7*2-VI7*2-II7*2-V7*2 | 7926cc5b | Wikipedia rhythm changes
    progression iiø7-V7♭9-i7*2 | 99c07ae5 | OMT ii V I
    progression iiø7*½-V7♭9*½-i7 | 2d330d30 | OMT ii V I
    progression Imaj7-♯i°7-ii7-V7 | f7771db1 | Wikipedia turnaround
    progression Imaj7-♭iii°7-ii7-V7 | 01bf2f39 | Wikipedia turnaround
    progression Imaj7-VI7-ii7-V7 | 25a32bb7 | OMT ii V I; Wikipedia turnaround
    progression Imaj7-vi7-ii7-V7 | a50071cf | OMT ii V I; Wikipedia turnaround
    progression Imaj7*½-♭III7*½-♭VImaj7*½-VII7*½-IIImaj7*½-V7*½-Imaj7 | 5048df25 | Wikipedia Coltrane changes
    progression Imaj7*2-i7-IV7-♭VIImaj7*2 | 3e61bdca | OMT modulation; Wikipedia modulation
    progression Imaj7*2-♯ivø7-VII7-IIImaj7*2 | dfc6d427 | OMT modulation; Wikipedia modulation
    progression IV-I-V-vi | bdc30668 | OMT four chords
    progression IV-I/3-ii-V | f96dc5cd | OMT classical schemas; OMT figured bass
    progression iv-i/5-V-i | 2cc114f0 | OMT classical schemas; OMT figured bass
    progression IV-I/5-V-I | e9ba9d30 | OMT classical schemas; OMT figured bass
    progression IV-iv-I*2 | 70bbf622 | Wikipedia progressions; OMT modal schemas
    progression IV-V-iii-vi | c2791afa | Wikipedia progressions; OMT modal schemas
    progression iv7-♭VII7-♭IIImaj7-♭VImaj7-iiø7-V7♭9-i7*2 | 53e76420 | Mulholland and Hojnacki
    progression iv7-♭VII7-♭IIImaj7*2 | 23f2dc6a | Mulholland and Hojnacki
    progression iv7-♭VII7-Imaj7*2 | fe0c69b3 | Wikipedia backdoor
    progression ♯ivø7-VII7-iii7-VI7-ii7-V7-Imaj7*2 | 3d3324fb | Mulholland and Hojnacki
    progression v7-I7-IVmaj7*2 | 9cc0005c | Mulholland and Hojnacki
    progression vi-IV-I-V | e3742f0e | OMT four chords
    progression vi-IV-V-I | 84c2f1e6 | Wikipedia progressions; OMT modal schemas
    progression vi7-II7-ii7-V7 | 5d80f7a8 | Mulholland and Hojnacki
    progression ♭VI7-V7♭9-i7*2 | 4cbe73d3 | Mulholland and Hojnacki
    progression viiø7-III7-vi7*2 | a5339ecb | Mulholland and Hojnacki
    question above | 8e26c32e | OMT intervals; Puget Sound wide intervals
    question bass | bc80dca0 | OMT roman numerals; OMT figured bass
    question cadence | 79377c7a | Wikipedia cadence; OMT cadences
    question chord | d8850460 | OMT triads; OMT seventh chords; OMT figured bass
    question circle | 5029b120 | Wikipedia common progression; Milne, circle of fifths; OMT minor scales
    question clef | 78bd2765 | Wikipedia clef
    question degree | fc973259 | OMT scales; OMT minor scales
    question ending | b8835cd4 | Wikipedia cadence; OMT cadences
    question far | c6749ea5 | OMT clefs
    question figures | 51a9a0cd | OMT figured bass; Puget Sound suspension
    question foreign | e1510dd0 | OMT embellishing tones; Puget Sound passing notes
    question home | b9210e73 | Puget Sound major signatures; Puget Sound minor signatures
    question interval | 34659e00 | OMT intervals
    question leads | 3d8706cc | OMT V7; OMT leading-tone chord
    question made | c0869a57 | OMT triads; OMT seventh chords; OMT figured bass
    question melody | dabbc188 | RCM syllabus 2022
    question mode | d46de241 | OMT modes; OMT minor scales; Wikipedia blue note; Puget Sound jazz scales; Wikipedia Hirajoshi
    question moved | 92f33882 | OMT modulation
    question name | 5d35387b | OMT half steps
    question numeral | bee3fd38 | OMT roman numerals; OMT tonicization; OMT augmented sixths; OMT cadential 6/4
    question place | 992ac826 | OMT scales; OMT minor scales
    question progression | 1078120f | OMT roman numerals; OMT figured bass
    question scale | d56d3c26 | OMT modes; OMT minor scales; Wikipedia blue note; Puget Sound jazz scales; Wikipedia Hirajoshi
    question side | bd8759cb | none: higher, lower and the same are what the words mean
    question signature | c1e08c5f | Puget Sound major signatures; Puget Sound minor signatures
    question staff | 8ca764f7 | OMT clefs
    question tones | eedb5d92 | Puget Sound jazz voicings; Puget Sound minor signatures; Wikipedia tritone substitution
    question tune | 659774ab | Wikipedia harmonization; OMT modal mixture
    question voices | 526add20 | OMT intervals
    question whole | 3f139d7f | Foundations of Aural Skills
    question roots | 9e39b116 | Foundations of Aural Skills; OMT chord symbols; OMT jazz voicings
    question backed | c8512e25 | Foundations of Aural Skills; OMT chord symbols; OMT jazz voicings
    question hands | d702acc1 | Foundations of Aural Skills
    question familiar | b315d919 | Wikipedia transposition; OMT scales
    question phrase | 5db2bb5a | Wikipedia transposition; OMT scales
    question memory | 5006ce03 | Wikipedia transposition; OMT scales
    question bassed | 8bd4a0d4 | Wikipedia transposition; OMT roman numerals
    question chorded | 47494757 | Wikipedia transposition; OMT roman numerals
    question row | af19664d | Wikipedia transposition; OMT roman numerals
    question both | b7ad0fdc | Wikipedia transposition; OMT scales
    question song | fc836021 | Wikipedia transposition; OMT roman numerals
    question chart | fc357072 | OMT roman numerals; OMT tonicization
    question aims | 845f8389 | OMT ii V I; OMT roman numerals
    question suits | fa55e6f4 | Puget Sound chord and scale; OMT chord scales
    question returns | 93ab9776 | Wikipedia bridge; Puget Sound verse and chorus
    question built | 02ad5359 | Puget Sound AABA form; Puget Sound ABAC form; Wikipedia twelve bars
    question section | 3c2f0027 | Wikipedia bridge; Puget Sound verse and chorus
    question goes | 8c84632b | Puget Sound V7 to I; Puget Sound vii°7
    question ornament | 2b9ba9db | Wikipedia ornaments; Wikipedia mordent; Dolmetsch ornaments
    question sign | 4b9c0b28 | Dolmetsch articulation; Wikipedia octave; Wikipedia dynamics
    question word | 330e0339 | Wikipedia musical terms
    question repeats | dfa702c0 | Wikipedia repeat sign; Wikipedia da capo; Wikipedia dal segno; Dolmetsch repeats
    question onward | 107f0a88 | OMT ii V I; OMT roman numerals
    question between | 73189e98 | OMT tonicization
    question chain | e5c36ebe | Wikipedia circle progression; Wikipedia vamp
    question carry | 81f4d9b6 | Wikipedia sequence; Wikipedia circle progression
    question pattern | 9c978f62 | Wikipedia sequence
    question swap | f04e8682 | Wikipedia tritone substitution; Wikipedia backdoor; OMT modal mixture; OMT substitutions
    question modal | 946dd0df | OMT modes
    question modern | 3711c806 | Wikipedia tone cluster; Wikipedia quartal harmony; Wikipedia whole-tone scale
    question subject | 899ee371 | Wikipedia fugue; invention, Playable Book
    question long | 7a8be974 | Wikipedia sonata form; variations, Piano Street
    rhythm alone | 1f7c62c7 | OMT notation; Gerou and Lusk
    rhythm atempo | 80d26eaf | OMT notation; Gerou and Lusk
    rhythm bigtriplets | 78b89330 | Wikipedia tuplet
    rhythm bossa | d66fb831 | Wikipedia clave; Wikipedia bossa nova
    rhythm changing | d77716f7 | OMT asymmetry
    rhythm charleston | 505295f0 | comping, Artissimo; Wikipedia tresillo
    rhythm cinquillo | 5aef887c | Wikipedia cinquillo
    rhythm compound | 3a81c546 | OMT compound metre
    rhythm compound16 | 72770d12 | OMT compound metre
    rhythm compoundrests | 1f9edfe5 | OMT compound metre
    rhythm dotted | 29887de7 | OMT notating rhythm
    rhythm dotted8 | 93724187 | OMT notating rhythm
    rhythm duplets | 99030578 | Wikipedia tuplet
    rhythm eighths | 23c772d1 | OMT notating rhythm; OMT simple metre
    rhythm faster | 9ca3b2bd | OMT notation; Gerou and Lusk
    rhythm five4 | 20343959 | OMT asymmetry
    rhythm fives | ddfd58f1 | Wikipedia tuplet
    rhythm habanera | e99ee192 | Wikipedia tresillo
    rhythm hemiola | 766b66f0 | Wikipedia hemiola; OMT dissonance
    rhythm hemiola8 | dcb0b5c2 | Wikipedia hemiola; OMT dissonance
    rhythm mixed | 8e47aee9 | OMT notating rhythm; OMT simple metre
    rhythm offbeats | 4d2afd85 | OMT other rhythm; Gerou and Lusk
    rhythm quarters | 7aa2ea7c | OMT notating rhythm; OMT simple metre
    rhythm rests | 2e1a3710 | Gerou and Lusk; OMT notating rhythm
    rhythm rests16 | 5f5a397c | Gerou and Lusk; OMT notating rhythm
    rhythm rumba32 | 88d95c80 | Wikipedia clave
    rhythm sevens | 01bb84e4 | Wikipedia tuplet
    rhythm siciliano | b3b53a0b | Wikipedia siciliana
    rhythm sixes | 8790a3d8 | Wikipedia tuplet
    rhythm sixteenths | 04eebd6c | OMT notating rhythm; OMT simple metre
    rhythm slower | a8c57881 | OMT notation; Gerou and Lusk
    rhythm son23 | acbc62d7 | Wikipedia clave
    rhythm son32 | 2983005b | Wikipedia clave
    rhythm swing | a14a4e1a | OMT swing
    rhythm swingoff | 0c94bc67 | OMT swing
    rhythm syncopes | ab1cfaff | OMT other rhythm; Gerou and Lusk
    rhythm syncopes16 | 7410bd8d | OMT other rhythm; Gerou and Lusk
    rhythm thirtyseconds | 9e775698 | OMT notating rhythm; OMT simple metre
    rhythm ties | c7defe77 | OMT notating rhythm
    rhythm tresillo | e006e588 | Wikipedia tresillo
    rhythm tripletmixed | 239cc52e | OMT other rhythm
    rhythm triplets | c123b3e3 | OMT other rhythm
    rhythm uneven | 3540c5e6 | OMT asymmetry
    rhythm waves | bb9b5e8d | OMT notation; Gerou and Lusk
    rhythm accents | 88eb8ecd | Wikipedia accent
    rhythm accents16 | 99ea62aa | Wikipedia accent
    rhythm accents32 | 897a57dc | Wikipedia accent
    rhythm compoundaccents | 2112d6ee | Wikipedia accent
    rhythm accents3 | 9e7b60c1 | Wikipedia accent
    rhythm accents6 | a52fed5b | Wikipedia accent
    rhythm accents5 | 5771836b | Wikipedia accent
    rhythm accents7 | 2eca920d | Wikipedia accent
    sign 15ma | 3261c2f4 | Wikipedia octave
    sign 15mb | 206d20b5 | Wikipedia octave
    sign 8va | 81f1f773 | Wikipedia octave
    sign 8vb | 990780c2 | Wikipedia octave
    sign a tempo | e5db5874 | Wikipedia musical terms
    sign above flat | 47adab8e | Dolmetsch ornaments
    sign above natural | e68495ac | Dolmetsch ornaments
    sign above sharp | f8fa4c15 | Dolmetsch ornaments
    sign accent | 83d1841b | Wikipedia accent
    sign arpeggiate | 2042d560 | Wikipedia arpeggio
    sign arpeggiate-down | 139c6e52 | Wikipedia arpeggio
    sign bass | f7f4c48b | Wikipedia clef
    sign below flat | ab00d932 | Dolmetsch ornaments
    sign below natural | cfd70f88 | Dolmetsch ornaments
    sign below sharp | ff951a79 | Dolmetsch ornaments
    sign breath-mark | 7e572a3d | Wikipedia breath mark
    sign caesura | b61b42e7 | Wikipedia caesura
    sign coda | aeede35c | Wikipedia coda
    sign con forza | 7d9c501a | Wikipedia musical terms
    sign cresc. | 438ea269 | Wikipedia musical terms
    sign crescendo | 1aa3ec4a | Wikipedia dynamics; OMT notation
    sign cue | 26acfc64 | Wikipedia cue note
    sign D.C. | 86b266c4 | Wikipedia da capo
    sign D.C. al Fine | c3a4840a | Wikipedia da capo
    sign D.S. | 8c12d723 | Wikipedia dal segno
    sign D.S. al Coda | 40d80852 | Wikipedia dal segno
    sign delayed-turn | 3d334a21 | Wikipedia ornaments; C. P. E. Bach
    sign detached-legato | e8292865 | Dolmetsch articulation
    sign dim. | 0b4481f9 | Wikipedia musical terms
    sign diminuendo | eaa2901c | Wikipedia dynamics; OMT notation
    sign dolce | 3811dee1 | Wikipedia musical terms
    sign double-sharp | ff643c9c | Wikipedia accidental
    sign ending | b7d1e396 | Wikipedia repeat sign
    sign ending-1 | 3546c987 | Wikipedia repeat sign
    sign ending-2 | a3b8484c | Wikipedia repeat sign
    sign espressivo | 0ac4b13a | Wikipedia musical terms
    sign f | 1236bd9b | Wikipedia dynamics; OMT notation
    sign fermata | 0fd8e475 | Wikipedia fermata
    sign ff | 0a69c74a | Wikipedia dynamics; OMT notation
    sign fff | 16c84e6d | Wikipedia dynamics; OMT notation
    sign ffff | 5b16cb24 | Wikipedia dynamics; OMT notation
    sign Fine | 643fe04e | Wikipedia da capo
    sign finger-1 | f966b706 | Wikipedia fingering
    sign finger-2 | de6d866e | Wikipedia fingering
    sign finger-3 | a826237a | Wikipedia fingering
    sign finger-4 | 02216f08 | Wikipedia fingering
    sign finger-5 | 1cf3bbf9 | Wikipedia fingering
    sign flat | f2f4b60e | Wikipedia accidental
    sign flat-flat | e3850dd5 | Wikipedia accidental
    sign fp | 906f4b67 | Wikipedia dynamics; OMT notation
    sign fz | f9f199b4 | Dolmetsch articulation; Wikipedia musical terms
    sign glissando | e9dfd488 | Wikipedia glissando
    sign grace-long | f4004045 | Dolmetsch ornaments; Wikipedia grace note
    sign grace-short | babb1716 | Dolmetsch ornaments; Wikipedia grace note
    sign harmony | fc691fe0 | OMT chord symbols
    sign inverted-mordent | 756666a9 | Wikipedia mordent; MusicXML
    sign inverted-turn | 47698950 | Wikipedia ornaments; C. P. E. Bach
    sign join | 4895fbdc | Wikipedia beam
    sign legatissimo | cb2e71c1 | Wiktionary legatissimo
    sign legato | 4365f599 | Wikipedia musical terms
    sign leggiero | 8a78b82c | Wikipedia musical terms
    sign light-heavy | f39f2a4b | Wikipedia bar
    sign light-light | 55004969 | Wikipedia bar
    sign loco | a80ce72c | Wikipedia musical terms
    sign loudness | 55aedd55 | Wikipedia dynamics; OMT notation
    sign m.d. | cba2eed7 | Wikipedia musical terms
    sign m.s. | ce8e2552 | Wikipedia musical terms
    sign metronome | a8445234 | Wikipedia metronome
    sign mf | b0ae22bd | Wikipedia dynamics; OMT notation
    sign mordent | c8eb94a7 | Wikipedia mordent; MusicXML
    sign movement | 5aef04f1 | Wikipedia tempo; Wikipedia musical terms
    sign mp | 0669030e | Wikipedia dynamics; OMT notation
    sign natural | 76b63b30 | Wikipedia accidental
    sign non-arpeggiate | 9ccac00c | MusicXML
    sign p | b910e636 | Wikipedia dynamics; OMT notation
    sign pedal | a50b56b5 | Wikipedia sustain pedal; Wikipedia pedals
    sign pedal-bars | e5dab359 | Wikipedia sustain pedal; Wikipedia pedals
    sign pp | e36e837f | Wikipedia dynamics; OMT notation
    sign ppp | baf14c90 | Wikipedia dynamics; OMT notation
    sign pppp | cc2b67a4 | Wikipedia dynamics; OMT notation
    sign rehearsal | ee1ebeab | Wikipedia rehearsal letter
    sign repeat | 4e99cab0 | Wikipedia repeat sign
    sign repeat-begin | 9c2d7cbb | Wikipedia repeat sign
    sign repeat-end | e8deeeeb | Wikipedia repeat sign
    sign rf | 986b11fd | Dolmetsch articulation; Wikipedia musical terms
    sign rfz | 416f6afd | Dolmetsch articulation; Wikipedia musical terms
    sign rit. | 4ca2d401 | Wikipedia musical terms
    sign segno | 066fd1db | Wikipedia dal segno
    sign sempre | c7bfca85 | Wikipedia musical terms
    sign sempre legato | 4897a853 | Wikipedia musical terms
    sign separate | 9cde6a86 | Wikipedia beam
    sign sf | f30e786c | Dolmetsch articulation; Wikipedia musical terms
    sign sffz | 6bdc88f5 | Dolmetsch articulation; Wikipedia musical terms
    sign sfp | c051b022 | Dolmetsch articulation; Wikipedia musical terms
    sign sfz | e8313066 | Dolmetsch articulation; Wikipedia musical terms
    sign sharp | e35171b1 | Wikipedia accidental
    sign simile | e6495e2e | Wikipedia musical terms
    sign slur | 55124470 | Wikipedia slur
    sign sostenuto | e7cf2b84 | Wikipedia musical terms
    sign sotto voce | 55548768 | Wikipedia musical terms
    sign spiccato | b0229d07 | MusicXML; SMuFL names
    sign staccatissimo | 8184b548 | Dolmetsch articulation
    sign staccato | 8f3a3d68 | Dolmetsch articulation
    sign stretto | 5fcd576e | Wikipedia musical terms
    sign strong-accent | 1250eda0 | Wikipedia marcato
    sign tempo | 0adb6899 | Wikipedia tempo; Wikipedia musical terms
    sign tenuto | 270ffd44 | Wikipedia tenuto
    sign tie | debb02bf | Wikipedia tie
    sign To Coda | fc781ca8 | Wikipedia coda
    sign tre corde | b7160243 | Wikipedia musical terms
    sign treble | 9bacea1a | Wikipedia clef
    sign tremolo-3 | 88c16c38 | Wikipedia tremolo; MusicXML
    sign tremolo-to-3 | 8100f36e | Wikipedia tremolo; MusicXML
    sign trill-mark | 381f9ac0 | Wikipedia trill; C. P. E. Bach
    sign tuplet | 30fc11fc | Wikipedia tuplet
    sign turn | d837ecb4 | Wikipedia ornaments; C. P. E. Bach
    sign una corda | 5aecf86c | Wikipedia musical terms
    sign wavy-line | 7027e96e | Wikipedia trill; C. P. E. Bach
    sign words | 45d013ab | Wikipedia tempo; Wikipedia musical terms
    sign pedal-line | f32333ce | Wikipedia sustain pedal; Wikipedia pedals
    sign pedal-line-bars | 7c942373 | Wikipedia sustain pedal; Wikipedia pedals
    solo altered | b6955dd5 | Wikipedia altered scale
    solo few | 078a4092 | Wikipedia improvisation
    solo fours | 88a56817 | trading, Columbia
    solo guide | 0adb3440 | Mulholland and Hojnacki
    solo motif | a2227374 | Mulholland and Hojnacki
    solo scale | 65de2139 | OMT chord scales
    solo tones | 30cf260d | OMT chord scales
    solo chorus | 08b533ea | copying, Jazzadvice; Wikipedia improvisation
    solo half | c8b745ae | copying, Jazzadvice; Wikipedia improvisation
    solo varied | cccb5ede | copying, Jazzadvice; Wikipedia improvisation
    style ballad | 2a1b09c9 | accompaniment, Omnes
    style beats | 1430a1f4 | accompaniment, Omnes
    style bossa | 99850ddd | Wikipedia bossa nova; Wikipedia clave
    style country | 7308d135 | Nathaniel School, country; Wikipedia walking bass
    style dub | 9142508a | Wikipedia reggae; Wikipedia one drop
    style eighths | e1f70f0a | accompaniment, Omnes
    style funk | e1f352f2 | Wikipedia funk; Manhattan Music, drum beats; none: the strokes of the right hand
    style gospel | a4e82999 | Tshepho, gospel bass; Wikipedia diminished seventh; none: the strokes of the right hand
    style halves | e64c19fe | Wikipedia drum beat; none: half notes in both hands, the chord of accompaniment, Omnes, held for a whole bar, struck twice
    style montuno | 167d17cf | Wikipedia guajeo; Salsa Timing
    style push | 6953dede | accompaniment, Omnes; Wikipedia tresillo
    style pushes | dad3efd2 | accompaniment, Omnes; Wikipedia tresillo
    style reggae | 95823994 | Wikipedia reggae; Wikipedia one drop
    style rolling | a15d9008 | accompaniment, Omnes; none: in sixteenths, there it stands in eighths
    style samba | 9405d51f | Wikipedia bossa nova; Wikipedia clave; MusicRadar, samba
    style shout | 27b523eb | Wikipedia shout; none: root and fifth in the left hand
    style shuffle | 1e7e1afa | OMT blues schemas; Manhattan Music, drum beats; none: the right hand on 2 and 4
    style six | d9570143 | six-eight, Tunable; OMT compound metre
    style soul | a05bdf76 | Manhattan Music, drum beats; none: the strokes of the right hand, and the bass drum after 3, there after 2
    style swing | ed14de8c | comping, Artissimo; OMT swing
    style tenths | 9580d4f5 | pianowithmelanie, tenth; none: the way up there has the ninth, too
    style threes | 80bf7fd6 | pianowithmelanie, tenth; none: in 3/4, there it stands in 4/4
    style walkingChords | 3d6632d2 | walking bass, Harmonikeys; comping, Artissimo; OMT swing
    style waltz | df0f2771 | Wikipedia waltz; Nathaniel School, country
    voicing close | 4edf095a | OMT chord symbols; OMT jazz voicings
    voicing drop2 | 1c5f40b5 | Wikipedia voicing
    voicing fourths | e4aaca1b | quartal voicings, Jazzify; Wikipedia quartal harmony
    voicing guide | 788cb400 | OMT jazz voicings; Mulholland and Hojnacki
    voicing left | 423e62ce | OMT chord symbols; OMT jazz voicings
    voicing open | acd709fc | Wikipedia voicing
    voicing position | 14850001 | OMT chord symbols; OMT jazz voicings
    voicing root | 482640f5 | OMT chord symbols; OMT jazz voicings
    voicing rootless | 94046586 | rootless voicings, Piano With Jonny; Mulholland and Hojnacki
    voicing shell | 18a118db | shell voicings, Jazz Piano Master
    voicing spread | 3e92ad5d | two-hand voicings, Learn Jazz Standards; Mulholland and Hojnacki
    voicing upper | 785ed749 | Wikipedia upper structure
    wall beat | eac3cf72 | Moyse, grouping; Bulletproof Musician, fast practice
    wall black | 4ce5cc0d | Golandsky Institute
    wall chords | 351ad475 | Stannard, fingering; none: that the hand lets go between two chords, there it is said of the hand in general
    wall common | 980f087f | OMT jazz voicings
    wall direction | 0482ef1b | Stannard, grouping
    wall fingers | 4701708e | Stannard, fourth finger; Stannard, fingering
    wall grouped | db7e401a | Moyse, grouping; Bulletproof Musician, fast practice
    wall guide, 2. Change something | b07450b6 | Stannard, grouping; Golandsky Institute
    wall guide, If it hurts | dded8198 | BAPAM health guide
    wall guide, Why it comes | b4487a6a | Stannard, speed
    wall joining | 75543b8e | Stannard, grouping
    wall leap | 46abc93f | Stannard, leaps
    wall octaves | 6e07faea | Stannard, fourth finger
    wall same | e8835ea6 | Stannard, fingering
    wall shake | 7b4045a7 | Taubman, basic principles
    wall together | e0f1840f | Melissa Harris, hands together
    wall turn | 09c8cc9a | Stannard, speed; Stannard, kinds of grouping
    wall wide | 25837491 | Stannard, grouping
    word Altered scale | 52234329 | Wikipedia altered scale
    word Bar | 446d15fe | OMT simple metre; OMT compound metre
    word Bass note | 27f05fb5 | OMT inversion
    word Beat | 9a95ec00 | OMT simple metre; OMT compound metre
    word Cadence | 0afcb0d5 | Wikipedia cadence
    word Chord | 12ed4260 | OMT triads
    word Clef | 182d3271 | Wikipedia clef
    word Dominant | 80f4fb3d | OMT scales
    word Dotted note | a77d12e5 | Wikipedia note value; OMT notating rhythm
    word Fingering | 1308e461 | Wikipedia fingering
    word Guide tones | 8f0e5b7e | Puget Sound jazz voicings
    word Half step | d2a2916b | Wikipedia semitone; OMT half steps
    word Interval | 47f897cd | OMT intervals
    word Key, as in C major | 8c9d43a2 | OMT scales
    word Leading note | 995c99c7 | OMT scales
    word Ledger line | ba11d8f8 | Wikipedia ledger line
    word Legato, staccato | bf9735ed | Wikipedia legato; Wikipedia staccato
    word Metre | f52535fe | OMT simple metre; OMT compound metre
    word Mode | 2741eb78 | OMT modes
    word Motif | c65a2eb9 | Wikipedia motif
    word Octave | e836a85c | OMT intervals
    word Pentatonic and blues scale | 050e36a2 | Wikipedia pentatonic scale; OMT blues scale
    word Polyrhythm | 06c2ffcc | Wikipedia polyrhythm
    word Position, inversion | 8f1da23a | OMT inversion
    word Progression | 57758a57 | OMT cadences
    word Quarter, eighth, sixteenth | 8c4d0df6 | Wikipedia note value; OMT notating rhythm
    word Rest | 474a8994 | OMT notating rhythm
    word Root | 7a8a35c9 | OMT triads
    word Scale | 64bde08b | OMT scales; OMT collections
    word Sharp ♯, flat ♭ and natural ♮ | 10195bce | Wikipedia accidental
    word Shell | 84545e5d | shell voicings, Jazz Piano Master
    word Signature | 8396da2c | Wikipedia key signature; OMT minor scales
    word Syncopation | 3787c116 | OMT other rhythm
    word Tenuto, portato | 3b500cac | Wikipedia tenuto; Wikipedia portato
    word Third, fifth, seventh, ninth | 3fc0428b | OMT intervals
    word Tie | a9eb1108 | OMT notating rhythm
    word Tonic | 35a11632 | OMT scales
    word Trading fours | 705db67c | trading, Columbia
    word Triad | bc52403d | OMT triads
    word Triplet | 143fe12c | OMT other rhythm
    word Tritone | 0d7947bb | OMT intervals
    word Voicing | e32edaf6 | Wikipedia voicing
    word Walking bass | 56d50d40 | Wikipedia walking bass
    """
}
