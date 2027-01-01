#!/bin/zsh
# Every setting has its explanation at its place: the rows of PianoTraining/Rows.swift are not compiled without one, or a `nil`, and no page goes round them.
cd ${0:h}/../PianoTraining
# What a style, a piece or a book is called, a remark, the words of a search and the numbers of pages are no settings; nor is the metronome or free tempo above the music, which is for the exercise at hand.
found=$(grep -nE '(^|[^A-Za-z0-9_.])(Stepper|Slider|ColorPicker|DatePicker|TextField) *[({]|SwiftUI\.(Toggle|Picker|Stepper)' *.swift | grep -v '^Rows.swift:' | grep -vE '^[^:]*:[0-9]+: *//|TextField\((entry|"(Name|Title|Title of the book|Composer|Book|Remarks|Words|Pages?|Who plays)")|SwiftUI\.Picker\("Beat", selection: Binding \{ now\.isFree \}')
[[ -z $found ]] && echo "ok   every setting stands in a row that has its explanation" || { echo "BAD  $found"; exit 1 }
python3 -I ../tools/check-settings.py $@
