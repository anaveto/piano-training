# Piano Training

Piano Training is an iPad app for people who learn or play the piano. The iPad is connected to a digital piano. The app shows or plays something, you play it on the piano, and the app shows which notes were right and what was wrong with the others.

Its eleven trainings cover reading music, rhythm, playing by ear, chords and harmony, technique, improvisation, and difficult bars of your own pieces. "Automatic practice" starts each day with what you are weakest at. Beginners can start with the names of the keys.

![The home page: a large button "Automatic practice", below it the eleven trainings in four columns, Reading, Ear, Harmony and Playing, and at the bottom the practice time of today and of the past seven days](docs/pictures/home.png)

This page describes version 33 (December 2026). The practice times and results in the pictures are made up.

## What you need

- An iPad with iPadOS 18 or later.
- A digital piano or keyboard with MIDI, connected by Bluetooth or by cable. MIDI tells the app which key was pressed, when and how hard. The exercises are made for 88 keys. The app does not listen through a microphone, so an acoustic piano alone does not work.
- A Mac with Xcode 27. The app is not in the App Store: you [build it](#build) and put it on the iPad yourself. A free Apple account is enough, but then you have to install the app again every 7 days. Your progress stays.
- For two trainings, Sight reading and Lead sheets, music files that you make yourself, which takes some work: see [Music files](docs/music-files.md). They are not in this repository, because part of the music is under copyright.

## The trainings

**Reading**

- **Sight reading** (needs music files). Short extracts of real pieces that you have not seen before, in every key. For beginners it starts with one hand and three notes. You play with the metronome, or the music waits for you.
- **Rhythm.** Written rhythms for one hand or two, from quarter notes to clave patterns and 7 against 5.

**Ear**

- **Ear.** Single notes: the app plays one, or several in a row, and you find them.
- **Playing by ear.** Everything beyond single notes: intervals, chords, scales, bass lines, chord progressions, phrases of tunes, and two voices at once.

**Harmony**

- **Chord notation.** The app shows a chord symbol, such as Cm7, and you play the chord. There are 80 kinds, the most frequent first.
- **Progressions.** Chord sequences from songs, blues and jazz, in every key and in time.
- **Lead sheets** (needs music files). You play a tune with chord symbols and add an accompaniment of your own, from single bass notes to stride and walking bass.
- **Theory.** Written questions, answered on the piano, from the names of the keys to figured bass.

**Playing**

- **Technique.** Scales, arpeggios, chords, octaves, trills, leaps, finger patterns and pedal, in every key.
- **Pieces.** Your own music, from a file, from notes that you enter, or from a photo (which needs one more step in the build). Choose the bars that go wrong, and they become an exercise in every key.
- **Improvisation.** The app plays bass and chords, and you make up a line over them, first with two notes, later with whole scales.

| ![Sight reading: a line of music with green and yellow notes and small signs beside the yellow ones, the next lines below, and at the bottom the result, 93% right](docs/pictures/sight-reading.png) | ![Technique: a scale in G major with green and yellow notes and small arrows, the next scales below, and at the bottom the result, 77% right, with what was uneven](docs/pictures/technique.png) |
| --- | --- |
| **Sight reading.** The top line has been played. Green notes were right; the yellow ones were held too long by the pedal. The app plays the singer's melody, the pianist the piano part, here a whole step higher than written. Both are options. | **Technique.** An arrow to the left means early, to the right late, *f* too loud. The text at the bottom says what was uneven. "The wall" is the first tempo with mistakes, today 108 beats a minute. |

[All trainings in detail](docs/trainings.md)

## Automatic practice

One tap on the home page, and the app leads you through the trainings.

- The first time, a training begins with a short check-up of what you know already.
- Your weakest area comes first, for a few minutes, then the next one.
- A new exercise begins with a practice round, which is not graded.
- Technique, rhythms and the bars of your pieces have to be perfect before they get faster. In the other trainings the difficulty changes so that you get 80 to 90 % right.
- The middle pedal, another one that you choose, or a button on the screen starts and pauses.

You can also open any training yourself.

| ![Playing by ear: four chords on a staff, named I, V, vi, IV, and below them the word Correct](docs/pictures/question.png) | ![Statistics: a bar chart of the practice time of seven days in the colors of the trainings, and below it the total time, the days with practice and the days in a row](docs/pictures/statistics.png) |
| --- | --- |
| **Playing by ear.** The app played four chords. Each one appeared on the staff when it was played correctly. | **Statistics.** The practice time of each day, in the colors of the trainings. |

[Automatic practice, check-ups and statistics in detail](docs/automatic-practice.md)

## How it judges

- Green is right, yellow is not quite right, red is wrong or missing.
- A small sign beside a yellow or red note says why: early, late, too short, too long, missed, or which key was played instead. Tap it, and it says by how much.
- What counts is the key, the moment, and how long the note sounds. In Technique the notes also have to be even, in time and in loudness.
- You can set how strict the app is.

[All signs and limits](docs/how-it-judges.md)

What you play stays on the iPad: the app sends nothing to the internet.

## For builders

### Build

Needs Xcode 27 and an iPad with iPadOS 18 or later.

1. Run `tools/verovio/make.sh`. It builds [Verovio](https://www.verovio.org), which engraves the sheet music, into `Verovio/`. This takes about 2 minutes.
2. If you have [music files](docs/music-files.md), put them into `PianoTraining/`.
3. Open `PianoTraining.xcodeproj`, choose your team and a bundle identifier of your own, and run.

To let Pieces read photos of sheet music, run `tools/photo-reader/make.sh` before step 3. It needs Rust and takes some minutes the first time. It writes a library into `PhotoScore/` and its models (160 MB) into `PianoTraining/`. Without it the app runs, but Pieces have no camera and no photos.

### Exercises

The music for Sight reading and Lead sheets is not in this repository: part of it is under copyright. Without it the app runs, Sight reading says "No exercises", the home page has no Lead sheets, the melodies of Playing by ear are made up instead of cut from real tunes, and Pieces have no ready scores. [docs/music-files.md](docs/music-files.md) says which files the app takes and which tools make them from your own MusicXML files.

### Tests

`tools/test.sh OUTPUT_DIR TEST...` runs the tests of the app's pages in the iPad simulator, with a simulated piano. `tools/check-*.swift` check the rules on the Mac. [docs/tests.md](docs/tests.md) says more, also about the logs that the app writes.

### Releases

[docs/release.md](docs/release.md) lists what to update on this page with each version, and how to make its pictures.

## Credits and licenses

In this repository or in the app that it builds:

- Piano: [Salamander Grand Piano V3](https://archive.org/details/SalamanderGrandPianoV3) by Alexander Holm, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/); one velocity layer, cut and levelled.
- Metronome (`Tick.wav`, `Tock.wav`, `Between.wav`): cut from [Sound Classic Metronome 96](https://commons.wikimedia.org/wiki/File:Sound_Classic_Metronome_96.ogg) by Olga Ernst, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/); the three files are under the same license.
- Sheet music: [Verovio](https://github.com/rism-digital/verovio) by RISM Digital Center, LGPL-3.0. The app links it as a static library; with this repository and `tools/verovio/make.sh` you can build the app with another version of it.
- Photo reader: uses homr (https://github.com/liebharc/homr), licensed under AGPL-3.0, through its Rust port [homr-rs](https://github.com/pzfreo/homr-rs), AGPL-3.0; its models are under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). `tools/photo-reader` is under AGPL-3.0 too.
- Music font: Bravura by Steinberg, SIL Open Font License (`PianoTraining/Bravura-OFL.txt`).
- Type on printed pages: Libre Bodoni, SIL Open Font License (`PianoTraining/LibreBodoni-OFL.txt`).
- Voicings (`PianoTraining/Voicing.swift`): after the voicing dictionary of [tonal](https://github.com/tonaljs/tonal), MIT.
- Frequencies of chords (`PianoTraining/ChordOrder.swift`) and progressions (`PianoTraining/Harmony.swift`), counted from:
  - [Chordonomicon](https://huggingface.co/datasets/Musictheory94/Chordonomicon) (arXiv 2410.22046), CC BY-NC 4.0
  - the Real Book statistics of [ChoCo](https://github.com/smashub/choco)
  - the [iRealPro Corpus of Jazz Standards](https://zenodo.org/records/3546040) by Daniel Shanahan and Yuri Broze, CC BY 4.0
- Pictures on this page: made in the simulator, with made-up practice. The songs in the picture of Sight reading are by Louise Reichardt, George Butterworth and Ernest Chausson, from the OpenScore Lieder Corpus, CC0.

In the author's own copy of the app only; the files are not in this repository:

- Songs with their singer's line: [OpenScore Lieder Corpus](https://github.com/OpenScore/Lieder), CC0.
- Pieces for piano: [PDMX](https://github.com/pnlong/PDMX), of which only what is in the public domain or CC0 is taken, and masses by Palestrina from the corpus of [music21](https://github.com/cuthbertLab/music21).
- Hymns and chorales: [Open Hymnal Project](http://openhymnal.org), public domain; [Bach_chorale_FB](https://github.com/juyaolongpaul/Bach_chorale_FB) by Yaolong Ju and others, CC BY 4.0.
- Tunes of Lead sheets: [OpenEWLD](https://github.com/00sapo/OpenEWLD), lead sheets in the public domain; and jazz standards typed by users of [MuseScore](https://musescore.com), taken where their chords are those of the iRealPro Corpus (above).
- "What is this piece?" (`Identify.notes`): the notes of typed scores (DCML, PDMX, Humdrum and MEI collections) and of recordings ([Aria-MIDI](https://huggingface.co/datasets/loubb/aria-midi)); parts of them are under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
