#!/usr/bin/env python3
"""The build folder of tools/test.sh: python3 tools/test_test_sh.py. Xcode, the simulator and the test piano are stand-ins."""
import os, shutil, subprocess, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
XCODEBUILD = """#!/bin/zsh
dd=${@[$(( ${@[(i)-derivedDataPath]} + 1 ))]}
if [[ $* == *build-for-testing* ]]; then mkdir -p $dd/Build; print app > $dd/Build/app; [[ ! -e $STAND/broken ]] || { print "error: broken"; exit 1 }; exit; fi
: > $STAND/began.$$; while [[ -e $STAND/wait ]]; do sleep 0.05; done
[[ -e $dd/Build/app ]] && print "Test Case '-[UITests testOne]' passed (1.0 seconds)." || print "Test Case '-[UITests testOne]' failed (1.0 seconds)."
"""
XCRUN = """#!/bin/zsh
case "$*" in ("simctl list devices"*) print "    Test iPad 1 (00000000-0000-0000-0000-000000000001) (Booted)"; print "    Test iPad 2 (00000000-0000-0000-0000-000000000002) (Booted)";; (*fakepiano*) cat > /dev/null;; esac
"""


class BuildFolder(unittest.TestCase):
    def setUp(self):
        self.top = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, self.top, True)
        self.tree = os.path.join(self.top, "tree"); bin_ = os.path.join(self.top, "bin")
        for folder in ("tree/tools", "tree/UITests", "tree/PianoTraining.xcodeproj", "home", "bin"):
            os.makedirs(os.path.join(self.top, folder))
        for name in ("test.sh", "quiet-simulator.txt"):
            shutil.copy(os.path.join(HERE, name), os.path.join(self.tree, "tools"))
        open(os.path.join(self.tree, "PianoTraining.xcodeproj/project.pbxproj"), "w").close()
        for path, text in ((bin_ + "/xcodebuild", XCODEBUILD), (bin_ + "/xcrun", XCRUN), (self.tree + "/tools/piano.sh", "#!/bin/zsh\n")):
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


if __name__ == "__main__":
    unittest.main()
