# The usual way of each part

One line for each part that can be built in more than one way: how it is usually built, where that was read, and what this app does. A new part gets its line, looked up first, in the same commit. The check at the commit reads the first and the third column.

| Part | Usual way | Source | Here |
| --- | --- | --- | --- |
| Where state lives | `@Observable` models made in the app and handed down by the environment, `@State` for what one page alone needs; both apps read keep such models in a `static let shared` as well | [Managing model data](https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app), [Ice Cubes, IceCubesApp.swift](https://github.com/Dimillian/IceCubesApp/blob/main/IceCubesApp/App/Main/IceCubesApp.swift), [Pocket Casts, AutoplayHelper.swift](https://github.com/Automattic/pocket-casts-ios/blob/trunk/podcasts/AutoplayHelper.swift) | differs: `PieceTurns.shared`, which piece comes and where it stands, is read from the shared instance and not from the environment, as `Speeds` and `Pieces` beside it are, because rules without a page (`Course.passage`, `SightReader`) ask it too. A test or a check puts `PieceTurns(isKept: false)` in its place, which writes nothing |
