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
# What a training keeps may not be there yet: `saved.levels!` ended the app at the first exercise of Transposing in free tempo (1 January 2027).
forced=$(grep -HnE '\bsaved\.[A-Za-z]+!([^=]|$)' $root/PianoTraining/*.swift || true)
[[ -z $forced ]] || { print -r -- "BAD  what is kept is opened with \"!\", and may not be there yet: \`?? [:]\`, or Course.set(level:of:)"; print -r -- "$forced"; exit 1 }
build=$(mktemp -d); trap 'rm -r $build' EXIT
sed -E 's/private\(set\) //; s/private //' $root/PianoTraining/SightReader.swift > $build/SightReader.swift
for file in Trainer Asker EarTrainer; do sed -E 's/private\(set\) //; s/private //' $root/PianoTraining/$file.swift > $build/$file.swift; done
# What notes the keys as music is written by playing it, without the page.
{ print 'import Foundation\n@MainActor'; sed -n '/^final class Recorder/,/^}/p' $root/PianoTraining/SheetEditor.swift } > $build/Recorder.swift
# As in the unit tests: every file but those with pages and with what only an iPad has, and of the others what stands outside of `#if !RULES`.
out=(${(f)"$(sed -n '/not in RuleTests \*\/ = {/,/);/p' $root/PianoTraining.xcodeproj/project.pbxproj | grep -oE '[A-Za-z0-9+]+\.swift')"} SightReader.swift Trainer.swift Asker.swift EarTrainer.swift)
app=(${${(f)"$(print -l $root/PianoTraining/*.swift)"}:#*/(${(j:|:)~out})})
app+=($root/tools/session/*.swift $build/{SightReader,Trainer,Asker,EarTrainer,Recorder}.swift)
sdk=${SDK:-macosx}; [[ $sdk == macosx ]] && target=arm64-apple-macos15.0 || target=arm64-apple-ios18.0-simulator   # SDK=iphonesimulator: tools/piano.sh
common=(-swift-version 5 -D RULES -target $target -I $root/Verovio/include -L $root/Verovio/$sdk)
fast=${3:--Onone}; [[ $1 == types ]] && fast=-types
part=${PART:-$build}/$sdk$fast-$(cat $0 $app | shasum | cut -c1-12); mkdir -p $part
zmodload zsh/system; : >> $part/lock; zsystem flock -f lock $part/lock   # two programs that are built at the same time wait for one part
# To look only at types its names are enough, without any code: 9 s of the processor in place of 80.
[[ $1 != types || -f $part/done ]] || { xcrun -sdk $sdk swiftc $common -wmo -Xfrontend -experimental-skip-non-inlinable-function-bodies-without-types -enable-testing -parse-as-library -module-name AppPart -emit-module -emit-module-path $part/AppPart.swiftmodule $app; touch $part/done }
# File by file, eight at a time: as a whole module the optimised one took 5 minutes in place of 1, and the programs were no faster (2026-12-31).
[[ -f $part/done ]] || { mkdir $build/objects; (cd $build/objects; xcrun -sdk $sdk swiftc $common $fast -j 8 -enable-batch-mode -enable-testing -parse-as-library -module-name AppPart -emit-module -emit-module-path $part/AppPart.swiftmodule -c $app; xcrun libtool -static -o $part/libAppPart.a *.o); touch $part/done }
zsystem flock -u $lock
touch $part; rm -rf $part:h/$sdk$fast-*(N/mh+24)   # those of earlier files, not used for a day
# A page is drawn in its place, not beside: what a check looks at is there at once (since 39.15 a piece came a moment after its start, and twelve parts of check-session ended in a crash, 2 January 2027).
swift() {   # MAIN.swift FOLDER [OPTION...]: a program with @main is no main.swift, and one that says so has the keys of player.swift
  local main=$2/main.swift names="; typealias CommandLine = AppPart.CommandLine; typealias Bundle = AppPart.Bundle; func exit(_ code: Int32) -> Never { AppPart.leave(code) }"; local begin="$names; steady(); PageDrawing.runs = { $0() }"; local -a own; mkdir -p $2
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
