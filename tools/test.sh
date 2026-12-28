#!/bin/zsh
# Runs the app in the iPad simulator from a fresh install, with tools/fakepiano.swift as the keyboard: the tests run
# at the same time, two at most, each in its own simulator. The simulator starts without its call and system sound
# services: their sound stream made the Mac's speakers crackle (2026-12-25; none in the runs since). The app plays
# nothing in the simulator.
#   test.sh OUTPUT_DIR TEST...     TEST: testDefaults, testSettings, testChords, testChordAnswers, testSound, testEager,
#                                        testReading, testReadingKeys, testStrictness,
#                                        testFrequency, testStatistics,
#                                        testAutomaticEar, testAutomaticChords, testAutomaticReading, testOptions, testColor,
#                                        testOrder, testPage, testPractice, testChordSymbols, testAutomaticPractice,
#                                        testExtracts, testAutomaticExtracts, testTechnique, testAutomaticTechnique, testPracticeRound, testPieces,
#                                        testMyScores, testPicture, testShare, testRhythm, testRhythmPieces, testSkills, testHarmony, testLeads, testLeadsYours,
#                                        testReadingOptions, testTechniqueForms, testPlayingByEar, testAutomaticPlayingByEar, testTransposingByEar,
#                                        testTheory, testTheoryPassages, testTheoryNewChord, testAutomaticTheory, testFourParts, testByHeart, testImprovisation, testImitation, testImprovisationSongs, testAutomaticImprovisation, testEvenness, testShading,
#                                        testTurns, testEarTogether, testSmallerPart, testFreeReading, testMakeExercise, testTriads, testLeaps, testWall, testEndsAsked, testEndsPlayed, testFirstSteps, testCountOffSign, testPianoSounds, testDontKnowQuestions, testDontKnowReading, testDontKnowHarmony, testHarmonyMinor, testLeavingOut, testStaves, testDontKnow, testOwnChords, testStudies, testEmptyChoice, testBarsGone, testSigns, testEveryBlock
#                                        testVerdictSettings, testVerdictMusic, testVerdictAnswers, testVerdictPages, testMessages, testPopUp, testMessageBetweenAreas, testKeysAsPedals, testKeysLearnt, testFindingMistakes, testWithOthers
#                                  writes TEST.log, TEST.piano.log and TEST.xcresult there
set -u
here="${0:A:h}"; out="$1"; mkdir -p "$out"
export DEVELOPER_DIR=/Applications/Xcode-27.2.0.app/Contents/Developer
bundle="$(sed -nE 's/.*PRODUCT_BUNDLE_IDENTIFIER = ([^;]*); INFO.*/\1/p' "$here/../PianoTraining.xcodeproj/project.pbxproj")"
cp "$here/fakepiano.swift" "$out/main.swift"
{ print 'import Foundation'; sed -n '/^enum Subject/,/^}/p' "$here/../PianoTraining/Statistics.swift"; } > "$out/subject.swift"
xcrun -sdk iphonesimulator swiftc -target arm64-apple-ios18.0-simulator -I "$here/../Verovio/include" -L "$here/../Verovio/iphonesimulator" \
  -o "$out/fakepiano" "$out/main.swift" "$out/subject.swift" "$here/no-passages.swift" "$here/no-tunes.swift" "$here/../PianoTraining/"{Music,Scale,Swing,Evenness,Push,Kept,Day,Shade,Expression,Bank,ChordTypes,ChordOrder,Technique,Leaps,TechniqueForms,Rhythm,Harmony,OwnChords,Accompaniment,Voicing,Quiz,Finding,Theory,TheoryOrder,KeyOrder,Harmonising,Solo,SoloSong,Ideas,SameTune,Song,Lead,SongOrder,Sheet,Engraver,Sparing,Others}.swift \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$here/fakepiano.plist" || exit 1
common=(-project "$here/../PianoTraining.xcodeproj" -scheme PianoTraining -derivedDataPath "$out/dd")
xcodebuild $common -destination "generic/platform=iOS Simulator" build-for-testing > "$out/build.log" 2>&1 ||
  { grep "error:" "$out/build.log"; exit 1; }

run() {
  local test="$1" sim film fifo="$out/$1.fifo"
  sim="$(xcrun simctl list devices available | grep -F "    $2 (" | sed -nE '1s/.*\(([0-9A-F-]{36})\).*/\1/p')"
  rm -rf "$out/$test.xcresult" "$fifo" "$out/$test.log" "$out/$test.steps"; mkfifo "$fifo"
  # With KEEP set the simulator of the run before goes on: a start costs the Mac more than the test.
  if [[ -z "${KEEP:-}" ]] || ! xcrun simctl list devices | grep -F "$sim" | grep -F Booted > /dev/null; then
    xcrun simctl shutdown "$sim" 2>/dev/null   # a run that was broken off leaves its keyboard there
    for try in 1 2 3; do
      xcrun simctl boot "$sim" --disabledJob=com.apple.telephonyutilities.callservicesd \
        --disabledJob=com.apple.audio.systemsoundserver-simd && break
      xcrun simctl list devices | grep -F "$sim" | grep -F Booted > /dev/null && break; sleep 10   # a loaded Mac refuses it at times
    done
  fi
  xcrun simctl bootstatus "$sim" >/dev/null
  xcrun simctl ui "$sim" appearance dark   # as the user's iPad; the app stays light
  xcrun simctl uninstall "$sim" "$bundle"
  xcrun simctl spawn "$sim" defaults delete "$bundle" 2>/dev/null   # what a test set up from outside stays there
  xcrun simctl spawn "$sim" "$out/fakepiano" < "$fifo" > "$out/$test.piano.log" 2>&1 &
  exec 3> "$fifo"
  xcrun simctl spawn "$sim" log stream --level debug --style compact --predicate 'subsystem == "PianoTraining"' >&3 2>/dev/null &
  local stream=$!
  TEST_RUNNER_STEPS="$out/$test.steps" xcodebuild $common -destination "platform=iOS Simulator,id=$sim" -only-testing:"UITests/UITests/$test" \
    -resultBundlePath "$out/$test.xcresult" test-without-building 2>&1 | while IFS= read -r line; do
    print -r -- "$line" >> "$out/$test.log"
    case "$line" in
      "STEP add A"*) print "add Piano-A 7001" >&3;;
      "STEP add B"*) print "add Piano-B 7002" >&3;;
      "STEP remove A"*) print "remove Piano-A" >&3;;
      "STEP remove B"*) print "remove Piano-B" >&3;;
      "STEP perfect"*) print "perfect" >&3;;
      "STEP eager"*) print "eager" >&3;;
      "STEP leave"*) print "leave" >&3;;
      "STEP pedal left"*) print "pedal 67" >&3;;
      "STEP pedal right"*) print "pedal 64" >&3;;
      "STEP pedal"*) print "pedal" >&3;;
      "STEP upper"*) print "upper" >&3;;
      "STEP exact"*) print "exact" >&3;;
      "STEP sings"*) print "sings" >&3;;
      "STEP uneven"*) print "uneven" >&3;;
      "STEP even"*) print "even" >&3;;
      "STEP bass"*) print "bass" >&3;;
      "STEP flat"*) print "flat" >&3;;
      "STEP shaded"*) print "shaded" >&3;;
      "STEP keys"*) print -r -- "${line#STEP }" >&3;;
      # A picture for the photo library: $PICTURE, or what is on the screen now.
      "STEP picture"*) [[ -n "${PICTURE:-}" ]] && cp "$PICTURE" "$out/$test.photo.png" || xcrun simctl io "$sim" screenshot "$out/$test.photo.png" 2>/dev/null
                       xcrun simctl addmedia "$sim" "$out/$test.photo.png";;
      # The progress of one training, by its name inside the app.
      "STEP forget "*) rm -f "$(xcrun simctl get_app_container "$sim" "$bundle" data)/Library/Application Support/course/${line#STEP forget }.json";;
      "STEP silent"*) print "silent" >&3;;
      "STEP film"*) xcrun simctl io "$sim" recordVideo --codec h264 --force "$out/$test.mp4" >/dev/null 2>&1 & film=$!;;
      "STEP cut"*) kill -INT "${film:-0}" 2>/dev/null; wait "${film:-0}" 2>/dev/null;;
      "STEP loud"*) print "loud" >&3;;
      "STEP turned"*) print "turned" >&3;;
      # All of Ear is known but this item.
      "STEP ear "*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" "${line#STEP ear }" <<'PY' >> "$out/$test.log" 2>&1
import datetime, json, os, sys
folder = sys.argv[1] + "/Library/Application Support/course"; os.makedirs(folder, exist_ok=True); today = ((datetime.datetime.now() - datetime.timedelta(hours=4)).date() - datetime.date(2026, 1, 1)).days
items = [str(note) for note in range(48, 84)] + [f"x{count}" for count in range(2, 9)] + [f"p:{kind}:{count}" for kind in ("third", "octave", "sixth", "mixed") for count in (2, 3, 4)] + [f"m:{kind}:{count}" for kind in ("pair", "chord") for count in (3, 4, 6)]
items += [f"b:{kind}:{count}" for kind in (12, 13, 22, 23, 33) for count in (1, 2, 3)] + [f"r:{count}" for count in (1, 2, 4)]
known = {item: {"stage": "known", "steps": 7, "due": today + 5, "gap": 8, "shown": True} for item in items if item != sys.argv[2].strip()}
json.dump({"version": 3, "items": known, "asked": 4000, "times": [], "seen": [], "isPlaced": True, "ladder": 3}, open(folder + "/notes.json", "w")); print("all known but", sys.argv[2])
PY
      ;;
      # Practice on days before, two years back at most, and 6 minutes more today.
      "STEP history"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" <<'PY' >> "$out/$test.log" 2>&1
import datetime, json, sys
name = sys.argv[1] + "/Library/Application Support/times.json"; saved = json.load(open(name)); today = (datetime.datetime.now() - datetime.timedelta(hours=4)).date()
print("times before:", saved)
for back, notes, chords, keys in [(0, 400, 370, 0), (1, 620, 0, 900), (2, 130, 420, 2400), (4, 700, 310, 0), (5, 20, 0, 1500), (9, 600, 600, 600), (20, 1200, 0, 300), (75, 900, 900, 5400), (200, 0, 600, 0)]:
    day = saved.setdefault(str(today - datetime.timedelta(back)), {})
    for subject, seconds in [("notes", notes), ("chords", chords), ("keys", keys)]: day[subject] = day.get(subject, 0) + seconds
json.dump(saved, open(name, "w"))
PY
      ;;
      # Practice in nearly every training on the days before, as automatic practice leads through them.
      "STEP all history"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" <<'PY' >> "$out/$test.log" 2>&1
import datetime, json, os, sys
name = sys.argv[1] + "/Library/Application Support/times.json"; os.makedirs(os.path.dirname(name), exist_ok=True); saved = json.load(open(name)) if os.path.exists(name) else {}; today = (datetime.datetime.now() - datetime.timedelta(hours=4)).date()
for back in range(7):
    day = saved.setdefault(str(today - datetime.timedelta(back)), {})
    for place, subject in enumerate(["byEar", "harmony", "leads", "theory", "rhythm", "technique", "passages", "solo", "spare"]):
        if (back + place) % 4: day[subject] = day.get(subject, 0) + 60 * (4 + (3 * back + 5 * place) % 9)
json.dump(saved, open(name, "w"))
PY
      ;;
      # Two weeks of sight reading and of intervals, weak below the left staff and at tritones.
      "STEP gaps"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" <<'PY' >> "$out/$test.log" 2>&1
import datetime, json, os, sys
folder = sys.argv[1] + "/Library/Application Support/notes"; os.makedirs(folder, exist_ok=True); today = (datetime.datetime.now() - datetime.timedelta(hours=4)).date(); sums = {}
def hit(name, share):
    sums[name] = sums.get(name, 0.5) + share
    if sums[name] < 1: return False
    sums[name] -= 1; return True
for back in range(1, 15):
    lines = []
    for number in range(12):
        notes = [[beat * 480, 60 + beat % 5 if staff == 0 else 36 if beat % 4 == 0 else 48, staff, 2 * hit(staff == 1 and beat % 4 == 0, 0.6 if staff == 1 and beat % 4 == 0 else 0.93), 0, 400, 60] for beat in range(16) for staff in (0, 1)]
        lines.append({"at": 0, "kind": "reading", "exercise": f"2-{number}", "key": 7, "tempo": 60, "beat": 60, "share": 0.9, "notes": notes, "wrong": [], "automatic": True})
    for number in range(40):
        first, step = 60 + number % 12, 1 + number % 7; right = hit(step, 0.55 if step == 6 else 0.93)
        lines.append({"at": 0, "kind": "ear", "notes": [first, first + step], "played": [first, first + step + (not right)], "velocities": [], "right": right, "seconds": 1, "automatic": True})
    open(f"{folder}/{today - datetime.timedelta(back)}.jsonl", "w").write("".join(json.dumps(line) + "\n" for line in lines))
PY
      ;;
      # Two weeks of extracts in Sight reading, on which leaps went worse than their levels say.
      "STEP levels"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" <<'PY' >> "$out/$test.log" 2>&1
import datetime, json, random, sys
name = sys.argv[1] + "/Library/Application Support/course/keys.json"; saved = json.load(open(name)); today = ((datetime.datetime.now() - datetime.timedelta(hours=4)).date() - datetime.date(2026, 1, 1)).days
saved["curve"] = [{"day": today - back, "levels": {"Baroque": 3 + 0.15 * (14 - back), "Classical": 2.5 + 0.1 * (14 - back)}} for back in range(14, -1, -1) if back % 5 != 3]
saved["levels"] = dict(saved["curve"][-1]["levels"]); saved["results"] = []
for number in range(200):
    marks = random.randrange(256); saved["results"].append({"id": str(number), "marks": marks, "sharps": number % 8, "off": (1.2 if marks & 2 else 0) - (0.6 if marks & 1 else 0) + random.uniform(-1, 1)})
json.dump(saved, open(name, "w")); print("levels of", len(saved["curve"]), "days")
PY
      ;;
      # The passages were put away yesterday, clean in every key at the tempo of the piece.
      "STEP every key"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" "$sim" "$bundle" <<'PY' >> "$out/$test.log" 2>&1
import datetime, glob, json, subprocess, sys
today = ((datetime.datetime.now() - datetime.timedelta(hours=4)).date() - datetime.date(2026, 1, 1)).days; records = {}; last = {}
for name in glob.glob(sys.argv[1] + "/Library/Application Support/pieces/*.json"):
    piece = json.load(open(name))
    for own in piece["excerpts"]:
        for id in (own["id"], own["id"] + "~own"): records[id] = {"turns": [], "isDone": True, "due": today + 3, "gap": 3}
        for key in range(15): last[f"{own['id']}:{key}"] = {"tempo": 400, "day": today - 1, "isOver": True}
for key, value in ("records", records), ("lastSpeeds", last): subprocess.run(["xcrun", "simctl", "spawn", sys.argv[2], "defaults", "write", sys.argv[3], key, "-data", json.dumps(value).encode().hex()], check=True)
print("clean in every key:", list(records))
PY
      ;;
      # Scales and the passages brought nothing for days: from today on only the part that goes wrong comes, there the ninth note, here the second bar.
      "STEP one place"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" "$sim" "$bundle" <<'PY' >> "$out/$test.log" 2>&1
import datetime, glob, json, os, subprocess, sys
today = ((datetime.datetime.now() - datetime.timedelta(hours=4)).date() - datetime.date(2026, 1, 1)).days; records = {}; last = {}; spots = {}
def stuck(id, key, tempo, place):
    records[id] = {"turns": [tempo], "isDone": False, "due": today, "gap": 1}; records[id + "~part"] = {"turns": [], "isDone": False, "due": today, "gap": 0}
    last[f"{id}:{key}"] = {"tempo": tempo, "day": today - 1, "isOver": True}; spots[f"{id}:{key}"] = [[place, 0], [place, 1], [place, 0]]
stuck("major:run", 7, 200, 8)
# The loudness had its turn today.
name = sys.argv[1] + "/Library/Application Support/course/technique.json"; saved = {"version": 2, "items": {}, "asked": 0, "times": [], "seen": [], "trained": {"Dynamics": today}}; os.makedirs(os.path.dirname(name), exist_ok=True); json.dump(saved, open(name, "w"))
for name in glob.glob(sys.argv[1] + "/Library/Application Support/pieces/*.json"):
    for own in json.load(open(name))["excerpts"]:
        stuck(own["id"], 7, 60, 1)
        records[own["id"] + "~own"] = {"turns": [], "isDone": True, "due": today + 3, "gap": 3}
for key, value in ("records", records), ("lastSpeeds", last), ("spots", spots): subprocess.run(["xcrun", "simctl", "spawn", sys.argv[2], "defaults", "write", sys.argv[3], key, "-data", json.dumps(value).encode().hex()], check=True)
print("goes wrong at one place:", list(records))
PY
      ;;
      # A day goes by for what the app saved: all that is due comes a day nearer.
      "STEP tomorrow"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" <<'PY' >> "$out/$test.log" 2>&1
import glob, json, sys
for name in glob.glob(sys.argv[1] + "/Library/Application Support/course/*.json"):
    saved = json.load(open(name))
    for item in saved["items"].values(): item["due"] -= 1
    json.dump(saved, open(name, "w")); print("a day later:", name.rsplit("/", 1)[1])
PY
      ;;
    esac
    # A test that waits for a step reads here that it is done.
    [[ "$line" == "STEP "* ]] && print -r -- "$line" >> "$out/$test.steps"
  done
  print quit >&3; exec 3>&-; kill $stream 2>/dev/null
  grep -E "error:|Test Case.*(passed|failed)" "$out/$test.log"
  [[ -n "${KEEP:-}" ]] || xcrun simctl shutdown "$sim"
}
sims=("${SIM1:-iPad (10th generation)}" "${SIM2:-iPad Air 11-inch (M2)}")
for test in ${@:2}; do run "$test" "${sims[1]}" & shift sims; done
wait
