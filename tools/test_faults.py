#!/usr/bin/python3 -I
"""python3 -I tools/test_faults.py: what tools/faults/plant.swift puts into a file, on a small program: asleep the faults change nothing, awake each one does what its line in the list says. Seconds; needs Xcode, no build of the app."""
import importlib.util, os, subprocess, tempfile, unittest
from pathlib import Path

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("faults", HERE + "/faults.py"); faults = importlib.util.module_from_spec(spec); spec.loader.exec_module(faults)
PLANTED = '''import Foundation
enum Planted {
    static let awake = ProcessInfo.processInfo.environment["FAULT"].flatMap(Int.init) ?? -1
    static func leftOut(_ n: Int, _ v: Bool) -> Bool { n == awake || v }
    static func never(_ n: Int, _ v: Bool) -> Bool { n != awake && v }
    static func turned(_ n: Int, _ v: Bool) -> Bool { (n == awake) != v }
    static func done(_ n: Int) -> Bool { n != awake }
}
'''


class Plant(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.folder = tempfile.TemporaryDirectory(); cls.plant = faults.planter(cls.folder.name)

    @classmethod
    def tearDownClass(cls): cls.folder.cleanup()

    def planted(self, code, lines=""):
        """The kinds and code of the faults, and a way to run the program with one of them awake."""
        d = tempfile.mkdtemp(dir=self.folder.name); os.mkdir(d + "/out")
        Path(d + "/main.swift").write_text(code)
        subprocess.run([self.plant, d + "/out", d + "/list", d + "/main.swift" + lines], check=True, capture_output=True)
        listed = [l.split("\t") for l in Path(d + "/list").read_text().splitlines() if l]
        def run(awake=None):
            if not os.path.exists(d + "/program"):
                Path(d + "/out/Planted.swift").write_text(PLANTED)
                r = faults.sh("xcrun", "-sdk", "macosx", "swiftc", "-swift-version", "5", "-o", d + "/program", d + "/out/main.swift", d + "/out/Planted.swift")
                self.assertEqual(r.returncode, 0, r.stderr + Path(d + "/out/main.swift").read_text())
            return subprocess.run([d + "/program"], capture_output=True, text=True, env=dict(os.environ, FAULT=str(awake or -1))).stdout.split()
        return [(l[3], l[4]) for l in listed], run

    def test_each_condition_between_commas_is_left_out(self):
        found, run = self.planted("func f(_ a: Bool, _ b: Bool) -> String { if a, !b { return \"yes\" } else { return \"no\" } }\nprint(f(true, true), f(false, false))\n")
        self.assertEqual(found, [("left out", "a"), ("left out", "!b")])
        self.assertEqual([run(), run(1), run(2)], [["no", "no"], ["no", "yes"], ["yes", "no"]])

    def test_and_with_or(self):
        found, run = self.planted("let a = CommandLine.arguments.count == 1, b = false, c = CommandLine.arguments.count == 1\nlet x = a && b || c\nprint(x)\n", ":2")
        self.assertEqual(found, [("left out", "a"), ("left out", "b"), ("never", "c")])
        self.assertEqual([run(), run(1), run(3)], [["true"], ["true"], ["false"]])

    def test_one_condition_is_turned_round(self):
        found, run = self.planted("func f(_ a: Int) -> Int { guard a > 2 else { return 0 }; return a == 5 ? 7 : 8 }\nprint(f(1), f(5))\n")
        self.assertEqual(found, [("turned round", "a > 2"), ("turned round", "a == 5")])
        self.assertEqual([run(), run(1), run(2)], [["0", "7"], ["8", "0"], ["0", "8"]])

    def test_a_call_and_an_assignment_are_not_done(self):
        found, run = self.planted("var sum = 0\nfunc add(_ n: Int) { sum += n }\nfunc f() { add(1); sum = sum * 10 }\nf()\nprint(sum)\n", ":3")
        self.assertEqual(found, [("not done", "add(1)"), ("not done", "sum = sum * 10")])
        self.assertEqual([run(), run(1), run(2)], [["10"], ["0"], ["1"]])

    def test_what_is_not_touched(self):
        """What a closure gives back, a first value, the log, and a line that says why."""
        code = '''struct Log { func notice(_ t: String) {} }
let log = Log()
struct S { let n: Int; init(_ a: Int) { n = a } }
func g(_ a: Bool) -> Int { let n: Int; if a { n = 1 } else { n = 2 }; return n }
func h(_ all: [Int]) -> [Int] { log.notice("x"); return all.map { max($0, 2) } }
func k(_ a: Bool, _ b: Bool) -> Bool { a && b }   // no fault: for this test
print(S(3).n, g(true), h([1]).count, k(true, true))
'''
        found, run = self.planted(code)
        self.assertEqual(found, [("turned round", "a")])
        self.assertEqual(run(), ["3", "1", "1", "true"])

    def test_only_the_lines_named(self):
        found, _ = self.planted("func f(_ a: Bool) -> Int { if a { return 1 }; return 2 }\nfunc g(_ a: Bool) -> Int { if !a { return 1 }; return 2 }\nprint(f(true))\n", ":2-3")
        self.assertEqual(found, [("turned round", "!a")])

    def test_conditions_inside_of_conditions(self):
        found, run = self.planted("func f(_ all: [Int]) -> Bool { !all.isEmpty && all.contains { $0 > 1 && $0 < 4 } }\nprint(f([1]), f([2]), f([5]))\n")
        self.assertEqual([c for _, c in found], ["!all.isEmpty", "all.contains { $0 > 1 && $0 < 4 }", "$0 > 1", "$0 < 4"])
        self.assertEqual([run(), run(3), run(4)], [["false", "true", "false"], ["true", "true", "false"], ["false", "true", "true"]])

    def test_a_match_is_a_condition_and_no_assignment(self):
        found, run = self.planted("func f(_ a: Int) -> Int { a > 0 && 2...4 ~= a ? 1 : 0 }\nprint(f(1), f(3))\n")
        self.assertEqual(found, [("left out", "a > 0"), ("left out", "2...4 ~= a")])
        self.assertEqual([run(), run(2)], [["0", "1"], ["1", "1"]])


if __name__ == "__main__": unittest.main()
