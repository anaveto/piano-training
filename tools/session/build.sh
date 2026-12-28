#!/bin/zsh
# build.sh OUT MAIN.swift: a program that drives SightReader with a clock and a keyboard of its own, without the app's pages.
# OPT=-O builds longer and runs faster. The reader's own state is opened and its clock replaced in a copy.
set -e
root=${0:A:h:h:h}; build=$(mktemp -d); trap 'rm -r $build' EXIT
sed -E 's/private\(set\) //; s/private //; s/AVAudioTime.seconds\(forHostTime: mach_absolute_time\(\)\)/Clock.now/' $root/PianoTraining/SightReader.swift > $build/SightReader.swift
cp $2 $build/main.swift
# The time of a block, without its line on the page.
{ print 'import Foundation'; sed -n '/^struct WorkTime/,/^}/p' $root/PianoTraining/WorkTime.swift } > $build/WorkTime.swift
# What a trainer has to offer, without the page around it.
sed '/^extension EnvironmentValues/,$d' $root/PianoTraining/Work.swift > $build/Engines.swift
# Everything without a page of its own and without what only an iPad has.
app=(${(f)"$(grep -LE '@main|: View \{|: View, |^import (CoreMIDI|CoreBluetooth|UIKit|VisionKit|Vision|PhotosUI|WebKit)|class (Player|SightReader)\b' $root/PianoTraining/*.swift)"} $root/PianoTraining/{ContentsPage,Guide}.swift)
xcrun swiftc ${=OPT:--Onone} -wmo -num-threads 6 -swift-version 5 -target arm64-apple-macos15.0 -I $root/Verovio/include -L $root/Verovio/macosx -o $1 $build/main.swift $root/tools/session/*.swift $build/{SightReader,WorkTime,Engines}.swift $app
