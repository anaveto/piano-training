# The usual way of each part

One line for each part that can be built in more than one way: how it is usually built, where that was read, and what this app does. A new part gets its line, looked up first, in the same commit. The check at the commit reads the first and the third column.

| Part | Usual way | Source | Here |
| --- | --- | --- | --- |
| Tests without pages | a large number of fast tests of the rules, in a test target that uses the app's own code | [Testing](https://developer.apple.com/documentation/xcode/testing), [test plans](https://developer.apple.com/documentation/xcode/organizing-tests-to-improve-feedback) | the same: `RuleTests/`; the programs in tools/check-*.swift go through all the music and long times |
| A page over the page | a short task that belongs to the page below; Cancel leaves without a change, Done keeps it; one at a time | [Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets) | no new one with the technical tests: `Drill.sheet(in:)` there is a sheet of music |
