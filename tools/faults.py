#!/usr/bin/python3 -I
"""Whether the unit tests find a fault, for each fault that can be put into the app's rules: a condition left out or turned round, a call or an assignment that is not done (tools/faults/plant.swift).

  faults.py OUT                       the lines that were changed since the branch left origin/main, uncommitted ones too
  faults.py OUT --since COMMIT,...    since those commits: what stands in one of them is not looked at
  faults.py OUT FILE.swift[:LINES]... these files of PianoTraining/, or lines of them: Push.swift:12-40,55
  faults.py OUT --all                 every file that the unit tests take in
  faults.py --push                    before a push, by git: refuses main a change that no run without a name of a file has shown to be held
      --some N                        N of the faults, the same ones each time; --draw NUMBER takes others
      --most N                        the N quickest tests first (20), the others only where none of these finds it

With --all --some N the share goes into docs/faults-found.tsv, a line for each time, with the lines of the app that no fault can reach; when it has fallen by more than the draw explains, the last line says so, and it ends with 3.
All faults stand in one build, asleep; a run wakes one of them (Planted.swift) and runs only the tests that came by its place. OUT/faults.tsv, a line as soon as it is known: number, file, line, kind, code, what became of it: found by a TEST,
"found by none", or "no test comes here". Ends with 1 when a fault is not found, with 2 when the tests fail without one. A line that says why it needs none, "// no fault: REASON", has none.
Before: Muter, whose faults leave out what stands between commas (plant.swift).
"""
import argparse, collections, concurrent.futures, glob, hashlib, json, os, random, re, subprocess, sys, tempfile, threading, time

HERE = os.path.dirname(os.path.abspath(__file__)); TREE = os.path.dirname(HERE); sys.path.insert(0, HERE)
import unit
CHAIN, ENV = unit.CHAIN, unit.ENV
HELD = os.environ.get("HELD") or os.path.expanduser("~/Library/Caches/piano-training-tests/held")   # the variable only for test_faults.py


def sh(*c, **k):
    return subprocess.run(c, capture_output=True, text=True, env=ENV, **k)


def ruled(text=None, files=None):
    """The app's files that the unit tests take in."""
    return unit.taken(text or open(TREE + "/PianoTraining.xcodeproj/project.pbxproj").read(), files or os.listdir(TREE + "/PianoTraining"))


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


def later():
    """The state of main from which on one run looks at everything new, after the install (tools/later.txt); "" when each push is asked for its own run."""
    try: return next((l.split()[0] for l in open(HERE + "/later.txt") if l.strip() and l[0] != "#"), "")
    except FileNotFoundError: return ""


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
        tests = sh("git", "-C", TREE, "ls-tree", "--name-only", new, "RuleTests/").stdout.split()
        if late := unit.unbegun({os.path.basename(f): sh("git", "-C", TREE, "show", f"{new}:{f}").stdout for f in tests}): print("Not pushed to main: " + late, file=sys.stderr); return 1
        rules = set(ruled(sh("git", "-C", TREE, "show", new + ":PianoTraining.xcodeproj/project.pbxproj").stdout, sh("git", "-C", TREE, "ls-tree", "--name-only", new, "PianoTraining/").stdout.split()))
        lines = {f: own for f, own in changed([old, *begun()], new).items() if f in rules}
        if not lines or os.path.exists(f"{HELD}/{key(lines, rules)}"): continue
        if since := later():
            print(f"Goes into main: {sum(map(len, lines.values()))} new lines in {len(lines)} files of rules that no run has shown to be held. The one run after the install looks at them (tools/later.txt):\n  one-job python3 -I tools/faults.py OUT --since {since}", file=sys.stderr); continue
        print(f"Not pushed to main: {sum(map(len, lines.values()))} new lines in {', '.join(lines)}, and no run has shown that a unit test finds a fault in them (docs/tests.md, \"Held by the tests\").\n"
              f"  one-job python3 -I tools/faults.py FOLDER/fpush-NAME\nBy a folder whose name begins with fpush the run stands early in the Mac's queue. It runs all unit tests, too. What it names gets a test, or its line says why it needs none: // no fault: REASON", file=sys.stderr)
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
    """The app's files as they are built, with the faults where there are some. One that is the same stays as it is, so that only the others are built anew."""
    os.makedirs(to, exist_ok=True); rules = ruled()
    for f in set(os.listdir(to)) - set(rules): os.remove(f"{to}/{f}")   # only in the copy, which this program makes
    for f in rules:
        text = open(f"{planted}/{f}" if os.path.exists(f"{planted}/{f}") else f"{TREE}/PianoTraining/{f}").read()
        if not os.path.exists(f"{to}/{f}") or open(f"{to}/{f}").read() != text: open(f"{to}/{f}", "w").write(text)


class Runner:
    def __init__(self, bundle, out):
        self.bundle, self.out = bundle, out

    def run(self, name, wanted=(), limit=300, **more):
        """Runs the tests whose names begin so, all of them without; {test: (passed, seconds)} and how it ended: in words where it computed longer than `limit` for one test, or stood."""
        with tempfile.TemporaryDirectory(prefix="faults-") as home:
            log = f"{self.out}/{name}.log" if name else home + "/log"   # several with a fault run at the same time
            p = unit.begin(self.bundle, map(re.escape, wanted), log, home, "--event-stream-version", "0", "--event-stream-output-path", home + "/events", **more)
            code = unit.watch(p, log, limit, 120)
            return self.read(home + "/events"), code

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


def first(run, suite, text):
    """The tests of a suite without a fault, {test: (passed, seconds)}, and what is said of each that ended the program. After such a one all the others run again: only a program that comes to its end writes down which faults its tests came by.
    On 1 January 2027 ReadingTests ended at its tenth test of 27, and not a word was said of it."""
    gone, said = [], []
    while names := [f".{suite}/{test}(" for test in unit.tests(suite, text) if test not in gone] if gone else [f".{suite}/"]:
        name = f"first-{suite}" + (f"-{len(gone) + 1}" if gone else ""); reached = f"{run.out}/{suite}.reached"
        if os.path.exists(reached): os.remove(reached)
        done, code = run.run(name, names, REACHED=reached)
        with open(f"{run.out}/{name}.log", errors="replace") as log: end = unit.ended(code, log.read())
        if not end: return done, said + ([] if done else [suite + ": no test ran"])
        test = (end[0] or "").split("(")[0]; said.append(f"{suite}: {end[1]} ({run.out}/{name}.log)")
        if not test or test in gone or sum(" hangs: " in s for s in said) == 3: return done, said + [suite + ": the others did not run to their end"]
        gone.append(test)
    return {}, said


def drawn(faults, some, number, plant):
    """So many of the faults, the same ones for each `number`, planted anew on their lines alone: with every place of the app in the copy each test wrote down thousands of them,
    and one suite took 17 minutes of the processor (1 January 2027)."""
    wanted, lines, out = collections.Counter(tuple(f[1:]) for f in random.Random(number).sample(faults, some)), {}, []
    for name, line, *_ in wanted: lines.setdefault(name, set()).add(int(line))
    for f in plant({name: [",".join(map(str, sorted(own)))] for name, own in lines.items()}):
        if wanted[tuple(f[1:])]: wanted[tuple(f[1:])] -= 1; out.append(f)
    return out


def batches(tests, most):
    """So many, then twice as many, until all had their turn."""
    at = 0
    while at < len(tests): yield tests[at:at + most]; at, most = at + most, 2 * most


def met(text, done):
    """By which faults the tests of a suite came, from its .reached: number -> tests. "*" is a block of a queue: whose it was nobody knows, so all that ran are tried (the clean-up of LogFiles.swift was called missed, 1 January 2027)."""
    out = {}
    for line in filter(None, text.splitlines()):
        number, *tests = line.split("\t"); out[number] = set(tests) - {"*"} | (set(done) if "*" in tests else set())
    return out


def tried(run, number, tests, seconds, most):
    """What the tests that come by a fault make of it. With the 20 quickest alone 33 of 150 faults were called missed that had slower tests, too (1 January 2027)."""
    for some in (own for batch in batches(tests, most) for own in unit.apart(batch)):
        done, code = run.run("", ["/".join(t.split(".", 1)[-1].split("/")[:2]) for t in some], limit=20 + 5 * sum(seconds[t] for t in some), FAULT=number)
        failed = [t for t, (ok, _) in done.items() if not ok]
        if failed: return "found by " + failed[0].split("/")[1]
        if isinstance(code, str): return "found: it stands still"
        if len(done) < len(some): return "found: it ends the program"
    return "found by none" if tests else "no test comes here"


def each(path, faults, work, at_once):
    """What becomes of each fault, in their order. Each is written down as it comes: a run that was ended after about 95 of 120 left nothing (1 January 2027)."""
    open(path, "w").close(); one_by_one = threading.Lock()
    def told(fault):
        what = work(fault)
        with one_by_one, open(path, "a") as f: f.write("\t".join([*fault, what]) + "\n")
        return fault, what
    with concurrent.futures.ThreadPoolExecutor(at_once) as pool: return list(pool.map(told, faults))


TITLES = "time\tcommit\tdraw\tplaces\tdrawn\tfound\tfound by none\tno test comes\tlines outside\tlines\n"


def outside(rules):
    """How many lines of the app no fault of this program can reach, and how many it has: the files of pages."""
    count = lambda f: sum(1 for _ in open(f, errors="replace")); all_ = glob.glob(TREE + "/PianoTraining/*.swift")
    return sum(count(f) for f in all_ if os.path.basename(f) not in rules), sum(map(count, all_))


def measured(table, now, draw, places, kinds, lines):
    """Writes down what one draw has shown, and says when the share of faults found has fallen since the last line, by more than two draws of the same tests would differ (two standard errors, 19 of 20 times).
    Until 1 January 2027 the share was one number, counted by hand, and nobody would have heard that it fell."""
    isNew = not os.path.exists(table); old = [] if isNew else [l.split("\t") for l in open(table).read().splitlines()[1:]]
    found, drawn = kinds["found"], sum(kinds.values())
    with open(table, "a") as f: f.write((TITLES if isNew else "") + "\t".join(map(str, [*now, draw, places, drawn, found, kinds["found by none"], kinds["no test comes here"], *lines])) + "\n")
    if not old: return ""
    was, of = int(old[-1][5]), int(old[-1][4]); both = (was + found) / (of + drawn)
    return f"FALLEN: {found} of {drawn} found, and {was} of {of} on {old[-1][0]} ({old[-1][1]})" if was / of - found / drawn > 2 * (both * (1 - both) * (1 / of + 1 / drawn)) ** 0.5 else ""


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    if sys.argv[1:] == ["--push"]: return push()
    p.add_argument("out"); p.add_argument("files", nargs="*"); p.add_argument("--since"); p.add_argument("--all", action="store_true")
    p.add_argument("--some", type=int); p.add_argument("--draw", type=int, default=1); p.add_argument("--most", type=int, default=20); p.add_argument("--at-once", type=int, default=max(2, (os.cpu_count() or 4) // 2))
    a = p.parse_args(); start = time.time(); rules = set(ruled())
    if late := unit.unbegun({os.path.basename(f): open(f).read() for f in glob.glob(TREE + "/RuleTests/*.swift")}): print(late); return 2
    own = None if a.all or a.files else changed(a.since.split(",") if a.since else ["origin/main", *begun()])
    chosen = {f: [] for f in rules} if a.all else {f.split(":")[0]: f.split(":")[1:] for f in a.files} if a.files else {f: [",".join(str(n) for n, _ in l)] for f, l in own.items()}
    pages = sorted(set(chosen) - rules); chosen = {f: l for f, l in chosen.items() if f in rules}
    if pages: print("No unit test reaches a file of pages: " + ", ".join(pages))
    if not chosen: print("No rule of the app was changed."); return 0
    out = os.path.abspath(a.out); os.makedirs(out, exist_ok=True); build = TREE + "/build/faults"; os.makedirs(build, exist_ok=True)
    def plant(chosen):
        nonlocal planted
        planted = tempfile.mkdtemp(prefix="planted-", dir=build)
        r = sh(planter(build), planted, out + "/list.tsv", *[f"{TREE}/PianoTraining/{f}" + (":" + ",".join(l) if l else "") for f, l in sorted(chosen.items())])
        if r.returncode: sys.exit("not planted:\n" + r.stdout + r.stderr)
        return [l.split("\t") for l in open(out + "/list.tsv").read().splitlines() if l]
    planted = None; faults = plant(chosen); places = len(faults)
    if a.some and a.some < len(faults): print(f"{a.some} drawn of {len(faults)} places"); faults = drawn(faults, a.some, a.draw, plant)
    if not faults:
        if own is not None: keep(own, rules)
        print("Nothing in what was changed can be left out: no condition, call or assignment."); return 0
    copy(build + "/app", planted); bundle = unit.build(build + "/unit", out + "/build.log", build + "/app")
    if not bundle: print(*unit.errors(out + "/build.log"), "NOT BUILT", sep="\n"); return 2
    built = time.time(); run = Runner(bundle, out)

    text = "\n".join(open(f).read() for f in glob.glob(TREE + "/RuleTests/*.swift")); suites = unit.suites(text)
    came, seconds, bad = collections.defaultdict(set), {}, []
    with concurrent.futures.ThreadPoolExecutor(a.at_once) as pool:
        for suite, (done, said) in zip(suites, pool.map(lambda suite: first(run, suite, text), suites)):
            seconds.update({t: s for t, (ok, s) in done.items() if ok}); bad += [t for t, (ok, _) in done.items() if not ok] + said
            if os.path.exists(f"{out}/{suite}.reached"):
                for number, tests in met(open(f"{out}/{suite}.reached").read(), done).items(): came[number] |= tests
    if bad: print("The tests fail without a fault" + (", so nothing can be said:" if own is not None else "; these are left out:"), *sorted(bad)[:20], sep="\n  ")
    if bad and own is not None: return 2
    looked = time.time(); print(f"{sum(any(t in seconds for t in came[f[0]]) for f in faults)} of {len(faults)} places are reached by a test")

    results = each(out + "/faults.tsv", faults, lambda fault: tried(run, fault[0], sorted((t for t in came[fault[0]] if t in seconds), key=seconds.get), seconds, a.most), a.at_once)
    with open(out + "/faults.tsv", "w") as f: f.writelines("\t".join([*fault, what]) + "\n" for fault, what in results)
    kinds = collections.Counter("found" if w.startswith("found") and w != "found by none" else w for _, w in results)
    for fault, what in [r for r in results if r[1] in ("found by none", "no test comes here")]: print(f"{fault[1]}:{fault[2]}: {what}: {fault[3]}: {fault[4][:150]}")
    print(f"{kinds['found']} of {len(results)} faults found, {kinds['found by none']} found by none, {kinds['no test comes here']} where no test comes; built in {built - start:.0f} s, tests alone {looked - built:.0f} s, with the faults {time.time() - looked:.0f} s")
    if a.all and a.some:
        now = sh("date", "-u", "+%Y-%m-%d %H:%M UTC").stdout.strip(), sh("git", "-C", TREE, "log", "-1", "--format=%h").stdout.strip()
        if fell := measured(TREE + "/docs/faults-found.tsv", now, a.draw, places, kinds, outside(rules)): print(fell); return 3
    if bad: return 2
    if kinds["found"] < len(results): return 1
    if own is not None and not a.some: keep(own, rules)
    return 0


if __name__ == "__main__":
    sys.exit(main())
