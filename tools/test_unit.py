#!/usr/bin/python3 -I
"""python3 -I tools/test_unit.py: tools/rules.sh and tools/unit.py with a made-up tree, compiler and test runner: what is named before anything is built, which tests are asked for, what is said of their run, and that nothing counts as passed that did not run to its end. Half a minute, without the app."""
import os, shutil, signal, subprocess, sys, tempfile, time, unittest, unittest.mock
from pathlib import Path

HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import unit

PROJECT = 'x /* not in RuleTests */ = { membershipExceptions = (Page.swift, ); };\ny = { membershipExceptions = (build.sh, main.swift, ); };'
SUITE = "struct %s {\n    init() { begin() }\n    @Test func first() {}\n    @Test func second() {}\n}\n"
# In place of Swift's compiler: it says which files it was given, and says what stands in "broken".
COMPILER = '#!/bin/zsh\nprint -rl -- ${(M)@:#*.swift} > "$TOP/compiled"; [[ ! -s "$TOP/broken" ]] || { cat "$TOP/broken"; exit 1 }\n'
# In place of Swift's test runner: it says what stands in the files of the suites or tests that it is asked for, does what stands in "does-NAME" after each, and says at its end that it has come there.
RUNNER = r'''#!/bin/zsh
print -r -- "$DRAW|${(j: :)${@:#*/RuleTests}}" >> "$TOP/asked"; mkdir "$HOMEDIR/used" || exit 9
code=0
for name in ${(M)@:#\\.*/*}; do
  name=${${${name#\\.}%/}%\\\(}; suite=${name%%/*}; name=${name:s/\//./}
  [[ -e "$TOP/says-$name" ]] || continue
  [[ $suite == $last ]] || print "◇ Suite $suite started."; last=$suite; cat "$TOP/says-$name"; . "$TOP/does-$name"
done
print "✔ Test run with some tests in some suites passed after 0.001 seconds."; exit $code
'''
# At work without an end, as long as the run is there that started it.
WORKS = "while [[ $(ps -o ppid= -p $$) -ne 1 ]]; do for i in {1..20000}; do :; done; done"
PASSES = ["◇ Test first() started.", "✔ Test first() passed after 0.001 seconds."]
# Each way in which a test can end its program, between tests that pass.
ENDS = """import Foundation
import Testing
func begin() {}
func nothing<T>(_ one: T) -> [T] { ProcessInfo.processInfo.environment["NEVER"] == nil ? [] : [one] }
func deep(_ n: Int) -> Int { n < 0 ? 0 : 1 + deep(n + 1) % 7 }
struct EmptyTests {
    init() { begin() }
    @Test func aFirst() { #expect(nothing(1)[0] == 1) }
    @Test func bPasses() {}
    @Test func cNil() { #expect(nothing(1).first! == 1) }
    @Test(arguments: [1, 2]) func dCase(n: Int) { if n == 2 { #expect(nothing(n)[1] == 1) } }
    @Test func ePasses() {}
    @Test func fLeaves() { exit(0) }
    @Test func gDeep() { _ = Planted.done(-1); #expect(deep(1) == 0) }
    @Test func hWaits() async { await Task.detached { _ = nothing(1)[0] }.value }
    @Test func iLater() { DispatchQueue.main.async { exit(0) } }
    @Test func jPasses() async throws { try await Task.sleep(for: .milliseconds(200)) }   // fixed wait: in it the block of the test before runs
    @Test func kLast() { fatalError() }
}
struct StartTests {
    init() { begin(); _ = nothing(1)[0] }
    @Test func only() {}
}
struct WellTests {
    init() { begin() }
    @Test func aFirst() {}
    @Test func fails() { #expect(nothing(1).count == 1) }
}
"""
ENDLESS = """import Foundation
import Testing
func begin() {}
func here() { try! "\\(getpid())".write(toFile: ProcessInfo.processInfo.environment["PID"]!, atomically: true, encoding: .utf8) }
struct EndlessTests {
    init() { begin() }
    @Test func works() { here(); while ProcessInfo.processInfo.environment["NEVER"] == nil {} }
    @Test func waits() async { here(); await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in } }
}
"""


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

    def says(self, name, *lines, does=""):
        name = name.replace("/", "."); self.write("says-" + name, "".join(l + "\n" for l in lines)); self.write("does-" + name, does + "\n")

    def rules(self, *names, **more):
        """The exit code and the lines of a run."""
        r = self.begun(*names, **more); said, wrong = r.communicate(timeout=900)   # only so that it ends at last: at a load of 145 a minute was too short (1 January 2027)
        self.assertEqual(wrong, "", wrong); return r.returncode, said.splitlines()

    def begun(self, *names, **more):
        source = Path(self.top, "tools/unit.py"); source.write_text(source.read_text().replace('XCODE + "/Toolchains/XcodeDefault.xctoolchain/usr"', f'"{self.top}/chain"'))
        env = {"PATH": self.top + "/bin:/usr/bin:/bin", "HOME": self.top, "TOP": self.top, "TMPDIR": self.top, "AT_ONCE": "1", **more}
        return subprocess.Popen(["/bin/zsh", self.top + "/tools/rules.sh", self.top + "/out", *names], env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)

    def until(self, isSo):
        end = time.time() + 600   # only so that it ends at last
        while not isSo():
            self.assertLess(time.time(), end); time.sleep(0.1)   # fixed wait: between two looks

    @staticmethod
    def goes(pid):
        try: os.kill(pid, 0); return True
        except ProcessLookupError: return False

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

    def test_a_suite_in_two_programs_is_measured_as_one(self):
        kept = Path(self.top, "build/rules.seconds"); kept.parent.mkdir(exist_ok=True); kept.write_text("ATests 90.0\nATests/first 50.0\nATests/second 40.0\n")
        for name, seconds in [("first", 3), ("second", 2)]: self.says(f"ATests/{name}", "◇ Suite ATests started.", f"◇ Test {name}() started.", f"✔ Test {name}() passed after {seconds}.000 seconds.", f"✔ Suite ATests passed after {seconds}.000 seconds.")
        code, said = self.rules("ATests", AT_ONCE="2"); self.assertEqual((code, said[-1].split(";")[0]), (0, "2 passed, 0 failed")); self.assertEqual(kept.read_text(), "ATests 5.0\nATests/first 3.0\nATests/second 2.0\n")

    def test_nothing_is_kept_of_a_test_that_is_named_by_a_sentence(self):
        """Each tree reads the file by its own rule, and older ones take the second word for the seconds: no run of theirs got past its build (2 January 2027)."""
        self.says("ATests", "◇ Suite ATests started.", "◇ Test \"Its name has words\" started.", "✔ Test \"Its name has words\" passed after 3.000 seconds.", "✔ Suite ATests passed after 3.000 seconds.")
        self.assertEqual(self.rules("ATests")[0], 0); self.assertEqual(Path(self.top, "build/rules.seconds").read_text(), "ATests 3.0\n")

    def test_what_one_tree_has_measured_serves_all_trees_of_its_clone(self):
        """Of some tests of a suite nothing is kept, and a build of another kind, in a folder of its own, leaves the times as they are."""
        subprocess.run(["git", "init", "-q", self.top], check=True); there = Path(self.top, ".git/rules.seconds"); there.write_text("ATests 9.0\nCTests 5.0\n")
        self.says("ATests", "✔ Test first() passed after 0.001 seconds.", "✔ Suite ATests passed after 3.000 seconds."); self.says("ATests/first", "✔ Test first() passed after 0.001 seconds.", "✔ Suite ATests passed after 1.000 seconds.")
        self.rules("ATests/first"); self.assertEqual(there.read_text(), "ATests 9.0\nCTests 5.0\n")
        self.rules("ATests", UNIT=self.top + "/build/other"); self.assertEqual(there.read_text(), "ATests 9.0\nCTests 5.0\n")
        self.rules("ATests"); self.assertEqual(there.read_text(), "ATests 3.0\nATests/first 0.001\nCTests 5.0\n")
        self.assertEqual([f.name for f in there.parent.glob("rules.seconds*")], ["rules.seconds"])

    def test_a_test_named_by_a_sentence_stands_among_the_seconds(self):
        """Another tree keeps the seconds of single tests in the same file, and some of them are named in words."""
        subprocess.run(["git", "init", "-q", self.top], check=True); there = Path(self.top, ".git/rules.seconds"); there.write_text('ATests 9.0\nCTests/"The page goes past its edges" 0.5\n')
        self.says("ATests", "✔ Test first() passed after 0.001 seconds.", "✔ Suite ATests passed after 3.000 seconds.")
        self.assertEqual(self.rules("ATests")[1][-1].split(";")[0], "1 passed, 0 failed"); self.assertEqual([l.split(" ")[0] for l in there.read_text().splitlines()], ["ATests", "ATests/first", "CTests/\"The"])

    def test_a_failure_is_told_once_with_what_stands_beside_it(self):
        issue = ["✘ Test first() recorded an issue at ATests.swift:3:5: Expectation failed: (a → 1) == 2", "↳ the left hand alone", "↳ a → false"]
        self.says("ATests", "◇ Test first() started.", *issue, *issue, "✘ Test first() failed after 0.002 seconds with 2 issues.", "✔ Test second() passed after 0.001 seconds.", "✘ Test run with 2 tests in 1 suite failed after 0.003 seconds with 2 issues.", does="code=1")
        code, said = self.rules("ATests")
        self.assertEqual((code, said[:-1], said[-1].split(";")[0]), (1, [issue[0], "    the left hand alone"], "1 passed, 1 failed"))

    def test_what_this_copy_of_the_app_has_nothing_for_is_named_and_counted(self):
        self.says("ATests", *PASSES, '➜ Test second(_:) skipped: "this copy of the app has no pieces for the exercises"'); self.says("BTests", '➜ Suite BTests skipped: "no scans here"', *PASSES)
        code, said = self.rules("ATests", "BTests")
        self.assertEqual((code, said[:-1], said[-1].split(";")[0]), (0, ["NOT RUN, no scans here: BTests", "NOT RUN, this copy of the app has no pieces for the exercises: second(_:)"], "2 passed, 0 failed, 2 NOT RUN"))

    def test_a_case_of_a_test_does_not_count_as_a_test(self):
        self.says("ATests", "◇ Test case passing 1 argument a → 1 to first(_:) started.", "✔ Test case passing 1 argument a → 1 to first(_:) passed after 0.001 seconds.", "✔ Test first(_:) with 2 test cases passed after 0.002 seconds.", "✔ Test run with 1 test in 1 suite passed after 0.003 seconds.")
        self.assertEqual(self.rules("ATests")[1][-1].split(";")[0], "1 passed, 0 failed")

    def test_a_failure_is_counted_although_its_test_did_not_end(self):
        self.says("ATests", "✔ Test second() passed after 0.001 seconds.", "✘ Test first() recorded an issue at ATests.swift:3:5: Expectation failed", does="code=1")
        code, said = self.rules("ATests"); self.assertEqual((code, said[-1].split(";")[0]), (1, "1 passed, 1 failed"))

    def test_a_test_that_failed_with_two_arguments_is_one(self):
        self.says("ATests", *[f"✘ Test first(_:) recorded an issue with 1 argument keys → {n} at ATests.swift:3:5: Expectation failed" for n in (25, 61)], "✘ Test first(_:) with 2 test cases failed after 3.000 seconds with 2 issues.", does="code=1")
        code, said = self.rules("ATests"); self.assertEqual((code, said[-1].split(";")[0]), (1, "0 passed, 1 failed"))

    def test_a_test_that_ends_the_program_is_named_and_all_after_it_run(self):
        """ReadingTests ended at its tenth test of 27, and the others did not run (1 January 2027)."""
        self.write("RuleTests/ATests.swift", "struct ATests {\n    init() { begin() }\n" + "".join(f"    @Test func {n}() {{}}\n" for n in ("first", "second", "third")) + "}\n")
        # BTests has a test of the same name as one that ran. Of a signal that macOS takes for a crash it would keep a report.
        self.says("ATests", *PASSES, "◇ Test second() started.", does="kill -KILL $$"); self.says("ATests/third", *(l.replace("first", "third") for l in PASSES)); self.says("BTests", *PASSES)
        code, said = self.rules()
        self.assertEqual((code, said[0], said[1].split(";")[0]), (1, f"✘ Test second() ended the program by signal 9 ({self.top}/out/1.log)", "3 passed, 1 failed"))
        self.assertEqual([l.split("--filter ", 1)[1] for l in self.asked()], [r"\.ATests/ --filter \.BTests/", r"\.ATests/third\( --filter \.BTests/"])

    def test_two_that_end_the_program_are_both_named(self):
        self.says("ATests", "◇ Test first() started.", does="kill -KILL $$"); self.says("ATests/second", "◇ Test second() started.", does="exit 0"); self.says("BTests", *PASSES)
        code, said = self.rules()
        self.assertEqual((code, [l.split(" (")[0] for l in said[:2]], said[2].split(";")[0]), (1, ["✘ Test first() ended the program by signal 9", "✘ Test second() ended the program with 0"], "1 passed, 2 failed"))

    def test_an_end_between_two_tests_is_no_pass(self):
        """A block that runs when its test is over: nothing is open then, and the code may be that of a good run."""
        self.says("ATests", *PASSES, does="exit 0"); self.says("ATests/second", *(l.replace("first", "second") for l in PASSES)); self.says("BTests", *PASSES)
        code, said = self.rules()
        self.assertEqual((code, said[0], len(self.asked())), (1, f"✘ Test first() was over, then it ended the program with 0 ({self.top}/out/1.log)", 2)); self.assertIn("3 passed", said[1])

    def test_a_fault_that_was_expected_and_came_is_a_pass(self):
        self.says("ATests", "◇ Test first() started.", "━ Test first() recorded a known issue at ATests.swift:3:5: Issue recorded", "━ Test first() passed after 0.001 seconds with 1 known issue.", "━ Test run with 1 test in 1 suite passed after 0.001 seconds with 1 known issue.", does="exit 0")
        code, said = self.rules("ATests"); self.assertEqual(code, 0, said); self.assertIn("1 passed, 0 failed", said[-1])

    def test_an_end_before_the_first_test_is_told_once(self):
        self.says("ATests", does="kill -KILL $$")
        code, said = self.rules(); self.assertEqual((code, said[0], len(self.asked())), (1, f"✘ Test (none had begun) ended the program by signal 9 ({self.top}/out/1.log)", 1))

    def test_of_a_suite_with_three_that_hang_the_rest_is_named(self):
        """Each takes HANG seconds, five minutes as a rule."""
        names = ["one", "two", "three", "four", "five"]; self.write("RuleTests/ATests.swift", "struct ATests {\n    init() { begin() }\n" + "".join(f"    @Test func {n}() {{}}\n" for n in names) + "}\n")
        for name, n in zip(["ATests", *(f"ATests/{n}" for n in names[1:])], names): self.says(name, f"◇ Test {n}() started.", does=WORKS)
        self.says("BTests", *PASSES); code, said = self.rules(HANG="1")
        self.assertEqual((code, [l.split(" hangs")[0] for l in said[:3]], said[3]), (1, [f"✘ Test {n}()" for n in names[:3]], "✘ Not run after three that hang: ATests/four ATests/five")); self.assertIn("1 passed, 3 failed", said[4])

    def hangs(self, does, hang):
        self.says("ATests", *(l.replace("first", "second") for l in PASSES), "◇ Test first(_:) started.", "◇ Test case passing 1 argument keys → 61 to first(_:) started.", does=does)
        return self.rules("ATests", HANG=hang)

    def test_a_test_that_computes_without_end_is_ended_and_named(self):
        code, said = self.hangs(WORKS, "3")
        self.assertRegex(said[0], r"^✘ Test first\(_:\) passing 1 argument keys → 61 hangs: \d+ s went by without a line of its log, \d+ s of them without work"); self.assertEqual((code, said[1].split(";")[0]), (1, "1 passed, 1 failed"))

    def test_a_test_that_stands_is_ended_and_named(self):
        code, said = self.hangs("zmodload zsh/zselect; zselect -t 9000", "5")   # fixed wait: stands for a test that never goes on
        self.assertRegex(said[0], r"^✘ Test first\(_:\) passing 1 argument keys → 61 hangs: \d+ s went by without a line of its log, \d+ s of them without work"); self.assertEqual(code, 1)

    def test_a_test_that_waits_for_ever_and_computes_a_little_is_ended_and_named(self):
        # As one that a planted fault left asking whether something is so: 20 s of work in 90 minutes, and nothing ended it (1 January 2027).
        code, said = self.hangs("zmodload zsh/zselect; while [[ $(ps -o ppid= -p $$) -ne 1 ]]; do for i in {1..2000}; do :; done; zselect -t 20; done", "5")   # fixed wait: stands for what never comes
        self.assertRegex(said[0], r"^✘ Test first\(_:\) passing 1 argument keys → 61 hangs: \d+ s went by without a line of its log"); self.assertEqual(code, 1)

    def test_what_require_gives_is_not_called_at_once(self):
        """Each of these aborted the compiler on 2 January 2027, and its message named no line; the forms of `fine` did not."""
        bad = ["try #require(pass(to, level))()", "_ = try #require(c.g)(1)", "#expect(try #require(c.g)(1) == 1)", "(try #require(c.f))()", "try #require(c.o)?(1)", "try #require(c.o)!(1)", "try #require(c.g).self(1)", "try #require(\n            c.f, \"it has (none\")()"]
        fine = ["let back = try #require(c.f); back()", "_ = try #require(c.a)[0]", "_ = try #require(c.a).count { $0 > 1 }", "try #require(c.k)[0]()", "try made(try #require(c.a))()", "try #require(c.f)\n        (1, 2)"]
        for line in bad + fine:
            with self.subTest(line):
                self.write("RuleTests/ATests.swift", f"struct ATests {{\n    init() {{ begin() }}\n    @Test func first() throws {{\n        {line}\n    }}\n}}\n")
                said = "CALLED AT ONCE, THE COMPILER ABORTS, `let` FIRST: ATests.swift:4"
                (self.assertEqual if line in bad else self.assertNotEqual)(self.rules(), (1, [said]))

    def test_a_test_outside_its_suite_is_named_and_nothing_is_built(self):
        self.write("RuleTests/ATests.swift", SUITE % "ATests" + "@MainActor @Test(arguments: [1]) func third(n: Int) {}\n")
        self.assertEqual(self.rules(), (1, ["A TEST OUTSIDE ITS SUITE NEVER RUNS: ATests.swift"])); self.assertFalse(os.path.exists(self.top + "/compiled"))

    def test_a_run_that_is_told_to_end_begins_nothing_more(self):
        """Each group began its rest anew once its runner was killed, and the run stood for five minutes more (1 January 2027). The files of a test give the clean-up something to do."""
        self.says("ATests", "◇ Test first() started.", does='for i in {1..3000}; do : > "$HOMEDIR/$i"; done; print $$ > "$TOP/at-work"; ' + WORKS)
        for how in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
            with self.subTest(how):
                for f in ("asked", "at-work"): Path(self.top, f).unlink(missing_ok=True)
                run = self.begun("ATests"); self.until(lambda: os.path.exists(self.top + "/at-work") and Path(self.top, "at-work").read_text().strip() or run.poll() is not None); own = int(Path(self.top, "at-work").read_text())
                run.send_signal(how); said = run.communicate(timeout=600); self.assertEqual((run.returncode, *said), (1, "", ""))
                self.assertEqual(len(self.asked()), 1); self.until(lambda: not self.goes(own) and not [f for f in os.listdir(self.top) if f.startswith("unit-")])

    def test_an_end_without_a_word_is_no_pass(self):
        code, said = self.rules("ATests"); self.assertEqual((code, said[-1]), (1, "NO TEST WAS RUN"))


class Real(unittest.TestCase):
    setUp, write, until, goes = Run.setUp, Run.write, Run.until, staticmethod(Run.goes)
    """Swift's own compiler and runner, with a program of three suites."""
    def test_each_way_to_end_the_program(self):
        for name in ("ATests", "BTests"): os.remove(f"{self.top}/RuleTests/{name}.swift")
        self.write("RuleTests/EndsTests.swift", ENDS); shutil.copy(HERE + "/faults/Planted.swift", self.top + "/tools/faults/Planted.swift")
        # With FAULT the program ends by itself where it would crash, with 99: macOS keeps no report. Planted.done gives the thread whose stack runs full another one for that.
        r = subprocess.run(["/bin/zsh", self.top + "/tools/rules.sh", self.top + "/out"], env=dict(os.environ, FAULT="-1", AT_ONCE="1"), capture_output=True, text=True, timeout=900)
        ends = [l.split(" (/")[0] for l in r.stdout.splitlines() if "the program" in l]; at = lambda name: f"✘ Test {name} ended the program with "
        self.assertEqual(ends, [at("aFirst()") + "99", at("cNil()") + "99", at("dCase(n:)").replace(" ended", " passing 1 argument n → 2 ended") + "99", at("fLeaves()") + "0", at("gDeep()") + "99", at("hWaits()") + "99", ends[6], at("kLast()") + "99", at("only()") + "99"], r.stdout + r.stderr)
        self.assertRegex(ends[6], r"Test (iLater\(\)( was over, then it)?|jPasses\(\)) ended the program with 0$"); self.assertEqual(r.returncode, 1)
        self.assertTrue(any("fails() recorded an issue" in l for l in r.stdout.splitlines()))

    def test_it_ends_with_the_run_that_started_it(self):
        """Killed by its own caller, a run of this file left one at work for an hour (1 January 2027)."""
        for name in ("ATests", "BTests"): os.remove(f"{self.top}/RuleTests/{name}.swift")
        self.write("RuleTests/EndlessTests.swift", ENDLESS); shutil.copy(HERE + "/faults/Planted.swift", self.top + "/tools/faults/Planted.swift")
        for name in ("works", "waits"):
            with self.subTest(name):
                run = subprocess.Popen([sys.executable, "-I", self.top + "/tools/unit.py", self.top + "/out-" + name, "EndlessTests/" + name], env=dict(os.environ, PID=f"{self.top}/{name}"), stdout=subprocess.DEVNULL)
                self.until(lambda: os.path.exists(f"{self.top}/{name}") or run.poll() is not None); own = int(Path(self.top, name).read_text()); os.kill(own, 0)
                run.kill(); run.wait(); self.until(lambda: not self.goes(own))


class Held(unittest.TestCase):
    """A program of tests that does nothing at all, looked at every two seconds; the clock is the list of these moments."""
    def watched(self, moments):
        clock, ended = iter(moments), []
        class Tests:
            pid = 0
            def wait(self, limit=None):
                if limit is None or not left[0]: return 0
                left[0] -= 1; raise subprocess.TimeoutExpired("tests", limit)
        left = [len(moments) - 1]
        with tempfile.NamedTemporaryFile() as log, unittest.mock.patch.object(unit, "spent", lambda pid: (0.0, 0.0)), unittest.mock.patch.object(unit.time, "time", lambda: next(clock)), \
                unittest.mock.patch.object(unit.os, "killpg", lambda *_: ended.append(True)):
            return unit.watch(Tests(), log.name, 300, 120), bool(ended)

    def test_one_that_stands_is_ended(self):
        code, ended = self.watched([1000 + 2 * n for n in range(100)]); self.assertTrue(ended); self.assertIn("without work", code)

    def test_ten_minutes_held_are_no_time_for_it(self):
        self.assertEqual(self.watched([1000 + 2 * n + (600 if n > 20 else 0) for n in range(50)]), (0, False))


class Parts(unittest.TestCase):
    def test_the_time_in_which_a_test_waits_for_a_core_does_not_count(self):
        for what, passed, worked, ready, counts in [
            ("at work", 30, 30, 30, 30), ("waits for what never comes", 30, 0, 0, 30), ("ready, and gets a twentieth of a core", 30, 1.5, 30, 1.5),
            ("half the time ready without a core, half of it at rest", 30, 0, 15, 15), ("two threads on one core", 30, 30, 60, 30), ("eight threads, one core for a second", 30, 1, 240, 1)]:
            with self.subTest(what): self.assertEqual(unit.counted(passed, worked, ready), counts)

    def test_the_longest_suites_begin_first_each_where_the_least_waits(self):
        self.assertEqual(unit.groups(["A", "B", "C", "D"], {"A": 1, "B": 9, "C": 5, "D": 3}, 2), [["B"], ["C", "D", "A"]])

    def test_a_long_suite_is_shared_out_test_by_test(self):
        """A test that is new to it takes as long as one of the others. A suite measured as a whole only, one that is short, and a test that was asked for stay as they are."""
        text = "struct ATests {\n    @Test func one() {}\n    @Test func two() {}\n    @Test func new() {}\n}\nstruct BTests {\n    @Test func one() {}\n}\n"; long = {"ATests": 90, "ATests/one": 80, "ATests/two": 10, "BTests": 15, "BTests/one": 15}
        self.assertEqual(unit.groups(["ATests", "BTests"], long, 2, text), [["ATests/one"], ["ATests/new", "BTests", "ATests/two"]])
        self.assertEqual(unit.groups(["ATests", "BTests"], {"ATests": 90, "BTests": 15}, 2, text), [["ATests"], ["BTests"]])
        self.assertEqual(unit.groups(["ATests/two", "BTests"], long, 2, text), [["BTests"], ["ATests/two"]])

    def test_suites_never_measured_are_spread_and_no_group_is_empty(self):
        self.assertEqual(unit.groups(["A", "B", "C"], {}, 2), [["A", "C"], ["B"]]); self.assertEqual(unit.groups(["A"], {}, 4), [["A"]])

    def test_a_suite_with_files_of_its_own_runs_in_a_program_of_its_own(self):
        self.assertEqual(unit.groups(["A", "MadeMusicRunTests/a", "B", "MadeMusicTests"], {"A": 1, "B": 9}, 1), [["MadeMusicRunTests/a", "MadeMusicTests"], ["B", "A"]])
        self.assertEqual(unit.groups(["MadeMusicTests"], {}, 4), [["MadeMusicTests"]])

    def test_the_suites_whose_texts_are_kept_never_share_a_program_with_the_apps_own_music(self):
        """Each half gets programs by its time. WorkRunTests keeps no text and needs the app's tunes."""
        long = {"RunTests": 30, "PlanRunTests": 30, "ATests": 20, "BTests": 20, "WorkRunTests": 20}
        self.assertEqual(unit.groups(list(long), long, 4), [["PlanRunTests"], ["RunTests"], ["ATests", "WorkRunTests"], ["BTests"]])
        self.assertEqual(unit.groups(["RunTests/a", "ATests"], {"ATests": 90}, 2), [["RunTests/a"], ["ATests"]])
        self.assertEqual(unit.apart(["RuleTests.A/one()/A.swift:1:1", "RuleTests.MadeMusicTests/two()/M.swift:1:1"]), [["RuleTests.MadeMusicTests/two()/M.swift:1:1"], ["RuleTests.A/one()/A.swift:1:1"]])


if __name__ == "__main__":
    unittest.main()
