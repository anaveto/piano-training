#!/bin/zsh
# Runs the app in the iPad simulator from a fresh install, with tools/fakepiano.swift as the keyboard: the tests run
# at the same time, the longest first, each in a simulator of its own: "Test iPad 1", "Test iPad 2" and on, which all runs on this Mac share,
# as many as the number in ~/Library/Caches/piano-training-tests/size says, read anew before each test;
# or those of SIMS (names with commas between them). Of two runs the one with fewer tests has the next free one, so that a small
# change does not wait for a full set. A simulator starts without the services in quiet-simulator.txt: with them it takes 6 GB of memory in
# place of 2.5 and twice the processor (2026-12-28), and the sound stream of two of them made the Mac's speakers crackle (2026-12-25). The app
# plays nothing in the simulator.
#   test.sh OUTPUT_DIR TEST...     TEST: PageTests: all pages drawn in the app, each group from a fresh install, or one group of them, PageTests.NAME; or a way through the app, by taps: a test of UITests/*.swift
#                                  writes TEST.log, TEST.piano.log and TEST.xcresult there
# CASES=FILE, with lines "PageTests.NAME CASE(_:)": of a group that it names, only these cases run.
# DRAW=NUMBER: other draws than those of 1 (PianoTraining/Chance.swift).
set -u; [[ -z "${DRAW:-}" ]] || export TEST_RUNNER_DRAW=$DRAW
here="${0:A:h}"; out="$1"; mkdir -p "$out"
(( ! ${@[(Ie)PageTests]} )) || set -- "$out" ${(f)"$(grep -ohE "struct [A-Za-z]+Tests\b" "$here"/../PageTests/*.swift | sed "s/struct /PageTests./")"} ${${@:2}:#PageTests}
export DEVELOPER_DIR=/Applications/Xcode-27.2.0.app/Contents/Developer
bundle="$(sed -nE 's/.*PRODUCT_BUNDLE_IDENTIFIER = ([^;]*); INFO.*/\1/p' "$here/../PianoTraining.xcodeproj/project.pbxproj" | head -1)"
"$here/piano.sh" "$out" || exit 1
# One build for each tree, from which its next run goes on: a folder for each run left 1 GB every time (31 December 2026: 17 of them in nine hours).
# Beside another run of the same tree this one builds in a folder of its own, which goes at its end. One that is there from before stays.
build="${here:h}/build/dd-pages" own=; mkdir -p "$build"; zmodload zsh/system; : >> "$build.lock"
if zsystem flock -t 0 -f building "$build.lock" 2>/dev/null; then [[ -e "$out/dd" ]] || ln -sfn "$build" "$out/dd"
elif [[ ! -e "$out/dd" ]]; then own=1; fi
trap '[[ -z "$own" ]] || rm -rf "$out/dd"' EXIT
common=(-project "$here/../PianoTraining.xcodeproj" -derivedDataPath "$out/dd")
[[ -z "${COVERAGE:-}" ]] || common+=(-enableCodeCoverage YES)   # what each test ran in the app, in its TEST.xcresult
# The ways through the app run on the version that goes to the iPad; the drawn pages look into the app, which only the Debug version allows. It is optimised all the same:
# without that six of them wanted up to 25 cores at once, and pages stood still while a case counted its seconds.
all=("${@:2}"); drawn=(${(M)all:#PageTests*}); ways=(${all:#PageTests*})
: > "$out/build.log"
(( ! $#ways )) || xcodebuild $common -scheme PianoTraining -configuration Release -destination "generic/platform=iOS Simulator" build-for-testing >> "$out/build.log" 2>&1 ||
  { grep "error:" "$out/build.log"; exit 1; }
(( ! $#drawn )) || xcodebuild $common -scheme Pages -destination "generic/platform=iOS Simulator" SWIFT_OPTIMIZATION_LEVEL=-O SWIFT_COMPILATION_MODE=singlefile build-for-testing >> "$out/build.log" 2>&1 ||
  { grep "error:" "$out/build.log"; exit 1; }

# The simulator's launchd reads this file when it starts; on iOS 27.2 `simctl boot --disabledJob` does nothing.
quiet() {
  python3 -I - "$1" "$here/quiet-simulator.txt" "$bundle" <<'PY'
import os, plistlib, sqlite3, sys
folder = f"/private/var/tmp/com.apple.CoreSimulator.SimDevice.{sys.argv[1]}"; name = folder + "/disabled.plist"; os.makedirs(folder, mode=0o700, exist_ok=True)
saved = plistlib.load(open(name, "rb")) if os.path.exists(name) else {}; saved |= {line.strip(): True for line in open(sys.argv[2]) if line.startswith("com.")}
plistlib.dump(saved, open(name + ".new", "wb")); os.rename(name + ".new", name)
# The size of the app's window, one for each way the iPad is held, stays through a new installation: after a test in a small window the next one would begin in it.
state = os.path.expanduser(f"~/Library/Developer/CoreSimulator/Devices/{sys.argv[1]}/data/Library/FrontBoard/applicationState.db")
if os.path.exists(state):
    with sqlite3.connect(state, timeout=20) as db:
        db.execute("""DELETE FROM kvs WHERE application_identifier IN (SELECT id FROM application_identifier_tab WHERE application_identifier = ?)
                      AND key IN (SELECT id FROM key_tab WHERE key = 'SBApplicationLastWindowSizePerDisplayOrdinalKey')""", (sys.argv[3],))
PY
}

# Whether the app's last window there was smaller than the screen: as long as the simulator runs, the next one would be so, too.
small() {
  python3 -I - "$1" "$bundle" <<'PY'
import os, plistlib, sqlite3, sys
state = os.path.expanduser(f"~/Library/Developer/CoreSimulator/Devices/{sys.argv[1]}/data/Library/FrontBoard/applicationState.db")
if not os.path.exists(state): sys.exit(1)
kept = sqlite3.connect(f"file:{state}?mode=ro", uri=True, timeout=20).execute("""SELECT value FROM kvs WHERE
  application_identifier IN (SELECT id FROM application_identifier_tab WHERE application_identifier = ?)
  AND key IN (SELECT id FROM key_tab WHERE key = 'SBApplicationLastWindowSizePerDisplayOrdinalKey')""", (sys.argv[2],)).fetchall()
windows = [window for (value,) in kept for window in plistlib.loads(value).values()]
sys.exit(not any(window["size"][side] < window["referenceBounds"][side] for window in windows for side in ("Width", "Height")))
PY
}

# Puts a file into Files, "On My iPad", under the name that is given: the test iPads are shared, and other files stand there.
in_files() {
  for group in "$HOME/Library/Developer/CoreSimulator/Devices/$sim/data/Containers/Shared/AppGroup/"*; do
    [[ "$(/usr/libexec/PlistBuddy -c "Print MCMMetadataIdentifier" "$group/.com.apple.mobile_container_manager.metadata.plist" 2>/dev/null)" == group.com.apple.FileProvider.LocalStorage ]] && mkdir -p "$group/File Provider Storage" && cp "$1" "$group/File Provider Storage/${2:-${1:t}}"
  done
}
run() {
  local test="$1" starts= sim fifo="$out/$1.fifo" own="UITests/UITests/$1"; local -a version=(-scheme PianoTraining -configuration Release)
  [[ "$test" != PageTests* ]] || { version=(-scheme Pages); own="${test/.//}"; }
  local -a cases=(${(f)"$(awk -v t="$test" '$1 == t {print $2}' "${CASES:-/dev/null}")"}) only=(-only-testing:"$own")
  (( ! $#cases )) || only=("${(@)cases/#/-only-testing:$own/}")
  sim="$(xcrun simctl list devices available | grep -F "    $2 (" | sed -nE '1s/.*\(([0-9A-F-]{36})\).*/\1/p')"
  rm -rf "$out/$test.xcresult" "$fifo" "$out/$test.log" "$out/$test.steps"; mkfifo "$fifo"
  # With KEEP set the simulator of the run before goes on: a start costs the Mac more than the test.
  if [[ -z "${KEEP:-}" ]] || ! xcrun simctl list devices | grep -F "$sim" | grep -F Booted > /dev/null || small "$sim"; then
    xcrun simctl shutdown "$sim" 2>/dev/null   # a run that was broken off leaves its keyboard there
    quiet "$sim"
    # One after the other: a start is the heaviest part.
    : >> "$shared/start"; zsystem flock -f starts "$shared/start"
    for try in 1 2 3; do
      xcrun simctl boot "$sim" && break
      xcrun simctl list devices | grep -F "$sim" | grep -F Booted > /dev/null && break; sleep 10   # a loaded Mac refuses it at times
    done
  fi
  # Behind the user's programs, which have 0, and before the compilers, which have 10 and more: what a simulator starts takes this over from its first process.
  renice 8 -p $(pgrep -f "launchd_sim .*/$sim/") > /dev/null
  xcrun simctl bootstatus "$sim" >/dev/null
  [[ -z "${starts:-}" ]] || { zsystem flock -u $starts; starts=; }
  xcrun simctl ui "$sim" appearance dark   # as the user's iPad; the app stays light
  xcrun simctl uninstall "$sim" "$bundle"
  xcrun simctl spawn "$sim" defaults delete "$bundle" 2>/dev/null   # what a test set up from outside stays there
  # "command": what a function of the shell starts (xcrun in ~/.zshenv) does not get the signal that ends it.
  # Written to after its end the pipe of the test piano would end this shell, too, and the app went on for 8 minutes with nobody reading (2026-12-31).
  trap '' PIPE
  command xcrun simctl spawn "$sim" "$out/fakepiano" < "$fifo" > "$out/$test.piano.log" 2>&1 &
  local piano=$!
  exec 3> "$fifo"
  command xcrun simctl spawn "$sim" log stream --level debug --style compact --predicate 'subsystem == "PianoTraining"' >&3 2>/dev/null &
  local stream=$!
  # Into a file: of a pipe that is full for a moment xcodebuild leaves pieces out, and with them steps of the test piano (2026-12-31: 27 holes in 95,736 lines, and 46 in 14,036 with a smaller pipe).
  : > "$out/$test.told"
  TEST_RUNNER_STEPS="$out/$test.steps" command xcodebuild $common $version -collect-test-diagnostics never -destination "platform=iOS Simulator,id=$sim" $only \
    -resultBundlePath "$out/$test.xcresult" test-without-building > "$out/$test.told" 2>&1 &
  local build=$! told line= part= over=
  exec {told}< "$out/$test.told"
  while true; do
    # The end of the file is the end of the run only when xcodebuild has gone and nothing came after that.
    IFS= read -r -u $told line || { part+="$line"; [[ -z "$over" ]] || break; kill -0 $build 2>/dev/null || over=1; zselect -t 5; continue; }
    line="$part$line"; part=
    print -r -- "$line" >> "$out/$test.log"
    # Without the test piano each case would wait for a keyboard to its end.
    kill -0 $piano 2>/dev/null || {
      print -r -- "error: the test piano has ended, and the run with it: $(tail -2 "$out/$test.piano.log" | head -1)" >> "$out/$test.log"
      kill $build; command xcrun simctl terminate "$sim" "$bundle" 2>/dev/null; break
    }
    case "$line" in
      "STEP add A"*) print "add Piano-A 7001" >&3;;
      "STEP add B"*) print "add Piano-B 7002" >&3;;
      "STEP add S"*) print "add SMK25Mini 7003" >&3;;
      "STEP remove S"*) print "remove SMK25Mini" >&3;;
      "STEP add C"*) print "add SINCO-SMK25Mini 7004" >&3;;
      "STEP remove C"*) print "remove SINCO-SMK25Mini" >&3;;
      "STEP stands"*) print "stands" >&3;;
      "STEP goes"*) print "goes" >&3;;
      "STEP remove A"*) print "remove Piano-A" >&3;;
      "STEP remove B"*) print "remove Piano-B" >&3;;
      "STEP perfect"*) print "perfect" >&3;;
      "STEP eager"*) print "eager" >&3;;
      "STEP leave"*) print "leave" >&3;;
      "STEP again"*) print "again" >&3;;
      "STEP pedal left"*) print "pedal 67" >&3;;
      "STEP pedal right"*) print "pedal 64" >&3;;
      "STEP pedal"*) print "pedal" >&3;;
      "STEP upper"*) print "upper" >&3;;
      "STEP exact"*) print "exact" >&3;;
      "STEP stops"*) print "stops" >&3;;
      "STEP sings"*) print "sings" >&3;;
      "STEP uneven"*) print "uneven" >&3;;
      "STEP even"*) print "even" >&3;;
      "STEP bass"*) print "bass" >&3;;
      "STEP flat"*) print "flat" >&3;;
      "STEP shaded"*) print "shaded" >&3;;
      "STEP keys"*) print -r -- "${line#STEP }" >&3;;
      # A picture for the photo library: that of the test in the file $PICTURES (lines "TEST PATH"; of several the one numbered $TURN), else $PICTURE, or what is on the screen now.
      "STEP picture"*) rm -f "$out/$test.photo.png"  # A file written over keeps the date of its first making, and the library sorts by it.
                       own="$(awk -v t="$test" -v n="${TURN:-1}" '$1 == t && ++k == n {sub(/^[^ ]+ /, ""); print}' "${PICTURES:-/dev/null}")"; own="${own:-${PICTURE:-}}"
                       [[ -n "$own" ]] && cp "$own" "$out/$test.photo.png" || xcrun simctl io "$sim" screenshot "$out/$test.photo.png" 2>/dev/null
                       xcrun simctl addmedia "$sim" "$out/$test.photo.png";;
      # The PDF of the test in the file $PICTURES.
      "STEP own PDF"*) in_files "$(awk -v t="$test" '$1 == t {sub(/^[^ ]+ /, ""); print; exit}' "${PICTURES:-/dev/null}")" "Own PDF.pdf";;
      # What iPadOS made of a print, saved from its dialogue in Files: the newest PDF there, as TEST.NAME.pdf.
      "STEP printed"*) made="$(ls -t "$HOME/Library/Developer/CoreSimulator/Devices/$sim/data/Containers/Shared/AppGroup/"*"/File Provider Storage/"*.pdf 2>/dev/null | head -1)"
                       print "PRINTED ${line#STEP printed }: ${made:t}, $(stat -f %z "$made" 2>/dev/null) bytes" >> "$out/$test.log"; [[ -n "$made" ]] && mv "$made" "$out/$test.${line#STEP printed }.pdf";;
      "STEP silent"*) print "silent" >&3;;
      "STEP loud"*) print "loud" >&3;;
      "STEP turned"*) print "turned" >&3;;
      # Practice in nearly every training on the days before, as automatic practice leads through them.
      "STEP all history"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" <<'PY' >> "$out/$test.log" 2>&1
import datetime, json, os, sys
name = sys.argv[1] + "/Library/Application Support/times.json"; os.makedirs(os.path.dirname(name), exist_ok=True); saved = json.load(open(name)) if os.path.exists(name) else {}; today = (datetime.datetime.now() - datetime.timedelta(hours=4)).date()
for back in range(7):
    day = saved.setdefault(str(today - datetime.timedelta(back)), {})
    for place, subject in enumerate(["byEar", "harmony", "leads", "transposing", "theory", "rhythm", "technique", "passages", "solo", "spare"]):
        if (back + place) % 4: day[subject] = day.get(subject, 0) + 60 * (4 + (3 * back + 5 * place) % 9)
json.dump(saved, open(name, "w"))
PY
      ;;
    esac
    # A test that waits for a step reads here that it is done.
    [[ "$line" == "STEP "* ]] && print -r -- "$line" >> "$out/$test.steps"
  done
  [[ -z "$part" ]] || print -r -- "$part" >> "$out/$test.log"
  exec {told}<&-; rm -f "$out/$test.told"
  print quit >&3 2>/dev/null; exec 3>&-; kill $stream 2>/dev/null
  # Drawn pages are told in other words: all of them as one test. One that ended the app is left out when the others begin again, and the last line then says "passed".
  local ended=; ! grep -q "^Restarting after unexpected exit" "$out/$test.log" || ended="s/ passed / failed /"
  [[ "$test" != PageTests* ]] || print -r -- "$(sed -nE "s/^.*Test run with [1-9][0-9]* tests?.* (passed|failed) after ([0-9.]+) seconds.*/Test Case '-[$test $test]' \1 (\2 seconds)./p" "$out/$test.log" | sed "$ended")" >> "$out/$test.log"
  grep -E "error:|✘|Test Case.*(passed|failed)" "$out/$test.log"
  local took="$(sed -nE "s/^Test Case.* $test\]' passed \(([0-9]+).*/\1/p" "$out/$test.log")"
  [[ -z "$took" ]] || (( $#cases )) || print "$took" > "$shared/$test.seconds"
  [[ -n "${KEEP:-}" ]] || xcrun simctl shutdown "$sim"
}
zmodload zsh/system zsh/zselect
shared="$HOME/Library/Caches/piano-training-tests"; mkdir -p "$shared"   # the locks of the simulators, who waits, how long each test took
tests=(${(f)"$(for test in ${@:2}; do print "$(cat "$shared/$test.seconds" 2>/dev/null || print 9999) $test"; done | sort -rn | sed 's/.* //')"})
taken="$(mktemp -d)"
size() { cat "$shared/size" 2>/dev/null || print 6 }
# The exit code of the whole: whether every test passed.
passed() { local test; for test in $tests; do grep -q "^Test Case.* $test\]' passed" "$out/$test.log" || return 1; done }
# Whether a process of a mark "NAME.PID" is still there.
lives() { kill -0 "${1##*.}" 2>/dev/null }

# Waits for a simulator of the pool and holds it: its number in $held, the lock in $lock.
hold() {
  local mark="$shared/wait.$#tests.$sysparams[pid]" other smaller n
  : > "$mark"
  while true; do
    smaller=
    for other in "$shared"/wait.*(N); do
      lives "$other" || { rm -f "$other"; continue; }
      (( ${${other#*/wait.}%.*} < $#tests )) && smaller=1
    done
    [[ -n "$smaller" ]] || for (( n = 1; n <= $(size); n++ )); do
      : >> "$shared/$n.lock"
      zsystem flock -t 0 -f lock "$shared/$n.lock" 2>/dev/null && { held=$n; rm -f "$mark"; return; }
    done
    sleep 1
  done
}

if [[ -n "${SIMS:-}" ]]; then
  for sim in "${(@s:,:)SIMS}"; do
    { for test in $tests; do mkdir "$taken/$test" 2>/dev/null && run "$test" "$sim"; done } &
  done
  wait
else
  KEEP=1
  : > "$shared/run.$$"
  for (( worker = 1; worker <= 14 && worker <= $#tests; worker++ )); do
    { for test in $tests; do
        mkdir "$taken/$test" 2>/dev/null || continue
        hold; sim="Test iPad $held"
        xcrun simctl list devices available | grep -F "    $sim (" > /dev/null || xcrun simctl create "$sim" "iPad (10th generation)" > /dev/null
        # A run that was broken off leaves its keyboard there.
        [[ -e "$shared/$held.busy" ]] && xcrun simctl shutdown "$sim" 2>/dev/null
        : > "$shared/$held.busy"
        run "$test" "$sim"
        rm -f "$shared/$held.busy"
        (( held <= $(size) )) || xcrun simctl shutdown "$sim"   # the number was made smaller meanwhile
        zsystem flock -u $lock
      done } &
  done
  wait
  rm -f "$shared/run.$$"
  # The last run ends the simulators, but none that a run which begins meanwhile holds.
  for other in "$shared"/run.*(N); do lives "$other" && { passed; exit }; rm -f "$other"; done
  for number in "$shared"/*.lock(N); do
    zsystem flock -t 0 -f lock "$number" 2>/dev/null || continue
    xcrun simctl shutdown "Test iPad ${number:t:r}" 2>/dev/null
    zsystem flock -u $lock
  done
fi
passed
