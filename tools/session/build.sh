#!/bin/zsh
# build.sh OUT MAIN.swift [-O|-Onone [LINKER OPTION...]]: a program of tools/ with the app's own files, which it finds by itself, without the app's pages; SightReader has a clock and a keyboard of its own.
# build.sh types [MAIN.swift...]: only looks whether they can be built, all programs of tools/ that name this script without a name; one that cannot is told as BAD.
# The app's part is a module of its own, built once: with PART=FOLDER it stays there for the next program, until a file of the app changes. A name that the program gives itself goes before one of the app.
# The reader's own state is opened in a copy; that of the trainings that ask questions is opened as well.
set -e; unsetopt bgnice
# The command line tools alone cannot build pages: they lack SwiftUI's macros.
export DEVELOPER_DIR=/Applications/Xcode-27.2.0.app/Contents/Developer
root=${0:A:h:h:h}
# What a program is started with may be missing. Opened with "!", it ended four programs in a crash in one second on 31 December 2026 (check-change without HOMEDIR).
own=(${(M)@:#*.swift}); (( $#own )) || own=($root/tools/*.swift)
forced=$(grep -HnE '(environment\["[^"]+"\]|getenv\([^)]*\))!' $own $root/tools/session/*.swift || true)
[[ -z $forced ]] || { print -r -- "BAD  opened with \"!\", and may be missing: ownFolder(), CommandLine.file(1), number(1) and text(1) of tools/session/start.swift say so in words"; print -r -- "$forced"; exit 1 }
build=$(mktemp -d); trap 'rm -r $build' EXIT
sed -E 's/private\(set\) //; s/private //' $root/PianoTraining/SightReader.swift > $build/SightReader.swift
for file in Trainer Asker EarTrainer; do sed -E 's/private\(set\) //; s/private //' $root/PianoTraining/$file.swift > $build/$file.swift; done
# The time of a block, without its line on the page.
{ print 'import Foundation'; sed -n '/^struct WorkTime/,/^}/p' $root/PianoTraining/WorkTime.swift } > $build/WorkTime.swift
# What is kept of the scores that came in, without their pages.
{ print 'import Foundation'; sed -n '/^struct Taken/,/^}/p' $root/PianoTraining/Originals.swift } > $build/Taken.swift
# What notes the keys as music is written by playing it, without the page.
{ print 'import Foundation\n@MainActor'; sed -n '/^final class Recorder/,/^}/p' $root/PianoTraining/SheetEditor.swift } > $build/Recorder.swift
# What a trainer has to offer, without the page around it.
sed '/^#if !RULES/,$d' $root/PianoTraining/Work.swift > $build/Engines.swift
# The guide's words, without its buttons: the views need SwiftUI's macros.
sed -e '/^struct AboutButton/,$d' -e '1s/^import SwiftUI$/import Foundation/' $root/PianoTraining/Guide.swift > $build/Guide.swift
# Everything without a page of its own and without what only an iPad has.
app=(${(f)"$(grep -LE '@main|Settings\.load\(\)|: (View|OpenPage) \{|: View, |^import (CoreMIDI|CoreBluetooth|UIKit|VisionKit|PhotosUI|WebKit)|class (Player|SightReader|Trainer|Asker|EarTrainer)\b' $root/PianoTraining/*.swift)"})
app+=($root/PianoTraining/Store.swift $root/tools/session/*.swift $build/{SightReader,Trainer,Asker,EarTrainer,WorkTime,Taken,Recorder,Engines,Guide}.swift)
sdk=${SDK:-macosx}; [[ $sdk == macosx ]] && target=arm64-apple-macos15.0 || target=arm64-apple-ios18.0-simulator   # SDK=iphonesimulator: tools/piano.sh
common=(-swift-version 5 -target $target -I $root/Verovio/include -L $root/Verovio/$sdk)
fast=${3:--Onone}; [[ $1 == types ]] && fast=-types
part=${PART:-$build}/$sdk$fast-$(cat $0 $app | shasum | cut -c1-12); mkdir -p $part
zmodload zsh/system; : >> $part/lock; zsystem flock -f lock $part/lock   # two programs that are built at the same time wait for one part
# To look only at types its names are enough, without any code: 9 s of the processor in place of 80.
[[ $1 != types || -f $part/done ]] || { xcrun -sdk $sdk swiftc $common -wmo -Xfrontend -experimental-skip-non-inlinable-function-bodies-without-types -enable-testing -parse-as-library -module-name AppPart -emit-module -emit-module-path $part/AppPart.swiftmodule $app; touch $part/done }
# File by file, eight at a time: as a whole module the optimised one took 5 minutes in place of 1, and the programs were no faster (2026-12-31).
[[ -f $part/done ]] || { mkdir $build/objects; (cd $build/objects; xcrun -sdk $sdk swiftc $common $fast -j 8 -enable-batch-mode -enable-testing -parse-as-library -module-name AppPart -emit-module -emit-module-path $part/AppPart.swiftmodule -c $app; xcrun libtool -static -o $part/libAppPart.a *.o); touch $part/done }
zsystem flock -u $lock
touch $part; rm -rf $part:h/$sdk$fast-*(N/mh+24)   # those of earlier files, not used for a day
swift() {   # MAIN.swift FOLDER [OPTION...]: a program with @main is no main.swift, and one that says so has the keys of player.swift
  local main=$2/main.swift names="; typealias CommandLine = AppPart.CommandLine; typealias Bundle = AppPart.Bundle"; local begin="$names; steady()"; local -a own; mkdir -p $2
  grep -q '^@main' $1 && { main=$2/program.swift; own=(-parse-as-library); begin=$names }   # it calls steady() itself
  awk -v begin="$begin" '!n && /^import /{$0 = $0 "; @testable import AppPart" begin; n = 1} 1' $1 > $main
  grep -q '^//.*tools/player.swift' $1 && { awk '!n && /^import /{$0 = $0 "; @testable import AppPart"; n = 1} 1' $root/tools/player.swift > $2/player.swift; own+=($2/player.swift) }
  xcrun -sdk $sdk swiftc $common -I $part -L $part ${@:3} $main $own
}
if [[ $1 != types ]]; then swift $2 $build/own $fast -lAppPart -o $1 ${@:4}; exit; fi
all=(${@:2}); (( $#all )) || all=(${(f)"$(grep -l '^//.*session/build.sh' $root/tools/*.swift)"})
integer n=0
for f in $all; do
  { swift $f $build/$f:t:r -typecheck > $build/$f:t:r.log 2>&1 && print "ok   $f:t" || { print "BAD  $f:t"; grep -E "^/.*error:" $build/$f:t:r.log | sort -u | head -5 } } &
  (( ++n % 4 )) || wait
done; wait
