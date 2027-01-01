#!/usr/bin/python3 -I
"""python3 -I tools/test_unit.py: tools/rules.sh and tools/unit.py with a made-up tree, compiler and test runner: what is named before anything is built, which tests are asked for, what is said of their run, and that nothing counts as passed that did not run to its end. Half a minute, without the app."""
import os, shutil, subprocess, sys, tempfile, unittest
from pathlib import Path

HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import unit

PROJECT = 'x /* not in RuleTests */ = { membershipExceptions = (Page.swift, ); };\ny = { membershipExceptions = (build.sh, main.swift, ); };'
SUITE = "struct %s {\n    init() { begin() }\n    @Test func first() {}\n    @Test func second() {}\n}\n"
# In place of Swift's compiler: it says which files it was given, and says what stands in "broken".
COMPILER = '#!/bin/zsh\nprint -rl -- ${(M)@:#*.swift} > "$TOP/compiled"; [[ ! -s "$TOP/broken" ]] || { cat "$TOP/broken"; exit 1 }\n'
# In place of Swift's test runner: it says what stands in the files of the suites that it is asked for, and does what stands in "does-SUITE" after each.
RUNNER = r'''#!/bin/zsh
print -r -- "$DRAW|${(j: :)${@:#*/RuleTests}}" >> "$TOP/asked"; mkdir "$HOMEDIR/used" || exit 9
for suite in ${${${(M)@:#\\.*/*}#\\.}%%/*}; do
  [[ -e "$TOP/says-$suite" ]] || continue
  print "◇ Suite $suite started."; cat "$TOP/says-$suite"; . "$TOP/does-$suite"
done
'''


class Run(unittest.TestCase):
    """The whole of tools/rules.sh, from its start to what it prints and its exit code."""
    def setUp(self):
        own = tempfile.TemporaryDirectory(); self.addCleanup(own.cleanup); self.top = os.path.realpath(own.name)
        self.write("PianoTraining.xcodeproj/project.pbxproj", PROJECT)
        for f in ("PianoTraining/Rule.swift", "PianoTraining/Page.swift", "PianoTraining/Book.pieces", "tools/session/NoPages.swift", "tools/session/main.swift", "tools/faults/Planted.swift", "Verovio/data/x"): self.write(f, "")
        for name in ("ATests", "BTests"): self.write(f"RuleTests/{name}.swift", SUITE % name)
        for f in ("rules.sh", "unit.py"): shutil.copy(HERE + "/" + f, self.top + "/tools/" + f)
        self.write("bin/xcrun", COMPILER, 0o755); self.write("chain/libexec/swift/pm/swiftpm-testing-helper", RUNNER, 0o755)

    def write(self, name, text, mode=0o644):
        path = Path(self.top, name); path.parent.mkdir(parents=True, exist_ok=True); path.write_text(text); path.chmod(mode)

    def says(self, suite, *lines, does=""):
        self.write("says-" + suite, "".join(l + "\n" for l in lines)); self.write("does-" + suite, does + "\n")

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

    def test_the_music_and_the_engraving_librarys_data_lie_beside_the_tests(self):
        """Without them every sheet is empty: on 31 December 2026 a test took the first of none and ended the run."""
        self.says("ATests", "✔ Test first() passed after 0.001 seconds."); self.rules("ATests"); inside = self.top + "/build/unit/RuleTests.xctest/Contents/Resources/"
        self.assertEqual([os.path.exists(inside + f) for f in ("Book.pieces", "data/x", "Rule.swift")], [True, True, False])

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
        self.says("ATests", "◇ Test first() started.", *issue, *issue, "✘ Test first() failed after 0.002 seconds with 2 issues.", "✔ Test second() passed after 0.001 seconds.", "✘ Test run with 2 tests in 1 suite failed after 0.003 seconds with 2 issues.", does="exit 1")
        code, said = self.rules("ATests")
        self.assertEqual((code, said[:-1], said[-1].split(";")[0]), (1, [issue[0], "    the left hand alone"], "1 passed, 1 failed"))

    def test_a_case_of_a_test_does_not_count_as_a_test(self):
        self.says("ATests", "◇ Test case passing 1 argument a → 1 to first(_:) started.", "✔ Test case passing 1 argument a → 1 to first(_:) passed after 0.001 seconds.", "✔ Test first(_:) with 2 test cases passed after 0.002 seconds.", "✔ Test run with 1 test in 1 suite passed after 0.003 seconds.")
        self.assertEqual(self.rules("ATests")[1][-1].split(";")[0], "1 passed, 0 failed")

    def test_a_failure_is_counted_although_its_test_did_not_end(self):
        self.says("ATests", "✔ Test second() passed after 0.001 seconds.", "✘ Test first() recorded an issue at ATests.swift:3:5: Expectation failed", does="exit 1")
        code, said = self.rules("ATests"); self.assertEqual((code, said[-1].split(";")[0]), (1, "1 passed, 1 failed"))

    def test_a_test_that_failed_with_two_arguments_is_one(self):
        self.says("ATests", *[f"✘ Test first(_:) recorded an issue with 1 argument keys → {n} at ATests.swift:3:5: Expectation failed" for n in (25, 61)], "✘ Test first(_:) with 2 test cases failed after 3.000 seconds with 2 issues.", does="exit 1")
        code, said = self.rules("ATests"); self.assertEqual((code, said[-1].split(";")[0]), (1, "0 passed, 1 failed"))

    def test_a_test_that_ends_the_program_is_named_and_the_suites_after_it_run(self):
        self.says("ATests", "✔ Test second() passed after 0.001 seconds.", "◇ Test first() started.", does="kill -KILL $$")   # of a signal that macOS takes for a crash it would keep a report
        self.says("BTests", "✔ Test first() passed after 0.001 seconds.")
        code, said = self.rules()
        self.assertEqual((code, said[0], said[1].split(";")[0]), (1, f"✘ Test first() ended the program by signal 9, and the rest of its suite did not run ({self.top}/out/1.log)", "2 passed, 1 failed"))
        self.assertEqual([l.split("--filter ", 1)[1] for l in self.asked()], [r"\.ATests/ --filter \.BTests/", r"\.BTests/"])

    def hangs(self, does, hang):
        self.says("ATests", "✔ Test second() passed after 0.001 seconds.", "◇ Test first(_:) started.", "◇ Test case passing 1 argument keys → 61 to first(_:) started.", does=does)
        return self.rules("ATests", HANG=hang)

    def test_a_test_that_computes_without_end_is_ended_and_named(self):
        code, said = self.hangs("while :; do :; done", "3")
        self.assertRegex(said[0], r"^✘ Test first\(_:\) passing 1 argument keys → 61 hangs: [34567] s went by without a line of its log, 0 s of them without work"); self.assertEqual((code, said[1].split(";")[0]), (1, "1 passed, 1 failed"))

    def test_a_test_that_stands_is_ended_and_named(self):
        code, said = self.hangs("zmodload zsh/zselect; zselect -t 100000", "5")   # fixed wait: stands for a test that never goes on
        self.assertRegex(said[0], r"^✘ Test first\(_:\) passing 1 argument keys → 61 hangs: ([5-9]) s went by without a line of its log, \1 s of them without work"); self.assertEqual(code, 1)

    def test_a_test_that_waits_for_ever_and_computes_a_little_is_ended_and_named(self):
        # As one that a planted fault left asking whether something is so: 20 s of work in 90 minutes, and nothing ended it (1 January 2027).
        code, said = self.hangs("zmodload zsh/zselect; while :; do for i in {1..2000}; do :; done; zselect -t 20; done", "5")   # fixed wait: stands for what never comes
        self.assertRegex(said[0], r"^✘ Test first\(_:\) passing 1 argument keys → 61 hangs: [5-9] s went by without a line of its log"); self.assertEqual(code, 1)

    def test_an_end_without_a_word_is_no_pass(self):
        code, said = self.rules("ATests"); self.assertEqual((code, said[-1]), (1, "NO TEST WAS RUN"))


class Parts(unittest.TestCase):
    def test_the_time_in_which_a_test_waits_for_a_core_does_not_count(self):
        for what, passed, worked, ready, counts in [
            ("at work", 30, 30, 30, 30), ("waits for what never comes", 30, 0, 0, 30), ("ready, and gets a twentieth of a core", 30, 1.5, 30, 1.5),
            ("half the time ready without a core, half of it at rest", 30, 0, 15, 15), ("two threads on one core", 30, 30, 60, 30), ("eight threads, one core for a second", 30, 1, 240, 1)]:
            with self.subTest(what): self.assertEqual(unit.counted(passed, worked, ready), counts)

    def test_the_longest_suites_begin_first_each_where_the_least_waits(self):
        self.assertEqual(unit.groups(["A", "B", "C", "D"], {"A": 1, "B": 9, "C": 5, "D": 3}, 2), [["B"], ["C", "D", "A"]])

    def test_suites_never_measured_are_spread_and_no_group_is_empty(self):
        self.assertEqual(unit.groups(["A", "B", "C"], {}, 2), [["A", "C"], ["B"]]); self.assertEqual(unit.groups(["A"], {}, 4), [["A"]])


if __name__ == "__main__":
    unittest.main()
