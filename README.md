# Piano Training

Piano Training is an iPad app for people who learn or play the piano. It shows or plays something, you play it on a digital piano connected to the iPad, and it shows which notes were right and what was wrong with the others.

Its nineteen trainings go from key names to a recital. Repertoire helps you find and print pieces.

![The home page: a large button "Automatic practice", below it the nineteen trainings, Free play and Repertoire on six cards, Reading, Listening, Theory, Technique, Making music and Pieces, and at the bottom the weakest area and the practice time of each of the past seven days](docs/pictures/home.png)

This page describes version 39 (January 2027). The results in the pictures are made up.

## What you need

- An iPad with iPadOS 18 or later.
- A digital piano or keyboard with MIDI, connected by Bluetooth or cable. 25 keys are enough: what needs more [waits for a larger keyboard](docs/trainings.md#keyboards). An acoustic piano does not work. Without one you can only practise questions answered by tapping.
- A Mac with Xcode 27. The app is not in the App Store: you [build it](#build) yourself. With a free Apple account you repeat this every 7 days; your progress stays.
- For the trainings with real music and Repertoire, files that are not here, because part of the music is under copyright. You can [make most of them](docs/music-files.md).

## The trainings

**Reading**

- **Sight reading.** Short extracts of real pieces and songs, and whole pieces, new to you, in every key, with the metronome or at your own pace. What goes wrong comes again. Beginners start with one hand and three notes.
- **Leaving notes out.** Music too hard at sight, kept in time: bass, tune and one note of each chord stay.
- **Lead sheets.** You play a tune from chord symbols with your own accompaniment, at last whole songs from memory.
- **Transposing at sight.** You read in one key and play in another, from five-finger tunes to hymns.
- **Sight Reading Factory.** Its [site](https://www.sightreadingfactory.com), with your account: the middle pedal presses “Start”, the right one “Next”, the left one “Retry”.
- **Piano Marvel.** Its [site](https://pianomarvel.com), with your account: the library, lessons, graded pieces and the sight reading test hear your piano. The middle pedal plays and stops, the right one goes to the next piece, the left one plays again.

**Listening**

- **Notes and chords by ear.** The app plays notes, intervals, chords, scales, bass lines, progressions or bars of real pieces, and you find them.
- **Rapid fire by ear.** Five minutes of notes a tenth of a second long, answered at once: half a second after you let go of the right key the next one sounds. From C4–G4 to all keys and to chords.
- **Playing by ear.** The app plays a phrase of a tune, and you find it, at your own pace or in time. Later come whole tunes, with your own bass and chords.
- **Transposing by ear.** You hear something in one key and play it in another.
- **Finding mistakes.** You find the mistake in what you hear.

**Theory**

- **Chord notation.** You play the chord of a symbol such as Cm7: 80 kinds, the most frequent first.
- **Progressions.** From songs, blues and jazz, in every key.
- **Keys, intervals, analysis.** Written questions, answered on the piano, up to chords in real pieces.

**Technique**

- **Scales and exercises.** Scales, arpeggios, chords, octaves, trills, leaps, patterns and pedal, in every key, then in real pieces.
- **Fingering.** You find fingers for real passages, then see others.
- **Rhythm.** Rhythms for one hand or two, up to 7 against 5.

**Making music**

- **Improvisation.** You copy short ideas, change them, then play your own, at last over whole songs.
- **Playing with others.** The app sings or plays the other part; you follow or lead.
- **Free play.** The iPad sounds what you play and shows its notes and chords; the circle of fifths and four other charts open beside them.

**Pieces**

- **Great performances** (needs music files). Play after pianists on YouTube or your own recordings; see and hear where you differ.
- **Learn a piece.** Your own music, from a MusicXML file, a photo ([one more step](#build)) or notes you enter. Step by step, and bars that go wrong become exercises.
- **Performing.** A piece once, as before listeners.

| ![Sight reading: the piano part of a song, green up to where it is played, the next songs below, and at the bottom the result of the one before, 100% right](docs/pictures/sight-reading.png) | ![Scales and exercises: a scale in D major with green and yellow notes and small arrows, the next scales below, and at the bottom the result, 82% right, with what was uneven](docs/pictures/technique.png) |
| --- | --- |
| **Sight reading.** The piano part of a song; the app plays the melody. | **Scales and exercises.** An arrow to the left means early, to the right late, *f* too loud. |

[All trainings in detail](docs/trainings.md)

## Automatic practice

One tap, or the middle pedal, and the app leads you through the trainings.

- First, each training checks what you know.
- Technique, pieces, reading, improvising, listening, theory and rhythm take turns, in sessions of about five minutes. A weak field comes more often, and new things come day by day.
- Each exercise begins with an ungraded practice round.
- "Too easy" and "Too hard" beside everything change what comes next.
- Scales and exercises, rhythms and pieces must be perfect before they get faster. Elsewhere 80 to 90% should be right.
- "History" shows everything that was played, heard and asked, by day: to practise it again, to hear it, or to open the whole piece.

| ![Notes and chords by ear: the staff with the keys that were struck, all green, and below it the four chords, D, A, Bm, G, and 100% right](docs/pictures/question.png) | ![Statistics: a bar chart of the practice time of seven days in the colors of the trainings, and below it the total time, the days with practice and the days in a row](docs/pictures/statistics.png) |
| --- | --- |
| **Notes and chords by ear.** Four chords, and the keys that found them. | **Statistics.** The practice time by day and training. |

[Automatic practice in detail](docs/automatic-practice.md)

## Repertoire

Without [its files](#what-you-need) you can still learn and print your own pieces.

- **Find.** 43,700 piano pieces with their level. The app suggests short ones for your weakest areas.
- **Learn and print.** 2,270 have a score in the app.
- **My books.** A PDF of a book opens by the titles of its pieces, to read, print and play.
- **What is this piece?** Play or photograph some of it.

| ![The page of a piece, Chopin's Prelude in E minor: its level to play and to read, what it trains, its status "Learning", buttons to work on it and to print it, and easier pieces of the same kind](docs/pictures/repertoire.png) | ![The print page: buttons for paper and size, a switch for fingerings, and the first page of the prelude as it will be printed](docs/pictures/print.png) |
| --- | --- |
| **A piece.** Level 5 is about grade 5 of the ABRSM exams. | **Print.** The same prelude, on A4. |

[Repertoire, levels and printing in detail](docs/repertoire.md)

## How it judges

- Green is right, yellow not quite, red wrong or missing.
- A small sign beside a yellow or red note says why: early, late, short, long, missed, or the key played instead. A tap shows by how much.
- Key, moment and length of a note count, in Scales and exercises also evenness, loudness only if you want.
- You set how strict the app is.

[All signs and limits](docs/how-it-judges.md)

What you play stays on the iPad. The app goes online only for books, pieces, scores and YouTube.

## For builders

### Build

Needs Xcode 27 and an iPad with iPadOS 18 or later.

1. Run `tools/verovio/make.sh`. It builds [Verovio](https://www.verovio.org), which engraves the sheet music, into `Verovio/`. This takes about 2 minutes.
2. If you have [music files](docs/music-files.md), put them into `PianoTraining/`.
3. Open `PianoTraining.xcodeproj`, choose your team and a bundle identifier of your own, and run.

To let Learn a piece read photos of sheet music, run `tools/photo-reader/make.sh` before step 3. It needs Rust and takes some minutes the first time. It writes a library into `PhotoScore/` and its models (160 MB) into `PianoTraining/`. Without it the app runs, but Learn a piece has no camera and no photos.

To let Great performances take in recordings of your own, run `tools/note-writer/make.sh` before step 3. It loads the network that writes down the notes of piano sound (75 MB) into `PianoTraining/`. Without it the app runs, but has no "Add a recording".

### Exercises

The music for Sight reading and Lead sheets and the files of Repertoire are not in this repository: part of them is under copyright. Without them the app runs, Sight reading says "No exercises", the home page has no Lead sheets, no Finding mistakes and no Repertoire, the melodies of Playing by ear are made up instead of cut from real tunes, and Pieces have no ready scores. [docs/music-files.md](docs/music-files.md) says which files the app takes. For Sight reading, Lead sheets and the ready scores there are tools that make them from your own MusicXML files, for Repertoire there are none here.

### Tests

`tools/test.sh OUTPUT_DIR TEST...` runs the tests of the app's pages in the iPad simulator, with a simulated piano. `tools/check-*.swift` check the rules on the Mac. [docs/tests.md](docs/tests.md) says more, also about the logs that the app writes.

### What holds here

What the app is held to, with the last value (2 January 2027). A change that touches a line measures it again; a line that is not met names the work that has taken it.

- **Rules are right:** every rule test passes; `tools/rules.sh OUTPUT_DIR`, after version 39.15: 3,543 passed, 0 failed, met.
- **The tests notice a fault:** each one put into a new line of a rule is found; of 150 put in all over the app 90 are found ([docs/faults-found.tsv](docs/faults-found.tsv)), tests for the rest are being written, not met: taken by `unit tests`.
- **What is played as written is right:** every passage for Sight reading with a trill or a grace note, in free tempo and in time: 0 and 3 of 7,562 marked wrong, not met: taken by `mac queue`.
- **Every word is whole,** in windows from 375 points and with every text size; the page tests read each word as it is drawn, `tools/test.sh OUTPUT_DIR PageTests`: in version 36.9 cut in the line over the music and the names of what is learned, mended since and to be run on 39, not met: taken by `mac queue`.
- **Nothing lies on anything else or over the edge:** the same page tests: met.
- **It answers at once:** no touch keeps it busy for 0.4 seconds or more; `StillTests` among the page tests: 14 places in version 36.8, the longest 0.8 seconds, not met: taken by `mac queue`.
- **The same code gives the same result:** draws, clock and files of a test are its own ([docs/tests.md](docs/tests.md)); a test that passes only the second time is mended: one of the page tests of version 36.9, not met: taken by `unit tests`.
- **Nothing of others in here:** no music under copyright, no practice records; what the app needs and this repository leaves out stands in [docs/music-files.md](docs/music-files.md): met.

### Releases

[docs/release.md](docs/release.md) lists what to update on this page with each version, and how to make its pictures.

## Credits and licenses

**This project is in the public domain** ([LICENSE](LICENSE)). Anyone may use, change, share and sell it, for any purpose, without asking and without naming anyone.

What others made keeps its own license and is named here. An app that is built with the photo reader may be passed on only as AGPL-3.0 asks, with its source; without the photo reader that does not apply.

In this repository or in the app that it builds:

- Voice (the singer of a song): [VocalSet](https://zenodo.org/records/1442513) by Julia Wilkins, Prem Seetharaman, Alison Wahl and Bryan Pardo, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); changed: three long tones of one singer moved to a note every three half steps, and looped (`tools/make-voice.py`).
- Piano: [Salamander Grand Piano V3](https://archive.org/details/SalamanderGrandPianoV3) by Alexander Holm, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/); one velocity layer, cut and levelled.
- Metronome (`Tick.wav`, `Between.wav`; `ClickOnBeat.wav` and `ClickBetween.wav`, which are not free and not here, take the place of this mechanical pair where they are): cut from [Sound Classic Metronome 96](https://commons.wikimedia.org/wiki/File:Sound_Classic_Metronome_96.ogg) by Olga Ernst, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/); the two files are under the same license.
- Metronome sounds `KDM3Beat.wav`, `KDM3Sub.wav`, `MarvelBeat.wav`, `MarvelSub.wav`, `WoodBeat.wav`, `WoodSub.wav`, `BeepBeat.wav`, `BeepSub.wav`: synthesised by `tools/make-metronomes.py` from measured resonances of the two metronomes in `metronomes.wav` (Korg KDM-3 and Piano Marvel); they contain no recording and are own work in the public domain ([Unlicense](LICENSE)).
- Drums (`Drums.sf2`): made by `tools/make-drums.py` from sines and noise, no recordings. Their patterns follow counts in the [Groove MIDI Dataset](https://magenta.tensorflow.org/datasets/groove) by Google LLC, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- Drums, bass, violin, cello and flute of the partners (`Band.sf2`, made by `tools/cut-band.py`, not in this repository): the drums from [Virtuosity Drums](https://github.com/sfzinstruments/virtuosity_drums) (CC0), the violin from [VSCO 2 Community Edition](https://github.com/sgossner/VSCO-2-CE) (CC0), the cello from [Sonatina Symphonic Orchestra](https://github.com/peastman/sso) by Mattias Westlund, [CC Sampling Plus 1.0](https://creativecommons.org/licenses/sampling+/1.0/), bass and flute from [MuseScore General](https://ftp.osuosl.org/pub/musescore/soundfont/MuseScore_General/) by S. Christian Collins and Frank Wen, MIT; cut, levelled and looped.
- Applause and coughs (`Applause.m4a`, `Cough1.m4a`, `Cough2.m4a`): cut from recordings by [Amada44](https://commons.wikimedia.org/wiki/File:Sound_Effects_-_Applause_after_a_concert.ogg) (CC0), [stilgar](https://commons.wikimedia.org/wiki/File:Man_coughing.ogg) (public domain) and [Ashe Kirk](https://commons.wikimedia.org/wiki/File:Woman_coughing_three_times.wav) (CC0).
- Sheet music: [Verovio](https://github.com/rism-digital/verovio) by RISM Digital Center, LGPL-3.0. The app links it as a static library; with this repository and `tools/verovio/make.sh` you can build the app with another version of it.
- Photo reader: uses homr (https://github.com/liebharc/homr), licensed under AGPL-3.0, through its Rust port [homr-rs](https://github.com/pzfreo/homr-rs), AGPL-3.0; its models are under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). `tools/photo-reader` is under AGPL-3.0 too.
- Search of the settings (`Meaning.vectors`): made with `tools/make-meaning.py` and the searches in `Meaning.words` from [potion-base-8M](https://huggingface.co/minishlab/potion-base-8M) of [Model2Vec](https://github.com/MinishLab/model2vec) by MinishLab, MIT License, itself made from [bge-base-en-v1.5](https://huggingface.co/BAAI/bge-base-en-v1.5) by BAAI, MIT License.
- Music font: Bravura by Steinberg, SIL Open Font License (`PianoTraining/Bravura-OFL.txt`).
- Type on printed pages: Libre Bodoni, SIL Open Font License (`PianoTraining/LibreBodoni-OFL.txt`).
- Fingers (`PianoTraining/Fingers.swift`, `PianoTraining/Fingers-v1.bin`): after [auto-fingering](https://github.com/sunstrikes/auto-fingering) by sunstrikes, Apache License 2.0, with its model of printed fingers from Mutopia (CC0), [RANOTE](https://ranote.zzxxccvv.com/en/about/sources) (CC BY 4.0) and PDMX (CC BY 4.0); ten of its weights after [PianoMotion Studio](https://github.com/shafranek-js/pianomotion-studio) by shafranek-js, MIT with attribution. Notices: `PianoTraining/Fingers-LICENSE.txt`.
- The partner that follows (`PianoTraining/OthersRun.swift`): after the rule of [ACCompanion](https://github.com/CPJKU/accompanion) by the Institute of Computational Perception, Johannes Kepler University Linz, Apache-2.0; changed and written anew in Swift.
- Voicings (`PianoTraining/Voicing.swift`): after the voicing dictionary of [tonal](https://github.com/tonaljs/tonal) by Felix Roos, MIT (`PianoTraining/Voicing-MIT.txt`).
- Frequencies of chords (`PianoTraining/ChordOrder.swift`) and progressions (`PianoTraining/Harmony.swift`), counted from:
  - [Chordonomicon](https://huggingface.co/datasets/Musictheory94/Chordonomicon) (arXiv 2410.22046), CC BY-NC 4.0
  - the Real Book statistics of [ChoCo](https://github.com/smashub/choco)
  - the [iRealPro Corpus of Jazz Standards](https://zenodo.org/records/3546040) by Daniel Shanahan and Yuri Broze, CC BY 4.0
- Pictures on this page: made in the simulator, with made-up practice. The songs in the picture of Sight reading are by Franz Schubert, Robert Schumann and Clara Schumann, from the OpenScore Lieder Corpus, CC0. Chopin's prelude is from the [first editions of the Chopin Institute](https://github.com/pl-wnifc/humdrum-chopin-first-editions), CC BY 4.0.

In the author's own copy of the app only; the files are not in this repository:

- Songs with their singer's line: [OpenScore Lieder Corpus](https://github.com/OpenScore/Lieder), CC0.
- Pieces for piano: [PDMX](https://github.com/pnlong/PDMX), of which only what is in the public domain or CC0 is taken.
- Hymns and chorales: [Open Hymnal Project](http://openhymnal.org), public domain; [Bach_chorale_FB](https://github.com/juyaolongpaul/Bach_chorale_FB) by Yaolong Ju and others, CC BY 4.0.
- Playing with others: the songs, hymns and chorales above, pieces for four hands and duets from PDMX, and the bar times of nine recordings of *Winterreise* from the [Schubert Winterreise Dataset](https://zenodo.org/records/10839767) by Christof Weiß and others, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/).
- Tunes of Lead sheets: [OpenEWLD](https://github.com/00sapo/OpenEWLD), lead sheets in the public domain; and jazz standards, taken where their chords are those of the iRealPro Corpus (above), from:
  - users of [MuseScore](https://musescore.com), who typed them; from them and PDMX also songs for progressions that few others have
  - [OpenBook](https://github.com/veltzer/openbook) by its contributors, MIT, part of it from Wikifonia
  - [PSjazzEval](https://github.com/florento/PSjazzEval), CC BY 4.0
  - [JAZZMUS](https://huggingface.co/datasets/PRAIG/JAZZMUS), University of Alicante, CC BY-NC 4.0
  - the [Omnibook](https://homepages.loria.fr/evincent/omnibook/) of Inria and Ircam, CC BY-NC-SA 2.0
  - [Sheet Sage](https://github.com/chrisdonahue/sheetsage), from Hooktheory, CC BY-NC-SA 3.0
  - [PDMX](https://github.com/pnlong/PDMX), CC0 or public domain by its uploaders
- Which of them are swing: the names of styles in [JazzStandards](https://github.com/mikeoliphant/JazzStandards).
- Scores of Repertoire: [first editions of Chopin](https://github.com/pl-wnifc/humdrum-chopin-first-editions) of the Chopin Institute, CC BY 4.0; [DCML](https://github.com/DCMLab), Lausanne, CC BY-NC-SA 4.0 where stated; encodings by [Craig Sapp](https://github.com/craigsapp), Stanford, part of them CC BY-NC-SA 4.0; preludes of the Well-Tempered Clavier from [When in Rome](https://github.com/MarkGotham/When-in-Rome) and with the staves of [Knute Snortum's edition](https://github.com/ksnortum/bach-well-tempered-2), both CC BY-SA 4.0, and from [ASAP](https://github.com/fosfrancesco/asap-dataset), CC BY-NC-SA 4.0; the [Digital Interactive Mozart Edition](https://dme.mozarteum.at/movi/en), CC BY-NC-SA 4.0; [TROMPA](https://github.com/trompamusic-encodings), CC BY 4.0; and free files by users of MuseScore. The app names the source of each score.
- Great performances (`Performances.data`): the notes of recordings, written down by programs, from [PianoCoRe](https://zenodo.org/records/19186016) by Ilya Borovik, CC BY-NC-SA 4.0, which joins [ATEPP](https://github.com/tangjjbetsy/ATEPP) (CC BY 4.0), [Aria-MIDI](https://huggingface.co/datasets/loubb/aria-midi) (CC BY-NC-SA 4.0) and others; [PiJAMA](https://github.com/almostimplemented/PiJAMA), CC BY-NC 3.0; [PIAST](https://github.com/Hayeonbang/PIAST), CC BY-NC 4.0; and [MAJEPPA](https://huggingface.co/datasets/kkwsts/MAJEPPA-Dataset), mixed terms. The videos play in YouTube's own player. Names and order of songs and pianists come from [Deezer](https://developers.deezer.com). To switch between two playings at the same place is the idea of [trackswitch.js](https://github.com/audiolabs/trackswitch.js); to lay a playing on its score note by note is that of [parangonar](https://github.com/sildater/parangonar). No code of theirs is in the app.
- Notes of recordings that you add: the network of [Qiuqiang Kong and others](https://zenodo.org/records/4034264), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), in the CoreML form of [Harmonia](https://github.com/SimonChen026/Harmonia) by Simon Chen, MIT License; the steps before and after the network follow Harmonia.
- "What is this piece?" (`Identify.notes`): the notes of typed scores (DCML, PDMX, Humdrum and MEI collections) and of recordings ([Aria-MIDI](https://huggingface.co/datasets/loubb/aria-midi)); parts of them are under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
