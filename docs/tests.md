# Tests and logs

## Where a test belongs

- **A rule** is checked without a page, on a clock that the check moves: what is judged right, what comes next, when it counts off, what is saved, how a list or a correction behaves. It goes into the `tools/check-*.swift` of its subject; `tools/check-session.swift` plays whole sessions.
- **The layout of a page**, its buttons and their places, is shown by the page once, upright and across (`everyPage` in `UITests/UITests.swift`).
- **A way through the app** that is used often gets a page test: page, sound, keyboard and files together. It shows the way once, with one case of each rule on it, in at most 45 seconds.

A new rule brings no new page test. A page test starts with its settings given (`-settings`) instead of tapping to them, and waits for what it needs (`waitForExistence`, `settled`), not for a number of seconds.

## Page tests

`tools/test.sh OUTPUT_DIR TEST...` runs the interface tests in the iPad simulator, with `tools/fakepiano.swift` as the keyboard. The names of the tests stand in the first lines of the script. The tests of Sight reading and Lead sheets need the [music files](music-files.md).

What iPadOS makes of a print can be saved from its dialogue (share sign, "Save to Files"); the step `printed NAME` takes the file out of the simulator, and `tools/compare-print.swift` compares it page by page with the original. A test never taps "Print" in that dialogue: the simulator reaches the printers of the network.

## Checks of the rules

`tools/check-*.swift` check the rules on the Mac, without a simulator. The first lines of each file say how to run it.

`tools/check-figures.swift` checks the figures of Scales and exercises and the octave lines of all music: `leaps` (back and forth, within the reach), `places` (every leap in every key as drawn: at most three ledger lines, each position written in one way, the hand of each note known), `same` (the same number, the same notes), `leads`, `lines` and `exercises` (notes beyond the third ledger line), `ranges` (where each pattern lies) and `draw` (pictures).

`tools/check-scroll.sh` films the page of the trainings on the Mac, off the screen, and holds each scroll against the clock of the music: when a line is over, when the next one starts to move, how long that takes, and whether lines stand over each other. `check-scroll.sh "820 1180 slow"` takes one film alone. It says `??` where the Mac was too busy to take the pictures; that is no result.

## Logs

- The app writes a log for each day in its own folder (`Library/Logs`, kept for 60 days): keys, touches, pages, questions and answers, the steps of Automatic practice, changed settings, connections, faults and standstills.
- `notes/` in `Library/Application Support` holds every answer and exercise as JSON.
