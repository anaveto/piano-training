#!/bin/zsh
# rules.sh OUT [SUITE[/TEST]...]: builds the rule tests (RuleTests/, docs/tests.md) and runs them on the Mac, all of them without names. The suites run in AT_ONCE (4) groups
# beside each other, each with kept settings of its own. OUT/GROUP.log; it ends with each failure once, the tests that ended the program, and how many passed.
# DRAW=NUMBER: other draws than those of 1 (PianoTraining/Chance.swift); tools/draws.sh goes through many. BUILT=1: nothing is built.
# HANG=SECONDS (300): what a test may compute between two lines of its log, or stand without computing, before it is ended and named.
set -u; unsetopt bgnice
here="${0:A:h}"; mkdir -p "$1"; out="${1:A}"; shift; began=$(date +%s)
export DEVELOPER_DIR=/Applications/Xcode-27.2.0.app/Contents/Developer
common=(-project "$here/../PianoTraining.xcodeproj" -scheme Rules -destination platform=macOS -derivedDataPath "${DD:-$here/../build/dd-rules}")
[[ -z "${DRAW:-}" ]] || export TEST_RUNNER_DRAW=$DRAW
# A suite without it goes on with the draws and the clock that the one before left, and which one that was differs from run to run.
free=($(grep -LE "\bbegin\(\)" "$here"/../RuleTests/*Tests.swift)); (( ! $#free )) || { print "WITHOUT begin() IN init(): ${free:t}"; exit 1 }
# Optimised, as the app on the iPad is, file by file: without it tests that count or draw much ran for minutes, and out of their time beside the page tests.
[[ -n "${BUILT:-}" ]] || xcodebuild build-for-testing $common SWIFT_OPTIMIZATION_LEVEL=-O SWIFT_COMPILATION_MODE=singlefile ENABLE_TESTABILITY=YES > "$out/build.log" 2>&1 || { grep -E "error:" "$out/build.log" | sort -u; print "NOT BUILT"; exit 1; }
built=$(date +%s); wanted=("$@"); typeset -A of
# A case is named with its brackets, or nothing would run: SeekTests/theOwnVerdict stands for SeekTests/theOwnVerdict(_:).
for (( n = 1; n <= $#wanted; n++ )); do
  [[ $wanted[n] == */* && $wanted[n] != *\(* ]] || continue
  own=$(python3 -I - "${wanted[n]#*/}" "$here"/../RuleTests/*.swift <<'END'
import re, sys
for name in sys.argv[2:]:
    text = open(name).read(); found = re.search(r"func " + re.escape(sys.argv[1]) + r"\(", text)
    if not found: continue
    # An argument may be a pair with names of its own: those are not asked for.
    depth, own = 0, ""
    for sign in text[found.end():]:
        if sign == ")" and depth == 0: break
        depth += (sign in "([") - (sign in ")]")
        if depth == 0: own += sign
    print("(" + "".join((part.split(":")[0].split() + ["_"])[0] + ":" for part in own.split(",") if ":" in part) + ")"); break
END
)
  [[ -n $own ]] || { print "NO SUCH TEST: $wanted[n]"; exit 1 }
  wanted[n]+=$own
done
(( $#wanted )) || wanted=($(grep -ohE "struct [A-Za-z]+Tests\b" "$here"/../RuleTests/*.swift | awk '{print $2}'))
# The longest ones, as the last run measured them, begin first, each in the group that has the least until then.
times="$here/../build/rules.seconds"; mkdir -p "$times:h"; touch "$times"; typeset -a load; groups=${AT_ONCE:-4}; (( groups <= $#wanted )) || groups=$#wanted
for (( g = 1; g <= groups; g++ )); do load[g]=0; done
for line in "${(@f)$(for one in $wanted; do print "$(awk -v n="${one%%/*}" '$1 == n { t = $2 } END { print t + 0.1 }' "$times") $one"; done | sort -rn)}"; do
  least=1; for (( g = 2; g <= groups; g++ )); do (( load[g] < load[least] )) && least=$g; done
  (( load[least] += ${line%% *} )); of[$least]+=" -only-testing:RuleTests/${line#* }"
done
# By the clock alone (the limit of Xcode's test plan) a Mac with much else to do ended a test that only waited for a core: 15 s of computing took it over 300 s.
watch() { # PID OF XCODEBUILD, GROUP
  local own size old=-1 tests=() from=0 last=0 stood=$SECONDS
  while sleep 2; kill -0 $1 2>/dev/null; do
    tests=($(pgrep -P $1 -f xctest)); (( $#tests )) || { from=0 last=0 stood=$SECONDS; continue }
    own=$(ps -o time= -p ${(j:,:)tests} | awk -F: '{ t = 0; for (i = 1; i <= NF; i++) t = 60 * t + $i; all += t } END { print all + 0 }'); size=$(stat -f %z "$out/$2.log")
    (( size == old && own >= from )) || { old=$size from=$own }
    (( own - last < 0.01 && own >= last )) || { last=$own stood=$SECONDS }
    (( own - from > hang || SECONDS - stood > hang )) || continue
    print "✘ Test $(sed -nE 's/.*◇ Test (case passing .* to )?([^ ]+\(.*\)) started\.$/\2 \1/p' "$out/$2.log" | tail -1 | sed -E 's/ case (passing .*) to $/ \1/; s/ +$//') hangs: it computed $(( int(own - from) )) s and stood $(( SECONDS - stood )) s" >> "$out/$2.hangs"
    kill $tests; old=-1 last=0 stood=$SECONDS
  done
}
zmodload zsh/mathfunc; hang=${HANG:-300}; rm -f "$out"/<->.hangs(N)
for g in ${(k)of}; do
  xcodebuild test-without-building -collect-test-diagnostics never $common ${=of[$g]} > "$out/$g.log" 2>&1 &
  watch $! $g &
done; wait
logs=(); for g in ${(k)of}; do logs+=("$out/$g.log"); done; hangs=("$out"/<->.hangs(N))
cat $logs | sed -nE 's/.*[✔✘] Suite ([A-Za-z]+) .*after ([0-9.]+) seconds.*/\1 \2/p' > "$times.new"
{ grep -vwFf <(awk '{print $1}' "$times.new") "$times"; cat "$times.new"; } > "$times.all"; mv "$times.all" "$times"
cat /dev/null $hangs; grep -hE "✘ Test .*recorded an issue|Fatal error|error:" $logs | sed -E 's/^[^✘]*✘/✘/' | cut -c1-300 | awk '!was[$0]++' | head -60
bad=0; for l in $logs; do grep -q "TEST EXECUTE SUCCEEDED" "$l" || bad=1; done; (( ! $#hangs )) || bad=1
# A test that ends the program has no line of its own: xcodebuild names it at the end only, and goes on without it.
ended=(${(f)"$(for l in $logs; do awk '/^Failing tests:/ { on = 1; next } !NF { on = 0 } on' "$l"; done | sed -E 's/^[[:space:]]*//; s/^-\[//; s/\]$//; s/^([A-Za-z]+)[ .]/\1\//' | sort -u | while read -r one; do cat $logs $hangs | grep -qF "✘ Test ${one#*/}" || print -r -- "$one"; done)"})
(( ! $#ended )) || { print "ENDED THE PROGRAM: $ended"; bad=1 }
print "$(cat $logs | grep '✔ Test ' | grep -vc '✔ Test run with') passed, $(( $#ended + $(cat $logs $hangs | sed -nE 's/.*✘ Test ([^ (]+\([^)]*\)).*/\1/p' | sort -u | wc -l | tr -d ' ') )) failed; built in $(( built - began )) s, run in $(( $(date +%s) - built )) s"
grep -q '✔ Test \|✘ Test ' $logs || { print "NO TEST WAS RUN"; bad=1 }
# Beside others that ran, one whose name xcodebuild does not know would be missed by nobody.
for one in ${(M)wanted:#*/*\(*}; do cat $logs | grep -qF "Test ${one#*/}" || { print "NOT RUN: $one"; bad=1 }; done
exit $bad
