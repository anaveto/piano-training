#!/usr/bin/python3 -I
"""python3 -I tools/test_unit.py: tools/rules.sh and tools/unit.py with a made-up tree, compiler and test runner: what is named before anything is built, which tests are asked for, what is said of their run, and that nothing counts as passed that did not run to its end. Seconds, without the app."""
import os, shutil, subprocess, sys, tempfile, unittest
from pathlib import Path

HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import unit

PROJECT = 'x /* not in RuleTests */ = { membershipExceptions = (Page.swift, ); };\ny = { membershipExceptions = (build.sh, main.swift, ); };'
SUITE = "struct %s {\n    init() { begin() }\n    @Test func first() {}\n    @Test func second() {}\n}\n"
# In place of Swift's compiler: it says which files it was given, and says what stands in "broken".
COMPILER = '#!/bin/zsh\nprint -rl -- ${(M)@:#*.swift} > "$TOP/compiled"; [[ ! -s "$TOP/broken" ]] || { cat "$TOP/broken"; exit 1 }\n'
# In place of Swift's test runner: it says what stands in the file of the first suite that it is asked for, and ends as "ends" says.
RUNNER = '''#!/bin/zsh
print -r -- "$DRAW|${(j: :)${@:#*/RuleTests}}" >> "$TOP/asked"; mkdir "$HOMEDIR/used" || exit 9
said="$TOP/says-${${${(M)@:#\\\\.*/*}[1]#\\\\.}%%/*}"; [[ ! -e "$said" ]] || cat "$said"; . "$TOP/ends"
'''


class Run(unittest.TestCase):
    """The whole of tools/rules.sh, from its start to what it prints and its exit code."""
    def setUp(self):
        own = tempfile.TemporaryDirectory(); self.addCleanup(own.cleanup); self.top = os.path.realpath(own.name)
        self.write("PianoTraining.xcodeproj/project.pbxproj", PROJECT); self.write("ends", "exit 0\n")
        for f in ("PianoTraining/Rule.swift", "PianoTraining/Page.swift", "PianoTraining/Book.pieces", "tools/session/NoPages.swift", "tools/session/main.swift", "tools/faults/Planted.swift", "Verovio/data/x"): self.write(f, "")
        for name in ("ATests", "BTests"): self.write(f"RuleTests/{name}.swift", SUITE % name)
        for f in ("rules.sh", "unit.py"): shutil.copy(HERE + "/" + f, self.top + "/tools/" + f)
        self.write("bin/xcrun", COMPILER, 0o755); self.write("chain/libexec/swift/pm/swiftpm-testing-helper", RUNNER, 0o755)

    def write(self, name, text, mode=0o644):
        path = Path(self.top, name); path.parent.mkdir(parents=True, exist_ok=True); path.write_text(text); path.chmod(mode)

    def says(self, suite, *lines, ends=None):
        self.write("says-" + suite, "".join(l + "\n" for l in lines))
        if ends: self.write("ends", ends)

    def rules(self, *names, **more):
        """The exit code and the lines of a run."""
        source = Path(self.top, "tools/unit.py"); source.write_text(source.read_text().replace('XCODE + "/Toolchains/XcodeDefault.xctoolchain/usr"', f'"{self.top}/chain"'))
        env = {"PATH": self.top + "/bin:/usr/bin:/bin", "HOME": self.top, "TOP": self.top, "TMPDIR": self.top, "AT_ONCE": "1", **more}
        r = subprocess.run(["/bin/zsh", self.top + "/tools/rules.sh", self.top + "/out", *names], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(r.stderr, "", r.stderr); return r.returncode, r.stdout.splitlines()

    def asked(self):
        return Path(self.top, "asked").read_text().splitlines()

    def test_a_suite_that_does_not_begin_anew_is_named_and_nothing_is_built(self):
        self.write("RuleTests/NewTests.swift", "struct NewTests {\n}\n")
        self.assertEqual(self.rules(), (1, ["WITHOUT begin() IN init(): NewTests.swift"])); self.assertFalse(os.path.exists(self.top + "/compiled"))

    def test_a_name_that_no_suite_or_test_has_is_named_and_nothing_is_built(self):
        for name in ("CTests", "ATests/third", "Tests"):
            with self.subTest(name): self.assertEqual(self.rules("ATests", name), (1, ["NO SUCH TEST: " + name]))
        self.assertFalse(os.path.exists(self.top + "/compiled"))

    def test_the_pages_and_the_start_of_a_program_are_not_built(self):
        self.says("ATests", "✔ Test first() passed after 0.001 seconds."); self.rules("ATests")
        self.assertEqual(Path(self.top, "compiled").read_text().split(), ["PianoTraining/Rule.swift", "tools/session/NoPages.swift", "RuleTests/ATests.swift", "RuleTests/BTests.swift", "tools/faults/Planted.swift"])

    def test_what_does_not_compile_is_named_and_nothing_is_run(self):
        self.write("broken", "Rule.swift:1:2: error: no such thing\nRule.swift:1:2: note: here\n")
        self.assertEqual(self.rules(), (1, ["Rule.swift:1:2: error: no such thing", "NOT BUILT"])); self.assertFalse(os.path.exists(self.top + "/asked"))

    def test_only_the_named_tests_are_asked_for(self):
        self.says("ATests", "✔ Test first() passed after 0.001 seconds."); self.rules("ATests/first", "BTests", DRAW="7")
        self.assertIn(r"--filter \.ATests/first\( --filter \.BTests/", self.asked()[0]); self.assertTrue(self.asked()[0].startswith("7|"))

    def test_all_are_asked_for_without_names_in_processes_beside_each_other(self):
        self.says("ATests", "✔ Test first() passed after 0.001 seconds."); self.says("BTests", "✔ Test first() passed after 0.001 seconds.")
        code, said = self.rules(AT_ONCE="4")
        self.assertEqual((code, said[-1].split(";")[0]), (0, "2 passed, 0 failed")); self.assertEqual(sorted(l.split("--filter ")[1] for l in self.asked()), [r"\.ATests/", r"\.BTests/"])

    def test_a_failure_is_told_once_with_what_stands_beside_it(self):
        issue = ["✘ Test first() recorded an issue at ATests.swift:3:5: Expectation failed: (a → 1) == 2", "↳ the left hand alone", "↳ a → false"]
        self.says("ATests", "◇ Test first() started.", *issue, *issue, "✘ Test first() failed after 0.002 seconds with 2 issues.", "✔ Test second() passed after 0.001 seconds.", "✘ Test run with 2 tests in 1 suite failed after 0.003 seconds with 2 issues.", ends="exit 1\n")
        code, said = self.rules("ATests")
        self.assertEqual((code, said[:-1], said[-1].split(";")[0]), (1, [issue[0], "    the left hand alone"], "1 passed, 1 failed"))

    def test_a_case_of_a_test_does_not_count_as_a_test(self):
        self.says("ATests", "◇ Test case passing 1 argument a → 1 to first(_:) started.", "✔ Test case passing 1 argument a → 1 to first(_:) passed after 0.001 seconds.", "✔ Test first(_:) with 2 test cases passed after 0.002 seconds.", "✔ Test run with 1 test in 1 suite passed after 0.003 seconds.")
        self.assertEqual(self.rules("ATests")[1][-1].split(";")[0], "1 passed, 0 failed")

    def test_a_program_that_ends_in_a_test_is_no_pass(self):
        self.says("ATests", "✔ Test second() passed after 0.001 seconds.", "◇ Test first() started.", ends="kill -KILL $$\n")   # of a signal that macOS takes for a crash it would keep a report
        code, said = self.rules("ATests")
        self.assertEqual((code, said[0]), (1, f"ENDED BEFORE ITS END by signal 9, in: first() ({self.top}/out/1.log)"))

    def test_an_end_without_a_word_is_no_pass(self):
        code, said = self.rules("ATests"); self.assertEqual((code, said[-1]), (1, "NO TEST WAS RUN"))


class Parts(unittest.TestCase):
    def test_the_longest_suites_begin_first_each_where_the_least_waits(self):
        self.assertEqual(unit.groups(["A", "B", "C", "D"], {"A": 1, "B": 9, "C": 5, "D": 3}, 2), [["B"], ["C", "D", "A"]])

    def test_suites_never_measured_are_spread_and_no_group_is_empty(self):
        self.assertEqual(unit.groups(["A", "B", "C"], {}, 2), [["A", "C"], ["B"]]); self.assertEqual(unit.groups(["A"], {}, 4), [["A"]])


if __name__ == "__main__":
    unittest.main()
