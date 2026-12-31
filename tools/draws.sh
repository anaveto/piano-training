#!/bin/zsh
# draws.sh OUT FROM TO [SUITE[/TEST]...]: the search over many draws, apart from the tests that run before an install (docs/tests.md): the rule tests with each number from FROM to TO in place of 1.
# It names each test that failed and the numbers at which it did; DRAW=NUMBER tools/rules.sh OUT SUITE/TEST shows that failure again. With MINUTES it ends after so many.
# What it finds is mended in the app or in the test, and the draw becomes a case of its own.
set -u; here="${0:A:h}"; mkdir -p "$1"; out="${1:A}"; from=$2 to=$3; shift 3; end=$(( $(date +%s) + 60 * ${MINUTES:-100000} )); export BUILT=
for (( n = from; n <= to; n++ )); do
  (( $(date +%s) < end )) || { print "ended before $n: the time is over"; break }
  DRAW=$n "$here/rules.sh" "$out/$n" "$@" > "$out/$n.txt" 2>&1; BUILT=1
  grep -q "NOT BUILT\|NO SUCH TEST\|NO TEST WAS RUN" "$out/$n.txt" && { tail -3 "$out/$n.txt"; exit 1 }
  print "$n: $(tail -1 "$out/$n.txt")"
done
print "failed at:"; for f in "$out"/<->.txt; do sed -nE "s/^✘ Test ([^ ]+) .*/\1 ${f:t:r}/p" "$f" | sort -u; done | awk '{of[$1] = of[$1] " " $2} END {for (n in of) print n ":" of[n]}' | sort
! grep -q "^✘" "$out"/<->.txt
