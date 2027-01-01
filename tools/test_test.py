"""Tests of tools/test.sh and of the start of tools/rules.sh: the whole script runs, with a made-up xcodebuild, simulator and test piano in place of the real ones.
   python3 -I tools/test_test.py     (seconds, without Xcode)"""
import os, pathlib, shutil, signal, stat, subprocess, tempfile, time, unittest

GROUP = "PageTests.MadeUpTests"
PASSED = "✔ Test run with 1 test in 1 suite passed after 1.000 seconds."

XCRUN = """#!/bin/zsh
case "$*" in
  "simctl list devices"*) print "    Test iPad 1 (00000000-0000-0000-0000-000000000001) (Booted)";;
  *"log stream"*) print "a word of the app"; exec sleep 60;;
  *fakepiano) exec "${@[-1]}";;
esac
"""

# Writes down what it is told, one line each, until it is told to quit or to END, if that is given.
PIANO = """#!/bin/zsh
while IFS= read -r line; do [[ "$line" == quit ]] && exit; print -r -- "$line"; [[ "$line" != "${END:-}" ]] || exit; done
"""

# As xcodebuild does: what the way out does not take at once is left out.
XCODEBUILD = """#!/usr/bin/env python3
import os, sys, time
if "test-without-building" not in sys.argv: sys.exit()
os.set_blocking(1, False)
for piece in open(os.environ["TOLD"], encoding="utf-8").read().split("<pause>"):
    for line in piece.splitlines(keepends=True):
        try: os.write(1, line.encode())
        except BlockingIOError: pass
    time.sleep(float(os.environ["PAUSE"]))   # fixed wait: the pause in the output is what the case is about
"""


class TestRun(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(); self.addCleanup(folder.cleanup)
        self.tree = pathlib.Path(folder.name).resolve(); self.out = self.tree / "out"
        here = pathlib.Path(__file__).resolve().parent
        self.put("tools/test.sh", (here / "test.sh").read_text())
        self.put("tools/piano.sh", '#!/bin/zsh\ncp "${0:A:h}/fakepiano" "$1/fakepiano"\n')
        self.put("tools/fakepiano", PIANO)
        self.put("PianoTraining.xcodeproj/project.pbxproj", "PRODUCT_BUNDLE_IDENTIFIER = made.up; INFO\n")
        self.put("home/Library/Caches/piano-training-tests/size", "1\n")
        for name, text in {"xcrun": XCRUN, "xcodebuild": XCODEBUILD, "pgrep": "#!/bin/zsh\n", "renice": "#!/bin/zsh\n"}.items():
            self.put("bin/" + name, text)

    def put(self, name, text):
        file = self.tree / name; file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text, encoding="utf-8"); file.chmod(file.stat().st_mode | stat.S_IXUSR)

    def run_told(self, told, pause=0, **more):
        """Runs the script on an xcodebuild that says `told`; the exit code, the lines of the log, what the piano was told and the steps that a test finds done."""
        self.put("told", told)
        environment = {"HOME": str(self.tree / "home"), "TMPDIR": str(self.tree), "PATH": f"{self.tree}/bin:/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_GB.UTF-8",
                       "TOLD": str(self.tree / "told"), "PAUSE": str(pause), **more}
        run = subprocess.Popen([str(self.tree / "tools/test.sh"), str(self.out), GROUP], env=environment, start_new_session=True,
                               stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try: code = run.wait(timeout=60)
        finally:
            try: os.killpg(run.pid, signal.SIGKILL)   # what a run that did not end leaves behind
            except ProcessLookupError: pass
        log, piano = ((self.out / (GROUP + end)).read_text(encoding="utf-8").splitlines() for end in (".log", ".piano.log"))
        steps = self.out / (GROUP + ".steps")
        return code, log, piano, steps.read_text(encoding="utf-8").splitlines() if steps.exists() else []

    def test_every_line_and_step_arrives_when_many_come_at_once(self):
        lines = [f"STEP keys {n}" if n % 100 == 0 else f"PianoTraining[1:2] [app] line {n} of a test that says much at once" for n in range(20_000)] + [PASSED]
        code, log, piano, steps = self.run_told("\n".join(lines) + "\n")
        self.assertEqual(len(log), 20_002)   # and the line that names the group
        self.assertEqual(log[:20_001], lines)
        self.assertEqual(steps, [f"STEP keys {n}" for n in range(0, 20_000, 100)])
        self.assertEqual(piano, ["a word of the app"])   # the steps come to it in the app's log, in their order
        self.assertEqual(code, 0)

    def test_a_line_that_comes_in_two_pieces_is_one_step(self):
        code, log, _, steps = self.run_told(f"STEP ke<pause>ys 60 64\n{PASSED}\n", pause=0.5)
        self.assertEqual(log[:2], ["STEP keys 60 64", PASSED])
        self.assertEqual(steps, ["STEP keys 60 64"])
        self.assertEqual(code, 0)

    def test_a_last_line_without_its_end_is_kept(self):
        code, log, _, _ = self.run_told("one\n" + PASSED)
        self.assertEqual(log[:2], ["one", PASSED])
        self.assertEqual(code, 0)

    def test_the_run_ends_with_the_test_piano_and_says_so(self):
        # Each piece is a second: without the end of the run it would go on for two minutes.
        code, log, _, _ = self.run_told("STEP keys 1\n" + "<pause>a line\n" * 120 + PASSED + "\n", pause=1, END="a word of the app")
        self.assertIn("error: the test piano has ended, and the run with it", log[-2])
        self.assertEqual(code, 1)


# The build folder of a run. This xcodebuild notes in $STAND that its test has begun, and ends it when the file "wait" is gone.
BUILDER = """#!/bin/zsh
dd=${@[$(( ${@[(i)-derivedDataPath]} + 1 ))]}
if [[ $* == *build-for-testing* ]]; then mkdir -p $dd/Build; print app > $dd/Build/app; [[ ! -e $STAND/broken ]] || { print "error: broken"; exit 1 }; exit; fi
: > $STAND/began.$$; while [[ -e $STAND/wait ]]; do sleep 0.05; done
[[ -e $dd/Build/app ]] && print "Test Case '-[UITests testOne]' passed (1.0 seconds)." || print "Test Case '-[UITests testOne]' failed (1.0 seconds)."
"""
SIMULATORS = """#!/bin/zsh
case "$*" in ("simctl list devices"*) print "    Test iPad 1 (00000000-0000-0000-0000-000000000001) (Booted)"; print "    Test iPad 2 (00000000-0000-0000-0000-000000000002) (Booted)";; (*fakepiano*) cat > /dev/null;; esac
"""


class BuildFolder(unittest.TestCase):
    def setUp(self):
        self.top = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, self.top, True)
        self.tree = os.path.join(self.top, "tree"); bin_ = os.path.join(self.top, "bin")
        for folder in ("tree/tools", "tree/UITests", "tree/PianoTraining.xcodeproj", "home", "bin"):
            os.makedirs(os.path.join(self.top, folder))
        for name in ("test.sh", "quiet-simulator.txt"):
            shutil.copy(os.path.join(os.path.dirname(os.path.abspath(__file__)), name), os.path.join(self.tree, "tools"))
        open(os.path.join(self.tree, "PianoTraining.xcodeproj/project.pbxproj"), "w").close()
        for path, text in ((bin_ + "/xcodebuild", BUILDER), (bin_ + "/xcrun", SIMULATORS), (self.tree + "/tools/piano.sh", "#!/bin/zsh\n")):
            with open(path, "w") as f:
                f.write(text)
            os.chmod(path, 0o755)
        self.env = {"PATH": bin_ + ":/usr/bin:/bin:/usr/sbin:/sbin", "HOME": os.path.join(self.top, "home"), "STAND": self.top}

    def start(self, out):
        return subprocess.Popen(["/bin/zsh", os.path.join(self.tree, "tools/test.sh"), os.path.join(self.top, out), "testOne"], env=self.env,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)

    def run_one(self, out):
        run = self.start(out); text = run.communicate(timeout=60)[0]
        return run.returncode, text

    def folders(self, out):
        """The real build folders after a run: of the run's own and of the tree."""
        own = os.path.join(self.top, out, "dd")
        return os.path.isdir(own) and not os.path.islink(own), os.path.exists(os.path.join(self.tree, "build/dd-pages/Build/app"))

    def test_two_runs_leave_one_build(self):
        self.assertEqual([self.run_one("one")[0], self.run_one("two")[0]], [0, 0])
        self.assertEqual([self.folders("one"), self.folders("two")], [(False, True), (False, True)])

    def test_a_run_beside_another_leaves_the_other_its_build_and_none_of_its_own(self):
        open(os.path.join(self.top, "wait"), "w").close()
        first = self.start("one"); end = time.monotonic() + 60
        while not any(n.startswith("began.") for n in os.listdir(self.top)) and time.monotonic() < end:
            time.sleep(0.05)
        made = os.stat(os.path.join(self.tree, "build/dd-pages/Build/app")).st_mtime_ns
        second = self.start("two")
        while sum(n.startswith("began.") for n in os.listdir(self.top)) < 2 and time.monotonic() < end:
            time.sleep(0.05)
        during = self.folders("two")[0]; os.remove(os.path.join(self.top, "wait"))
        first.communicate(timeout=60); second.communicate(timeout=60)
        self.assertEqual((first.returncode, second.returncode, during), (0, 0, True))
        self.assertEqual(os.stat(os.path.join(self.tree, "build/dd-pages/Build/app")).st_mtime_ns, made)
        self.assertEqual(self.folders("two"), (False, True))

    def test_a_folder_from_before_stays(self):
        os.makedirs(os.path.join(self.top, "one/dd"))
        self.assertEqual(self.run_one("one")[0], 0)
        self.assertTrue(self.folders("one")[0])

    def test_a_link_to_a_cleared_build_is_used_again(self):
        self.run_one("one"); shutil.rmtree(os.path.join(self.tree, "build"))
        self.assertEqual(self.run_one("one")[0], 0)
        self.assertEqual(self.folders("one"), (False, True))

    def test_a_broken_build_still_ends_with_an_error(self):
        open(os.path.join(self.top, "broken"), "w").close()
        code, text = self.run_one("one")
        self.assertEqual((code, "error: broken" in text), (1, True))


class Rules(unittest.TestCase):
    """tools/rules.sh with a made-up tree: before anything is built it looks for suites that go on with what the one before left."""
    def run_with(self, suite, builder="#!/bin/zsh\nprint 'error: built'; exit 1\n", *names):
        with tempfile.TemporaryDirectory() as top:
            for name, text in (("RuleTests/OtherTests.swift", "struct OtherTests {\n    init() { begin() }\n}\n"), ("RuleTests/NewTests.swift", suite), ("bin/xcodebuild", builder)):
                path = os.path.join(top, name); os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "w") as f:
                    f.write(text)
                os.chmod(path, 0o755)
            os.makedirs(os.path.join(top, "tools")); shutil.copy(os.path.join(os.path.dirname(os.path.abspath(__file__)), "rules.sh"), os.path.join(top, "tools"))
            run = subprocess.run(["/bin/zsh", os.path.join(top, "tools/rules.sh"), os.path.join(top, "out"), *names], env={"PATH": os.path.join(top, "bin") + ":/usr/bin:/bin", "HOME": top}, capture_output=True, text=True, timeout=60)
            return run.returncode, run.stdout.splitlines()

    def test_a_suite_that_does_not_begin_anew_is_named_and_nothing_is_built(self):
        self.assertEqual(self.run_with("struct NewTests {\n}\n"), (1, ["WITHOUT begin() IN init(): NewTests.swift"]))

    def test_suites_that_all_begin_anew_are_built(self):
        self.assertEqual(self.run_with("struct NewTests {\n    init() { begin(); Room.moved = 0 }\n}\n"), (1, ["error: built", "NOT BUILT"]))

    def test_a_test_that_ends_the_program_is_named(self):
        told = ["◇ Test onceMore(_:) started.", "Restarting after unexpected exit, crash, or test timeout", "✔ Test other() passed after 0.001 seconds.", "✘ Test wrong() recorded an issue at A.swift:1:1: no",
                "✘ Test wrong() failed after 0.001 seconds with 1 issue.", "", "Failing tests:", "\t-[NewTests onceMore(_:)]", "\tNewTests.heard()", "\tNewTests.wrong()", "", "** TEST EXECUTE FAILED **"]
        code, lines = self.run_with("struct NewTests {\n    init() { begin() }\n}\n", "#!/bin/zsh\n[[ $1 == test-without-building ]] || exit 0\ncat <<'END'\n" + "\n".join(told) + "\nEND\n")
        self.assertEqual(code, 1)
        self.assertEqual(lines[:-1], ["✘ Test wrong() recorded an issue at A.swift:1:1: no", "ENDED THE PROGRAM: NewTests/heard() NewTests/onceMore(_:)"])
        self.assertRegex(lines[-1], "^2 passed, 3 failed;")   # the made-up xcodebuild says the same for each of the two suites

    PAIRS = "struct NewTests {\n    init() { begin() }\n    @Test(arguments: all) func pairs(_ name: String, _ own: (keys: Int, low: Int), at place: [Int] = [1, 2]) async {\n    }\n}\n"

    def told(self, ran):
        """An xcodebuild that says what it was asked for, and that this one passed."""
        return f"#!/bin/zsh\n[[ $1 == test-without-building ]] || exit 0\nprint -r -- \"error: ${{@[-1]}}\"\nprint '✔ Test {ran} passed after 0.001 seconds.\n** TEST EXECUTE SUCCEEDED **'\n"

    def test_one_with_a_pair_among_its_arguments_is_asked_for_by_their_names_alone(self):
        code, lines = self.run_with(self.PAIRS, self.told("pairs(_:_:at:)"), "NewTests/pairs")
        self.assertEqual((code, lines[:-1]), (0, ["error: -only-testing:RuleTests/NewTests/pairs(_:_:at:)"]))

    def test_one_that_did_not_run_beside_others_is_named(self):
        code, lines = self.run_with(self.PAIRS, self.told("other()"), "NewTests/pairs", "OtherTests")
        self.assertEqual((code, lines[-1]), (1, "NOT RUN: NewTests/pairs(_:_:at:)"))


if __name__ == "__main__":
    unittest.main()
