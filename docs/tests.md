# Tests and logs

## Page tests

`tools/test.sh OUTPUT_DIR TEST...` runs the interface tests in the iPad simulator, with `tools/fakepiano.swift` as the keyboard. The names of the tests stand in the first lines of the script. The tests of Sight reading and Lead sheets need the [music files](music-files.md).

What iPadOS makes of a print can be saved from its dialogue (share sign, "Save to Files"); the step `printed NAME` takes the file out of the simulator, and `tools/compare-print.swift` compares it page by page with the original. A test never taps "Print" in that dialogue: the simulator reaches the printers of the network.

## Checks of the rules

`tools/check-*.swift` check the rules on the Mac, without a simulator. The first lines of each file say how to run it.

`tools/check-figures.swift` checks the figures of Scales and exercises and the octave lines of all music: `leaps` (back and forth, within the reach), `places` (every leap in every key as drawn: at most three ledger lines, each position written in one way, the hand of each note known), `same` (the same number, the same notes), `leads`, `lines` and `exercises` (notes beyond the third ledger line), `ranges` (where each pattern lies) and `draw` (pictures).

## Logs

- The app writes a log for each day in its own folder (`Library/Logs`, kept for 60 days): keys, touches, pages, questions and answers, the steps of Automatic practice, changed settings, connections, faults and standstills.
- `notes/` in `Library/Application Support` holds every answer and exercise as JSON.
