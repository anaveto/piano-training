#!/usr/bin/python3 -I
"""Whether the unit tests find a fault, for each fault that can be put into the app's rules: a condition left out or turned round, a call or an assignment that is not done (tools/faults/plant.swift).

  faults.py OUT                       the lines that were changed since the branch left origin/main, uncommitted ones too
  faults.py OUT --since COMMIT,...    since those commits: what stands in one of them is not looked at
  faults.py OUT FILE.swift[:LINES]... these files of PianoTraining/, or lines of them: Push.swift:12-40,55
  faults.py OUT --all                 every file that the unit tests take in
  faults.py --push                    before a push, by git: refuses main a change that no run without a name of a file has shown to be held
      --some N                        N of the faults, the same ones each time; --draw NUMBER takes others
      --most N                        at most N tests for a fault (20), the quickest first

All faults stand in one build, asleep; a run wakes one of them (Planted.swift) and runs only the tests that came by its place. OUT/faults.tsv: number, file, line, kind, code, what became of it: found by a TEST,
"found by none", or "no test comes here". Ends with 1 when a fault is not found, with 2 when the tests fail without one. A line that says why it needs none, "// no fault: REASON", has none.
Before: Muter, whose faults leave out what stands between commas (plant.swift).
"""
import argparse, collections, concurrent.futures, filecmp, glob, hashlib, json, os, random, re, shutil, signal, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__)); TREE = os.path.dirname(HERE)
XCODE = "/Applications/Xcode-27.2.0.app/Contents/Developer"
CHAIN = XCODE + "/Toolchains/XcodeDefault.xctoolchain/usr"; PLATFORM = XCODE + "/Platforms/MacOSX.platform/Developer"
ENV = dict(os.environ, DEVELOPER_DIR=XCODE)
HELD = os.environ.get("HELD") or os.path.expanduser("~/Library/Caches/piano-training-tests/held")   # the variable only for test_faults.py


def sh(*c, **k):
    return subprocess.run(c, capture_output=True, text=True, env=ENV, **k)


def ruled(text=None, files=None):
    """The app's files that the unit tests take in."""
    text = text or open(TREE + "/PianoTraining.xcodeproj/project.pbxproj").read()
    out = set(re.findall(r"([\w+-]+\.swift)", re.search(r"not in RuleTests \*/ = \{.*?\); \};", text, re.S)[0]))
    return [f for f in sorted(map(os.path.basename, files or os.listdir(TREE + "/PianoTraining"))) if f.endswith(".swift") and f not in out]


def changed(since, at=None):
    """{file: its lines that this branch wrote, uncommitted ones too, or as they stand in the commit `at`}: not those that it took from main or from another state named in `since`.
    A line that is only gone is not among them: what it did is held by the tests that fail now."""
    if sh("git", "-C", TREE, "merge-base", at or "HEAD", since[0]).returncode: sys.exit(f"{since[0]} is no state that this branch comes from")
    asked = [("diff", "--name-only", since[0], *([at] if at else []))] + ([] if at else [("ls-files", "-o", "--exclude-standard")])
    files = {os.path.basename(f) for c in asked for f in sh("git", "-C", TREE, *c, "--", "PianoTraining").stdout.split() if f.endswith(".swift")}
    lines = {}
    for f in sorted(files):
        text = sh("git", "-C", TREE, "show", f"{at}:PianoTraining/{f}").stdout if at else open(f"{TREE}/PianoTraining/{f}").read() if os.path.exists(f"{TREE}/PianoTraining/{f}") else ""
        blame = sh("git", "-C", TREE, "blame", "-s", "--abbrev=40", *["^" + s for s in since], *([at] if at else []), "--", "PianoTraining/" + f)
        # A file that git does not know yet is new as a whole. A line of an older state has ^ before its commit.
        own = [n for n, l in enumerate(blame.stdout.splitlines(), 1) if not l.startswith("^")] if not blame.returncode else list(range(1, len(text.splitlines()) + 1))
        if own: lines[f] = [(n, text.splitlines()[n - 1]) for n in own]
    return lines


def begun():
    """The states of the branches that were begun before every change had to bring its tests (tools/begun.txt): what they had written by then is not asked for."""
    try: named = [l.split()[0] for l in open(HERE + "/begun.txt") if l.strip() and l[0] != "#"]
    except FileNotFoundError: return []
    return [c for c in named if not sh("git", "-C", TREE, "cat-file", "-e", c + "^{commit}").returncode]


def key(lines, rules):
    """The name under which it is kept that these lines are held by the tests: the same after main was merged in."""
    return hashlib.sha1("\n".join(f"{f}\t{t.strip()}" for f, own in sorted(lines.items()) if f in rules for _, t in own).encode()).hexdigest()


def keep(lines, rules):
    os.makedirs(HELD, exist_ok=True)
    open(f"{HELD}/{key(lines, rules)}", "w").write(sh("git", "-C", TREE, "log", "-1", "--format=%H %cI").stdout)


def push():
    """git's hook before a push (tools/hooks/pre-push): main takes no change of a rule that the unit tests do not hold."""
    for line in sys.stdin.read().splitlines():
        _, new, goal, old = line.split()
        if goal != "refs/heads/main" or not int(new, 16): continue
        rules = set(ruled(sh("git", "-C", TREE, "show", new + ":PianoTraining.xcodeproj/project.pbxproj").stdout, sh("git", "-C", TREE, "ls-tree", "--name-only", new, "PianoTraining/").stdout.split()))
        lines = {f: own for f, own in changed([old, *begun()], new).items() if f in rules}
        if not lines or os.path.exists(f"{HELD}/{key(lines, rules)}"): continue
        print(f"Not pushed to main: {sum(map(len, lines.values()))} new lines in {', '.join(lines)}, and no run has shown that a unit test finds a fault in them (docs/tests.md, \"Held by the tests\").\n"
              f"  one-job python3 -I tools/faults.py OUTPUT_DIR\nIt runs all unit tests, too. What it names gets a test, or its line says why it needs none: // no fault: REASON", file=sys.stderr)
        return 1
    return 0


def planter(build):
    """The planter, built once for each state of its source."""
    source = HERE + "/faults/plant.swift"; own = f"{build}/plant-" + hashlib.sha1(open(source, "rb").read()).hexdigest()[:12]
    if not os.path.exists(own):
        host = CHAIN + "/lib/swift/host"
        r = sh("xcrun", "-sdk", "macosx", "swiftc", "-swift-version", "5", "-O", "-I", host, "-L", host, "-Xlinker", "-rpath", "-Xlinker", host, "-lSwiftSyntax", "-lSwiftParser", "-lSwiftSyntaxBuilder", "-o", own + ".new", source)
        if r.returncode: sys.exit("the planter is not built:\n" + r.stderr[-3000:])
        os.replace(own + ".new", own)
    return own


def copy(to, planted):
    """The tree beside this one that is built: a file that is the same stays as it is, so that only the others are built anew. Music and libraries are links to the tree's own (as clones of their files)."""
    wanted = {}
    for folder in ("PianoTraining", "PianoTraining.xcodeproj", "RuleTests", "tools/session", "Verovio", "PhotoScore"):
        for at, _, files in os.walk(f"{TREE}/{folder}"):
            for f in files: wanted[os.path.relpath(f"{at}/{f}", TREE)] = f"{at}/{f}"
    for f in glob.glob(TREE + "/*.xctestplan") + [TREE + "/Info.plist"]: wanted[os.path.basename(f)] = f
    wanted["RuleTests/Planted.swift"] = HERE + "/faults/Planted.swift"
    wanted.update({f"PianoTraining/{f}": f"{planted}/{f}" for f in os.listdir(planted)})
    for at, _, files in os.walk(to):
        for f in files:
            if os.path.relpath(f"{at}/{f}", to) not in wanted: os.remove(f"{at}/{f}")   # only in the copy, which this program makes
    for name, source in wanted.items():
        goal = f"{to}/{name}"
        if os.path.exists(goal) and os.path.getsize(goal) == os.path.getsize(source) and filecmp.cmp(source, goal, shallow=not name.endswith(".swift")): continue
        os.makedirs(os.path.dirname(goal), exist_ok=True)
        if subprocess.run(["cp", "-c", source, goal], capture_output=True).returncode: shutil.copyfile(source, goal)


class Runner:
    def __init__(self, bundle, out):
        self.binary, self.out = bundle + "/Contents/MacOS/RuleTests", out

    def run(self, name, wanted=(), limit=900, **more):
        """Runs the tests whose names begin so, all of them without; {test: (passed, seconds)} and whether the program ended by itself."""
        with tempfile.TemporaryDirectory(prefix="faults-") as home:
            events = home + "/events"
            words = [CHAIN + "/libexec/swift/pm/swiftpm-testing-helper", "--test-bundle-path", self.binary, self.binary, "--testing-library", "swift-testing", "--no-parallel", "--event-stream-version", "0", "--event-stream-output-path", events]
            for w in wanted: words += ["--filter", re.escape(w)]
            env = dict(ENV, HOMEDIR=home, DYLD_FRAMEWORK_PATH=PLATFORM + "/Library/Frameworks", DYLD_LIBRARY_PATH=PLATFORM + "/usr/lib", SWIFT_DETERMINISTIC_HASHING="1", **more)
            with open(f"{self.out}/{name}.log", "w") as log: p = subprocess.Popen(words, stdout=log, stderr=log, env=env, start_new_session=True)
            try: code = p.wait(limit)
            except subprocess.TimeoutExpired:
                os.killpg(p.pid, signal.SIGKILL); p.wait(); code = "out of time"
            return self.read(events), code

    @staticmethod
    def read(path):
        began, bad, done = {}, set(), {}
        try: lines = open(path).read().splitlines()
        except FileNotFoundError: return {}
        for line in lines:
            try: e = json.loads(line)
            except ValueError: continue   # cut off where the program ended
            if e.get("kind") != "event": continue
            e = e["payload"]; test, at = e.get("testID"), e["instant"]["absolute"]
            if e["kind"] == "testStarted": began[test] = at
            elif e["kind"] == "issueRecorded" and not e.get("issue", {}).get("isKnown"): bad.add(test)
            elif e["kind"] == "testEnded" and test in began: done[test] = (test not in bad, at - began[test])
        for t in bad - set(done): done[t] = (False, 0)
        return done


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    if sys.argv[1:] == ["--push"]: return push()
    p.add_argument("out"); p.add_argument("files", nargs="*"); p.add_argument("--since"); p.add_argument("--all", action="store_true")
    p.add_argument("--some", type=int); p.add_argument("--draw", type=int, default=1); p.add_argument("--most", type=int, default=20); p.add_argument("--at-once", type=int, default=max(2, (os.cpu_count() or 4) // 2))
    a = p.parse_args(); start = time.time(); rules = set(ruled())
    own = None if a.all or a.files else changed(a.since.split(",") if a.since else ["origin/main", *begun()])
    chosen = {f: [] for f in rules} if a.all else {f.split(":")[0]: f.split(":")[1:] for f in a.files} if a.files else {f: [",".join(str(n) for n, _ in l)] for f, l in own.items()}
    pages = sorted(set(chosen) - rules); chosen = {f: l for f, l in chosen.items() if f in rules}
    if pages: print("No unit test reaches a file of pages: " + ", ".join(pages))
    if not chosen: print("No rule of the app was changed."); return 0
    out = os.path.abspath(a.out); os.makedirs(out, exist_ok=True); build = TREE + "/build/faults"; os.makedirs(build, exist_ok=True)
    planted = tempfile.mkdtemp(prefix="planted-", dir=build)
    r = sh(planter(build), planted, out + "/list.tsv", *[f"{TREE}/PianoTraining/{f}" + (":" + ",".join(l) if l else "") for f, l in sorted(chosen.items())])
    if r.returncode: sys.exit("not planted:\n" + r.stdout + r.stderr)
    faults = [l.split("\t") for l in open(out + "/list.tsv").read().splitlines() if l]
    if not faults:
        if own is not None: keep(own, rules)
        print("Nothing in what was changed can be left out: no condition, call or assignment."); return 0
    copy(build + "/tree", planted)
    r = sh("xcodebuild", "build-for-testing", "-project", build + "/tree/PianoTraining.xcodeproj", "-scheme", "Rules", "-destination", "platform=macOS", "-derivedDataPath", build + "/dd",
           "SWIFT_OPTIMIZATION_LEVEL=-O", "SWIFT_COMPILATION_MODE=singlefile", "ENABLE_TESTABILITY=YES", "OTHER_LDFLAGS=-Wl,-alias,_rules_main,_main")
    open(out + "/build.log", "w").write(r.stdout + r.stderr)
    if r.returncode: print(*sorted(set(re.findall(r".*error:.*", r.stdout)))[:30], "NOT BUILT", sep="\n"); return 2
    built = time.time(); run = Runner(build + "/dd/Build/Products/Debug/RuleTests.xctest", out)

    suites = sorted(set(re.findall(r"\bstruct (\w+Tests)\b", "\n".join(open(f).read() for f in glob.glob(TREE + "/RuleTests/*.swift")))))
    came, seconds, bad = collections.defaultdict(set), {}, []
    def first(suite):
        done, code = run.run("first-" + suite, [suite + "/"], REACHED=f"{out}/{suite}.reached")
        return suite, done, code
    with concurrent.futures.ThreadPoolExecutor(a.at_once) as pool:
        for suite, done, code in pool.map(first, suites):
            seconds.update({t: s for t, (ok, s) in done.items() if ok}); bad += [t for t, (ok, _) in done.items() if not ok]
            if code == "out of time" or not done: bad.append(suite + (": out of time" if done else ": no test ran"))
            if os.path.exists(f"{out}/{suite}.reached"):
                for line in open(f"{out}/{suite}.reached").read().splitlines():
                    number, *tests = line.split("\t"); came[number] |= set(tests)
    if bad: print("The tests fail without a fault" + (", so nothing can be said:" if own is not None else "; these are left out:"), *sorted(bad)[:20], sep="\n  ")
    if bad and own is not None: return 2
    looked = time.time(); print(f"{sum(any(t in seconds for t in came[f[0]]) for f in faults)} of {len(faults)} places are reached by a test")
    if a.some and a.some < len(faults): faults = sorted(random.Random(a.draw).sample(faults, a.some), key=lambda f: int(f[0]))

    def told(fault):
        tests = sorted((t for t in came[fault[0]] if t in seconds), key=seconds.get)[:a.most]
        if not tests: return fault, "no test comes here"
        usual = sum(seconds[t] for t in tests)
        done, code = run.run("fault", ["/".join(t.split(".", 1)[-1].split("/")[:2]) for t in tests], limit=20 + 5 * usual, FAULT=fault[0])
        failed = [t for t, (ok, _) in done.items() if not ok]
        return fault, "found by " + failed[0].split("/")[1] if failed else "found: it stands still" if code == "out of time" else f"found: it ends the program" if len(done) < len(tests) else "found by none"
    with concurrent.futures.ThreadPoolExecutor(a.at_once) as pool: results = list(pool.map(told, faults))
    with open(out + "/faults.tsv", "w") as f: f.writelines("\t".join([*fault, what]) + "\n" for fault, what in results)
    kinds = collections.Counter("found" if w.startswith("found") and w != "found by none" else w for _, w in results)
    for fault, what in [r for r in results if r[1] in ("found by none", "no test comes here")][:60]: print(f"{fault[1]}:{fault[2]}: {what}: {fault[3]}: {fault[4][:150]}")
    print(f"{kinds['found']} of {len(results)} faults found, {kinds['found by none']} found by none, {kinds['no test comes here']} where no test comes; built in {built - start:.0f} s, tests alone {looked - built:.0f} s, with the faults {time.time() - looked:.0f} s")
    if bad: return 2
    if kinds["found"] < len(results): return 1
    if own is not None and not a.some: keep(own, rules)
    return 0


if __name__ == "__main__":
    sys.exit(main())
