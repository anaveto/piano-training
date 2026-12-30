#!/bin/zsh
# piano.sh OUTPUT_DIR: builds the test piano (tools/fakepiano.swift) there, as tools/test.sh needs it. It knows only the files of the app that are named here: what they use has to stand in one of them.
set -u
here="${0:A:h}"; out="$1"; mkdir -p "$out"
export DEVELOPER_DIR=/Applications/Xcode-27.2.0.app/Contents/Developer
cp "$here/fakepiano.swift" "$out/main.swift"
xcrun -sdk iphonesimulator swiftc -target arm64-apple-ios18.0-simulator -I "$here/../Verovio/include" -L "$here/../Verovio/iphonesimulator" \
  -o "$out/fakepiano" "$out/main.swift" "$here/no-passages.swift" "$here/../PianoTraining/"{Music,Scale,Swing,Evenness,Push,Kept,Day,Shade,Expression,Bank,ChordTypes,ChordOrder,Technique,Leaps,TechniqueForms,Rhythm,Metre,RhythmWriter,Harmony,OwnChords,Accompaniment,Voicing,Quiz,Theory,TheoryOrder,KeyOrder,Harmonising,Solo,Lead,Sheet,SheetSigns,SheetNotation,SheetEdit,Signs,TechniqueNotation,Engraver}.swift \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$here/fakepiano.plist" || exit 1
