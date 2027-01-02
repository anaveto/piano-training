"""The unit tests (RuleTests/, docs/tests.md) built and run on the Mac. tools/rules.sh starts it, tools/faults.py takes its parts.

  unit.py OUT [SUITE[/TEST]...]   all suites without names, in AT_ONCE (4) processes beside each other, each with a home folder of its own. OUT/GROUP.log

Swift's own compiler and test runner, without Xcode's build: the first time as long as that one, afterwards only the files that a change reaches, in seconds. It builds into build/unit, or UNIT.
It ends with each failure once and with how many passed. DRAW=NUMBER: other draws (PianoTraining/Chance.swift); BUILT=1: nothing is built.
HANG=SECONDS (300): how long a test may take between two lines of its log, at work or not, before it is ended and named; the time in which it waits for a core does not count. The tests after it run all the same, as after one that ends the program; of a suite with three that hang the rest is named and not run.
"""
import atexit, collections, concurrent.futures, ctypes, fcntl, json, os, re, shutil, signal, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__)); TREE = os.path.dirname(HERE)
XCODE = "/Applications/Xcode-27.2.0.app/Contents/Developer"
CHAIN = XCODE + "/Toolchains/XcodeDefault.xctoolchain/usr"; PLATFORM = XCODE + "/Platforms/MacOSX.platform/Developer"
ENV = dict(os.environ, DEVELOPER_DIR=XCODE)
LONG = 20   # seconds
system, base = ctypes.CDLL(None), (ctypes.c_uint32 * 2)(); system.mach_timebase_info(ctypes.byref(base))


def taken(project, files):
    """Of these files of PianoTraining/ those that the unit tests take in: the project file names the others."""
    out = set(re.findall(r"([\w+-]+\.swift)", re.search(r"not in RuleTests \*/ = \{.*?\); \};", project, re.S)[0]))
    return [f for f in sorted(map(os.path.basename, files)) if f.endswith(".swift") and f not in out]


def sources():
    project = open(TREE + "/PianoTraining.xcodeproj/project.pbxproj").read()
    there = lambda folder: [f for f in sorted(os.listdir(f"{TREE}/{folder}")) if f.endswith(".swift")]
    # Of the programs of tools/ their start is not wanted.
    left = re.search(r"membershipExceptions = \((build\.sh,.*?)\)", project, re.S)[1].replace(" ", "").split(",")
    return ["PianoTraining/" + f for f in taken(project, os.listdir(TREE + "/PianoTraining"))] + ["tools/session/" + f for f in there("tools/session") if f not in left] \
        + ["RuleTests/" + f for f in there("RuleTests")] + ["tools/faults/Planted.swift"]


def build(folder, log, app=None):
    """Builds the bundle of the tests in `folder`, what has changed since the last time; its path, or nothing, and the errors stand in `log`. `app`: the folder whose copies of the app's files are built in place of the tree's own."""
    bundle = folder + "/RuleTests.xctest"; inside = bundle + "/Contents/Resources"
    for at in (folder + "/objects", bundle + "/Contents/MacOS", inside): os.makedirs(at, exist_ok=True)
    lock = open(folder + "/lock", "w"); fcntl.flock(lock, fcntl.LOCK_EX)   # two at the same time in one tree wait for one another
    # What the app reads, all in one folder as Xcode lays it, and what the engraving library reads beside it. Links: what is gone from the tree is gone here.
    for f in os.listdir(inside):
        if not os.path.exists(f"{inside}/{f}"): os.remove(f"{inside}/{f}")
    for at, _, names in os.walk(TREE + "/PianoTraining", followlinks=True):
        for f in names:
            if not f.endswith(".swift") and ".xcassets" not in at and not os.path.lexists(f"{inside}/{f}"): os.symlink(f"{at}/{f}", f"{inside}/{f}")
    if not os.path.lexists(inside + "/data"): os.symlink(TREE + "/Verovio/data", inside + "/data")
    # The same paths each time: with one file less or more than the last time the compiler builds everything anew.
    files = {f: f"{app}/{os.path.basename(f)}" if app and f.startswith("PianoTraining/") else f for f in sources()}
    at = lambda f, kind: f"{folder}/objects/{f[:-6].replace('/', '-')}.{kind}"
    json.dump({"": {"swift-dependencies": folder + "/objects/all.swiftdeps"}, **{own: {"object": at(f, "o"), "swift-dependencies": at(f, "swiftdeps"), "dependencies": at(f, "d")} for f, own in files.items()}}, open(folder + "/map.json", "w"))
    link = lambda *words: [w for word in words for w in ("-Xlinker", word)]
    # Optimised, as the app on the iPad is, file by file: without it tests that count or draw much run for minutes. Nobody starts the bundle as a program: the runner asks for its `main` (Planted.swift).
    r = subprocess.run(["xcrun", "-sdk", "macosx", "swiftc", "-swift-version", "5", "-target", "arm64-apple-macos15.0", "-D", "RULES", "-D", "DEBUG", "-enable-bare-slash-regex", "-parse-as-library", "-module-name", "RuleTests",
        "-O", "-incremental", "-enable-batch-mode", "-j", os.environ.get("JOBS", "4"), "-output-file-map", folder + "/map.json", "-emit-library", *link("-bundle", "-alias", "_rules_main", "_main"),
        "-o", bundle + "/Contents/MacOS/RuleTests", "-I", "Verovio/include", "-L", "Verovio/macosx", "-F", PLATFORM + "/Library/Frameworks", "-I", PLATFORM + "/usr/lib", "-L", PLATFORM + "/usr/lib",
        *link("-rpath", PLATFORM + "/Library/Frameworks", "-rpath", PLATFORM + "/usr/lib"), "-plugin-path", CHAIN + "/lib/swift/host/plugins/testing", *files.values()], capture_output=True, text=True, env=ENV, cwd=TREE)
    open(log, "w").write(r.stdout + r.stderr)
    return None if r.returncode else bundle


def errors(log):
    return sorted({l.strip() for l in open(log, errors="replace") if "error:" in l or "Undefined symbol" in l or '", referenced from' in l})[:30]


def begin(bundle, filters, log, home, *more, **variables):
    """Starts the tests whose names one of these patterns fits, all without any, one after the other in a process of its own."""
    binary = bundle + "/Contents/MacOS/RuleTests"
    words = [CHAIN + "/libexec/swift/pm/swiftpm-testing-helper", "--test-bundle-path", binary, binary, "--testing-library", "swift-testing", "--no-parallel", *more]
    for f in filters: words += ["--filter", f]
    env = dict(ENV, HOMEDIR=home, TREE=TREE, DYLD_FRAMEWORK_PATH=PLATFORM + "/Library/Frameworks", DYLD_LIBRARY_PATH=PLATFORM + "/usr/lib", SWIFT_DETERMINISTIC_HASHING="1", **variables)
    with open(log, "w") as to: return subprocess.Popen(words, stdout=to, stderr=to, env=env, start_new_session=True)


def spent(pid):
    """The seconds of a process on a core, and on one or waiting for it, of all its threads together."""
    took = (ctypes.c_uint64 * 40)()   # rusage_info_v4: 16 bytes of name, user, system, ..., runnable
    if system.proc_pid_rusage(pid, 4, ctypes.byref(took)): return 0.0, 0.0
    return tuple(t * base[0] / base[1] / 1e9 for t in (took[2] + took[3], took[36]))


def counted(passed, worked, ready):
    """Of the seconds that passed those in which a process did not wait for a core. `worked`, `ready`: as `spent` gives them, in that time."""
    return min(passed, max(worked, passed - (ready - worked)))


def watch(p, log, computes, stands):
    """Waits until it ends: its code, or why it was ended. Not by the clock: on a Mac with much else to do 15 s of computing took a test over 300 s, for it only waited for a core. What goes by without such a wait counts, at work or not:
    a test that a fault left waiting for ever computed 20 s in 90 minutes, was neither at work for `computes` nor still for `stands`, and held a run up (1 January 2027).
    How long a thread waited is told only when it gets a core, seconds later on a full Mac: so it is added up over half minutes.
    Where this program itself stood, held with its tests for other work on the Mac (`kill -STOP`), or asleep with it, no time went by for them."""
    step = min(30, computes / 4, stands / 4); size, at, before, line, still = -1, time.time(), spent(p.pid), 0.0, 0.0; seen = at
    while True:
        try: return p.wait(min(2, step))
        except subprocess.TimeoutExpired: now = time.time()
        if now - seen > 20: at += now - seen
        seen = now
        if now - at < step: continue
        own, grown = spent(p.pid), os.path.getsize(log); worked = own[0] - before[0]
        went = counted(now - at, worked, own[1] - before[1]); at, before = now, own
        line = 0.0 if grown != size else line + went
        still = 0.0 if grown != size or worked > went / 20 else still + went; size = grown
        if line > computes or still > stands:
            os.killpg(p.pid, signal.SIGKILL); p.wait(); return f"{line:.0f} s went by without a line of its log, {still:.0f} s of them without work"


def suites(text):
    """Every suite that stands in the files of tests."""
    return sorted(set(re.findall(r"\bstruct (\w+Tests)\b", text)))


def tests(suite, text):
    """The names of the tests of a suite, as they stand in the files."""
    return re.findall(r"@Test\b.*?\bfunc (\w+)\(", re.search(rf"\bstruct {suite}\b(.*?)^\}}", text, re.S | re.M)[1], re.S)


def called(text):
    """The lines on which what `#require(...)` gives is called at once, with brackets around it or without, opened with "?" or "!" first or not: the compiler of Xcode 27.2 aborts there and names no line."""
    out = []
    for m in re.finditer(r"#require\(", text):
        at, depth, quoted = m.end(), 1, False
        while at < len(text) and depth:
            if text[at] == '"' and text[at - 1] != "\\": quoted = not quoted
            elif not quoted: depth += {"(": 1, ")": -1}.get(text[at], 0)
            at += 1
        if re.match(r"(\.self|[?!])*\(", text[at:at + 20]) or text[at:at + 2] == ")(" and re.search(r"(^|[^\w)\]>?!`])\((try )?$", text[:m.start()]): out.append(text.count("\n", 0, m.start()) + 1)
    return out


def unbegun(files):
    """What is said of the files of tests, text by name, that do not begin anew, or have a test that would not run or a line on which the compiler aborts: a suite without begin() goes on with the draws and the clock that the one before left, and which one that was differs from run to run."""
    own = sorted(f for f, text in files.items() if f.endswith("Tests.swift") and not re.search(r"\bbegin\(\)", text))
    # Suites are asked for by their names: what stands in none of them never ran, and nothing was said of it (ownVerdictSkipped, until 1 January 2027).
    out = sorted(f for f, text in files.items() if f.endswith("Tests.swift") and len(re.findall(r"@Test\b", text)) > sum(len(tests(s, text)) for s in suites(text)))
    at = [f"{f}:{n}" for f, text in sorted(files.items()) for n in called(text)]
    return "WITHOUT begin() IN init(): " + " ".join(own) if own else "A TEST OUTSIDE ITS SUITE NEVER RUNS: " + " ".join(out) if out else "CALLED AT ONCE, THE COMPILER ABORTS, `let` FIRST: " + " ".join(at) if at else None


def pattern(name, text):
    """What fits SUITE or SUITE/TEST and nothing else; nothing where there is none of that name."""
    suite, _, test = name.partition("/"); test = test.split("(")[0]
    if suite not in suites(text) or test and not re.search(rf"\bfunc {re.escape(test)}\(", text): return None
    return rf"\.{suite}/" + (rf"{test}\(" if test else "")


def apart(names):
    """Those of the suites whose texts are kept (…RunTests, but not WorkRunTests) and the others, what there is of them: they have made-up music in the place of the app's, and the app keeps what it has once read, so they run in programs of their own."""
    made = [n for n in names if re.search(r"\bMadeMusic|\b(?!Work)\w*RunTests\b", n)]
    return [own for own in (made, [n for n in names if n not in made]) if own]


def groups(names, seconds, count, text=""):
    """The longest ones, as the last run measured them, begin first, each in the group that has the least until then. A suite of more than LONG seconds is asked for test by test: one of 557 stayed alone when all others had ended (2 January 2027)."""
    if len(both := apart(names)) > 1:
        # As many of the programs as the time of each half asks for, one at least.
        whole = [sum(seconds.get(n.split("/")[0], 0) if "/" not in n else seconds.get(n, 0) for n in own) for own in both]
        first = min(max(1, round(count * whole[0] / (sum(whole) or 1))), max(1, count - 1))
        return groups(both[0], seconds, first, text) + groups(both[1], seconds, max(1, count - first), text)
    parts = {name: [f"{name}/{test}" for test in tests(name, text)] if text and "/" not in name and seconds.get(name, 0) > LONG else [] for name in names}
    # Measured by suites alone, as before 2 January, it stays whole: nothing tells its long tests from the short ones.
    names = [part for name in names for part in (parts[name] if any(one in seconds for one in parts[name]) else [name])]
    # A new test of a suite that is known takes as long as one of the others.
    def time(name): suite = name.split("/")[0]; return seconds.get(name, seconds.get(suite, 0) / max(1, len(parts.get(suite, []))))
    out = [[0.0, []] for _ in range(max(1, min(count, len(names))))]
    for name in sorted(names, key=lambda n: (-time(n), n)):
        own = min(out, key=lambda g: g[0]); own[0] += time(name) + 0.1; own[1].append(name)
    return [own for _, own in out if own]


def measured():
    """Where the seconds of each suite stand: once for all trees of a clone, as a new tree that knows none puts the longest suites into one group (30 minutes in place of 7, 2 January 2027). A build in a folder of its own, UNIT, may be another kind of build: its seconds stay with its tree."""
    git = not os.environ.get("UNIT") and subprocess.run(["git", "-C", TREE, "rev-parse", "--path-format=absolute", "--git-common-dir"], capture_output=True, text=True)
    return (git.stdout.strip() if git and not git.returncode else TREE + "/build") + "/rules.seconds"


def known(path):
    """A test can be named by a sentence, so the seconds are what stands after the last space."""
    return {name: float(time) for name, _, time in (l.rpartition(" ") for l in open(path))} if os.path.exists(path) else {}


def plain(said):
    return re.sub(r"\x1b\[\d*m", "", said).replace("\u200b", "")


def read(text):
    """Of what the runner said: each failure once with what stands beside it, how many passed and failed, the seconds of each suite and of each of its tests, and the tests that began and never ended."""
    lines = plain(text).splitlines(); told, passed, failed, seconds, open_, suite = [], 0, set(), {}, [], None
    for n, l in enumerate(lines):
        if re.search(r"✘ Test .*(recorded an issue|Caught error)|Fatal error|error:", l):
            own = [l[max(0, l.find("✘")):][:330]] + ["    " + m[2:400].strip() for m in lines[n + 1:n + 4] if m.startswith("↳ ") and not m.startswith("↳  ") and "→ false" not in m and "///" not in m]
            if own not in told: told.append(own)
        if m := re.search(r"✘ Test (.+?) recorded an issue", l): failed.add(m[1])
        # A case of one with arguments has a line of its own, and so has the whole run.
        if m := re.search(r"([◇✔✘━]) Test (?!run with |run started|case )(.+?) (started|passed after|failed after|with \d+ test cases? (?:passed|failed) after)", l):
            if m[3] == "started": open_.append(m[2]); continue
            if m[2] in open_: open_.remove(m[2])
            # The third sign: a fault in it was expected, and came.
            if m[1] in "✔━": passed += 1
            else: failed.add(m[2])
            # One that is named by a sentence is not asked for by it: it goes with what is left of its suite.
            if suite and (took := re.search(r"after ([\d.]+) seconds", l)) and (own := re.match(r"(\w+)\(", m[2])): seconds[f"{suite}/{own[1]}"] = float(took[1])
        if m := re.search(r"◇ Suite (\w+) started", l): suite = m[1]
        if m := re.search(r"Suite (\w+) .*after ([\d.]+) seconds", l): seconds[m[1]] = float(m[2])
    return told, passed, failed, seconds, open_


def skipped(text):
    """What a run left out because this copy of the app lacks something for it, by the reason that stands there: {reason: [test or suite]}. Eleven tests of the real pieces did not run in a whole run that said nothing of it (2 January 2027)."""
    out = collections.defaultdict(list)
    for name, why in re.findall(r"➜ ((?:Test|Suite) .+?) skipped(?:: \"(.*)\")?", plain(text)): out[why or "no reason given"].append(name.partition(" ")[2])
    return dict(out)


def ended(code, said):
    """Nothing where a run came to its end and said so. Else the test that the program was at, or the last one before, if one had begun; and in words what became of it."""
    said = plain(said); left = read(said)[4]
    if code in (0, 1) and not left and re.search(r"[✔✘━] Test run with .* (passed|failed) after", said): return None
    test = (left or re.findall(r"◇ Test (?!run |case )(.+?) started", said) or [None])[-1]
    case = re.findall(r"◇ Test case passing (.*) to .* started", said[said.rfind(f"◇ Test {test}"):]) if left else []
    how = "hangs: " + code if isinstance(code, str) else f"ended the program by signal {-code}" if code < 0 else f"ended the program with {code}"
    return test, f"✘ Test {test or '(none had begun)'}{' passing ' + case[-1] if case else ''} {how if left or not test else 'was over, then it ' + how}"


def rest(names, said, text):
    """Of the suites and tests that were asked for those that had not begun when the program ended; of a suite that had, its tests."""
    begun, suite = collections.defaultdict(set), None
    for m in re.finditer(r"◇ (?:Suite (\w+)|Test (?!run |case )(\w+)\(.*) started", plain(said)):   # one after the other
        suite = m[1] or suite
        if m[2]: begun[suite].add(m[2])
    if not begun: return []
    each = [n for name in names for n in ([f"{name}/{test}" for test in tests(name, text)] if name in begun else [name])]
    return [n for n in each if n.partition("/")[2].split("(")[0] not in begun.get(n.split("/")[0], ())]


def main():
    if len(sys.argv) < 2: sys.exit(__doc__)
    out = os.path.abspath(sys.argv[1]); os.makedirs(out, exist_ok=True); began = time.time(); folder = os.path.abspath(os.environ.get("UNIT") or TREE + "/build/unit")
    files = {f: open(f"{TREE}/RuleTests/{f}").read() for f in sorted(os.listdir(TREE + "/RuleTests")) if f.endswith(".swift")}; text = "\n".join(files.values()); wanted = sys.argv[2:] or suites(text)
    if late := unbegun(files): print(late); return 1
    for name in wanted:
        if not pattern(name, text): print("NO SUCH TEST: " + name); return 1
    bundle = folder + "/RuleTests.xctest" if os.environ.get("BUILT") else build(folder, out + "/build.log")
    if not bundle: print(*errors(out + "/build.log"), "NOT BUILT", sep="\n"); return 1
    built = time.time()
    # A copy is run: the next build does not wait for it, and does not change it under its feet.
    place = tempfile.mkdtemp(prefix="unit-"); atexit.register(shutil.rmtree, place, True)
    subprocess.run(["cp", "-cR", bundle, place], check=True)
    kept = measured(); os.makedirs(os.path.dirname(kept), exist_ok=True); seconds, new = known(kept), {}
    hang, runs, over = float(os.environ.get("HANG", "300")), [], []

    def stopped(*_):
        """Told to end: at once, with nothing begun any more, and the clean-up goes on by itself. Without `over` the end of a killed program was taken for that of a test, and the rest began (1 January 2027)."""
        over.append(True)
        for p in runs:
            try:
                if p.poll() is None: os.killpg(p.pid, signal.SIGKILL)
            except OSError: pass   # it ended just then
        subprocess.Popen(["/bin/rm", "-rf", place], start_new_session=True); os._exit(1)
    for how in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP): signal.signal(how, stopped)

    def follow(n, own):
        """Runs these; after a test that ended the program, or was ended, those that had not begun. What was said, and which ended it."""
        said, ends, hung = "", [], collections.Counter()
        while own and not over:
            turn = f"{n}-{len(ends) + 1}" if ends else f"{n}"; log = f"{out}/{turn}.log"; os.makedirs(f"{place}/home{turn}")
            p = begin(place + "/RuleTests.xctest", [pattern(name, text) for name in own], log, f"{place}/home{turn}"); runs.append(p); code = watch(p, log, hang, hang)
            now = open(log, errors="replace").read(); said += now; end = ended(code, now)
            if not end: return said, ends, code
            ends.append((end[0], f"{end[1]} ({log})")); own = rest(own, now, text)
            if isinstance(code, str) and end[0]:
                suite = re.findall(r"◇ Suite (\w+) started", plain(now))[-1]; hung[suite] += 1
                if hung[suite] == 3 and (left := [name for name in own if name.startswith(suite + "/")]):
                    ends.append((None, "✘ Not run after three that hang: " + " ".join(left))); own = [name for name in own if name not in left]
        return said, ends, 1

    passed, failed, bad, missing = 0, set(), False, collections.defaultdict(list); ways = list(enumerate(groups(wanted, seconds, int(os.environ.get("AT_ONCE", "4")), text), 1))
    with concurrent.futures.ThreadPoolExecutor(len(ways)) as pool:
        for said, ends, code in pool.map(lambda way: follow(*way), ways):
            told, good, wrong, took, _ = read(said)
            for lines in told[:60]: print(*lines, sep="\n")
            for test, line in ends: print(line); failed |= {test} - {None}
            # The parts of a suite that ran in several programs are one.
            for n, t in took.items():
                if n.split("/")[0] in wanted: new[n] = new.get(n, 0) + t
            for why, names in skipped(said).items(): missing[why] += names
            passed += good; failed |= wrong; bad |= code != 0 or bool(ends)
    # Of some tests of a suite the time says nothing of all; and another run may have written since.
    open(f"{kept}.{os.getpid()}", "w").writelines(f"{n} {t}\n" for n, t in sorted({**known(kept), **new}.items())); os.replace(f"{kept}.{os.getpid()}", kept)
    for why, names in sorted(missing.items()): print(f"NOT RUN, {why}: {' '.join(sorted(names))}")
    count = sum(map(len, missing.values())); print(f"{passed} passed, {len(failed)} failed{f', {count} NOT RUN' if count else ''}; built in {built - began:.0f} s, run in {time.time() - built:.0f} s")
    if not passed + len(failed): print("NO TEST WAS RUN"); bad = True
    return 1 if bad or failed else 0


if __name__ == "__main__":
    sys.exit(main())
