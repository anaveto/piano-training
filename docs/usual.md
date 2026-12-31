# The usual way of each part

One line for each part that can be built in more than one way: how it is usually built, where that was read, and what this app does. A new part gets its line, looked up first, in the same commit. The check at the commit reads the first and the third column.

| Part | Usual way | Source | Here |
| --- | --- | --- | --- |
| Tests without pages | `@Test` functions, one with arguments where a rule holds for many values; the model is driven without its view, on a clock that the test moves | [Implementing parameterized tests](https://developer.apple.com/documentation/testing/parameterizedtesting), [swift-clocks, TestClock](https://github.com/pointfreeco/swift-clocks/blob/main/README.md), [VoiceMemosTests.swift](https://github.com/pointfreeco/swift-composable-architecture/blob/main/Examples/VoiceMemos/VoiceMemosTests/VoiceMemosTests.swift) | the same, with `Clock.now` as the clock and a hand that plays the keys (`tools/session`) |
| Storage | `UserDefaults` for settings and small values; a type of one's own is stored as data, usually as JSON of a `Codable` | [UserDefaults](https://developer.apple.com/documentation/foundation/userdefaults), [Defaults, Defaults+Bridge.swift](https://github.com/sindresorhus/Defaults/blob/main/Sources/Defaults/Defaults%2BBridge.swift) | the same (`Kept`); a value that cannot be read is laid aside instead of dropped, and a new field is optional, so that what an older version kept is still read |
