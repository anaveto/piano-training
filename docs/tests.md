# Tests and logs

What runs before a branch goes into `main`, and what before a version goes on the iPad: [branches.md](branches.md).

## Where a test belongs

| What it shows | Where | How it runs |
| --- | --- | --- |
| **A rule:** what is judged right, what comes next, when it counts off, what is saved, how a list or a correction behaves | `RuleTests/`, on the Mac, without a page, on a clock that the test moves | `tools/rules.sh OUTPUT_DIR` |
| **A page:** nothing covered, nothing over the edge, what it says in which state, what a touch on it does; upright and across | `PageTests/`, drawn in the app in the simulator with its data given, and touched in the app's own process | the scheme `Pages`: `tools/test.sh OUTPUT_DIR PageTests` |
| **A way through the app** that is used often: page, sound, keyboard and files together | `UITests/`, by taps, at the piano's pace, at most 45 seconds, one case of each rule on it | the scheme `PianoTraining`: `tools/test.sh OUTPUT_DIR TEST...` |

**The rule tests are what is trusted:** when they pass, a change has broken nothing that the app did before. So every change of a rule brings its rule tests in the same commit, and `main` takes none without them (below, "Held by the tests"). A new page gets a drawing besides. A page test by taps comes only with a new way through the app. The pages and ways are the second net: a fault that only they find gets a rule test that fails on it before its mend, wherever a rule can show it.

**A page decides nothing.** What starts, pauses, sorts, filters, saves, offers or says something in one state and not in another stands in a file of rules: a class that the page watches, or a function that it calls. The page tells it what came (a pedal, a keyboard that is gone) and draws what it says. `WorkRun.swift` and `WorkPage` in Work.swift are the example. The settings are made of rows that say all of it themselves: words, limits, when a row stands there and what it changes (Tree.swift, Rows.swift). They are in the tests' target as they are, and only what draws them is not.

## Every test

- **First a list of what can go wrong at the piano, in the words of whoever plays:** the usual case, the smallest and the largest, nothing at all, broken off half-way, what must stay as it was. Each line gets a test, one behaviour each; its name says which.
- **The expected value is written out,** from what was asked for; not computed as the app does it, nor copied from its output.
- **It has failed once,** without the change or with the fault put in; then one run is enough. Only a new test with a wait, a touch, sound or threads in it also passes ten times in a row, that case alone (`CASES=FILE`), not its group: this shows whether the test is steady, not whether the app is right, so it runs after the install, the same day. A test that goes names the one that now shows the same.
- **It sets up what it needs:** settings, saved pieces, the state of a page.

## What the app teaches

- **Nothing is taught without a source outside the app.** Each scale, chord, progression, rhythm, sign, exercise and word of the glossary, and each text that explains, in the guides too, has a line in `PianoTraining/Sources.swift`: its place, a mark of what it says, and the book, syllabus or page where it was looked up. What is new or changed has no such line, or the mark is another one, and `SourcesTests` fails with the line to be written. First look it up, then write the line; the app's own code, docs and tests are no source. Where none is found, the line says `none:` and why.
- **Books differ:** the app goes one way and its text says which.
- **Whenever a rule counts as right what the page does not ask for,** or is stricter than the page says, the text behind the info button says so.
- `TaughtTests.swift` and the other `Taught…Tests` hold what was once wrong; each test names the source of the value it expects.

## The same code, the same result

- **Draws:** `begin()`, `Drawn` and `Visit` start all draws of app and test at a fixed number (`PianoTraining/Chance.swift`), and Swift goes through its sets in one order. `randomElement()`, `shuffled()` and `random(in:)` are written as ever; `SystemRandomNumberGenerator`, `drand48` and `arc4random` go past it and are not used.
- **Nothing from the run before:** each program of `tools/` begins with an empty home folder and settings of its own, and shares none with one that runs beside it (`tools/session/steady.swift`, shown by `python3 -I tools/steady_test.py`). The rule tests have their own (`RuleTests/Apart.swift`), the page tests a fresh install.
- **A wrong start is told in words:** a word, a file, a line or the app's music that is missing or of another kind ends a program of `tools/` with `BAD  wrong start: …`, not with a crash. Words are taken with `CommandLine.number(1)`, `file`, `folder`, `text`, `rows`, `part`, `pieces`, `scores`, `recordings`, contents with `reading`, scratch folders with `ownFolder()` (`tools/session/start.swift`). After a change there, or for a new program NAME: `python3 -I tools/start_test.py NAME`, which starts it in every wrong way; without a name all of them, some minutes.
- **What a test is about, it names:** this tune, this key, this day. The fixed start is for what holds for every draw: when the app draws once more or once less, all later draws differ.
- **Many draws** are a search of their own: `tools/draws.sh OUT FROM TO SUITE/TEST`. What it finds is mended, and that input, written out, becomes a test.
- **It waits for what has to be there** (`go`, `waitForExistence`, `settled`), not for a number of seconds. Where the test shows that nothing comes, the reason stands beside the wait: `// fixed wait: why`. In the page tests every limit is one of `Patience` (`PageTests/Patience.swift`), which counts the seconds that the app had: while the app, the test piano, the service for keyboards or a web page is ready and gets no processor, its time stands still. So a full Mac fails no test, and a thing that never comes fails it on any Mac. `wait` and `see` of `Visit` go by it; `Patience.wait(5) { … }` is for all else, `Patience.wait(1)` for a second in which nothing may come. An app that no longer answers ends after two minutes of its own time. The tests by taps wait by the same time (`Turns`), counted for the app, the test and what stands between them.
- **A test that fails is a finding,** about the app or about itself. It is not run again for a pass: `tools/draws.sh` or the named input shows it again, then the cause is mended.

## Held by the tests

    one-job python3 -I tools/faults.py FOLDER/fpush-NAME

By a folder whose name begins with `fpush` the run stands early in the Mac's queue. It puts a fault into each new line of the branch, one after the other (a condition left out or turned round, a call or an assignment that is not done), and runs the rule tests that come by that place. A fault that no test finds is named with its line: that behaviour can break without anyone knowing, so it gets a test. All rule tests run first, without a fault. It takes a few minutes; `tools/faults.py OUTPUT_DIR Push.swift:12-40` looks at some lines, `--all --some 300` at a share of the whole app.

- The push to `main` is refused while new lines of a rule have not gone through it (`tools/hooks/pre-push`, which lies as a copy in `.git/hooks`). Merging `main` in does not ask for another run. It is refused, too, while a suite of `RuleTests/` does not begin anew (`init() { begin() }`) or a test stands outside its suite, where it would never run: with one of them nothing runs, for any branch.
- While `tools/later.txt` is there, nothing is refused for that: the push names the new lines and goes on. The one run after the install takes them all, `one-job python3 -I tools/faults.py OUT --since COMMIT` with the commit of that file; when what it names has its tests, the file goes, and each push is asked again.
- A line whose fault changes nothing for the player says so itself: `// no fault: REASON`.
- `tools/begun.txt` names the branches that were begun before this: what they had written by then is not asked for.
- **How much the rule tests hold of the whole app** is measured with faults at places drawn by chance, other ones each time: `one-job python3 -I tools/faults.py OUT --all --some 150 --draw NUMBER`. Each measurement leaves a line in [faults-found.tsv](faults-found.tsv), with the lines of the app that it cannot reach (the files of pages); when the share has fallen by more than the draw explains, it says `FALLEN` and ends with 3.
- After a change there: `python3 -I tools/test_faults.py`, seconds, without the app.

## Rule tests

    tools/rules.sh OUTPUT_DIR
    tools/rules.sh OUTPUT_DIR SessionTests HarmonyTests/minor

It builds with Swift's own compiler, without Xcode: the first time in a tree in some minutes, afterwards only what a change reaches, in 2 to 20 seconds. So after each small change the suites that it touches are run, by name; all of them before a merge. All run in four groups beside each other (`AT_ONCE`), each with kept settings of its own; the last line says how many passed. A test that ends the program is named, and so is one that hangs, which is ended: it has computed for 300 s, or stood for as long. One that only waits for a core on a busy Mac goes on, and the tests after either run all the same; of a suite with three that hang the rest is named and not run. What is built lies in `build/unit`. In Xcode the scheme `Rules` runs the same tests.

After a change to `tools/unit.py` or `tools/rules.sh`: `python3 -I tools/test_unit.py`, a minute, without the app.

After a change to `tools/make-piece-passages.py` or `tools/make-song-passages.py`: `python3 -I tools/test_passages.py`, seconds, without the app. After one to `make-leads.py` or `make-songs.py` in `tools/sight-reading/`: `python3 -I tools/test_make_leads.py` and `tools/test_make_songs.py`, which read made-up scores: where each chord symbol lies, and which bars are left out.

The target `RuleTests` compiles the app's own files for the Mac, with the engraving library and the music that lies in `PianoTraining/`. A new file of rules needs nothing. A new file with a page in it, or with something that only an iPad has, is named in the list "not in RuleTests" of the project file. A file with rows of the settings is not named there: what it only draws stands in `#if !RULES` (`tools/session/NoPages.swift` has what stands in for it). Player, log and drawing are replaced by `tools/session/stubs.swift`, and both are used by the check programs, too, which are built from the same files (`tools/session/build.sh`).

- `begin()` in the `init` of a suite starts it like the first start of the app: nothing is kept, and nothing of the Mac's user is touched. Every suite has it; `tools/rules.sh` names one without and runs nothing. So it does with a line that calls what `#require(…)` gives at once, `try #require(x)()`: the compiler aborts there without naming it. `let own = try #require(x)` comes first.
- `Clock.now` is the time by which the app plays and judges. A test sets it and moves it: two minutes of music take a moment.
- `sheet([(0, "C4:4 D4:4 | E4:2")])` writes music, `play(passage, exact(passage))` plays it (`tools/session/sim.swift`).
- `await go(10) { trainer.phase == .answering }` lets time go by for a training that asks questions, until that is so: whoever waits goes on at its moment (`RuleTests/Apart.swift`).
- `session(.rhythm, settings)` gives a whole session with a keyboard; `hand.change` changes what is played, `hand.go(Clock.now + 60)` lets time go by (`tools/session/drive.swift`).

### Whole runs, kept as text

`RunTests`, `AskedRunTests` and the other suites whose names end with `RunTests` play a whole practice session, or go through a whole part of the app, with made-up input and planned mistakes. Everything that comes out is written down: what the page shows, what sounds, what is judged, saved, printed and logged. The text is compared, line by line, with the one kept in `RuleTests/Runs/`.

- **Only made-up music:** this repository is public. Before the app opens its lists, these suites put made-up tunes, extracts, songs, duets and ideas in their place (`MadeMusic`), and run in a program of their own. With the app's own music, or where a line names a source of it, nothing is kept and the test fails (`WholeRun.refused`, `KeptTextsTests`). Another kind of music that comes into the app is made up there first.
- **What it says:** something is different. Whether the app is right is what the other tests say, with the expected value written out. So a kept text takes the place of none of them, and a mend still brings a test of its own.
- **A difference is read before anything else.** Not wanted: the change is wrong. Wanted: `KEEP=1 tools/rules.sh OUTPUT_DIR RunTests` writes the texts anew, and they are committed with the change, so that the difference stands in the commit.
- **Nothing in it differs between two runs** (drawn names, the Mac's time, paths), and nothing comes from the app's library: the music is made up.
- **A new setting, a new kind of exercise** gets a run, or a place in one that is there.

Tests use [Swift Testing](https://developer.apple.com/documentation/testing): one `@Test` with `arguments` in place of a loop, so that a failure names its case.

## Drawn pages

`Drawn(page, Drawn.upright)` puts a page into a window of the app, as large as an iPad held that way, and gives back its picture, the places of its buttons and which of them cover each other (`PageTests/Drawing.swift`). `through` goes from its top to its end, a screen at a time. `tools/test.sh OUTPUT_DIR PageTests.PagesTests` runs one group. With `CASES=FILE`, whose lines read `PageTests.TrainingTests anotherPedal()`, only these cases of a group run, for example those that have just failed.

`Visit(settings)` begins with the first page and goes on with a finger: `tap`, `back`, `step` (the plus and minus of a number), `scroll(to:)`, `see` (`PageTests/Visit.swift`). Each touch goes through the system to what lies there, as one on the screen does ([Hammer](https://github.com/lyft/Hammer), only in these tests), so that a covered button fails. Nothing waits by the clock: each step goes on as soon as the page stands still. `Visit(on: page, size, settings)` puts up a page alone, with data made up for it. On a page held across no touch arrives: there `press` works a button as VoiceOver does. `strike([[60], [62, 65]])` sends keys as a keyboard does, `said` finds words by a pattern, and `isClear` fails where something is covered or hangs over the edge (`PageTests/AskedTests.swift`). What another app or the system itself has to do (Photos, Files, the print dialogue) needs a test by taps. `Drawn.step("pedal")` tells the test piano what to do; it reads the step in the app's log, after what the app said before it. What another app or the system itself has to do (Photos, Files, the print dialogue) needs a test by taps.

## Versions

`Debug` is for these tests: it builds only what has changed, and the tests can look into the app. `Release` goes to the iPad, and the page tests by taps run on it. An install names it: `-configuration Release`. The version number and the app's settings stand in both; a change goes into both.

## Page tests by taps

`tools/test.sh OUTPUT_DIR TEST...` runs them in the iPad simulator, with `tools/fakepiano.swift` as the keyboard. `tools/piano.sh OUTPUT_DIR` builds that keyboard alone, in a minute, and in two seconds while no file of the app has changed. TEST is a test of `UITests/*.swift`. The tests of Sight reading and Lead sheets need the [music files](music-files.md).

The build lies in `build/dd-pages` of the tree and serves its next run; `OUTPUT_DIR/dd` is a link to it. A run beside another one of the same tree builds in its own `OUTPUT_DIR/dd` and deletes it at its end.

When the test keyboard's program ends before the test, the run ends, too, and `TEST.log` says why. After a change of `tools/test.sh`: `python3 -I tools/test_test.py`, seconds, without Xcode and the simulator.

The test keyboards are Piano-A, Piano-B and SMK25Mini, which has 25 keys; the steps `add A`, `remove S` and so on switch them on and off. `add C` is the SMK25Mini on its cable, under its other name. After `stands` all that the SMK25Mini sends has one time stamp, as from the real one by Bluetooth, until `goes`. A line that the program cannot read is told as `NOT READ` in `TEST.piano.log`.

What iPadOS makes of a print can be saved from its dialogue (share sign, "Save to Files"); the step `printed NAME` takes the file out of the simulator, and `tools/compare-print.swift` compares it page by page with the original. A test never taps "Print" in that dialogue: the simulator reaches the printers of the network.

## Check programs

`tools/check-*.swift` go through all the music, all keys and long times, or measure. They run on the Mac, without a simulator; the first lines of each file say how. What a single case shows goes into `RuleTests/`.

    tools/session/build.sh check-harmony tools/check-harmony.swift -O
    tools/session/build.sh types

The first line builds one of them. It finds the app's files by itself, so no program keeps a list of them, and the app's part is compiled once: with `PART=FOLDER` it stays there for the next program. `types` looks in about half a minute whether all of them can still be built.

All of it before a delivery, the page tests on six test iPads and beside them the rule tests and check programs, takes 17 minutes from nothing on a Mac with 14 cores (version 35.14).

`tools/check-kept.swift` begins from what each earlier version kept on the iPad (docs/release.md, step 0), as the app does at its first start after an update, and once more from what this version made of it.

`tools/check-figures.swift` checks the figures of Scales and exercises and the octave lines of all music: `leaps` (back and forth, within the reach), `places` (every leap in every key as drawn: at most three ledger lines, each position written in one way, the hand of each note known), `same` (the same number, the same notes), `leads`, `lines` and `exercises` (notes beyond the third ledger line), `ranges` (where each pattern lies) and `draw` (pictures).

## Logs

- The app writes a log for each day in its own folder (`Library/Logs`, kept for 60 days): keys, touches, pages, questions and answers, the steps of Automatic practice, changed settings, connections, faults and standstills.
- `notes/` in `Library/Application Support` holds every answer and exercise as JSON.
