#!/usr/bin/python3 -I
"""python3 -I tools/test_faults.py: what tools/faults/plant.swift puts into a file, on a small program: asleep the faults change nothing, awake each one does what its line in the list says;
and which pushes to main the hook refuses, in a small repository. Seconds; needs Xcode, no build of the app."""
import importlib.util, os, shutil, subprocess, tempfile, unittest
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


class Each(unittest.TestCase):
    """What a run has found stands in its file when it is ended before the last fault."""
    FAULTS = [["1", "A.swift", "3", "left out", "a"], ["2", "A.swift", "4", "left out", "b"], ["3", "B.swift", "5", "not done", "c()"]]

    def test_what_was_found_before_the_end_stays(self):
        with tempfile.TemporaryDirectory() as d:
            def work(fault):
                if fault[0] == "3": raise KeyboardInterrupt
                return "found by test" + fault[0]
            with self.assertRaises(KeyboardInterrupt): faults.each(d + "/faults.tsv", self.FAULTS, work, 1)
            self.assertEqual(Path(d + "/faults.tsv").read_text(), "1\tA.swift\t3\tleft out\ta\tfound by test1\n2\tA.swift\t4\tleft out\tb\tfound by test2\n")

    def test_a_run_begins_with_an_empty_file(self):
        with tempfile.TemporaryDirectory() as d:
            Path(d + "/faults.tsv").write_text("of the run before\n")
            self.assertEqual(faults.each(d + "/faults.tsv", self.FAULTS[:1], lambda _: "found by none", 2), [(self.FAULTS[0], "found by none")])
            self.assertEqual(Path(d + "/faults.tsv").read_text(), "1\tA.swift\t3\tleft out\ta\tfound by none\n")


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

    def test_a_loop_without_end_and_a_first_value_stay(self):
        """`while true` is no condition: with one the function would have an end that gives nothing back. A `let` without a value gets its first one further down, one that may be nil, too."""
        found, run = self.planted("var n = 0\nfunc f(_ a: Int?) -> Int {\n    let b: Int?\n    if let a { n += 1; b = a } else { b = nil }\n    while true { if b == nil { return 0 }; return b! }\n}\nfunc g(_ a: Int) -> Int? {\n    var c: Int?\n    if a > 1 { c = a; n += 1 }\n    return c\n}\nprint(f(4), f(nil), g(2) ?? 0, n)\n")
        self.assertEqual(found, [("turned round", "b == nil"), ("turned round", "a > 1"), ("not done", "c = a"), ("not done", "n += 1")])
        self.assertEqual([run(), run(3), run(4)], [["4", "0", "2", "2"], ["4", "0", "0", "2"], ["4", "0", "2", "1"]])

    def test_only_the_lines_named(self):
        found, _ = self.planted("func f(_ a: Bool) -> Int { if a { return 1 }; return 2 }\nfunc g(_ a: Bool) -> Int { if !a { return 1 }; return 2 }\nprint(f(true))\n", ":2-3")
        self.assertEqual(found, [("turned round", "!a")])

    def test_some_are_drawn_and_planted_alone(self):
        d = tempfile.mkdtemp(dir=self.folder.name); os.mkdir(d + "/out")
        Path(d + "/main.swift").write_text("".join(f"func f{n}(_ a: Int, _ b: Int) -> Int {{ if a > {n}, b > {n} {{ return 1 }}; return 2 }}\n" for n in range(20)))
        def plant(chosen):
            subprocess.run([self.plant, d + "/out", d + "/list", *[f"{d}/{f}" + (":" + l[0] if l else "") for f, l in chosen.items()]], check=True, capture_output=True)
            return [l.split("\t") for l in Path(d + "/list").read_text().splitlines() if l]
        every = plant({"main.swift": []}); some = faults.drawn(every, 5, 1, plant)
        self.assertEqual((len(every), len(some)), (40, 5))
        self.assertTrue({tuple(f[1:]) for f in some} <= {tuple(f[1:]) for f in every})
        # Their numbers are those of the new copy, and nothing else stands in it than what is on their lines.
        self.assertEqual(Path(d + "/out/main.swift").read_text().count("Planted."), 2 * len({f[2] for f in some}))
        self.assertEqual([f[1:] for f in faults.drawn(every, 5, 1, plant)], [f[1:] for f in some])
        self.assertNotEqual([f[1:] for f in faults.drawn(every, 5, 2, plant)], [f[1:] for f in some])

    def test_conditions_inside_of_conditions(self):
        found, run = self.planted("func f(_ all: [Int]) -> Bool { !all.isEmpty && all.contains { $0 > 1 && $0 < 4 } }\nprint(f([1]), f([2]), f([5]))\n")
        self.assertEqual([c for _, c in found], ["!all.isEmpty", "all.contains { $0 > 1 && $0 < 4 }", "$0 > 1", "$0 < 4"])
        self.assertEqual([run(), run(3), run(4)], [["false", "true", "false"], ["true", "true", "false"], ["false", "true", "true"]])

    def test_a_match_is_a_condition_and_no_assignment(self):
        found, run = self.planted("func f(_ a: Int) -> Int { a > 0 && 2...4 ~= a ? 1 : 0 }\nprint(f(1), f(3))\n")
        self.assertEqual(found, [("left out", "a > 0"), ("left out", "2...4 ~= a")])
        self.assertEqual([run(), run(2)], [["0", "1"], ["1", "1"]])


class Ends(unittest.TestCase):
    """With a fault awake a test may end the program: it goes by itself (99), and macOS keeps no report of a crash, also where a call without end filled the stack."""
    @classmethod
    def setUpClass(cls):
        cls.folder = tempfile.TemporaryDirectory(); d = cls.folder.name; cls.bundle = d + "/Ends.xctest"; os.makedirs(cls.bundle + "/Contents/MacOS")
        Path(d + "/Ends.swift").write_text("""import Foundation
import Testing
func down(_ n: Int) -> Int { Planted.leftOut(1, n < 10) ? 1 + down(n + 1) : 0 }
@Test @MainActor func here() { #expect(down(0) == 10) }
@Test func elsewhere() async { #expect(await Task.detached { down(0) }.value == 10) }
@Test func stops() { precondition(!Planted.turned(2, false)) }
@Test @MainActor func later() async {
    _ = Planted.done(3)
    await withCheckedContinuation { go in DispatchQueue.main.async { _ = Planted.done(4); go.resume() } }
}
""")
        u = faults.unit; link = ["-Xlinker", "-bundle", "-Xlinker", "-alias", "-Xlinker", "_rules_main", "-Xlinker", "_main", "-Xlinker", "-rpath", "-Xlinker", u.PLATFORM + "/Library/Frameworks", "-Xlinker", "-rpath", "-Xlinker", u.PLATFORM + "/usr/lib"]
        r = faults.sh("xcrun", "-sdk", "macosx", "swiftc", "-swift-version", "5", "-target", "arm64-apple-macos15.0", "-Onone", "-parse-as-library", "-module-name", "RuleTests", "-emit-library", *link, "-o", cls.bundle + "/Contents/MacOS/RuleTests",
                      "-F", u.PLATFORM + "/Library/Frameworks", "-I", u.PLATFORM + "/usr/lib", "-L", u.PLATFORM + "/usr/lib", "-plugin-path", u.CHAIN + "/lib/swift/host/plugins/testing", d + "/Ends.swift", HERE + "/faults/Planted.swift")
        assert r.returncode == 0, r.stderr

    @classmethod
    def tearDownClass(cls): cls.folder.cleanup()

    def code(self, test, fault):
        with tempfile.TemporaryDirectory() as home:
            return faults.unit.begin(self.bundle, [test], home + "/log", home, FAULT=str(fault)).wait(timeout=60)

    def test_a_call_without_end(self):
        for test in ("here", "elsewhere"):
            with self.subTest(test): self.assertEqual([self.code(test, 99), self.code(test, 1)], [0, 99])

    def test_what_runs_from_the_main_queue_is_reached_by_its_test(self):
        with tempfile.TemporaryDirectory() as home:
            faults.unit.begin(self.bundle, ["later"], home + "/log", home, REACHED=home + "/reached").wait(timeout=60)
            # What the queue runs is in no test for Swift: all that ran are tried for it, this one too.
            self.assertEqual(faults.met(Path(home + "/reached").read_text(), ["later", "another"]), {"3": {"RuleTests.later()/Ends.swift:7:2"}, "4": {"later", "another"}})

    def test_a_condition_that_has_to_hold(self): self.assertEqual([self.code("stops", 99), self.code("stops", 2)], [0, 99])


class Met(unittest.TestCase):
    def test_a_block_of_a_queue_belongs_to_any_test_of_its_suite(self):
        self.assertEqual(faults.met("7\tA/one()\n8\t*\n9\t*\tA/one()\n\n", {"A/one()": (True, 1), "A/two()": (True, 1)}),
                         {"7": {"A/one()"}, "8": {"A/one()", "A/two()"}, "9": {"A/one()", "A/two()"}})


class Tried(unittest.TestCase):
    """Which tests a fault meets, and what is said of it."""
    TESTS = [f"RuleTests.OneTests/test{n}()/OneTests.swift:{n}:6" for n in range(50)]

    def tried(self, tests, finds=(), code=0, ends=None):
        """50 tests, the quickest first, of which `finds` fail; with `ends` the program ends at that one. What was said, and how many were run each time."""
        runs = []
        class Run:
            def run(self, name, wanted, limit, FAULT):
                runs.append(len(wanted)); own = [t for t in tests if "/".join(t.split(".", 1)[-1].split("/")[:2]) in wanted]
                if ends in own: own = own[:own.index(ends)]
                return {t: (t not in finds, 1) for t in own}, code
        return faults.tried(Run(), "7", tests, dict.fromkeys(tests, 0.1), 20), runs

    def test_one_of_the_quickest_finds_it(self): self.assertEqual(self.tried(self.TESTS, [self.TESTS[3]]), ("found by test3()", [20]))
    def test_a_slow_one_finds_it(self): self.assertEqual(self.tried(self.TESTS, [self.TESTS[49]]), ("found by test49()", [20, 30]))
    def test_none_finds_it(self): self.assertEqual(self.tried(self.TESTS), ("found by none", [20, 30]))
    def test_no_test_comes_by(self): self.assertEqual(self.tried([]), ("no test comes here", []))
    def test_it_stands_or_ends(self):
        self.assertEqual(self.tried(self.TESTS, code="it computed 99 s"), ("found: it stands still", [20]))
        self.assertEqual(self.tried(self.TESTS, ends=self.TESTS[30]), ("found: it ends the program", [20, 30]))


class Measured(unittest.TestCase):
    """Each draw leaves a line, and a share that has fallen is told."""
    def setUp(self):
        folder = tempfile.TemporaryDirectory(); self.addCleanup(folder.cleanup); self.table = folder.name + "/found.tsv"

    def draw(self, found, drawn=150, number=2, when="2027-01-01 12:00 UTC"):
        return faults.measured(self.table, (when, "abc1234"), number, 22233, faults.collections.Counter({"found": found, "found by none": drawn - found}), (5762, 63278))

    def test_the_first_draw_leaves_its_line(self):
        self.assertEqual(self.draw(49), "")
        self.assertEqual(Path(self.table).read_text(), faults.TITLES + "2027-01-01 12:00 UTC\tabc1234\t2\t22233\t150\t49\t101\t0\t5762\t63278\n")
    def test_a_share_that_fell_is_told(self):
        self.draw(135); self.assertEqual(self.draw(115, when="2027-01-02 02:00 UTC"), "FALLEN: 115 of 150 found, and 135 of 150 on 2027-01-01 12:00 UTC (abc1234)")
    def test_what_the_draw_explains_is_not(self):
        self.draw(135); self.assertEqual([self.draw(128), self.draw(140), self.draw(140)], ["", "", ""]); self.assertEqual(len(Path(self.table).read_text().splitlines()), 5)
    def test_all_found_and_one_missed(self):
        self.draw(150); self.assertEqual([self.draw(149), self.draw(150)], ["", ""])
    def test_another_number_of_faults(self):
        self.draw(135); self.assertEqual(self.draw(30, 50)[:7], "FALLEN:")

    def test_the_lines_of_pages_are_counted(self):
        rules = set(faults.ruled()); left, every = faults.outside(rules); self.assertTrue(0 < left < every); self.assertEqual(faults.outside(set(os.listdir(faults.TREE + "/PianoTraining")))[0], 0)


class First(unittest.TestCase):
    """A suite of four tests without a fault, in a made-up runner."""
    TEXT = "struct OneTests {\n" + "".join(f"    @Test func {n}() {{}}\n" for n in "abcd") + "}\n"

    def first(self, **ends):
        """`ends`: what becomes of the program at a test, its code or words. What came of it, and the tests that each run was asked for."""
        folder = tempfile.TemporaryDirectory(); self.addCleanup(folder.cleanup); asked = []
        class Run:
            out = folder.name
            def run(self, name, wanted, REACHED):
                asked.append(wanted); done = {}; self.left = os.path.exists(REACHED)
                with open(f"{self.out}/{name}.log", "w") as log:
                    print("◇ Suite OneTests started.", file=log)
                    for t in [t for t in "abcd" if wanted == [".OneTests/"] or f".OneTests/{t}(" in wanted]:
                        print(f"◇ Test {t}() started.", file=log)
                        if t in ends: return done, ends[t]
                        print(f"✔ Test {t}() passed after 0.001 seconds.", file=log); done[t] = (True, 0.001)
                    print("✔ Test run with 4 tests in 1 suite passed after 0.004 seconds.", file=log)
                Path(REACHED).write_text("1\ta\n"); return done, 0
        Path(folder.name + "/OneTests.reached").write_text("9\td\n")   # of a run before, into the same folder
        done, said = faults.first(Run(), "OneTests", self.TEXT); self.reached = Path(folder.name + "/OneTests.reached")
        return sorted(done), [s.split(" (/")[0] for s in said], asked

    def test_all_come_to_their_end(self): self.assertEqual(self.first(), (["a", "b", "c", "d"], [], [[".OneTests/"]]))
    def test_after_one_that_ends_the_program_all_others_run(self):
        """ReadingTests ended at its tenth test of 27; nothing was said, and what the nine before had reached was lost (1 January 2027)."""
        self.assertEqual(self.first(b=-5), (["a", "c", "d"], ["OneTests: ✘ Test b() ended the program by signal 5"], [[".OneTests/"], [".OneTests/a(", ".OneTests/c(", ".OneTests/d("]])); self.assertEqual(self.reached.read_text(), "1\ta\n")
    def test_the_first_and_the_last_end_the_program(self):
        self.assertEqual(self.first(a=0, d=-11)[:2], (["b", "c"], ["OneTests: ✘ Test a() ended the program with 0", "OneTests: ✘ Test d() ended the program by signal 11"]))
    def test_every_one_ends_the_program(self):
        done, said, asked = self.first(a=-5, b=-5, c=-5, d=-5); self.assertEqual((done, len(said), len(asked)), ([], 4, 4))
    def test_after_three_that_hang_the_others_wait_for_no_more(self):
        done, said, asked = self.first(**{t: "it computed 300 s" for t in "abcd"})
        self.assertEqual((said[-1], len(said), len(asked)), ("OneTests: the others did not run to their end", 4, 3)); self.assertFalse(self.reached.exists())


class Push(unittest.TestCase):
    """A repository with a file of rules and one of pages, main in another one, and the hook as it lies in .git/hooks."""
    def setUp(self):
        own = tempfile.TemporaryDirectory(); self.addCleanup(own.cleanup)
        self.top, self.goal, self.held = own.name + "/tree", own.name + "/goal.git", own.name + "/held"
        os.makedirs(self.top + "/tools"); os.makedirs(self.top + "/PianoTraining.xcodeproj")
        for f in ("faults.py", "unit.py"): shutil.copy(f"{HERE}/{f}", f"{self.top}/tools/{f}")
        Path(self.top + "/PianoTraining.xcodeproj/project.pbxproj").write_text('x /* not in RuleTests */ = { membershipExceptions = (Page.swift, ); };')
        self.git("init", "-q", "-b", "main"); self.git("remote", "add", "origin", self.goal)
        self.write("Rule.swift", "func a() {}"); self.write("Page.swift", "func b() {}"); self.commit()
        subprocess.run(["git", "clone", "-q", "--bare", self.top, self.goal], check=True); self.git("fetch", "-q", "origin")
        shutil.copy(HERE + "/hooks/pre-push", self.top + "/.git/hooks/pre-push")

    def git(self, *words, code=0):
        r = subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t", "-c", "commit.gpgsign=false", *words], cwd=self.top, capture_output=True, text=True, env=dict(os.environ, HELD=self.held))
        if code is not None: self.assertEqual(r.returncode, code, r.stderr)
        return r

    def write(self, name, *lines):
        os.makedirs(self.top + "/PianoTraining", exist_ok=True); Path(f"{self.top}/PianoTraining/{name}").write_text("\n".join(lines) + "\n")

    def commit(self):
        self.git("add", "-A"); self.git("commit", "-q", "-m", "x")
        return self.git("rev-parse", "HEAD").stdout.strip()

    def is_in_main(self):
        """What stands at hand is in main already, as if another one had brought it there."""
        subprocess.run(["git", "--git-dir", self.goal, "fetch", "-q", self.top, "+HEAD:refs/heads/main"], check=True); self.git("fetch", "-q", "origin")

    def push(self, to="main"):
        """Whether it went through; else what was said."""
        r = self.git("push", "origin", "HEAD:refs/heads/" + to, code=None)
        return True if r.returncode == 0 else r.stderr

    def hold(self):
        """What a run of faults.py leaves that found every fault in the lines of the branch."""
        code = "import importlib.util as u; s = u.spec_from_file_location('f', 'tools/faults.py'); f = u.module_from_spec(s); s.loader.exec_module(f); f.keep(f.changed(['origin/main', *f.begun()]), set(f.ruled()))"
        subprocess.run(["/usr/bin/python3", "-I", "-c", code], cwd=self.top, check=True, env=dict(os.environ, HELD=self.held))

    def test_a_rule_that_no_run_has_shown_is_refused(self):
        self.write("Rule.swift", "func a() {}", "func c() {}"); self.commit()
        self.assertIn("Not pushed to main: 1 new lines in Rule.swift", self.push())

    def test_a_suite_that_does_not_begin_anew_is_refused(self):
        """With one in main tools/rules.sh ran no test of any branch (1 January 2027)."""
        os.makedirs(self.top + "/RuleTests"); suite = Path(self.top + "/RuleTests/NewTests.swift"); suite.write_text("struct NewTests {\n}\n"); self.commit()
        self.assertIn("WITHOUT begin() IN init(): NewTests.swift", self.push()); self.assertIs(self.push("work"), True)
        self.write("Rule.swift", "func a() {}", "func c() {}")
        r = subprocess.run(["/usr/bin/python3", "-I", "tools/faults.py", "out"], cwd=self.top, capture_output=True, text=True)
        self.assertEqual((r.returncode, r.stdout), (2, "WITHOUT begin() IN init(): NewTests.swift\n"))
        suite.write_text("struct NewTests {\n    init() { begin() }\n}\n"); self.git("checkout", "-q", "PianoTraining"); self.commit()
        self.assertIs(self.push(), True)

    def test_a_rule_that_is_held_goes_in(self):
        self.write("Rule.swift", "func a() {}", "func c() {}"); self.commit(); self.hold()
        self.assertIs(self.push(), True)

    def test_a_line_after_the_run_is_refused(self):
        self.write("Rule.swift", "func a() {}", "func c() {}"); self.commit(); self.hold()
        self.write("Rule.swift", "func a() {}", "func c() {}", "func d() {}"); self.commit()
        self.assertIn("2 new lines", self.push())

    def test_main_merged_in_asks_for_no_other_run(self):
        self.git("switch", "-q", "-c", "work"); self.write("Rule.swift", "func a() {}", "func c() {}"); self.commit(); self.hold()
        self.git("switch", "-q", "main"); self.write("Other.swift", "func e() {}"); self.commit(); self.is_in_main()
        self.git("switch", "-q", "work"); self.git("merge", "-q", "--no-edit", "main")
        self.assertIs(self.push(), True)

    def test_what_was_begun_before_the_rule_is_not_asked_for(self):
        self.write("Rule.swift", "func a() {}", "func c() {}"); old = self.commit()
        Path(self.top + "/tools/begun.txt").write_text(f"# begun\n{old} work\n{'1' * 40} gone\n"); self.commit()
        self.assertIs(self.push(), True)
        self.write("Rule.swift", "func a() {}", "func c() {}", "func d() {}"); self.commit()
        self.assertIn("1 new lines", self.push())

    def test_what_waits_for_the_one_run_after_the_install_goes_in_and_is_told(self):
        """The user, 1 January 2027: "just get main onto the ipad with quick checks [...] and then do the comprehensive regression testing and fixes as a follow up"."""
        was = self.git("rev-parse", "HEAD").stdout.strip(); later = Path(self.top + "/tools/later.txt"); later.write_text(f"# one run\n{was} main\n")
        self.write("Rule.swift", "func a() {}", "func c() {}"); self.commit()
        r = self.git("push", "origin", "HEAD:refs/heads/main")
        self.assertIn("Goes into main: 1 new lines in 1 files", r.stderr); self.assertIn("--since " + was, r.stderr)
        os.makedirs(self.top + "/RuleTests"); suite = Path(self.top + "/RuleTests/NewTests.swift"); suite.write_text("struct NewTests {\n}\n"); self.commit()
        self.assertIn("WITHOUT begin() IN init(): NewTests.swift", self.push())
        suite.unlink(); later.unlink(); self.write("Rule.swift", "func a() {}", "func c() {}", "func d() {}"); self.commit()
        self.assertIn("Not pushed to main: 1 new lines in Rule.swift", self.push())

    def test_a_page_and_another_branch_go_through(self):
        self.write("Page.swift", "func b() {}", "func f() {}"); self.commit()
        self.assertIs(self.push(), True)
        self.write("Rule.swift", "func a() {}", "func c() {}"); self.commit()
        self.assertIs(self.push("work"), True)

    def test_a_line_that_is_only_gone_goes_through(self):
        self.write("Rule.swift", "func a() {}", "func c() {}"); self.commit(); self.is_in_main()
        self.write("Rule.swift", "func a() {}"); self.commit()
        self.assertIs(self.push(), True)


if __name__ == "__main__": unittest.main()
