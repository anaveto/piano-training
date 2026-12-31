# Piano Training

Piano Training is an iPad app for people who learn or play the piano. The app shows or plays something, you play it on a digital piano connected to the iPad, and the app shows which notes were right and what was wrong with the others.

Its eighteen trainings go from the names of the keys to a recital.

![The home page: a large button "Automatic practice", below it the eighteen trainings and Repertoire on six cards, Reading, Listening, Theory, Technique, Making music and Pieces, and at the bottom the weakest area and the practice time of each of the past seven days](docs/pictures/home.png)

This page describes version 36 (December 2026). The results in the pictures are made up.

## What you need

- An iPad with iPadOS 18 or later.
- A digital piano or keyboard with MIDI, connected by Bluetooth or by cable. The exercises are made for 88 keys. An acoustic piano alone does not work. Without a keyboard you can open every page, and practise the questions that are answered by tapping.
- A Mac with Xcode 27. The app is not in the App Store: you [build it](#build) yourself. With a free Apple account you have to repeat this every 7 days; your progress stays.
- For Sight reading, Leaving notes out, Lead sheets, Finding mistakes, Fingering, Playing with others and Repertoire, files that are not in this repository, because part of the music is under copyright. You can [make them](docs/music-files.md) yourself, except those of Repertoire. Everything else works without them.

## The trainings

**Reading**

- **Sight reading** (needs music files). Short extracts of real pieces and songs that you have not seen before, in every key, with the metronome or at your own pace. What did not go well comes again until it is 95% right, for four tries at most. For beginners it starts with one hand and three notes.
- **Leaving notes out** (needs music files). Music that is too hard at sight, kept in time: bass, tune and one note of each chord stay.
- **Lead sheets** (needs music files). You play a tune with chord symbols and add an accompaniment of your own, from single bass notes to walking bass, at last to whole songs from memory.
- **Transposing at sight.** You read in one key and play in another, from tunes for five fingers to songs and hymns.

**Listening**

- **Notes and chords by ear.** The app plays a note, a few in a row, an interval, a chord, a scale, a bass line, a progression or a few bars of a real piece, and you find it.
- **Playing by ear.** The app plays a phrase of a tune, and after a count-off you play it back in the same beat, in every key. Notes, lengths, tempo and rests count. Later you play whole tunes from memory, with bass and chords of your own.
- **Transposing by ear.** You hear something in one key and play it in another.
- **Finding mistakes.** You hear a passage twice and say which one is wrong, where, and why.

**Theory**

- **Chord notation.** You play the chord of a symbol such as Cm7: 80 kinds, the most frequent first.
- **Progressions.** Chord sequences from songs, blues and jazz, in every key.
- **Keys, intervals, analysis.** Written questions, answered on the piano, up to chords in real pieces.

**Technique**

- **Scales and exercises.** Scales, arpeggios, chords, octaves, trills, leaps, finger patterns and pedal, in every key.
- **Fingering.** You find fingers for real passages and compare them with another way.
- **Rhythm.** Written rhythms for one hand or two, up to 7 against 5.

**Making music**

- **Improvisation.** You copy short ideas over chords, change them, and later play your own, at last over whole songs.
- **Playing with others.** The app sings or plays the other part. You follow, lead, and find your way back.

**Pieces**

- **Learn a piece.** Your own music, from a MusicXML file, a photo ([one more step](#build)) or notes that you enter. You learn it step by step, with its repeats as printed and a pause between movements, and the bars that go wrong become exercises.
- **Performing.** A piece, once to the end, as before listeners, first thing each day.

| ![Sight reading: the piano part of a song, green up to where it is played, the next songs below, and at the bottom the result of the one before, 100% right](docs/pictures/sight-reading.png) | ![Scales and exercises: a scale in D major with green and yellow notes and small arrows, the next scales below, and at the bottom the result, 82% right, with what was uneven](docs/pictures/technique.png) |
| --- | --- |
| **Sight reading.** The piano part of a song; the app plays the singer's melody. Green notes were right, yellow ones held too long by the pedal. | **Scales and exercises.** An arrow to the left means early, to the right late, *f* too loud. |

[All trainings in detail](docs/trainings.md)

## Automatic practice

After one tap the app leads you through the trainings.

- The first time, a training begins with a check-up of what you know.
- Each training has a few minutes a day, on your weakest area in it. Then come the bars that you added, and sight reading, playing by ear and improvisation for as long as you like.
- Each exercise begins with an ungraded practice round.
- Scales and exercises, rhythms and your pieces have to be perfect before they get faster. Elsewhere the difficulty changes so that you get 80 to 90% right.

| ![Notes and chords by ear: four chords on a staff, named I, V, vi, IV, and below them the word Correct](docs/pictures/question.png) | ![Statistics: a bar chart of the practice time of seven days in the colors of the trainings, and below it the total time, the days with practice and the days in a row](docs/pictures/statistics.png) |
| --- | --- |
| **Notes and chords by ear.** The app played four chords; the staff shows what was played. | **Statistics.** The practice time by day and training. |

[Automatic practice, check-ups and statistics in detail](docs/automatic-practice.md)

## Repertoire

This page needs files that are not here and cannot be made here. Without them you can still learn and print your own pieces.

- **Find.** 43,000 piano pieces with their level. The app suggests short ones for your weakest areas, or only from your own books.
- **Learn and print.** 2,200 of them have a score in the app.
- **My books.** A book that you have as a PDF opens by the titles of its pieces, to read, print and play.
- **What is this piece?** Play some of it or photograph a page, and the app looks for it.
- **Great performances.** Play after pianists in videos or in recordings that you add, and see where you differ.

| ![The page of a piece, Chopin's Prelude in E minor: its level to play and to read, what it trains, its status "Learning", buttons to work on it and to print it, and easier pieces of the same kind](docs/pictures/repertoire.png) | ![The print page: buttons for paper and size, a switch for fingerings, and the first page of the prelude as it will be printed](docs/pictures/print.png) |
| --- | --- |
| **A piece.** Level 5 is about grade 5 of the ABRSM exams. | **Print.** The same prelude, on A4. |

[Repertoire, levels and printing in detail](docs/repertoire.md)

## How it judges

- Green is right, yellow is not quite right, red is wrong or missing.
- A small sign beside a yellow or red note says why: early, late, too short, too long, missed, or which key was played instead. A tap shows by how much.
- What counts is the key, the moment and the length of the note, in Scales and exercises also evenness. Loudness counts only if you want it to.
- You can set how strict the app is.

[All signs and limits](docs/how-it-judges.md)

What you play stays on the iPad. The app goes online only to look up books and to find and open pieces and scores.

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
- Search of the settings (`Meaning.vectors`): made with `tools/make-meaning.py` from [potion-base-8M](https://huggingface.co/minishlab/potion-base-8M) of [Model2Vec](https://github.com/MinishLab/model2vec) by MinishLab, MIT License, itself made from [bge-base-en-v1.5](https://huggingface.co/BAAI/bge-base-en-v1.5) by BAAI, MIT License.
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
- Pieces for piano: [PDMX](https://github.com/pnlong/PDMX), of which only what is in the public domain or CC0 is taken, and masses by Palestrina from the corpus of [music21](https://github.com/cuthbertLab/music21).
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
- Scores of Repertoire: [first editions of Chopin](https://github.com/pl-wnifc/humdrum-chopin-first-editions) of the Chopin Institute, CC BY 4.0; [DCML](https://github.com/DCMLab), Lausanne, CC BY-NC-SA 4.0 where stated; encodings by [Craig Sapp](https://github.com/craigsapp), Stanford, part of them CC BY-NC-SA 4.0; the [Digital Interactive Mozart Edition](https://dme.mozarteum.at/movi/en), CC BY-NC-SA 4.0; [TROMPA](https://github.com/trompamusic-encodings), CC BY 4.0; and free files by users of MuseScore. The app names the source of each score.
- Great performances (`Performances.data`): the notes of recordings, written down by programs, from [PianoCoRe](https://zenodo.org/records/19186016) by Ilya Borovik, CC BY-NC-SA 4.0, which joins [ATEPP](https://github.com/tangjjbetsy/ATEPP) (CC BY 4.0), [Aria-MIDI](https://huggingface.co/datasets/loubb/aria-midi) (CC BY-NC-SA 4.0) and others; [PiJAMA](https://github.com/almostimplemented/PiJAMA), CC BY-NC 3.0; [PIAST](https://github.com/Hayeonbang/PIAST), CC BY-NC 4.0; and [MAJEPPA](https://huggingface.co/datasets/kkwsts/MAJEPPA-Dataset), mixed terms. The videos play in YouTube's own player. Names and order of songs and pianists come from [Deezer](https://developers.deezer.com). To switch between two playings at the same place is the idea of [trackswitch.js](https://github.com/audiolabs/trackswitch.js); to lay a playing on its score note by note is that of [parangonar](https://github.com/sildater/parangonar). No code of theirs is in the app.
- Notes of recordings that you add: the network of [Qiuqiang Kong and others](https://zenodo.org/records/4034264), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), in the CoreML form of [Harmonia](https://github.com/SimonChen026/Harmonia) by Simon Chen, MIT License; the steps before and after the network follow Harmonia.
- "What is this piece?" (`Identify.notes`): the notes of typed scores (DCML, PDMX, Humdrum and MEI collections) and of recordings ([Aria-MIDI](https://huggingface.co/datasets/loubb/aria-midi)); parts of them are under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
