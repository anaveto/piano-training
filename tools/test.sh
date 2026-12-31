#!/bin/zsh
# Runs the app in the iPad simulator from a fresh install, with tools/fakepiano.swift as the keyboard: the tests run
# at the same time, the longest first, each in a simulator of its own: "Test iPad 1", "Test iPad 2" and on, which all runs on this Mac share,
# as many as the number in ~/Library/Caches/piano-training-tests/size says, read anew before each test;
# or those of SIMS (names with commas between them). Of two runs the one with fewer tests has the next free one, so that a small
# change does not wait for a full set. A simulator starts without the services in quiet-simulator.txt: with them it takes 6 GB of memory in
# place of 2.5 and twice the processor (2026-12-28), and the sound stream of two of them made the Mac's speakers crackle (2026-12-25). The app
# plays nothing in the simulator.
#   test.sh OUTPUT_DIR TEST...     TEST: testDefaults, testSettings, testChords, testChordAnswers, testSound, testEager,
#                                        testReading, testReadingKeys, testStrictness,
#                                        testFrequency, testStatistics,
#                                        testAutomaticEar, testAutomaticChords, testAutomaticReading, testOptions, testColor,
#                                        testOrder, testPage, testPractice, testChordSymbols, testAutomaticPractice,
#                                        testExtracts, testHymns, testAutomaticExtracts, testTechnique, testAutomaticTechnique, testPracticeRound, testPieces,
#                                        testRitardando, testLeadsYours, testTransposingByEar, testReadingChangingMetre, testImitation,
#                                        testImprovisationSongs, testEarTogether, testSideBySide, testSideBySideJazz, testLeavingOut, testDontKnow,
#                                        testMyScores, testPicture, testScanEditor, testCorrectPage, testCorrectPageAcross, testCorrectWhole, testCorrectWholeAcross, testEditorRows, testBarChoice, testConfirm, testReadPicture, testPDFWithDoubts, testReadPDF, testManyPages, testReadWrong, testFailedPhoto, testPhotoLog, testShare, testRhythm, testRhythmPieces, testSkills, testHarmony, testLeads, testTransposition, testBarNumbers,
#                                        testReadingOptions, testOwnBook, testTechniqueForms, testPlayingByEar, testAutomaticPlayingByEar,
#                                        testTheory, testTheoryPassages, testTheoryNewChord, testAutomaticTheory, testFourParts, testByHeart, testImprovisation, testAutomaticImprovisation, testEvenness, testShading,
#                                        testTurns, testSmallerPart, testFreeReading, testMakeExercise, testTriads, testLeaps, testWall, testEndsAsked, testEndsPlayed, testFirstSteps, testCountOffSign, testPianoSounds, testMetronome, testDontKnowQuestions, testDontKnowReading,
#                                        testDontKnowHarmony, testHarmonyMinor, testStaves, testOwnChords, testStudies, testEmptyChoice, testBarsGone, testSigns, testEveryBlock, testFewBars, testFewBarsPieces, testFailedPhotoTechnique, testPeriod, testFromBook,
#                                        testVerdictSettings, testVerdictReading, testVerdictDrills, testVerdictAnswers, testVerdictPages, testVerdictPieces, testVerdictPractice, testVerdictPracticeReading, testVerdictPracticeDrills, testVerdictAround, testMessages,
#                                        testPopUp, testMessageBetweenAreas, testKeysAsPedals, testKeysLearnt, testMenuBar, testDoneAndSkip, testPieceByHand, testRhythmPiecesByHand, testSheetsAcross, testVerdictTune,
#                                        testEveryPageUpright, testEveryPageAcross, testCategories, testSplitScreen, testHomePage, testIdentify, testIdentifyPicture, testLearning, testReturn, testLookUp, testRepertoire, testTaste, testBookPages, testBooks, testBooksRenewed, testPhotoName, testPedal, testPrint, testDelete, testRefuse,
#                                        testNoKeyboard, testNoKeyboardTheory, testSkipQuestion, testOnceMoreAndNext, testPlayAnyway, testSkipInPractice, testTypedNumber, testScores, testScoresAcross, testScoreFromWeb, testPageAtIMSLP,
#                                        testSettingsMenu, testSettingsSearch, testSettingsWhileWorking, testSettingsChangeWhileWorking, testSettingsFromElsewhere
#                                        test and Home, SightReading, LeadSheets, NotesByEar, PlayingByEar, ChordNotation, Progressions, Keys, Scales, Rhythm, Improvisation, LearnAPiece, Repertoire and Upright or Across: every page behind that button
#                                  writes TEST.log, TEST.piano.log and TEST.xcresult there
set -u
here="${0:A:h}"; out="$1"; mkdir -p "$out"
export DEVELOPER_DIR=/Applications/Xcode-27.2.0.app/Contents/Developer
bundle="$(sed -nE 's/.*PRODUCT_BUNDLE_IDENTIFIER = ([^;]*); INFO.*/\1/p' "$here/../PianoTraining.xcodeproj/project.pbxproj")"
parts=("$here/no-passages.swift" "$here/no-tunes.swift" "$here/../PianoTraining/"{Music,Scale,Swing,Evenness,Push,Kept,Day,Shade,Expression,Bank,ChordTypes,ChordOrder,Technique,Leaps,TechniqueForms,Rhythm,RhythmWriter,Harmony,OwnChords,Accompaniment,Voicing,Quiz,Theory,TheoryOrder,KeyOrder,Harmonising,Solo,SoloSong,Ideas,SameTune,Song,Lead,Transposing,SongOrder,Sheet,SheetSigns,SheetNotation,SheetEdit,Signs,TechniqueNotation,Engraver,Sparing}.swift)
# The keyboard is built again only when something in it is newer.
if [[ ! -x "$out/fakepiano" || -n "$(find "$here/fakepiano.swift" "$here/fakepiano.plist" $parts -newer "$out/fakepiano")" ]]; then
  cp "$here/fakepiano.swift" "$out/main.swift"
  { print 'import Foundation'; sed -n '/^enum Subject/,/^}/p' "$here/../PianoTraining/Statistics.swift" | sed '/static let there = /d'; } > "$out/subject.swift"
  xcrun -sdk iphonesimulator swiftc -target arm64-apple-ios18.0-simulator -I "$here/../Verovio/include" -L "$here/../Verovio/iphonesimulator" \
    -o "$out/fakepiano.new" "$out/main.swift" "$out/subject.swift" $parts \
    -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$here/fakepiano.plist" && mv "$out/fakepiano.new" "$out/fakepiano" || exit 1
fi
common=(-project "$here/../PianoTraining.xcodeproj" -scheme PianoTraining -derivedDataPath "$out/dd")
[[ -z "${COVERAGE:-}" ]] || common+=(-enableCodeCoverage YES)   # what each test ran in the app, in its TEST.xcresult
xcodebuild $common -destination "generic/platform=iOS Simulator" build-for-testing > "$out/build.log" 2>&1 ||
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

# Puts a file into Files, "On My iPad".
in_files() {
  for group in "$HOME/Library/Developer/CoreSimulator/Devices/$sim/data/Containers/Shared/AppGroup/"*; do
    [[ "$(/usr/libexec/PlistBuddy -c "Print MCMMetadataIdentifier" "$group/.com.apple.mobile_container_manager.metadata.plist" 2>/dev/null)" == group.com.apple.FileProvider.LocalStorage ]] && mkdir -p "$group/File Provider Storage" && cp "$1" "$group/File Provider Storage/"
  done
}
run() {
  local test="$1" starts= sim film fifo="$out/$1.fifo"
  sim="$(xcrun simctl list devices available | grep -F "    $2 (" | sed -nE '1s/.*\(([0-9A-F-]{36})\).*/\1/p')"
  rm -rf "$out/$test.xcresult" "$fifo" "$out/$test.log" "$out/$test.steps"; mkfifo "$fifo"
  # With KEEP set the simulator of the run before goes on: a start costs the Mac more than the test.
  if [[ -z "${KEEP:-}" ]] || ! xcrun simctl list devices | grep -F "$sim" | grep -F Booted > /dev/null; then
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
  command xcrun simctl spawn "$sim" "$out/fakepiano" < "$fifo" > "$out/$test.piano.log" 2>&1 &
  exec 3> "$fifo"
  command xcrun simctl spawn "$sim" log stream --level debug --style compact --predicate 'subsystem == "PianoTraining"' >&3 2>/dev/null &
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
      "STEP picture"*) rm -f "$out/$test.photo.png"  # A file written over keeps the date of its first making, and the library sorts by it.
                       own="$(awk -v t="$test" -v n="${TURN:-1}" '$1 == t && ++k == n {sub(/^[^ ]+ /, ""); print}' "${PICTURES:-/dev/null}")"; own="${own:-${PICTURE:-}}"
                       [[ -n "$own" ]] && cp "$own" "$out/$test.photo.png" || xcrun simctl io "$sim" screenshot "$out/$test.photo.png" 2>/dev/null
                       xcrun simctl addmedia "$sim" "$out/$test.photo.png";;
      # The progress of one training, by its name inside the app, and what was worked faster: an exercise that is begun would come first.
      "STEP forget "*) rm -f "$(xcrun simctl get_app_container "$sim" "$bundle" data)/Library/Application Support/course/${line#STEP forget }.json"
                       for key in climbs speeds lastSpeeds records bars hands; do xcrun simctl spawn "$sim" defaults delete "$bundle" $key 2>/dev/null; done;;
      # A page with lines of grey bars and no staff: as the newest photo, and as a file of two pages in Files.
      "STEP no music"*) rm -f "$out/$test.photo.png"  # as above
                        python3 -I - "$out/$test.photo.png" "$out/No music.pdf" <<'PY'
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
                        in_files "$out/No music.pdf";;
      # The PDF of the test in the file $PICTURES.
      "STEP own PDF"*) in_files "$(awk -v t="$test" '$1 == t {sub(/^[^ ]+ /, ""); print; exit}' "${PICTURES:-/dev/null}")";;
      # Its other ones into the app's own folder, as from the Mac.
      "STEP own folder"*) awk -v t="$test" '$1 == t && ++k > 1 {sub(/^[^ ]+ /, ""); print}' "${PICTURES:-/dev/null}" | while IFS= read -r own; do cp "$own" "$(xcrun simctl get_app_container "$sim" "$bundle" data)/Documents/"; done;;
      # A PDF of 200 pages in Files, all as heavy to draw as a scan.
      "STEP many pages"*) python3 -I - "$out/Many pages.pdf" <<'PY'
import sys, zlib
w, h, count = 8000, 11200, 200; rows = [bytes([250]) * w, bytes(60 if x % 170 > 30 else 250 for x in range(w))]
picture = zlib.compress(b"".join(rows[y % 200 < 70] for y in range(h))); marks = b"q 595 0 0 842 0 0 cm /I Do Q"
parts = [b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Kids[%s]/Count %d>>" % (b" ".join(b"%d 0 R" % (3 + 3 * n) for n in range(count)), count)]
for n in range(count):
    parts += [b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Contents %d 0 R/Resources<</XObject<</I %d 0 R>>>>>>" % (4 + 3 * n, 5 + 3 * n), b"<</Length %d>>stream\n%s\nendstream" % (len(marks), marks),
              b"<</Type/XObject/Subtype/Image/Width %d/Height %d/ColorSpace/DeviceGray/BitsPerComponent 8/Filter/FlateDecode/Length %d>>stream\n%s\nendstream" % (w, h, len(picture), picture)]
out = b"%PDF-1.4\n"; at = []
for number, own in enumerate(parts, 1): at.append(len(out)); out += b"%d 0 obj%sendobj\n" % (number, own)
start = len(out); out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(parts) + 1) + b"".join(b"%010d 00000 n \n" % place for place in at) + b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % (len(parts) + 1, start); open(sys.argv[1], "wb").write(out)
PY
                        in_files "$out/Many pages.pdf";;
      # What iPadOS made of a print, saved from its dialogue in Files: the newest PDF there, as TEST.NAME.pdf.
      "STEP printed"*) made="$(ls -t "$HOME/Library/Developer/CoreSimulator/Devices/$sim/data/Containers/Shared/AppGroup/"*"/File Provider Storage/"*.pdf 2>/dev/null | head -1)"
                       print "PRINTED ${line#STEP printed }: ${made:t}, $(stat -f %z "$made" 2>/dev/null) bytes" >> "$out/$test.log"; [[ -n "$made" ]] && mv "$made" "$out/$test.${line#STEP printed }.pdf";;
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
      # All that an app has kept, from the folder $DATA: its own "Application Support". The app is closed meanwhile.
      "STEP own data"*) own="$(xcrun simctl get_app_container "$sim" "$bundle" data)/Library/Application Support"; [[ -d "${DATA:-}" ]] && mkdir -p "$own" && cp -R "$DATA/." "$own/";;
      # The settings that lie beside that folder; the keyboard chosen there is none of the simulator's.
      "STEP own settings"*) set="${DATA:h}/settings.plist"; if [[ -f "$set" ]]; then xcrun simctl spawn "$sim" defaults import "$bundle" "$set"; for key in keyboardID keyboardName; do xcrun simctl spawn "$sim" defaults delete "$bundle" $key; done; fi;;
      # The books of an older version, from the file $BOOKS.
      "STEP own books"*) own="$(xcrun simctl get_app_container "$sim" "$bundle" data)/Library/Application Support"; [[ -f "${BOOKS:-}" ]] && mkdir -p "$own" && cp "$BOOKS" "$own/books.json";;
      "STEP silent"*) print "silent" >&3;;
      # It hears nothing more of the app and plays only "keys".
      "STEP still"*) kill $stream 2>/dev/null;;
      "STEP film"*) command xcrun simctl io "$sim" recordVideo --codec h264 --force "$out/$test.mp4" >/dev/null 2>&1 & film=$!;;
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
      "STEP play"*) python3 -I - "$here/../PianoTraining/Performances.data" ${=line#STEP play } > "$out/$test.playing" <<'PY'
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
        print "play $out/$test.playing" >&3;;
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
PY
      ;;
    esac
    # A test that waits for a step reads here that it is done.
    [[ "$line" == "STEP "* ]] && print -r -- "$line" >> "$out/$test.steps"
  done
  print quit >&3; exec 3>&-; kill $stream 2>/dev/null
  grep -E "error:|Test Case.*(passed|failed)" "$out/$test.log"
  local took="$(sed -nE "s/^Test Case.* $test\]' passed \(([0-9]+).*/\1/p" "$out/$test.log")"
  [[ -z "$took" ]] || print "$took" > "$shared/$test.seconds"
  [[ -n "${KEEP:-}" ]] || xcrun simctl shutdown "$sim"
}
zmodload zsh/system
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
  # The last run ends the simulators.
  for other in "$shared"/run.*(N); do lives "$other" && { passed; exit }; rm -f "$other"; done
  for lock in "$shared"/*.lock(N); do xcrun simctl shutdown "Test iPad ${lock:t:r}" 2>/dev/null; done
fi
passed
