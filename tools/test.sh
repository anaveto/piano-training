#!/bin/zsh
# Runs the app in the iPad simulator from a fresh install, with tools/fakepiano.swift as the keyboard: the tests run
# at the same time, two unless SIMS names more simulators, each in its own. The simulator starts without its call and system sound
# services: their sound stream made the Mac's speakers crackle (2026-12-25; none in the runs since). The app plays
# nothing in the simulator.
#   test.sh OUTPUT_DIR TEST...     TEST: testDefaults, testSettings, testChords, testChordAnswers, testSound, testEager,
#                                        testReading, testReadingKeys, testStrictness,
#                                        testFrequency, testStatistics,
#                                        testAutomaticEar, testAutomaticChords, testAutomaticReading, testOptions, testColor,
#                                        testOrder, testPage, testPractice, testChordSymbols, testAutomaticPractice,
#                                        testExtracts, testAutomaticExtracts, testTechnique, testAutomaticTechnique, testPracticeRound, testPieces,
#                                        testMyScores, testPicture, testScanEditor, testCorrectPage, testCorrectPageAcross, testCorrectWhole, testCorrectWholeAcross,
#                                        testEditorRows, testBarChoice, testConfirm, testReadPicture, testReadPDF, testReadWrong, testFailedPhoto, testPhotoLog, testShare,
#                                        testRhythm, testRhythmPieces, testSkills, testHarmony, testLeads, testTransposition, testLeadsYours, testStyles,
#                                        testReadingOptions, testTechniqueForms, testPlayingByEar, testAutomaticPlayingByEar, testTransposingByEar, testTheory,
#                                        testTheoryPassages, testTheoryNewChord, testAutomaticTheory, testFourParts, testByHeart, testImprovisation, testImitation,
#                                        testImprovisationSongs, testAutomaticImprovisation, testEvenness, testShading, testTurns, testFingering, testWhereItStops,
#                                        testEarTogether, testSmallerPart, testFreeReading, testMakeExercise, testSideBySide, testSideBySideJazz, testOwnRecording,
#                                        testTriads, testLeaps, testWall, testEndsAsked, testEndsPlayed, testFirstSteps, testCountOffSign, testPianoSounds,
#                                        testDontKnowQuestions, testDontKnowReading, testDontKnowHarmony, testHarmonyMinor, testLeavingOut, testStaves, testDontKnow,
#                                        testOwnChords, testStudies, testEmptyChoice, testBarsGone, testSigns, testEveryBlock, testFewBars, testFewBarsPieces,
#                                        testFailedPhotoTechnique, testPeriod, testVerdictSettings, testVerdictReading, testVerdictDrills, testVerdictAnswers,
#                                        testVerdictPages, testVerdictPieces, testVerdictPractice, testVerdictPracticeReading, testVerdictPracticeDrills,
#                                        testVerdictAround, testVerdictOthers, testMessages, testPopUp, testMessageBetweenAreas, testKeysAsPedals, testKeysLearnt,
#                                        testFindingMistakes, testPerforming, testPerformingSteps, testWithOthers, testDelete, testRefuse, testFromBook,
#                                        testEveryPageUpright, testEveryPageAcross, testCategories, testSplitScreen, testHomePage, testIdentify, testIdentifyPicture,
#                                        testLearning, testReturn, testLookUp, testRepertoire, testTaste, testBookPages, testBooks, testBooksRenewed, testPhotoName,
#                                        testPedal, testPrint, testFingeringHands, testWhereAProgressionStops, testWhereLeapsStop, testRhythmPiecesByHand, testRitardando,
#                                        testReadingChangingMetre, testManyPages
#                                  writes TEST.log, TEST.piano.log and TEST.xcresult there
set -u
here="${0:A:h}"; out="$1"; mkdir -p "$out"
export DEVELOPER_DIR=/Applications/Xcode-27.2.0.app/Contents/Developer
bundle="$(sed -nE 's/.*PRODUCT_BUNDLE_IDENTIFIER = ([^;]*); INFO.*/\1/p' "$here/../PianoTraining.xcodeproj/project.pbxproj")"
parts=("$here/no-passages.swift" "$here/no-tunes.swift" "$here/../PianoTraining/"{Music,Scale,Swing,Evenness,Push,Kept,Day,Shade,Expression,Bank,ChordTypes,ChordOrder,Technique,Leaps,TechniqueForms,Rhythm,Harmony,Styles,OwnChords,Accompaniment,Voicing,Quiz,Finding,Theory,TheoryOrder,KeyOrder,Harmonising,Solo,SoloSong,Ideas,SameTune,Song,Lead,Transposing,SongOrder,Sheet,SheetSigns,SheetNotation,SheetEdit,Signs,TechniqueNotation,Engraver,Sparing,Others,Performing,Fingers,Fingering,FingerOrder,Wall}.swift)
# The keyboard is built again only when something in it is newer.
if [[ ! -x "$out/fakepiano" || -n "$(find "$here/fakepiano.swift" "$here/fakepiano.plist" $parts -newer "$out/fakepiano")" ]]; then
  cp "$here/fakepiano.swift" "$out/main.swift"
  { print 'import Foundation'; sed -n '/^enum Subject/,/^}/p' "$here/../PianoTraining/Statistics.swift" | sed '/static let there = /d'; } > "$out/subject.swift"
  xcrun -sdk iphonesimulator swiftc -target arm64-apple-ios18.0-simulator -I "$here/../Verovio/include" -L "$here/../Verovio/iphonesimulator" \
    -o "$out/fakepiano.new" "$out/main.swift" "$out/subject.swift" $parts \
    -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$here/fakepiano.plist" && mv "$out/fakepiano.new" "$out/fakepiano" || exit 1
fi
common=(-project "$here/../PianoTraining.xcodeproj" -scheme PianoTraining -derivedDataPath "$out/dd")
xcodebuild $common -destination "generic/platform=iOS Simulator" build-for-testing > "$out/build.log" 2>&1 ||
  { grep "error:" "$out/build.log"; exit 1; }

# The notes of a pianist, "PIECE NUMBER FROM TO": the seconds from FROM to TO louder, up to 20 s after them.
played() {
  python3 -I - "$here/../PianoTraining/Performances.data" "$@" <<'PY'
import json, lzma, struct, sys
data = open(sys.argv[1], "rb").read(); size = struct.unpack("<I", data[4:8])[0]; own = [p for p in json.loads(data[8:8 + size])["performances"] if p["piece"].replace(" ", "_") == sys.argv[2]][int(sys.argv[3])]
raw = lzma.decompress(data[own["offset"]:own["offset"] + own["length"]]); n = len(raw) // 6; word = lambda i: int.from_bytes(raw[2 * i:2 * i + 2], "little"); a, b = float(sys.argv[4]), float(sys.argv[5]); time = 0; first = None; ends = {}; rows = []
for i in range(n):
    time += word(i); at = time / 1000; first = at if first is None else first
    if at < b + 20: rows.append([at - first, raw[4 * n + i], min(127, raw[5 * n + i] + (25 if a <= at < b else 0)), max(0.05, 4 * word(n + i) / 1000)])
for i, row in enumerate(rows):   # a key that is struck again went up before
    later = next((r[0] for r in rows[i + 1:] if r[1] == row[1]), None)
    if later is not None: row[3] = max(0.02, min(row[3], later - row[0] - 0.02))
print("\n".join("%.3f %d %d %.3f" % tuple(row) for row in rows))
PY
}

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
      "STEP again"*) print "again" >&3;;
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
      # A picture for the photo library: that of the test in the file $PICTURES (lines "TEST PATH"; of several the one numbered $TURN), else $PICTURE, or what is on the screen now.
      "STEP picture"*) own="$(awk -v t="$test" -v n="${TURN:-1}" '$1 == t && ++k == n {sub(/^[^ ]+ /, ""); print}' "${PICTURES:-/dev/null}")"; own="${own:-${PICTURE:-}}"
                       [[ -n "$own" ]] && cp "$own" "$out/$test.photo.png" || xcrun simctl io "$sim" screenshot "$out/$test.photo.png" 2>/dev/null
                       xcrun simctl addmedia "$sim" "$out/$test.photo.png";;
      # The progress of one training, by its name inside the app.
      "STEP forget "*) rm -f "$(xcrun simctl get_app_container "$sim" "$bundle" data)/Library/Application Support/course/${line#STEP forget }.json";;
      # A page with lines of grey bars and no staff: as the newest photo, and as a file of two pages in Files.
      "STEP no music"*) python3 -I - "$out/$test.photo.png" "$out/No music.pdf" <<'PY'
import struct, sys, zlib
w, h = 1500, 2000; rows = [bytes([0]) + bytes(250 if not (150 < y < 1850 and y % 60 < 22) else v for x in range(w) for v in [90 if 150 < x < 1200 + (y // 60 * 37) % 200 and x % 170 > 30 else 250]) for y in range(h)]
def part(kind, data): return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0)) + part(b"IDAT", zlib.compress(b"".join(rows))) + part(b"IEND", b""))
marks = "0.4 g " + " ".join(f"{60 + x * 70} {700 - y * 25} 58 9 re f" for y in range(25) for x in range(6)); page = "<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Contents 5 0 R>>"
parts = ["<</Type/Catalog/Pages 2 0 R>>", "<</Type/Pages/Kids[3 0 R 4 0 R]/Count 2>>", page, page, f"<</Length {len(marks)}>>stream\n{marks}\nendstream"]; text = "%PDF-1.4\n"; at = []
for number, own in enumerate(parts, 1): at.append(len(text)); text += f"{number} 0 obj{own}endobj\n"
start = len(text); text += f"xref\n0 {len(parts) + 1}\n0000000000 65535 f \n" + "".join(f"{place:010d} 00000 n \n" for place in at) + f"trailer<</Size {len(parts) + 1}/Root 1 0 R>>\nstartxref\n{start}\n%%EOF"; open(sys.argv[2], "w").write(text)
PY
                        xcrun simctl addmedia "$sim" "$out/$test.photo.png"
                        for group in "$HOME/Library/Developer/CoreSimulator/Devices/$sim/data/Containers/Shared/AppGroup/"*; do
                          [[ "$(/usr/libexec/PlistBuddy -c "Print MCMMetadataIdentifier" "$group/.com.apple.mobile_container_manager.metadata.plist" 2>/dev/null)" == group.com.apple.FileProvider.LocalStorage ]] && mkdir -p "$group/File Provider Storage" && cp "$out/No music.pdf" "$group/File Provider Storage/"
                        done;;
      # A file of 24 pages in Files, each as heavy to draw as a scan.
      "STEP many pages"*) python3 -I - "$out/Many pages.pdf" <<'PY'
import sys, zlib
w, h, count = 8000, 11200, 24; rows = [bytes([250]) * w, bytes(60 if x % 170 > 30 else 250 for x in range(w))]
picture = zlib.compress(b"".join(rows[y % 200 < 70] for y in range(h))); marks = b"q 595 0 0 842 0 0 cm /I Do Q"
parts = [b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Kids[%s]/Count %d>>" % (b" ".join(b"%d 0 R" % (3 + 3 * n) for n in range(count)), count)]
for n in range(count):
    parts += [b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Contents %d 0 R/Resources<</XObject<</I %d 0 R>>>>>>" % (4 + 3 * n, 5 + 3 * n), b"<</Length %d>>stream\n%s\nendstream" % (len(marks), marks),
              b"<</Type/XObject/Subtype/Image/Width %d/Height %d/ColorSpace/DeviceGray/BitsPerComponent 8/Filter/FlateDecode/Length %d>>stream\n%s\nendstream" % (w, h, len(picture), picture)]
out = b"%PDF-1.4\n"; at = []
for number, own in enumerate(parts, 1): at.append(len(out)); out += b"%d 0 obj%sendobj\n" % (number, own)
start = len(out); out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(parts) + 1) + b"".join(b"%010d 00000 n \n" % place for place in at) + b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % (len(parts) + 1, start); open(sys.argv[1], "wb").write(out)
PY
                        for group in "$HOME/Library/Developer/CoreSimulator/Devices/$sim/data/Containers/Shared/AppGroup/"*; do
                          [[ "$(/usr/libexec/PlistBuddy -c "Print MCMMetadataIdentifier" "$group/.com.apple.mobile_container_manager.metadata.plist" 2>/dev/null)" == group.com.apple.FileProvider.LocalStorage ]] && mkdir -p "$group/File Provider Storage" && cp "$out/Many pages.pdf" "$group/File Provider Storage/"
                        done;;
      # How long the app stood still since the last file was taken in, by its own log.
      "STEP standstills"*) awk '/file taken in/ { all = ""; most = 0 } /stood still for/ { all = all " " $(NF - 1); if ($(NF - 1) > most) most = $(NF - 1) } END { print "STILL", (most < 1000 ? "ok" : "BAD"), "ms:" all }' "$(xcrun simctl get_app_container "$sim" "$bundle" data)/Library/Logs/"2*.log >> "$out/$test.log" 2>&1;;
      # Pieces that the app has already, each as it keeps them: NUMBER.json and its picture NUMBER.jpg in the folder of the test in $PICTURES, else in $PIECES. The app is closed meanwhile.
      "STEP stored pieces"*) stored="$(xcrun simctl get_app_container "$sim" "$bundle" data)/Library/Application Support/pieces"
                        folder="$(awk -v t="$test" '$1 == t {sub(/^[^ ]+ /, ""); print; exit}' "${PICTURES:-/dev/null}")"; [[ -d "$folder" ]] || folder="${PIECES:-}"
                        [[ -n "$folder" ]] && mkdir -p "$stored" && for own in "$folder"/*.json; do cp "$own" "$stored/"; [[ -f "${own%.json}.jpg" ]] && cp "${own%.json}.jpg" "$stored/"; done;;
      # What lies beside the log of the newest reading: each picture and what the reader wrote; and its steps in the log.
      "STEP kept"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" <<'PY' >> "$out/$test.log" 2>&1
import glob, os, re, sys, time
logs = sys.argv[1] + "/Library/Logs"
def ended(steps): return bool(steps) and ("failed" in steps[-1] or "became the piece" in steps[-1])
# The newest reading, once it has ended; one that goes on after a minute gives way to the last one that has.
for turn in range(30):
    time.sleep(2); lines = [line for name in sorted(glob.glob(logs + "/*.log")) for line in open(name, errors="replace") if " photo " in line]
    numbers = sorted({int(own) for line in lines for own in re.findall(r" photo (\d+):", line)}); of = {own: [line.strip() for line in lines if f" photo {own}:" in line] for own in numbers}
    if numbers and ended(of[numbers[-1]]): break
number = max([own for own in numbers if ended(of[own])], default=max(numbers, default=0)); steps = of.get(number, []); files = {os.path.basename(name): os.path.getsize(name) for name in glob.glob(logs + "/kept/*/*") if f"-photo{number}-" in name}; pages = sum("turned by" in line for line in steps)
print("KEPT", files); print("\n".join(steps)); whole = pages > 0 and all(any(name.endswith(f"-photo{number}-page{page}.{kind}") and size > 0 and any(name in step for step in steps) for name, size in files.items()) for page in range(1, pages + 1) for kind in ("jpg", "musicxml"))
print("KEPT", "ok" if whole and ended(steps) else "BAD", "reading", number, "with", pages, "pages")
PY
      ;;
      # The books of an older version, from the file $BOOKS.
      "STEP own books"*) own="$(xcrun simctl get_app_container "$sim" "$bundle" data)/Library/Application Support"; [[ -f "${BOOKS:-}" ]] && mkdir -p "$own" && cp "$BOOKS" "$own/books.json";;
      "STEP silent"*) print "silent" >&3;;
      # It hears nothing more of the app and plays only "keys".
      "STEP still"*) kill $stream 2>/dev/null;;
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
    for place, subject in enumerate(["byEar", "harmony", "leads", "transposing", "theory", "rhythm", "technique", "passages", "solo", "spare"]):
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
      # The first chords are firm, and I V vi IV and I IV V I in G.
      "STEP firm"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" <<'PY' >> "$out/$test.log" 2>&1
import json, os, sys
folder = sys.argv[1] + "/Library/Application Support/course"; os.makedirs(folder, exist_ok=True)
def keep(subject, items): json.dump({"version": 3, "items": {id: {"stage": "known", "steps": 9, "shown": True, "due": 99999, "gap": 30, "firm": place} for place, id in enumerate(items)}, "asked": 500, "times": [], "seen": [], "isPlaced": True, "ladder": 3}, open(f"{folder}/{subject}.json", "w"))
keep("chords", [f"{root}:{kind}" for kind in ("", "m", "7", "m7", "maj7") for root in range(12)])
keep("harmony", [f"{id}:{way}:8" for id in ("I-IV-V-I", "I-V-vi-IV") for way in ("root", "position")])
print("firm: chords and two progressions in G")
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
      # Somebody plays after a pianist: "STEP play PIECE NUMBER FROM TO" (a tune with _ for its spaces), the pianist's notes with those seconds louder, up to 20 s after them.
      "STEP play"*) played ${=line#STEP play } > "$out/$test.playing"; print "play $out/$test.playing" >&3;;
      # The same as a sound file under On My iPad: "STEP sound PIECE NUMBER FROM TO".
      "STEP sound"*) played ${=line#STEP sound } > "$out/$test.sounding"; xcrun -sdk macosx swiftc "$here/sound.swift" -o "$out/sound"
                     for group in ~/Library/Developer/CoreSimulator/Devices/$sim/data/Containers/Shared/AppGroup/*/; do
                       [[ "$(plutil -extract MCMMetadataIdentifier raw "$group/.com.apple.mobile_container_manager.metadata.plist")" == group.com.apple.FileProvider.LocalStorage ]] || continue
                       mkdir -p "$group/File Provider Storage"; "$out/sound" "$here/../PianoTraining/Piano.sf2" "$out/$test.sounding" "$group/File Provider Storage/Recording.wav" >> "$out/$test.log" 2>&1
                     done;;
      # What was played today was played yesterday, and the sixth note of each piece was left out.
      "STEP yesterday"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" <<'PY' >> "$out/$test.log" 2>&1
import datetime, json, os, sys
folder = sys.argv[1] + "/Library/Application Support/notes"; today = (datetime.datetime.now() - datetime.timedelta(hours=4)).date(); lines = [json.loads(line) for line in open(f"{folder}/{today}.jsonl")]
for own in lines:
    if own["kind"] == "piece": note = sorted(own["notes"])[5]; note[3:7] = [0, -9999, -1, -1]; print("left out:", note, "of", own["exercise"])
open(f"{folder}/{today - datetime.timedelta(1)}.jsonl", "w").write("".join(json.dumps(own) + "\n" for own in lines)); os.remove(f"{folder}/{today}.jsonl")
PY
      ;;
      # The pieces of the app were learned eight days ago, with bars 2 to 3 and 9 as their hard spots.
      "STEP learned"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" <<'PY' >> "$out/$test.log" 2>&1
import datetime, glob, json, sys
day = ((datetime.datetime.now() - datetime.timedelta(hours=4)).date() - datetime.date(2026, 1, 1)).days - 8
for name in glob.glob(sys.argv[1] + "/Library/Application Support/pieces/*.json"):
    piece = json.load(open(name))
    if "sheet" not in piece: continue
    count = len(piece["sheet"]["bars"]); first = 1 if count == 17 else 0; hard = {first + 1, first + 2, first + 8}
    plays = {bar: [{"share": 0.6 if bar in hard and turn < 4 else 1, "isSlow": False, "day": day} for turn in range(7)] for bar in range(count)}
    piece["plays"] = {str(bar): turns for bar, turns in plays.items()}
    piece["way"] = {**(piece.get("way") or {}), "readings": [{"day": day - 9, "share": 0.7, "slow": 3}, {"day": day - 9, "share": 0.8, "slow": 1}], "wholes": [{"day": day, "share": 0.97, "slow": 0}], "frees": []}
    json.dump(piece, open(name, "w")); print("learned eight days ago:", piece["sheet"].get("title"), count, "bars")
PY
      ;;
      # A day goes by for what the app saved: all that is due comes a day nearer.
      "STEP tomorrow"*) python3 -I - "$(xcrun simctl get_app_container "$sim" "$bundle" data)" <<'PY' >> "$out/$test.log" 2>&1
import glob, json, sys
for name in glob.glob(sys.argv[1] + "/Library/Application Support/course/*.json"):
    saved = json.load(open(name))
    for item in saved["items"].values(): item["due"] -= 1
    json.dump(saved, open(name, "w")); print("a day later:", name.rsplit("/", 1)[1])
for name in glob.glob(sys.argv[1] + "/Library/Application Support/performing/takes.json"):
    saved = json.load(open(name))
    for own in [saved] + saved["all"]:
        for key in ("struck", "chosenOn", "day"):
            if key in own: own[key] -= 1
    json.dump(saved, open(name, "w")); print("a day later: the takes")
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
# Two simulators, or those of SIMS (names with commas between them): each takes the next test that none has taken.
sims=("${(@s:,:)${SIMS:-${SIM1:-iPad (10th generation)},${SIM2:-iPad Air 11-inch (M2)}}}")
taken="$(mktemp -d)"
for sim in $sims; do
  { for test in ${@:2}; do mkdir "$taken/$test" 2>/dev/null && run "$test" "$sim"; done } &
done
wait
