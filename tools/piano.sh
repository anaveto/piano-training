#!/bin/zsh
# piano.sh OUTPUT_DIR: builds the test piano (tools/fakepiano.swift) there, as tools/test.sh needs it. The app's part of it stays in build/part until a file of the app changes.
here="${0:A:h}"; mkdir -p "$1"
SDK=iphonesimulator PART="$here/../build/part" "$here/session/build.sh" "${1:A}/fakepiano" "$here/fakepiano.swift" -Onone \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$here/fakepiano.plist" || exit 1
