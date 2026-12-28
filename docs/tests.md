# Tests and logs

## Page tests

`tools/test.sh OUTPUT_DIR TEST...` runs the interface tests in the iPad simulator, with `tools/fakepiano.swift` as the keyboard. The names of the tests stand in the first lines of the script. The tests of Sight reading and Lead sheets need the [music files](music-files.md).

## Checks of the rules

`tools/check-*.swift` check the rules on the Mac, without a simulator. The first lines of each file say how to run it.

## Logs

- The app writes a log for each day in its own folder (`Library/Logs`, kept for 60 days): keys, touches, pages, questions and answers, the steps of Automatic practice, changed settings, connections, faults and standstills.
- `notes/` in `Library/Application Support` holds every answer and exercise as JSON.
