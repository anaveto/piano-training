# With each version: this page

The page on GitHub says what the version on GitHub does. These steps go into the same push as the version.

## 0. What earlier versions kept

    tools/session/build.sh OUT tools/check-kept.swift; OUT tools/kept [COPY...]

Every version reads what each one before it kept on the iPad: `tools/kept` has made-up data of each form, by the version that wrote it; a COPY is a folder of a real iPad, with `settings.plist` and `Application Support`. A new property of what is kept is optional or takes its first value in `init(from:)`, and a new form reads the old one. With a version that keeps something new, its own form goes into the folder: `OUT make tools/kept/VERSION.json`.

    git diff --stat $(git log -1 --format=%h -G"static let now = " -- PianoTraining/ScanKept.swift) -- PianoTraining/{Sheet,SheetNotation,SheetRepair,ScanInk,ScanRepair,ScanSigns,KnownPiece}.swift

What this prints has changed since pieces from photos were last corrected again. If anything else comes out of a photo by it, `ScanKept.now` goes up by one: only then does the app correct the pieces that are there again, once.

## 1. The text

Go through the list of what the version changes. For each point:

| What changed | Where it stands |
| --- | --- |
| the version itself | `README.md`, the line below the first picture |
| a training, a page or a button is new, gone or renamed | `README.md`, "The trainings"; the short line below |
| what a training holds | `docs/trainings.md` |
| what comes when, pauses, time, check-ups, statistics | `README.md`, "Automatic practice"; `docs/automatic-practice.md` |
| when a note is green, yellow or red; signs; limits | `README.md`, "How it judges"; `docs/how-it-judges.md` |
| the list, next pieces, levels, printing, books, the search for a piece | `README.md`, "Repertoire"; `docs/repertoire.md` |
| iPadOS, Xcode, a tool, a music file | `README.md`, "What you need" and "For builders"; `docs/music-files.md`; `docs/tests.md` |
| code, fonts, sounds, music or data by others | `README.md`, "Credits and licenses" |

`README.md` has at most 900 words before the part for builders. What is longer goes to `docs/`.

## 2. The short line at the top of the repository

    gh repo edit anaveto/piano-training --description "iPad app for piano practice with a MIDI piano: sight reading, rhythm, ear, harmony and technique, judged note by note, and pieces to find, learn and print"

## 3. The pictures

    tools/test.sh OUTPUT_DIR PageTests.NumbersTests PageTests.PicturesTests PageTests.RepertoirePageTests
    tools/release-page.sh OUTPUT_DIR

The second command makes the pictures from the tests, counts the words, and names links that lead nowhere and pictures over 300 kB. Without a folder it only checks. It is enough to run the tests of the pages that changed.

Then look at each picture. The repository is public:

- The practice in it is made up: only pictures of the page tests, none of an iPad in use.
- It shows no music under copyright, only what the table says. The case of Sight reading takes songs by three composers who died more than 70 years ago, named in the credits.

| Picture | Test, and its name there | Music in it | Why it is free |
| --- | --- | --- | --- |
| `home.png` | PageTests.NumbersTests, "home" | none | |
| `sight-reading.png` | PageTests.PicturesTests, "sight-reading" | songs by Franz Schubert (died 1828), Robert Schumann (1856) and Clara Schumann (1896) | composers dead for more than 70 years; files of the OpenScore Lieder Corpus, CC0 |
| `technique.png` | PageTests.PicturesTests, "technique" | the scale of D major | made by the app |
| `question.png` | PageTests.PicturesTests, "question" | the chords I V vi IV | made by the app |
| `statistics.png` | PageTests.NumbersTests, "statistics" | none | |
| `repertoire.png` | PageTests.RepertoirePageTests, "learning" | titles only, by Chopin, Bach, Grieg and Schumann | |
| `print.png` | PageTests.RepertoirePageTests, "print" | Prelude in E minor, Op. 28 No. 4, by Frédéric Chopin (1849) | composer dead for more than 70 years; first edition (Paris, Catelin), file of the Chopin Institute, CC BY 4.0 |
