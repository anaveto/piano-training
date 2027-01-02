# Music files

The app has room for music that is not in this repository: part of it is under copyright, and part of the files may not be passed on. Without them the app runs. Sight reading, Lead sheets, Fingering, Playing with others and Repertoire need such files. Everything else works without them.

All files go to `PianoTraining/` before the app is built. The first lines of each tool say what it takes, what it needs and what it writes.

| File | For | Without it |
| --- | --- | --- |
| `NAME.scores`, `Bach-2.bank` to `Bach-10.bank` | Sight reading, Transposing at sight; `NAME.scores` also for Leaving notes out, for the short pieces of Performing and for the bars of real pieces in Notes and chords by ear | the page of Sight reading says "No exercises", and Transposing at sight has only tunes that the app makes; without `NAME.scores` the home page has no Leaving notes out, and Notes and chords by ear has no such bars |
| `NAME.wholes` | Sight reading with whole pieces, and the whole score of an extract's piece | only extracts come, and the setting for whole pieces is not there |
| `Halves.list` | Sight reading | extracts in 4/4 whose page counts halves tick quarters |
| `NAME.leads` | Lead sheets, Transposing at sight | the home page has no Lead sheets; the melodies of Playing by ear are made up instead of cut from the tunes |
| `NAME.passages` | questions on real pieces in Keys, intervals, analysis | the training has no such questions |
| `NAME.rhythms` | the real pieces of Rhythm | Rhythm has no real pieces |
| `NAME.figures` | the real pieces of Scales and exercises | no real pieces come after the exercises |
| `NAME.fingers` | the passages of Fingering | the home page has no Fingering |
| `NAME.fingering` | numbers for the app's own fingers | the app takes the numbers that a free program had set by hand |
| `Own.pieces`, `Studies.pieces`, `Chorales.pieces` | ready scores in Learn a piece | the shelf of the missing file is not there |
| `Whole.songs`, `Tunes.ideas` | Improvisation | it has no whole songs; the app makes up the ideas to copy |
| `Repertoire.list` | the list of Repertoire | the home page has no Repertoire |
| `Repertoire.pieces` | scores in Repertoire | no piece of the list has a score in the app |
| `Others.duets` | Playing with others | the home page has no Playing with others |
| `Books.list` | My books | every book is looked up on the internet |
| `Identify.notes` | "What is this piece?" | the button is not there |
| `Performances.data`, `Performances-2.data` and so on | Great performances | the home page has no Great performances; "Side by side" has only the videos and recordings that the player adds |

The author's copy of the app holds about 72,000 extracts from 10,000 pieces for Sight reading, 1,723 tunes for Lead sheets and 2,270 ready scores. Where they come from stands under [Credits](../README.md#credits-and-licenses).

## Extracts for Sight reading: NAME.scores

- Extracts of four bars from real pieces, some older ones of three or two. A file holds each extract once, as MusicXML, with its level (1 to 10) in every key and the widest chord that one hand has to strike. The app moves it to the key that is asked for and engraves it, on two lines where one is too narrow. Which chords are too wide is set under “What to read”.
- `tools/sight-reading/make-extracts.py` makes the file from your own MusicXML files. It leaves out every extract that does not read back note for note in all 15 keys of its mode. With a file made before, its extracts stay as they are and new ones come between them. It takes the most work to set up: it needs a model for the levels (`levels.py`) and a program that checks the engraving (`check-extracts.swift`), both in the same folder.
- Only music for the piano goes in: what was written for it or another keyboard, what was arranged for it, and hymns as pianists play them. A band's or a choir's parts, a duet and a tune with a bass line stay out, whatever their file calls them. In works for the piano the hands may cross; in everything else an extract stays out where they cross or both have one key. `tools/sight-reading/hands.py` holds the rule, and `tools/check-hands.sh` holds it against the files that are in the app.
- Clefs as on a page for the piano: treble and bass, one at a time, each at its note, none hidden and none that holds already. `tools/sight-reading/clefs.py` sets them so, and `hands.py` holds the rule for exercises and whole pieces alike; your own scores stay as you wrote them.
- Songs, operas and musicals keep the singers' notes for the app to play.
- `tools/sight-reading/slurs.py` reads the slurs of a finished file again from the same MusicXML files and changes nothing else in it.
- `tools/sight-reading/one-hand.py` writes the level of each hand alone behind the names of a finished file, with the same model. It runs last: the other tools leave it out. Without it the app shows and chooses by the level of both hands, and says so.
- `Halves.list` names the extracts in 4/4 that their page counts in halves, by the sign for it or by a tempo mark. `tools/sight-reading/halves.py` makes it from the same MusicXML files; make it again when a `.scores` file changes.
- Music for four voices (hymns, chorales) comes on two staves and, set by the app, on three and four, also with alto and tenor clefs. `tools/sight-reading/parts.py` prepares it.

## Whole pieces for Sight reading: NAME.wholes

- Whole scores of the pieces that the extracts come from, and a record of each movement that Sight reading may ask for: where it stands, how long it takes at the full tempo with its repeats and with each bar once, its level in every key, its metre, and which keys each hand needs. A ready score (`.pieces`) is named there and not stored again.
- `tools/sight-reading/make-wholes.py` makes the file from the same MusicXML files as the extracts, and with the same model for the levels. `tools/sight-reading/movements.swift` is the app's own reading of a score: the tool asks it for the movements, their order and their length.
- A record gets each movement that is whole and for two hands. Titles that name a part, such as “excerpt”, “bars 1 to 8” or “preview”, scores that break off or that repeat a few bars without end, technical exercises, a second edition of the same piece and what has too few notes for a level get none; their scores are there to be looked up all the same. A piece of two bars is whole, too. Empty bars behind the last note are taken off, so that a record can have fewer bars than a ready score.
- The full tempo is the first one on the page: before the first note, behind the rests or the notes of an upbeat, or at the second bar. Without one it comes from the tempo word, by the table of MuseScore, or else from the marked pieces of the same style and metre. Programs write 120 or 80 by themselves where nobody gave a tempo; such a number counts as none.
- Scores of any length are in it. “Longest whole piece” only decides what comes.
- `tools/test_wholes.py` tests these rules with made-up scores.

Little-endian: "SRW1", UInt32 number of movements, UInt32 offset of the names, UInt32 their length. Then 36 bytes for each movement:

| At | Type | What |
| --- | --- | --- |
| 0, 2, 4 | UInt16 | the work's place in the names, the movement's first bar from 0, its bars |
| 6 | UInt16 | as in NAME.scores: 0 to 9 difficulties, 13 and 14 swing, 15 the metre changes inside |
| 8, 10 | UInt16 | tenths of a second at the full tempo, with the repeats and with each bar once; 65535: that or more |
| 12, 13 | UInt8 | beats, beat type; 0: no metre |
| 14 | UInt8 | bit 0 minor, by the last chord where it stands on the keynote of the major or the minor key, or else by all notes; the other bits the widest chord of one hand in half steps |
| 15 | UInt8 | signature of the first bar, sharps + 7 |
| 16 to 19 | UInt8 | lowest and highest key of the right hand, of the left hand; 127 and 0 without notes |
| 20 | UInt8 | 25 x (the level that nine of ten stretches of four bars do not pass, less the mean), in the movement's own key |
| 21 to 35 | UInt8 | 25 x the level in each of the 15 keys, from seven flats to seven sharps, the mean over its stretches of four bars; 255: the movement does not lie on the keyboard there |

Then the scores as in a `.pieces` file, each LZMA (xz); of a song the piano's part, with the singers' notes as “key:start:end” in the attribute `sung`, 480 to a quarter. Then the names, JSON, xz: a list of {id, title, composer, style, collection, kind, source, licence, offset, length}, and where a work needs them:

- `shelf` and `entry`, with offset and length 0: the score stands in that `.pieces` file;
- `tempos`, {bar from 0: quarters a minute}: a tempo from this bar on that the app does not find in the score;
- `numbers`, [[number, index], …]: from each bar number of an extract on, the place of that bar in the score, from 0. Without it the place is the number less one;
- `places`, {line: index}: the same for single extracts, by their place in the text of their piece, where the number leads elsewhere: in a file that counts from 1 again in each movement, or gives a bar no number.

A file above 95 MB goes on in `NAME-2.wholes`, with names of its own.

## Exercises for Sight reading: Bach-2.bank to Bach-10.bank

- Exercises of a book under copyright (BachScholar, "Sight-Reading & Harmony"), one file for each grade.
- `tools/sight-reading/make-bank.py` makes them from your own MusicXML files, one for each exercise, engraved in every key.

Sight reading takes both kinds, each by itself or both together.

## Tunes for Lead sheets: NAME.leads

- Eight or four bars of tunes with their chord symbols, each chord by its place in the key.
- `tools/sight-reading/make-leads.py` makes the file from MusicXML files with chord symbols:

      python3 -I tools/sight-reading/make-leads.py LIST.json PianoTraining/NAME.leads

- `tools/sight-reading/swing.py` writes into it, and into NAME.scores, where the music is swung.
- `tools/sight-reading/make-songs.py` adds the whole tunes, which the ways with whole tunes and the number charts need.
- Which tune comes in which [style](trainings.md#styles) goes by its title (`songs` in `Styles.swift`), then by the style that the file names for it (`tags`), then by its metre alone.
- Two files for Improvisation are made from the `.leads` files, and have to be made again when one of these changes: `order-songs.py` lists the whole tunes in `Whole.songs`, `make-ideas.py` writes the ideas to copy into `Tunes.ideas`:

      python3 -I tools/sight-reading/order-songs.py PianoTraining
      python3 -I tools/sight-reading/make-ideas.py PianoTraining

## Music for Playing with others: Others.duets

- Whole pieces with one part for the app and one for the player, the places where the written tempo changes, and the bars that suit each step.
- `tools/make-duets.py` makes it, and gives each part of a piece a level as in Sight reading:

      python3 -I tools/make-duets.py PianoTraining/Others.duets --songs LIEDER SONGS.json.gz Songs.scores --hymns PARTS PARTS.json.gz Parts.scores --duets FOLDER DUETS.json --timing RECORDINGS

- `--songs` takes the OpenScore Lieder Corpus, `--hymns` hymns and chorales in four voices, `--duets` any MusicXML files with two parts, such as pieces for four hands. Each can be left out.
- `--timing` takes the bar times of the [Schubert Winterreise Dataset](https://zenodo.org/records/10839767). The free singer goes by them.

## Questions on real pieces: NAME.passages

- Places in the extracts of a `.scores` file, with the chord, the key, the ending or the kind of note there.
- `tools/make-theory.py` makes it from pieces whose harmony experts have written down (the DCML corpora).
- `tools/make-song-passages.py` makes a second one from the `.leads` files: chords, scales, the form of whole tunes, repeats and jumps. Without it, or without the `.leads` files, the questions on tunes are missing.
- `tools/make-hand-passages.py` makes a third one from the `.scores` files: notes that want to go on, ornaments, signs and words. The extracts hold no words; `tools/all-words.py` lays those of the whole scores on them.
- `tools/read-pieces.py` and `tools/make-piece-passages.py` make a fourth one from the `.pieces` files: changes to far keys over 8 to 16 bars, chains of chords, patterns, scales, harmony after 1900, fugues, and the places of long forms. The app draws them from the same scores.
- `tools/count-signs.py` counts signs, words and repeats in whole scores, `tools/count-theory.py` makes the order of all questions, `TheoryOrder.swift`.

## Real pieces of Rhythm: NAME.rhythms

- Which extracts of the `.scores` files have which rhythm. `tools/make-rhythm.py` counts and makes it, and the order of the rhythms with it, `RhythmOrder.swift`.
- The same tool finds the bars of whole pieces that have a rare rhythm or change their metre. `tools/sight-reading/make-extracts.py` cuts extracts around them into a `.scores` file.

## Real pieces after the exercises: NAME.figures

- Extracts of the `.scores` files with what an exercise trains, such as a scale run or an Alberti bass.
- `tools/count-figures.swift` finds them, and `tools/make-figures.py` chooses among them. It also makes the order by how many pieces have each, `FigureOrder.swift`.

## Passages for Fingering: NAME.fingers

- Up to four bars of an extract in a `.scores` file, for one hand or both, with what they ask of the fingers and the fingers that stand in the printed score.
- `tools/count-fingers.swift` finds them, and `tools/make-fingers.py` chooses among them. It also makes the order, `FingerOrder.swift`. `tools/printed-fingers.py` reads the printed fingers from MusicXML files.

## Ready scores for Learn a piece: Own.pieces, Studies.pieces and Chorales.pieces

- Three collections: "My scores", "Studies" (by composer), "Hymns and chorales" (under headings of its own).
- `tools/make-pieces.py` makes them from MusicXML files:

      python3 -I tools/make-pieces.py LIST.json FOLDER PianoTraining/Own.pieces

- A score that is one exercise as a whole ("whole" in the list) is practised in every key as soon as it is opened.
- `tools/check-hands.sh` also reads Studies, Chorales and Repertoire: a piece stands on two staves, and neither hand has the lowest and the highest voice at once at three in ten of its places. That is how a score with a staff for each voice looks when its bass went to the right hand.

## Notes out of a PDF

- A PDF that a program for notes made holds each note as a sign of its music font, not as a picture. The app and `tools/engraved.swift` read it from there: notes, rests, voices, ties, slurs, fingerings, fermatas, accents and the like, trills, turns and mordents. Nothing is guessed from a picture.
- `tools/engraved.swift` writes MusicXML for the tools above. Its first lines say how it is built and called.
- Not read: hairpins, dynamics, words, chord symbols, endings, a tremblement (U+E56E), clefs for another octave, and music on more than two staves.
- A bar that does not come out even is marked, and the page is compared before it becomes a piece. Above one such bar in ten the app reads the pages as a picture instead.
- LilyPond, and often MuseScore, leave out the "3" of a triplet. Where a metre is written and a bar does not come out even, the reader looks for the fewest changes that make it so: triplets under a beam, notes that stand close but sound one after the other, a dot that belongs to the other voice.
- A tie begins farther right on its head than it ends on the next one, a slur between two notes of one height does not (`isTie`).
- Measured on 31 December 2026 against the files they were made from: of 38 scores engraved by MuseScore 28 are taken, 23 of them right in every bar, and in the other five each wrong bar is marked; of 24 pieces engraved by LilyPond, versions 2.8 to 2.19, 16 are taken, with each wrong bar marked. Of 6,030 bars in two books of BachScholar one differs from the reading of 29 December, and there the print has the new one.

## Files of Repertoire

The tools that make these four files are not in this repository. `Repertoire.pieces` has the format of `Own.pieces`, with the ids of the list. Its `<divisions>` stay below 2^27: Verovio counts in 32 bits, and beyond them a page may never end. The others are read by `Repertoire.swift`, `Books.swift` and `Identify.swift`.

## Recordings for Great performances: Performances.data

- The notes of pianists' recordings, each with its player and most with their video. What does not fit into 95 MB goes on in `Performances-2.data` and so on.
- `tools/performances/` makes the file from the collections named under [Credits](../README.md#credits-and-licenses); the first lines of each tool say what it takes. `match.py` finds by the notes which score a piece of the collection is (`tools/all-notes.swift` writes out those of the scores), `candidates.py` the recordings of each, `heard.py` and `fans.py` ask how well known recording and pianist are, `songs.py` which song a video plays, `long.py` which pieces are inside a long video, and `make.py` packs them.
- `tools/lay-performances.swift` lays every recording on its score, or on the best known recording where there is none; what does not fit is left out.
- `tools/check-alike.swift` checks the places that differ: it changes a recording in known bars and looks whether these bars are found.
- `tools/check-notes.swift` checks the notes that the app writes down from sound against those that were played.

## The same music twice

`tools/sight-reading/same.py` takes out of the extracts, the tunes and the pieces what is there twice apart from its key. With `NEW=NAME.scores` only the new files give way, and the others stay as they are.
