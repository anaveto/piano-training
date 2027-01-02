#!/bin/zsh
# check-scroll.sh: builds the page of sight reading for this Mac and films it with tools/check-scroll.swift, as a small and a large iPad,
# upright and across. It needs the exercise files. With arguments only these films: check-scroll.sh "820 1180 slow"; `build` only builds it.
set -e
# The command line tools alone cannot build pages: they lack SwiftUI's macros.
export DEVELOPER_DIR=/Applications/Xcode-27.2.0.app/Contents/Developer
root=${0:A:h:h}; app=$root/PianoTraining; build=$(mktemp -d); trap 'rm -r $build' EXIT
# The page without its settings and what only an iPad has, and the shared stand-ins with the real clock.
{ print 'import CoreText\nimport SwiftUI'
  sed -n '/^struct SightReadingView/,$p' $app/SightReadingView.swift |
    sed -E '/^#(if !RULES|endif)$/d; /^struct .*: Rowed \{/,/^\}/d; /navigationBarTitleDisplayMode/d; s/UIApplication.shared.isIdleTimerDisabled = (true|false)//; s/@State private var reader/@State var reader/; s/^(struct SightReadingView): OpenPage/\1: View/; s/[.]topBarLeading/.navigation/'
  sed -n '/^private extension Clef/,$p' $app/Notation.swift; sed -n '/^struct LeaveButtons/,/^}/p; /^struct DoneButton/,/^}/p; /^struct TimingBar/,/^}/p' $app/SettingsView.swift | sed '/Store.shared/d'; sed -n '/^struct ScoreText/,/^}/p' $app/App.swift; sed -n '/^struct StopButton/,/^}/p' $app/WallView.swift; sed -n '/^struct ActButton/,/^}/p; /^struct VerdictPanel/,/^}/p' $app/NoticeView.swift } > $build/Page.swift
sed '/^struct Drawing/,/^}/d; /^extension Color/d' $root/tools/session/stubs.swift > $build/stubs.swift
# The page around the work, without the trainings that are not built here.
sed -E '/^struct .*: Rowed \{/,/^\}/d; /^private struct ActRow/,/^}/d; /^extension (ChordTrainer|Soloist)/,/^}/d; s/UIApplication.shared.isIdleTimerDisabled = (true|false)//' $app/Work.swift > $build/Work.swift
# A Mac has no keyboard on its screen and no text size of its own.
sed -E '/toolbarBackground/d; s/max\(1, UIFontMetrics.*\/ 100\)/1/; s/\[\(UIResponder.*, false\)\]/[(Notification.Name, Bool)]()/' $app/Palette.swift > $build/Palette.swift
cp $root/tools/check-scroll.swift $build/main.swift
parts=(${(f)"$(grep -LE '@main|Settings\.load\(\)|: (View|OpenPage) \{|: View, |^import (CoreMIDI|CoreBluetooth|UIKit|VisionKit|PhotosUI)|class (Player|PlayerRun|Midi|Soloist)\b' $app/*.swift | grep -vE '/(Palette|SoloLook|[A-Za-z]+Desk)[.]swift')"} $app/{Guide,Reasons,TurnSign,WayMarks,WorkTime}.swift)
xcrun swiftc -Onone -swift-version 5 -target arm64-apple-macos15.0 -I $root/Verovio/include -L $root/Verovio/macosx -o $build/check-scroll $build/*.swift $root/tools/session/{sim,start}.swift $parts
ln -s $app/*.(bank|scores|leads|pieces|otf) $root/Verovio/data $build
# Three at a time.
for size in "744 1133" "1133 744" "1032 1376" "1376 1032"; do for kind in counted joined piece; do print $size $kind; done; done > $build/films
for size in "820 1180" "1180 820"; do for kind in slow free rhythm technique leads harmony; do print $size $kind; done; done >> $build/films
[[ ${1:-} == build ]] && exit
[ $# -gt 0 ] && print -l "$@" > $build/films
< $build/films xargs -L 1 -P 3 $build/check-scroll
