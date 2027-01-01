#!/bin/zsh
# check-search.sh: builds check-search.swift and runs it on the list that list-findables.py reads from the code. Tells what fails, and at the end how many held.
cd ${0:h}/..; out=$(mktemp -d); trap 'rm -r $out' EXIT
zsh tools/session/build.sh $out/check-search tools/check-search.swift -O > $out/log 2>&1 || { cat $out/log; print "BAD  check-search is not built"; exit 1 }
python3 -I tools/list-findables.py > $out/list.json || exit 1
cp PianoTraining/Meaning.{vectors,words} $out/
$out/check-search $out/list.json tools/search-words-*.txt > $out/found; held=$?
grep -E "^BAD|known words" $out/found; print "$(grep -c '^ok' $out/found) held"; exit $held
