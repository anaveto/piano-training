#!/usr/bin/env python3
"""What tools/rules.sh tells of a test that fails or hangs: python3 -I tools/rules_test.py (40 s, on a Mac). A stand-in takes the place of Xcode.
On 31 December 2026 a Mac with much else to do ended a test that computes 15 s, for it had taken 300 s by the clock, and the run's last line said "321 passed, 0 failed"."""
import os, pathlib, shutil, subprocess, tempfile, unittest

HERE = pathlib.Path(__file__).resolve().parent
XCODEBUILD = '''#!/bin/zsh
print "◇ Test run started."
print "◇ Test one() started."; print "✔ Test one() passed after 0.001 seconds."
/usr/bin/python3 -I "${0:h}/xctest" && print "** TEST EXECUTE SUCCEEDED **" || { print "** TEST EXECUTE FAILED **"; exit 65 }
'''
STARTED = 'print("◇ Test case passing 1 argument keys → 61 to other(_:) started.", flush=True)\n'
PASSED = 'print("✔ Test other(_:) with 1 test case passed after 9 seconds.", flush=True)\n'


class Rules(unittest.TestCase):
    def told(self, does, hang="300"):
        with tempfile.TemporaryDirectory() as folder:
            home = pathlib.Path(folder); (home / "tools").mkdir(); (home / "RuleTests").mkdir(); (home / "bin").mkdir()
            shutil.copy(HERE / "rules.sh", home / "tools/rules.sh")
            (home / "RuleTests/OneTests.swift").write_text("struct OneTests {\n    init() { begin() }\n}\n")
            (home / "bin/xcodebuild").write_text(XCODEBUILD); (home / "bin/xcodebuild").chmod(0o755)
            (home / "bin/xctest").write_text("import sys, time\n" + STARTED + does)
            done = subprocess.run([home / "tools/rules.sh", home / "out"], capture_output=True, text=True, timeout=240,
                                  env={**os.environ, "PATH": f"{home / 'bin'}:/usr/bin:/bin", "ZDOTDIR": folder, "BUILT": "1", "HANG": hang})
            return done.returncode, done.stdout

    def test_all_passed(self):
        code, told = self.told(PASSED)
        self.assertEqual((code, told.split(";")[0]), (0, "2 passed, 0 failed"))

    def test_a_failure_is_counted_although_its_test_did_not_end(self):
        code, told = self.told('print("✘ Test other(_:) recorded an issue with 1 argument keys → 61 at A.swift:1:1: Expectation failed", flush=True)\nsys.exit(1)\n')
        self.assertEqual((code, told.splitlines()[-1].split(";")[0]), (1, "1 passed, 1 failed"))

    def test_a_test_that_failed_with_two_arguments_is_one(self):
        line = 'print("✘ Test other(_:) recorded an issue with 1 argument keys → %d at A.swift:1:1: Expectation failed", flush=True)\n'
        code, told = self.told(line % 25 + line % 61 + 'print("✘ Test other(_:) with 2 test cases failed after 3 seconds with 2 issues.", flush=True)\nsys.exit(1)\n')
        self.assertEqual((code, told.splitlines()[-1].split(";")[0]), (1, "1 passed, 1 failed"))

    def test_a_test_that_computes_without_end_is_ended_and_named(self):
        code, told = self.told("while True: pass\n", hang="3")
        self.assertIn("✘ Test other(_:) passing 1 argument keys → 61 hangs: it computed", told)
        self.assertEqual((code, told.splitlines()[-1].split(";")[0]), (1, "1 passed, 1 failed"))

    def test_a_test_that_stands_is_ended_and_named(self):
        code, told = self.told("time.sleep(1000)\n", hang="5")   # fixed wait: stands for a test that never goes on
        self.assertIn("✘ Test other(_:) passing 1 argument keys → 61 hangs: it computed 0 s", told)
        self.assertEqual(code, 1)

    def test_a_test_that_only_waits_for_a_core_goes_on(self):
        # fixed wait: longer than the limit by the clock, with a little computing in each second, as on a Mac with much else to do
        code, told = self.told("""for _ in range(12):
    began = time.process_time()
    while time.process_time() < began + 0.1: pass
    time.sleep(1)
""" + PASSED, hang="6")
        self.assertEqual((code, told.split(";")[0]), (0, "2 passed, 0 failed"), told)


if __name__ == "__main__":
    unittest.main()
