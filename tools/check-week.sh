#!/bin/zsh
# check-week.sh [FOLDER FOR THE PICTURES]: builds the week of the first page for this Mac and runs tools/check-week.swift on it.
set -e
root=${0:A:h:h}; app=$root/PianoTraining; build=$(mktemp -d); trap 'rm -r $build' EXIT
{ print 'import Charts\nimport SwiftUI'
  sed -n '/^\(private \)*struct BarPart/,/^}/p;/^struct Card/,/^}/p;/^struct HomeCard/,/^}/p;/^struct WeekView/,/^}/p;/^private extension View/,/^}/p' $app/PracticeView.swift |
    sed 's/SkillsPage(courses: courses)/Text("Skills")/; s/StatisticsPage(wrong: wrong, courses: courses)/Text("Statistics")/' } > $build/Week.swift
{ print 'import Foundation'; sed -n '/^enum Subject/,/^}/p;/^enum Category/,/^}/p;/^func spoken/,/^}/p' $app/Statistics.swift | sed 's/ || LeadBook.isThere//; s/ || Library.isThere//' } > $build/Subject.swift
sed '/navigationBar/s/, for: .navigationBar//' $app/Palette.swift > $build/Palette.swift
cp $root/tools/check-week.swift $build/main.swift
xcrun swiftc -swift-version 5 -target arm64-apple-macos15.0 -o $build/check-week $build/*.swift
$build/check-week $@
