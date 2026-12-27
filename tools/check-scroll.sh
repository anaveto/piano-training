#!/bin/zsh
# check-scroll.sh: builds the page of sight reading for this Mac and films it with tools/check-scroll.swift, as a small and a large iPad,
# upright and across. It needs the exercise files.
set -e
root=${0:A:h:h}; app=$root/PianoTraining; build=$(mktemp -d); trap 'rm -r $build' EXIT
# The page without what only an iPad has, and the shared stand-ins with the real clock.
{ print 'import CoreText\nimport SwiftUI'
  sed -n '/^struct SightReadingView/,$p' $app/SightReadingView.swift |
    sed -E '/navigationBarTitleDisplayMode/d; s/UIApplication.shared.isIdleTimerDisabled = (true|false)//'
  sed -n '/^enum Glyph/,$p' $app/Notation.swift; sed -n '/^\/\/\/ In a check-up nobody/,/^}/p' $app/SettingsView.swift; sed -n '/^func spoken/,/^}/p' $app/PracticeView.swift } > $build/Page.swift
sed '/^struct Drawing/d; /^extension Color/d; s/^enum Clock .*/enum Clock { static var now: Double { ProcessInfo.processInfo.systemUptime } }/' $root/tools/session/stubs.swift > $build/stubs.swift
# The page around the work, without the trainings that ask questions.
sed -E '/^extension .*\{\}$/d; /^extension (Trainer|ChordTrainer|Soloist)/,/^}/d; s/UIApplication.shared.isIdleTimerDisabled = (true|false)//' $app/Work.swift > $build/Work.swift
sed '/toolbarBackground/d' $app/Palette.swift > $build/Palette.swift
cp $root/tools/check-scroll.swift $build/main.swift
parts=(${(f)"$(grep -LE '@main|: View \{|: View, |^import (CoreMIDI|CoreBluetooth|UIKit|VisionKit|Vision|PhotosUI)|class (Player|Soloist)\b' $app/*.swift | grep -v Palette.swift)"} $app/{Guide,Reasons,WorkTime}.swift)
xcrun swiftc -Onone -swift-version 5 -target arm64-apple-macos15.0 -I $root/Verovio/include -L $root/Verovio/macosx -o $build/check-scroll $build/*.swift $root/tools/session/sim.swift $parts
ln -s $app/*.(bank|scores|leads|pieces|otf) $root/Verovio/data $build
# Three at a time.
for size in "744 1133" "1133 744" "1032 1376" "1376 1032"; do for kind in counted joined piece; do print $size $kind; done; done |
  xargs -L 1 -P 3 $build/check-scroll
