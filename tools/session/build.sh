#!/bin/zsh
# build.sh OUT MAIN.swift [-O]: a program that drives SightReader with a clock and a keyboard of its own, without the app's pages.
# The reader's own state is opened and its clock replaced in a copy; that of the trainings that ask questions is opened as well.
set -e
# The command line tools alone cannot build pages: they lack SwiftUI's macros.
export DEVELOPER_DIR=/Applications/Xcode-27.2.0.app/Contents/Developer
root=${0:A:h:h:h}; build=$(mktemp -d); trap 'rm -r $build' EXIT
sed -E 's/private\(set\) //; s/private //; s/AVAudioTime.seconds\(forHostTime: mach_absolute_time\(\)\)/Clock.now/' $root/PianoTraining/SightReader.swift > $build/SightReader.swift
for file in Trainer Asker EarTrainer; do sed -E 's/private\(set\) //; s/private //' $root/PianoTraining/$file.swift > $build/$file.swift; done
cp $2 $build/main.swift
# The time of a block, without its line on the page.
{ print 'import Foundation'; sed -n '/^struct WorkTime/,/^}/p' $root/PianoTraining/WorkTime.swift } > $build/WorkTime.swift
# What is kept of the scores that came in, without their pages.
{ print 'import Foundation'; sed -n '/^struct Taken/,/^}/p' $root/PianoTraining/Originals.swift } > $build/Taken.swift
# What a trainer has to offer, without the page around it.
sed '/^extension EnvironmentValues/,$d' $root/PianoTraining/Work.swift > $build/Engines.swift
# The guide's words, without its buttons: the views need SwiftUI's macros.
sed -e '/^struct AboutButton/,$d' -e '1s/^import SwiftUI$/import Foundation/' $root/PianoTraining/Guide.swift > $build/Guide.swift
# Everything without a page of its own and without what only an iPad has.
<<<<<<< HEAD
app=(${(f)"$(grep -LE '@main|Settings\.load\(\)|: (View|OpenPage) \{|: View, |^import (CoreMIDI|CoreBluetooth|UIKit|VisionKit|Vision|PhotosUI)|class (Player|SightReader|Trainer|Asker|EarTrainer)\b' $root/PianoTraining/*.swift)"})
xcrun swiftc -j 4 -Onone -swift-version 5 -target arm64-apple-macos15.0 -I $root/Verovio/include -L $root/Verovio/macosx -o $1 $build/main.swift $root/tools/session/*.swift $build/{SightReader,Trainer,Asker,EarTrainer,WorkTime,Taken,Engines,Guide}.swift $app
=======
app=(${(f)"$(grep -LE '@main|Settings\.load\(\)|: (View|OpenPage) \{|: View, |^import (CoreMIDI|CoreBluetooth|UIKit|VisionKit|Vision|PhotosUI)|class (Player|SightReader|Trainer|Asker|EarTrainer)\b' $root/PianoTraining/*.swift)"} $root/PianoTraining/Guide.swift)
xcrun swiftc -j 4 ${3:--Onone} -swift-version 5 -target arm64-apple-macos15.0 -I $root/Verovio/include -L $root/Verovio/macosx -o $1 $build/main.swift $root/tools/session/*.swift $build/{SightReader,Trainer,Asker,EarTrainer,WorkTime,Taken,Engines}.swift $app
>>>>>>> origin/main
