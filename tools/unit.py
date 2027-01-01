"""The unit tests (RuleTests/, docs/tests.md) built and run on the Mac. tools/rules.sh starts it, tools/faults.py takes its parts.

  unit.py OUT [SUITE[/TEST]...]   all suites without names, in AT_ONCE (4) processes beside each other, each with a home folder of its own. OUT/GROUP.log

Swift's own compiler and test runner, without Xcode's build: the first time as long as that one, afterwards only the files that a change reaches, in seconds. It builds into build/unit, or UNIT.
It ends with each failure once and with how many passed. DRAW=NUMBER: other draws (PianoTraining/Chance.swift); BUILT=1: nothing is built.
HANG=SECONDS (300): how long a test may take between two lines of its log, at work or not, before it is ended and named; the time in which it waits for a core does not count. The suites after it run all the same, as after one that ends the program; the rest of its own does not.
"""
import atexit, concurrent.futures, ctypes, fcntl, json, os, re, shutil, signal, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__)); TREE = os.path.dirname(HERE)
XCODE = "/Applications/Xcode-27.2.0.app/Contents/Developer"
CHAIN = XCODE + "/Toolchains/XcodeDefault.xctoolchain/usr"; PLATFORM = XCODE + "/Platforms/MacOSX.platform/Developer"
ENV = dict(os.environ, DEVELOPER_DIR=XCODE)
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
    env = dict(ENV, HOMEDIR=home, DYLD_FRAMEWORK_PATH=PLATFORM + "/Library/Frameworks", DYLD_LIBRARY_PATH=PLATFORM + "/usr/lib", SWIFT_DETERMINISTIC_HASHING="1", **variables)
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
    How long a thread waited is told only when it gets a core, seconds later on a full Mac: so it is added up over half minutes."""
    step = min(30, computes / 4, stands / 4); size, at, before, line, still = -1, time.time(), spent(p.pid), 0.0, 0.0
    while True:
        try: return p.wait(min(2, step))
        except subprocess.TimeoutExpired: now = time.time()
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


def unbegun(files):
    """What is said of the files of tests, text by name, that do not begin anew: such a suite goes on with the draws and the clock that the one before left, and which one that was differs from run to run."""
    own = sorted(f for f, text in files.items() if f.endswith("Tests.swift") and not re.search(r"\bbegin\(\)", text))
    return "WITHOUT begin() IN init(): " + " ".join(own) if own else None


def pattern(name, text):
    """What fits SUITE or SUITE/TEST and nothing else; nothing where there is none of that name."""
    suite, _, test = name.partition("/"); test = test.split("(")[0]
    if suite not in suites(text) or test and not re.search(rf"\bfunc {re.escape(test)}\(", text): return None
    return rf"\.{suite}/" + (rf"{test}\(" if test else "")


def groups(names, seconds, count):
    """The longest ones, as the last run measured them, begin first, each in the group that has the least until then."""
    out = [[0.0, []] for _ in range(max(1, min(count, len(names))))]
    for name in sorted(names, key=lambda n: (-seconds.get(n.split("/")[0], 0), n)):
        own = min(out, key=lambda g: g[0]); own[0] += seconds.get(name.split("/")[0], 0) + 0.1; own[1].append(name)
    return [own for _, own in out if own]


def read(text):
    """Of what the runner said: each failure once with what stands beside it, how many passed and failed, the seconds of each suite, and the tests that began and never ended."""
    lines = re.sub(r"\x1b\[\d*m", "", text).replace("\u200b", "").splitlines(); told, passed, failed, seconds, open_ = [], 0, set(), {}, []
    for n, l in enumerate(lines):
        if re.search(r"✘ Test .*(recorded an issue|Caught error)|Fatal error|error:", l):
            own = [l[max(0, l.find("✘")):][:330]] + ["    " + m[2:400].strip() for m in lines[n + 1:n + 4] if m.startswith("↳ ") and not m.startswith("↳  ") and "→ false" not in m and "///" not in m]
            if own not in told: told.append(own)
        if m := re.search(r"✘ Test (.+?) recorded an issue", l): failed.add(m[1])
        # A case of one with arguments has a line of its own, and so has the whole run.
        if m := re.search(r"([◇✔✘]) Test (?!run with |run started|case )(.+?) (started|passed after|failed after|with \d+ test cases? (?:passed|failed) after)", l):
            if m[3] == "started": open_.append(m[2]); continue
            if m[2] in open_: open_.remove(m[2])
            if m[1] == "✔": passed += 1
            else: failed.add(m[2])
        if m := re.search(r"Suite (\w+) .*after ([\d.]+) seconds", l): seconds[m[1]] = float(m[2])
    return told, passed, failed, seconds, open_


def main():
    if len(sys.argv) < 2: sys.exit(__doc__)
    out = os.path.abspath(sys.argv[1]); os.makedirs(out, exist_ok=True); began = time.time(); folder = os.path.abspath(os.environ.get("UNIT") or TREE + "/build/unit")
    tests = {f: open(f"{TREE}/RuleTests/{f}").read() for f in sorted(os.listdir(TREE + "/RuleTests")) if f.endswith(".swift")}; text = "\n".join(tests.values()); wanted = sys.argv[2:] or suites(text)
    if late := unbegun(tests): print(late); return 1
    for name in wanted:
        if not pattern(name, text): print("NO SUCH TEST: " + name); return 1
    bundle = folder + "/RuleTests.xctest" if os.environ.get("BUILT") else build(folder, out + "/build.log")
    if not bundle: print(*errors(out + "/build.log"), "NOT BUILT", sep="\n"); return 1
    built = time.time()
    # A copy is run: the next build does not wait for it, and does not change it under its feet.
    place = tempfile.mkdtemp(prefix="unit-"); atexit.register(shutil.rmtree, place, True)
    subprocess.run(["cp", "-cR", bundle, place], check=True)
    kept = TREE + "/build/rules.seconds"; os.makedirs(os.path.dirname(kept), exist_ok=True)
    seconds = {l.split()[0]: float(l.split()[1]) for l in open(kept)} if os.path.exists(kept) else {}
    hang, runs = float(os.environ.get("HANG", "300")), []

    def stopped(*_):
        for p in runs:
            if p.poll() is None: os.killpg(p.pid, signal.SIGKILL)
        shutil.rmtree(place, True); os._exit(1)
    signal.signal(signal.SIGTERM, stopped)

    def follow(n, own):
        """Runs these suites; after one that ended the program, or was ended, those that had not begun. What was said, and what ended."""
        said, ended = "", []
        while own:
            turn = f"{n}-{len(ended) + 1}" if ended else f"{n}"; log = f"{out}/{turn}.log"; os.makedirs(f"{place}/home{turn}")
            p = begin(place + "/RuleTests.xctest", [pattern(name, text) for name in own], log, f"{place}/home{turn}"); runs.append(p); code = watch(p, log, hang, hang)
            now = open(log, errors="replace").read(); said += now; left = read(now)[4]
            if code in (0, 1) and not left: return said, ended, code
            case = (re.findall(r"◇ Test case passing (.*) to .* started", now[now.rfind("◇ Test " + left[-1]):]) or [""])[-1] if left else ""
            ended.append((left, f"✘ Test {left[-1] if left else '(none had begun)'}{' passing ' + case if case else ''} {'hangs: ' + code if isinstance(code, str) else f'ended the program by signal {-code}' if code < 0 else f'ended the program with {code}'}{', and the rest of its suite did not run' if left else ''} ({log})"))
            rest = [name for name in own if not re.search(rf"◇ Suite {name.split('/')[0]} started", now)]; own = rest if len(rest) < len(own) else []
        return said, ended, 1

    passed, failed, bad = 0, set(), False; ways = list(enumerate(groups(wanted, seconds, int(os.environ.get("AT_ONCE", "4"))), 1))
    with concurrent.futures.ThreadPoolExecutor(len(ways)) as pool:
        for said, ended, code in pool.map(lambda way: follow(*way), ways):
            told, good, wrong, took, _ = read(said)
            for lines in told[:60]: print(*lines, sep="\n")
            for left, line in ended: print(line); failed |= set(left)
            passed += good; failed |= wrong; seconds.update(took); bad |= code != 0 or bool(ended)
    open(kept + ".new", "w").writelines(f"{n} {t}\n" for n, t in sorted(seconds.items())); os.replace(kept + ".new", kept)
    print(f"{passed} passed, {len(failed)} failed; built in {built - began:.0f} s, run in {time.time() - built:.0f} s")
    if not passed + len(failed): print("NO TEST WAS RUN"); bad = True
    return 1 if bad or failed else 0


if __name__ == "__main__":
    sys.exit(main())
