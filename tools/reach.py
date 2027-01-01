#!/usr/bin/python3 -I
"""reach.py OUT: which conditions of 28 files of the app no whole run (RuleTests/*RunTests.swift, WholeRun.swift) comes by. All are planted, asleep, and each suite runs once, no fault is tried. OUT/not-reached.tsv, OUT/reached.tsv: number, file, line, kind, code, suites. Goes through the queue: one-job. Not run yet (1 January 2027)."""
# Planted.swift notes the test at every place, which takes many minutes with all places planted. For REACH_ONLY it needs these lines first (types checked, not run):
#   private static let only = ProcessInfo.processInfo.environment["REACH_ONLY"] != nil
#   nonisolated(unsafe) private static let flags: UnsafeMutablePointer<Bool> = { let own = UnsafeMutablePointer<Bool>.allocate(capacity: 1 << 16); own.initialize(repeating: false, count: 1 << 16); return own }()
#   in isAwake, first:            if only { flags[number] = true; return false }
#   in keep, after the guard:     if only { try? (0..<(1 << 16)).filter { flags[$0] }.map(String.init).joined(separator: "\\n").write(toFile: file, atomically: true, encoding: .utf8); return }
import os, sys, time, tempfile, collections, concurrent.futures
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import unit, faults
out = os.path.abspath(sys.argv[1]); os.makedirs(out, exist_ok=True); start = time.time()
FILES = "EngravedPage ScanSigns SheetNotation Print Engraver KnownPiece Sheet ScanRepair SheetSigns ScanInk Expression EngravedInk SheetRepair SheetEdit SheetPlayed Notation Plate SheetStanding PagesOnPaper TechniqueNotation MusicRows ReasonSigns SheetTold Accompaniment Meaning ScanFixes Swing Bank".split()
rules = set(faults.ruled()); own = [f + ".swift" for f in FILES if f + ".swift" in rules]; print("not in the unit tests:", [f for f in FILES if f + ".swift" not in rules])
build = faults.TREE + "/build/faults"; planted = tempfile.mkdtemp(prefix="planted-", dir=build)
r = faults.sh(faults.planter(build), planted, out + "/list.tsv", *[f"{faults.TREE}/PianoTraining/{f}" for f in sorted(own)])
if r.returncode: sys.exit("not planted:\n" + r.stdout + r.stderr)
places = [l.split("\t") for l in open(out + "/list.tsv").read().splitlines() if l]
faults.copy(build + "/app", planted); bundle = unit.build(build + "/unit", out + "/build.log", build + "/app")
if not bundle: print(*unit.errors(out + "/build.log"), "NOT BUILT", sep="\n"); sys.exit(2)
built = time.time(); run = faults.Runner(bundle, out); met = collections.defaultdict(set)
def one(suite):
    done, code = run.run("first-" + suite, [f".{suite}/"], REACHED=f"{out}/{suite}.reached", REACH_ONLY="1")
    return suite, [t for t, (ok, _) in done.items() if not ok], len(done), code
with concurrent.futures.ThreadPoolExecutor(3) as pool:
    for suite, bad, count, code in pool.map(one, ["SheetRunTests", "PrintRunTests", "PageRunTests", "ScanRunTests", "PdfRunTests"]):
        print(suite, count, "tests, code", code, "failed:", bad[:10])
        if os.path.exists(f"{out}/{suite}.reached"):
            for n in open(f"{out}/{suite}.reached").read().split(): met[n].add(suite)
for name, some in (("reached", [p for p in places if p[0] in met]), ("not-reached", [p for p in places if p[0] not in met])):
    with open(f"{out}/{name}.tsv", "w") as f: f.writelines("\t".join([*p, " ".join(sorted(met[p[0]]))]) + "\n" for p in some)
all_, none = collections.Counter(p[1] for p in places), collections.Counter(p[1] for p in places if p[0] not in met)
for f, n in all_.most_common(): print(f"{f}: {n - none[f]} of {n} places reached")
print(f"{len(places)} places; built in {built - start:.0f} s, run in {time.time() - built:.0f} s")
