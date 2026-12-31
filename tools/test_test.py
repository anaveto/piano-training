"""Tests of tools/test.sh: the whole script runs, with a made-up xcodebuild, simulator and test piano in place of the real ones.
   python3 -I tools/test_test.py     (seconds, without Xcode)"""
import os, pathlib, signal, stat, subprocess, tempfile, unittest

GROUP = "PageTests.MadeUpTests"
PASSED = "✔ Test run with 1 test in 1 suite passed after 1.000 seconds."

XCRUN = """#!/bin/zsh
case "$*" in
  "simctl list devices"*) print "    Test iPad 1 (00000000-0000-0000-0000-000000000001) (Booted)";;
  *"log stream"*) exec sleep 60;;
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
        """Runs the script on an xcodebuild that says `told`; the exit code, the lines of the log and what the piano was told."""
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
        return code, log, piano

    def test_every_line_and_step_arrives_when_many_come_at_once(self):
        lines = [f"STEP keys {n}" if n % 100 == 0 else f"PianoTraining[1:2] [app] line {n} of a test that says much at once" for n in range(20_000)] + [PASSED]
        code, log, piano = self.run_told("\n".join(lines) + "\n")
        self.assertEqual(len(log), 20_002)   # and the line that names the group
        self.assertEqual(log[:20_001], lines)
        self.assertEqual(piano, [f"keys {n}" for n in range(0, 20_000, 100)])
        self.assertEqual(code, 0)

    def test_a_line_that_comes_in_two_pieces_is_one_step(self):
        code, log, piano = self.run_told(f"STEP ke<pause>ys 60 64\n{PASSED}\n", pause=0.5)
        self.assertEqual(log[:2], ["STEP keys 60 64", PASSED])
        self.assertEqual(piano, ["keys 60 64"])
        self.assertEqual(code, 0)

    def test_a_last_line_without_its_end_is_kept(self):
        code, log, _ = self.run_told("one\n" + PASSED)
        self.assertEqual(log[:2], ["one", PASSED])
        self.assertEqual(code, 0)

    def test_the_run_ends_with_the_test_piano_and_says_so(self):
        # Each piece is a second: without the end of the run it would go on for two minutes.
        code, log, _ = self.run_told("STEP keys 1\n" + "<pause>a line\n" * 120 + PASSED + "\n", pause=1, END="keys 1")
        self.assertIn("error: the test piano has ended, and the run with it", log[-2])
        self.assertEqual(code, 1)


if __name__ == "__main__":
    unittest.main()
