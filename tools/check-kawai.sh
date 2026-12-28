#!/bin/zsh
# check-kawai.sh: the sign-in to a Kawai piano for its metronome and voice (Kawai.swift), against a piano by the rules of tools/check-kawai.swift.
set -e
root=${0:A:h:h}; app=$root/PianoTraining; build=$(mktemp -d); trap 'rm -r $build' EXIT
{ print 'import Foundation'; sed -n '/^private let packetSizes/p;/^func exclusiveWords/,/^}/p;/^func exclusiveMessages/,/^}/p' $app/Midi.swift; } > $build/Packets.swift
cp $app/Kawai.swift $build/; cp $root/tools/check-kawai.swift $build/main.swift
xcrun swiftc -swift-version 5 -target arm64-apple-macos15.0 -o $build/check-kawai $build/*.swift
$build/check-kawai
