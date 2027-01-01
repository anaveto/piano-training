"""The unit tests (RuleTests/, docs/tests.md) built and run on the Mac. tools/rules.sh starts it, tools/faults.py takes its parts.

  unit.py OUT [SUITE[/TEST]...]   all suites without names, in AT_ONCE (4) processes beside each other, each with a home folder of its own. OUT/GROUP.log

Swift's own compiler and test runner, without Xcode's build: the first time as long as that one, afterwards only the files that a change reaches, in seconds. It builds into build/unit, or UNIT.
It ends with each failure once and with how many passed. DRAW=NUMBER: other draws (PianoTraining/Chance.swift); BUILT=1: nothing is built.
"""
import atexit, fcntl, json, os, re, shutil, signal, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__)); TREE = os.path.dirname(HERE)
XCODE = "/Applications/Xcode-27.2.0.app/Contents/Developer"
CHAIN = XCODE + "/Toolchains/XcodeDefault.xctoolchain/usr"; PLATFORM = XCODE + "/Platforms/MacOSX.platform/Developer"
ENV = dict(os.environ, DEVELOPER_DIR=XCODE)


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


def suites(text):
    """Every suite that stands in the files of tests."""
    return sorted(set(re.findall(r"\bstruct (\w+Tests)\b", text)))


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
    text = "\n".join(open(f"{TREE}/RuleTests/{f}").read() for f in sorted(os.listdir(TREE + "/RuleTests")) if f.endswith(".swift")); wanted = sys.argv[2:] or suites(text)
    for name in wanted:
        if not pattern(name, text): print("NO SUCH TEST: " + name); return 1
    bundle = folder + "/RuleTests.xctest" if os.environ.get("BUILT") else build(folder, out + "/build.log")
    if not bundle: print(*errors(out + "/build.log"), "NOT BUILT", sep="\n"); return 1
    built = time.time()
    # A copy is run: the next build does not wait for it, and does not change it under its feet.
    place = tempfile.mkdtemp(prefix="unit-"); atexit.register(shutil.rmtree, place, True); signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    subprocess.run(["cp", "-cR", bundle, place], check=True)
    kept = TREE + "/build/rules.seconds"; os.makedirs(os.path.dirname(kept), exist_ok=True)
    seconds = {l.split()[0]: float(l.split()[1]) for l in open(kept)} if os.path.exists(kept) else {}
    runs = []
    for n, own in enumerate(groups(wanted, seconds, int(os.environ.get("AT_ONCE", "4"))), 1):
        os.makedirs(f"{place}/home{n}"); runs.append((begin(place + "/RuleTests.xctest", [pattern(name, text) for name in own], f"{out}/{n}.log", f"{place}/home{n}"), f"{out}/{n}.log"))
    atexit.register(lambda: [os.killpg(p.pid, signal.SIGKILL) for p, _ in runs if p.poll() is None])
    passed, failed, bad = 0, set(), False
    for p, log in runs:
        code = p.wait(); told, good, wrong, took, left = read(open(log, errors="replace").read())
        for lines in told[:60]: print(*lines, sep="\n")
        if code < 0 or left: print(f"ENDED BEFORE ITS END by signal {-code}, in: {', '.join(left) or 'nothing that had begun'} ({log})")
        passed += good; failed |= wrong; seconds.update(took); bad |= code != 0
    open(kept + ".new", "w").writelines(f"{n} {t}\n" for n, t in sorted(seconds.items())); os.replace(kept + ".new", kept)
    print(f"{passed} passed, {len(failed)} failed; built in {built - began:.0f} s, run in {time.time() - built:.0f} s")
    if not passed + len(failed): print("NO TEST WAS RUN"); bad = True
    return 1 if bad or failed else 0


if __name__ == "__main__":
    sys.exit(main())
