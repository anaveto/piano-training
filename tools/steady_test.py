#!/usr/bin/env python3
"""The same check program tells the same in every run: python3 -I tools/steady_test.py (about 10 s, on a Mac).
Until 31 December 2026 each run went on with what the runs before it had kept in ~/Library/Preferences/NAME.plist (the tunes that were played, an open block), and two at once wrote into one file."""
import os, pathlib, re, subprocess, tempfile, unittest

HERE = pathlib.Path(__file__).resolve().parent
MAIN = '''import Foundation
steady()
let kept = UserDefaults.standard
if CommandLine.arguments.last == "leave" {
    atexit { print("taken apart") }
    print(NSHomeDirectory())
    leave(3)
}
print("kept before:", kept.stringArray(forKey: "tunes") ?? [])
kept.set((kept.stringArray(forKey: "tunes") ?? []) + ["a tune"], forKey: "tunes")
print("draws:", (0..<3).map { _ in Int.random(in: 0..<1000) }, "order:", Array(Set(["c", "d", "e", "f", "g", "a", "b"])))
if CommandLine.arguments.count > 1 {
    let own = Process()
    own.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
    try! own.run(); own.waitUntilExit()
}
print("kept after:", kept.stringArray(forKey: "tunes") ?? [])
'''


class Steady(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.folder = tempfile.TemporaryDirectory(); cls.addClassCleanup(cls.folder.cleanup)
        cls.program = pathlib.Path(cls.folder.name) / f"steady-test-{os.getpid()}"
        main = pathlib.Path(cls.folder.name) / "main.swift"; main.write_text(MAIN)
        dice = pathlib.Path(cls.folder.name) / "dice.swift"   # the rest of that file needs half the app
        dice.write_text("enum Leap {\n" + re.search(r"    struct Dice.*?\n    }\n", (HERE.parent / "PianoTraining/Leaps.swift").read_text(), re.S)[0] + "}\n")
        subprocess.run(["xcrun", "-sdk", "macosx", "swiftc", "-o", cls.program, main, dice, HERE / "session/steady.swift", HERE.parent / "PianoTraining/Chance.swift"], check=True, capture_output=True)
        cls.kept = pathlib.Path.home() / f"Library/Preferences/{cls.program.name}.plist"; cls.addClassCleanup(lambda: cls.kept.unlink(missing_ok=True))

    def told(self, *arguments, **more):
        done = subprocess.run([self.program, *arguments], capture_output=True, text=True, env={**os.environ, **more})
        self.assertEqual((done.returncode, done.stderr), (0, ""))
        return done.stdout.splitlines()

    def test_a_second_run_tells_the_same_as_the_first(self):
        first = self.told()
        self.assertEqual(first[0], "kept before: []")
        self.assertEqual(first[2], 'kept after: ["a tune"]')
        self.assertEqual(self.told(), first)

    def test_four_runs_at_once_tell_the_same(self):
        all_ = [subprocess.Popen([self.program], stdout=subprocess.PIPE, text=True) for _ in range(4)]
        self.assertEqual(len({one.communicate()[0] for one in all_}), 1)

    def test_a_program_that_starts_itself_again_shares_nothing_with_it(self):
        self.assertEqual([line for line in self.told("again") if line.startswith("kept before")], ["kept before: []"] * 2)

    def test_nothing_is_written_into_the_home_folder(self):
        self.told()
        self.assertFalse(self.kept.exists())

    def test_a_home_that_was_given_stays(self):
        with tempfile.TemporaryDirectory() as home:
            (pathlib.Path(home) / "mine").write_text("mine")
            self.told(CFFIXED_USER_HOME=home)
            self.assertEqual((pathlib.Path(home) / "mine").read_text(), "mine")

    def test_it_ends_before_anything_is_taken_apart(self):
        done = subprocess.run([self.program, "leave"], capture_output=True, text=True)
        self.assertEqual((done.returncode, done.stderr), (3, ""))
        home, = done.stdout.splitlines()
        self.assertIn("steady-home-", home)
        self.assertFalse(os.path.exists(home))

    def test_other_draws_on_wish(self):
        self.assertNotEqual(self.told(DRAW="2")[1], self.told()[1])


if __name__ == "__main__":
    unittest.main()
