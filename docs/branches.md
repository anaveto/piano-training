# The way of a branch into main

Each part is built on a branch of its own, in a work tree of its own, by whoever builds it. The same person merges it. Nobody collects the branches of others.

`main` on GitHub is where all parts meet. It always builds, and what is on it works. It may be ahead of the version on the iPad.

## The steps

1. **Begin** at `origin/main`. A part that needs another one waits until that one is in `main`; it does not begin on the other's branch.
2. **Stay close.** Merge `origin/main` into the branch before each new piece of work and at least once a day. A conflict is solved on the branch, by reading both sides: what each of them does stays.
3. **Ready** means, on a state that holds the newest `origin/main`:
    - the app, the test keyboard and every `tools/check-*.swift` pass the type check;
    - all rule tests pass, and they find a fault in every new line of a rule: `tools/faults.py FOLDER/fpush-NAME` ([tests.md](tests.md), "Held by the tests"). git refuses the push without it;
    - the check programs of the rules that the branch touches pass;
    - the page tests of the pages that it touches pass, once;
    - what the app does is described where [release.md](release.md) says, except the version and the pictures.
4. **Merge:** `git push origin HEAD:main`. GitHub refuses it when `main` has moved. Then: merge `origin/main` again, the type check, and the checks of the files that both sides changed.
5. **A fault in `main`** is mended by whoever finds it first, on a small branch, the same way.

Half of a part may go in when it works by itself and nothing in the app leads to the missing half. Small merges meet fewer conflicts than large ones.

## Lines that many branches change

- `SightReader`, `Course`, `Guide`, `App` and `SettingsView`: only the lines that the part needs. No moving, renaming or new formatting beside a change.
- New code stands in a new file where it can. A new page test goes to the end of its group.
- The version number, its line in the README and the pictures are changed only by the delivery.

## From main to the iPad

One delivery at a time:

1. It takes the newest commit of `main` and the music files that belong to it, and keeps to them. What reaches `main` later goes with the next delivery.
2. It sets the version number, and does the steps of [release.md](release.md).
3. The full set of checks and page tests runs once on that state. A fault is mended in `main`, taken over, and only the failed tests run again.
4. The app is installed as soon as they have passed. A fault found after that, or another branch that is ready, goes with the next delivery. The commit gets the tag of its version.

Whoever merges something that a player sees starts the delivery. If one runs already, whoever merged last starts the next one after it, with all that has come in since.
