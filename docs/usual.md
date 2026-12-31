# The usual way of each part

One line for each part that can be built in more than one way: how it is usually built, where that was read, and what this app does. A new part gets its line, looked up first, in the same commit. The check at the commit reads the first and the third column.

| Part | Usual way | Source | Here |
| --- | --- | --- | --- |
| Tests without pages | a large number of fast tests of the rules, in a test target that uses the app's own code | [Testing](https://developer.apple.com/documentation/xcode/testing), [test plans](https://developer.apple.com/documentation/xcode/organizing-tests-to-improve-feedback) | the same: `RuleTests/`; the programs in tools/check-*.swift go through all the music and long times |
| A page over the page | a short task that belongs to the page below; Cancel leaves without a change, Done keeps it; one at a time | [Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets) | no new one with the technical tests: `Drill.sheet(in:)` there is a sheet of music |
| Tests through pages | few, for the common ways through the app; isowords, Pocket Casts and Kickstarter have none | [Testing](https://developer.apple.com/documentation/xcode/testing), [WWDC 2018, 417](https://developer.apple.com/videos/play/wwdc2018/417/) | the same: 13 in `UITests/Ways.swift`, each at most 45 seconds; single pages are drawn and touched in the app's own process (`PageTests/`) |
| Waiting | a rule gets its clock and the test moves it; no fixed waits in a test | [WWDC 2018, 417](https://developer.apple.com/videos/play/wwdc2018/417/), [isowords](https://github.com/pointfreeco/isowords) | the same in the rule tests (`Clock`); a page test goes on as soon as the page stands still; the ways through the app keep the piano's pace |
