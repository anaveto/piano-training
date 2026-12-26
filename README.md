# Piano Training

An iPad app for practice at a MIDI keyboard, over Bluetooth or USB. It has eleven trainings:

- **Ear**: the app plays a note or a sequence, and you play it back.
- **Playing by ear**: the app plays something, and you play it back, in every key: intervals up, down and together; degrees of the scale after a cadence; 26 kinds of chords with their inversions; bass lines; progressions; and phrases of tunes in 12 levels. The first note stands on the staff, the others appear as you find them. The middle pedal plays it again.
- **Chord notation**: the app shows a chord symbol, and you play the chord. It knows 80 kinds of chords on 12 roots, with inversions, other bass notes and other ways of writing: 2,508 chords in order of how often they are written.
- **Progressions**: the 54 most frequent chord progressions of songs, blues and jazz, in every key and in time, with nine voicings: close, open, shell, guide tones, rootless, fourths, drop 2 and others. You read them from notes, from chord symbols or from numerals; without notes, each chord appears on the staff after its beat, and any octave is right. The app can play the bass and can play each one to you first.
- **Lead sheets**: eight bars of a tune with chord symbols, in every key and in time. You play the tune with bass notes, chords, shells or rootless chords in the left hand, or with chords under it in the right hand, or you accompany the tune that the app plays. The notes of the chords appear when you play them. Tempo and difficulty follow what is right.
- **Theory**: written questions, answered on the keys in every key: key signatures, intervals above and below a note, degrees, Roman numerals with secondary dominants and augmented sixths, scales and modes, cadences, guide tones and tritone substitutes, figured bass, notes far above and below the staves, the alto, tenor and soprano clefs, and tunes that need chords, where every chord that fits the notes is right.
- **Improvisation**: the app plays bass and chords, and you play over them: with the notes of each chord, with its scale, from third or seventh to third or seventh, in turn with the app every four bars, or with a short motif that you carry through. All 54 progressions, in every key. A keyboard on the page shows the notes that fit; the app says how many of yours did, and gives no marks for taste.
- **Sight reading**: sheet music with a metronome: extracts from real pieces, or exercises, in every key. You choose styles, composers, collections and difficulties, or everything. Each note turns green, yellow or red by its key, its beat and its length. Options, each a switch: bars that disappear before you play them, a silent look at the music, bars without the metronome, swing, another key than written, and one hand with the app at the other one. In songs the app plays the singer. Hymns and chorales come on two staves, then on three and four, at last with alto and tenor clefs. After each exercise the app can say how the dynamics, the melody above the rest and the pedal were, or count them. In a break you can hear each exercise as you played it and as it is written.
- **Rhythm**: rhythms to read, or to echo by ear, with one hand or two, on any key or on notes in every key. 39 kinds from quarter notes to clave patterns, uneven and changing metres, metres of your own, and any 1 to 24 notes of one hand against 1 to 24 of the other. Each stroke is judged by its exact moment, and the app says how early or late you are.
- **Technique**: scales, modes, pentatonics, arpeggios, seventh and ninth chords in every key, as runs, chords, broken chords, octaves, thirds, fourths, sixths, trills, turns, tremolo, leaps or locked hands; the first 30 finger patterns of Hanon and patterns of your own; and left-hand patterns over chord changes, from Alberti bass to stride and walking bass. Hands alone, together, contrary or crossed, or with chords in the left hand; 1 to 9 notes to a beat, dotted, swung or repeated; each hand with a touch and a loudness of its own; with fingerings. The judge is strict: each note is compared with its neighbours, and a note that is early, late, too loud or too soft is marked. After each exercise the app names what was uneven, such as “4th of 4 early by 18 ms” or “2 beats uneven”, also where the notes were on the metronome as a whole. “Push the speed” begins slowly and goes faster after each clean time, until the first mistake: that is the limit of the day. Then it goes back before the limit for one or two clean times, and the exercise is put away until the next day. The app keeps the fastest clean tempo. In its automatic mode the tempo follows how well you play, and the groups (scales, arpeggios, chords, octaves, double notes, fingers, left hand) take turns from day to day.
- **Pieces**: your own music. A photo, a screenshot, a MusicXML file, or notes written by hand with the keys become a piece in the app. The app reads a picture by itself, on the iPad, and shows the picture above and its reading below: every note can be changed before you confirm. Play a piece with the metronome, as strictly judged as Technique and with its “Push the speed”, or in free tempo, where the music waits for you, and hear it. The app shows the bars that go wrong again and again. Choose the bars that trip you up, and they become an exercise in all 15 keys, slow at first and faster with each good round. Once it is known in its own key it also comes by heart: more of its notes are hidden each time, until all are. The theme of a passage can also become an exercise for both hands, one or two octaves apart. The app names what makes the chosen bars hard, such as thirds or broken octaves, and opens the exercise of Technique for it. The options of Sight reading are here too.

**Dynamics** belong to Technique, Pieces and Sight reading: one level from pp to ff, crescendos and diminuendos over the whole exercise or over 2, 4 or 8 beats, waves, loud and soft in turn, or one hand louder. The app writes the signs into the notes, also where the music has none, and says whether the level was right and the change large enough. What goes wrong comes again soon, what goes well after some days. How loud each level is on your piano, and how strict the app is, can be set.

**Automatic practice** leads through all of them after one tap. It takes the training that needs work most, stays with it for some minutes until its aim is reached, and goes on to the next one by itself. New and harder things come while more than 90 % of the answers are right, easier ones below 80 %. The middle pedal pauses.

**Skills** shows what the notes and answers say about you: ledger lines, leaps, accidentals, each interval and kind of chord, each hand, each note value and more, with a share of right ones and its margin. The home screen names what needs attention: what is clearly weaker than the rest, what fell in the past week, and what does not move. The automatic modes then ask more of it. A **check-up** at the very start of a training finds in a few minutes where to begin, and can be done again at any time.

In the automatic mode of a single training the app chooses what comes next: new items one by one, the most frequent or easiest first, each asked again at growing distances until it is known. The home screen shows the time spent on each training today, against a daily target, and over the past 7 days. In Sight reading the level of an extract also follows your own results: whether leaps, accidentals or other things are harder or easier for you than for most. The statistics show the level that you read, day by day. Nearly every number can be changed in the app. Every answer and every note played is written to a file on the iPad, one for each day (`PianoTraining/NoteLog.swift`).

## Build

Needs Xcode 27 and an iPad with iPadOS 18 or later.

1. Run `tools/verovio/make.sh`. It builds [Verovio](https://www.verovio.org), which engraves the sheet music, into `Verovio/`. This takes about 2 minutes.
2. Open `PianoTraining.xcodeproj`, choose your team and a bundle identifier of your own, and run.

Pieces read pictures only with a reader that is built apart: run `tools/photo-reader/make.sh`. It needs Rust and takes some minutes the first time. It writes the library into `PhotoScore/` and the models (160 MB) into `PianoTraining/`. Without it the app runs, and Pieces have no camera and no photos.

## Exercises

Sight reading uses files that are not in this repository. Without them the app runs, and sight reading says "No exercises". It takes two kinds, each by itself or both together, in `PianoTraining/`:

- `NAME.scores`: extracts of at most four bars from real pieces. A file holds each extract once, as MusicXML, with its level (1 to 10) in every key. The app moves it to the key that is asked for and engraves it. `tools/sight-reading/make-extracts.py` makes the file from your own MusicXML files. It leaves out every extract that does not read back note for note in all 15 keys of its mode. Songs keep the singer's notes for the app to play. Music for four voices (hymns, chorales) comes on two staves and, set by the app, on three and four, also with alto and tenor clefs; `tools/sight-reading/parts.py` prepares it.
- `Bach-2.bank` to `Bach-10.bank`: exercises of a book under copyright (BachScholar, "Sight-Reading & Harmony"), one file for each grade. `tools/sight-reading/make-bank.py` makes them from your own MusicXML files, one for each exercise, engraved in every key.

Lead sheets needs a file `NAME.leads`, also in `PianoTraining/`: eight or four bars of tunes with their chord symbols, each chord by its place in the key. `tools/sight-reading/make-leads.py` makes it from MusicXML files. Without one the home screen has no Lead sheets, and the melodies of Playing by ear are made up instead of cut from the tunes.

Pieces can open two collections of ready scores, `PianoTraining/Own.pieces` ("My scores") and `PianoTraining/Studies.pieces` ("Studies", by composer): `tools/make-pieces.py` makes them from MusicXML files.

## Tests

- `tools/test.sh OUTPUT_DIR TEST...` runs the interface tests in the iPad simulator, with `tools/fakepiano.swift` as the keyboard. The sight reading tests need the exercise files.
- `tools/check-*.swift` check the rules on the Mac; the first lines of each file say how to run it.

## Credits

- Piano: [Salamander Grand Piano V3](https://archive.org/details/SalamanderGrandPianoV3) by Alexander Holm, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/); one velocity layer, cut and levelled.
- Metronome (`Tick.wav`, `Tock.wav`): cut from [Sound Classic Metronome 96](https://commons.wikimedia.org/wiki/File:Sound_Classic_Metronome_96.ogg) by Olga Ernst, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/); the two files are under the same license.
- Sheet music: [Verovio](https://github.com/rism-digital/verovio) by RISM Digital Center, LGPL-3.0. The app links it as a static library; with this repository and `tools/verovio/make.sh` you can build the app with another version of it.
- Reader of pictures: uses homr (https://github.com/liebharc/homr), licensed under AGPL-3.0, through its Rust port [homr-rs](https://github.com/pzfreo/homr-rs), AGPL-3.0; its models are under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). `tools/photo-reader` is under AGPL-3.0 too.
- Music font: Bravura by Steinberg, SIL Open Font License (`PianoTraining/Bravura-OFL.txt`).
- Tunes of Lead sheets, in the author's own app: [OpenEWLD](https://github.com/00sapo/OpenEWLD), lead sheets in the public domain; and jazz standards typed by users of [MuseScore](https://musescore.com), taken where their chords are those of the iRealPro Corpus (above). The files are not in this repository.
- Songs with their singer's line, in the author's own app: [OpenScore Lieder Corpus](https://github.com/OpenScore/Lieder), CC0. The file is not in this repository.
- Hymns and chorales, in the author's own app: [Open Hymnal Project](http://openhymnal.org), public domain; [Bach_chorale_FB](https://github.com/juyaolongpaul/Bach_chorale_FB) by Yaolong Ju and others, CC BY 4.0. The file is not in this repository.
- Voicings (`PianoTraining/Voicing.swift`): after the voicing dictionary of [tonal](https://github.com/tonaljs/tonal), MIT.
- Frequencies of chords (`PianoTraining/ChordOrder.swift`) and progressions (`PianoTraining/Harmony.swift`), counted from:
  - [Chordonomicon](https://huggingface.co/datasets/Musictheory94/Chordonomicon) (arXiv 2410.22046), CC BY-NC 4.0
  - the Real Book statistics of [ChoCo](https://github.com/smashub/choco)
  - the [iRealPro Corpus of Jazz Standards](https://zenodo.org/records/3546040) by Daniel Shanahan and Yuri Broze, CC BY 4.0
