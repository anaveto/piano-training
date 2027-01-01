#!/usr/bin/env python3
"""A program of tools/ that is started wrongly says so and ends; none crashes: python3 -I tools/start_test.py [NAME...] (names: technique, change; without: all, some minutes, on a Mac).
Each is started in every way of WAYS: without its words, with files that are empty, cut off, without their head, of another kind, and without the app's files or its music. One that goes on has begun: it is ended after SECONDS of its own work.
On 31 December 2026 check-technique, started without PART PARTS, and check-change, without the app's files beside it, ended in a crash of Swift (SIGTRAP)."""
import concurrent.futures, os, pathlib, resource, shutil, signal, subprocess, sys, tempfile, unittest

HERE = pathlib.Path(__file__).resolve().parent
SECONDS = 3
SCORE = '<?xml version="1.0"?>\n<score-partwise version="4.0"><part-list><score-part id="P1"><part-name/></score-part></part-list><part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>' \
        '<note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>whole</type></note></measure></part></score-partwise>\n'
FILES = {"empty": b"", "cut": SCORE[:len(SCORE) // 2].encode(), "headless": SCORE[len(SCORE) // 2:].encode(), "picture": b"\x89PNG\r\n\x1a\n" + bytes(range(256)) * 4, "list": b"[]", "lines": b"a\tb\n\n\tc\n", "paths": b"a\tb\tc\td\n"}
WAYS = {"nothing": [], "a word": ["x"], "words": ["x"] * 5, "zeros": ["0"] * 5, "a part that is not there": ["9", "2"], "below zero": ["-1"] * 3, "a folder": ["folder"] * 5} \
    | {f"{name}": [name] * 5 for name in FILES} | {f"{name}, then zeros": [name, "0", "0"] for name in FILES}
FEW = {"nothing": [], "a part": ["0", "1"], "a list": ["list"], "a folder": ["folder"]}
# Programs whose first word says what they do.
OWN = {"figures": ["lines 0", "leads x", "places 0 0", "draw empty"], "engraved": ["doubts cut 1-2", "json picture x", "write empty list folder", "same"], "kept": ["make", "folder folder"], "technique": ["apart 0 0", "apart"],
       "practice": ["0 0", "turns x"], "identify": ["cut pages list empty folder", "empty pages"], "even": ["paths"], "compare-print": ["folder folder 1-2"]}

# A crash is caught in the program itself: macOS writes no report of it, as that is what this test is for.
CAUGHT = """#include <signal.h>
#include <unistd.h>
static char room[65536];
static void caught(int number) { _exit(200 + number); }
__attribute__((constructor)) static void begin(void) {
    stack_t own = { .ss_sp = room, .ss_size = sizeof room };
    sigaltstack(&own, 0);
    struct sigaction action = { .sa_handler = caught, .sa_flags = SA_ONSTACK };
    int all[] = { SIGTRAP, SIGILL, SIGSEGV, SIGBUS, SIGABRT, SIGFPE, SIGSYS };
    for (int n = 0; n < 7; n++) sigaction(all[n], &action, 0);
}
"""


def limits():
    resource.setrlimit(resource.RLIMIT_CPU, (SECONDS, SECONDS + 5))
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))


class Start(unittest.TestCase):
    names = []

    @classmethod
    def setUpClass(cls):
        cls.folder = tempfile.TemporaryDirectory(); cls.addClassCleanup(cls.folder.cleanup)
        cls.place = pathlib.Path(cls.folder.name).resolve()
        cls.programs = {one.stem.removeprefix("check-"): one for one in sorted(HERE.glob("*.swift")) if any(line.startswith("//") and "session/build.sh" in line for line in one.read_text().splitlines())}
        cls.names = cls.names or list(cls.programs)
        cls.takes = {name: "CommandLine." in one.read_text() for name, one in cls.programs.items()}   # one that takes no words is started without
        (cls.place / "caught.c").write_text(CAUGHT)
        subprocess.run(["xcrun", "clang", "-dynamiclib", "-o", cls.place / "caught.dylib", cls.place / "caught.c"], check=True)
        def build(name):
            done = subprocess.run(["zsh", HERE / "session/build.sh", cls.place / name, cls.programs[name]], capture_output=True, text=True, env={"PART": str(cls.place / "part"), **os.environ})
            if done.returncode: raise RuntimeError(f"{name} is not built:\n{done.stdout[-2000:]}{done.stderr[-2000:]}")
        with concurrent.futures.ThreadPoolExecutor(4) as several: list(several.map(build, cls.names))

    def start(self, job):
        """How it ended: None for one that ended by itself or went on, else the signal and its last words."""
        name, way, words, more = job
        with tempfile.TemporaryDirectory(dir=self.place) as at:
            at = pathlib.Path(at); (at / "folder").mkdir()
            for file, content in FILES.items(): (at / file).write_bytes(content)
            # It reaches neither the network nor a file of this Mac: a program may take a wrong word for a folder to write into.
            rules = f'(version 1)(allow default)(deny network*)(deny file-write* (subpath "/Users"))(allow file-write* (subpath "{at}"))'
            program = subprocess.Popen(["sandbox-exec", "-p", rules, "/usr/bin/env", f"DYLD_INSERT_LIBRARIES={self.place}/caught.dylib", self.place / name, *words], cwd=at, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, preexec_fn=limits,
                                       env={**os.environ, **({"APP_FILES": str(more)} if more else {})})
            said = program.communicate()[0].decode(errors="replace").strip()
            # One that was ended from outside leaves its home and its links to the app's files.
            for left in ("home", "files"): shutil.rmtree(pathlib.Path(tempfile.gettempdir()) / f"steady-{left}-{program.pid}", ignore_errors=True)
        number = program.returncode - 200 if program.returncode > 200 else -program.returncode
        if number <= 0 or number in (signal.SIGXCPU, signal.SIGKILL): return None
        return f"{name}, {way} ({' '.join(words)}): {signal.Signals(number).name}: {said[-300:]}"

    def started(self, ways, more=None, only=lambda name, way: True):
        with concurrent.futures.ThreadPoolExecutor(6) as several:
            ended = list(several.map(self.start, [(name, way, words, more) for name in self.names for way, words in ways.items() if only(name, way) and (self.takes[name] or not words)]))
        crashes = [one for one in ended if one]
        self.assertFalse(crashes, f"{len(crashes)} of {len(ended)} starts ended in a crash:\n" + "\n".join(crashes))

    def test_a_wrong_start_ends_in_words(self): self.started(WAYS)

    def test_a_wrong_word_after_what_it_does_ends_in_words(self):
        self.started({line: line.split() for name in self.names for line in OWN.get(name, [])}, only=lambda name, way: way in OWN.get(name, []))

    def test_a_start_without_the_apps_files_ends_in_words(self):
        files = self.place / "none"; files.mkdir()
        self.started(FEW, more=files)

    def test_a_start_with_the_public_repository_alone_ends_in_words(self):
        """The music is not in it."""
        files = self.place / "public"; files.mkdir()
        names = subprocess.run(["git", "-C", HERE.parent, "ls-files", "PianoTraining"], check=True, capture_output=True, text=True).stdout.split("\n")
        for name in {pathlib.Path(one).parts[1] for one in names if one and not one.endswith(".swift")}: (files / name).symlink_to(HERE.parent / "PianoTraining" / name)
        self.started(FEW, more=files)


    def test_a_value_of_the_start_that_is_forced_open_is_not_built(self):
        for forced in ('ProcessInfo.processInfo.environment["HOMEDIR"]!', 'getenv("HOMEDIR")!'):
            with self.subTest(forced):
                program = self.place / "check-forced.swift"; program.write_text(f"// session/build.sh\nimport Foundation\nprint({forced})\n")
                for words in ([self.place / "forced", program], ["types", program]):
                    done = subprocess.run(["zsh", HERE / "session/build.sh", *words], capture_output=True, text=True)
                    self.assertEqual((done.returncode, "check-forced.swift:3:" in done.stdout), (1, True), done.stdout[-300:] + done.stderr[-300:])

    def test_what_is_kept_and_forced_open_is_not_built(self):
        """Nothing is kept before the first exercise: the app ended there (1 January 2027)."""
        tree = self.place / "tree"; (tree / "tools/session").mkdir(parents=True); (tree / "PianoTraining").mkdir()
        shutil.copy(HERE / "session/build.sh", tree / "tools/session/build.sh"); program = tree / "tools/check-few.swift"; program.write_text("// session/build.sh\n")
        for line, is_refused in (('saved.levels!["~tune"] = 1', True), ("let own = saved.read!", True), ("guard saved.read != nil else { return }", False)):
            with self.subTest(line):
                (tree / "PianoTraining/Course.swift").write_text(line + "\n")
                done = subprocess.run(["zsh", tree / "tools/session/build.sh", "types", program], capture_output=True, text=True)
                self.assertEqual("Course.swift:1:" in done.stdout, is_refused, done.stdout[-300:])

    def test_a_part_that_is_not_there_is_told(self):
        """Without a part nothing is checked, and that is no pass."""
        for name in [one for one in ("change", "session", "placing", "verdict") if one in self.names]:
            with self.subTest(name):
                done = subprocess.run([self.place / name, "no such part"], capture_output=True, text=True)
                self.assertEqual((done.returncode, "BAD" in done.stdout), (2, True), done.stdout[-300:])

    def test_a_part_without_the_file_that_it_looks_at_is_no_wrong_word(self):
        """`saved` wants saved settings, which no delivery has: taken for a wrong word it ended every set of checks (31 December 2026)."""
        if "session" not in self.names: self.skipTest("session is not among the names")
        done = subprocess.run([self.place / "session", "saved"], capture_output=True, text=True, env={name: value for name, value in os.environ.items() if name != "SETTINGS"})
        self.assertEqual((done.returncode, "no settings to try" in done.stdout), (0, True), done.stdout[-300:])


if __name__ == "__main__":
    Start.names = sys.argv[1:]
    unittest.main(argv=sys.argv[:1], verbosity=2)
