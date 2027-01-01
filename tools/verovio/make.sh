#!/bin/zsh
# Builds Verovio (https://www.verovio.org, LGPL-3.0), which engraves the sheet music in the app, as a static library for the
# iPad, its simulator and the Mac.   make.sh [FOLDER]     into Verovio/ beside this repository's project file; about 2 minutes.
set -euo pipefail
version=6.5.0
here="${0:A:h}"; out="${1:-$here/../../Verovio}"; mkdir -p "$out"; out="${out:A}"
work="${VEROVIO_SOURCE:-$(mktemp -d)/verovio}"
[[ -d "$work" ]] || git -c advice.detachedHead=false clone -q --depth 1 --branch "version-$version" https://github.com/rism-digital/verovio.git "$work"
cd "$work"
# Changes of clef in 6.5.0: each belongs to the voice of the note after it, which was set for the first ones of the piece in place of the last ones; it stands
# before the grace notes at its time, not after them; a note that crosses to the other staff stands there under the clef of its time; silence in a voice is timed from the beginning
# of the bar; a tremolo has no time of its own beside that of its notes; a voice that ends before a clef is silent up to it; and clefs go in by time, whichever voice
# they were written with. It goes into a voice in which something begins or ends at its time: a longer note, a whole-bar rest or a voice that crosses over from the other
# staff would push it to another place, or lose it. A clef that begins a bar stands at the end of the bar before, however long that is, and silence before a clef is exact.
# The times of a bar are counted in the units (<divisions>) of that bar, not in those of the last one: a file may change them. A clef for a staff that is not there ended the program; it is passed over.
git apply --reverse --check "$here/clefs.patch" 2>/dev/null || git apply "$here/clefs.patch"
# The star of a pedal stands before the next "Ped." of its staff and after its own, and signs that follow each other closely push the notes apart; 6.5.0 sets each
# below its note, one on top of the other, and the last star of a line beyond its end. A pedal line of MusicXML begins with "Ped." where the file says so, and has no hook
# where it "resumes" or is "discontinued". The end of a pedal is drawn as its beginning is, a line or "Ped.", whatever the file says of the end; 6.5.0 sets each end a tenth of a beat
# early and leaves out a line that is shorter than that; and after "Ped." there is room for the end of its line, as there is for a star.
git apply --reverse --check "$here/pedals.patch" 2>/dev/null || git apply "$here/pedals.patch"
# A group inside another, as Verovio has it since 6.5.0 (its change 4692): the time of both, a number and a bracket for each.
git apply --reverse --check "$here/nested.patch" 2>/dev/null || git apply "$here/nested.patch"
# A bracket stands at the staff that the file gives it, with a number in the middle of its line: one over a group that goes over a bar line.
git apply --reverse --check "$here/brackets.patch" 2>/dev/null || git apply "$here/brackets.patch"
common=(-O2 -w -fvisibility=hidden -DBROTLI_STATIC -DHB_LEAN -DHB_MINI -DHB_OPTIMIZE_SIZE_MORE '-DHB_CONFIG_OVERRIDE_H="verovio-hb-config.h"'
  -DNO_HUMDRUM_SUPPORT -DNO_ABC_SUPPORT -DNO_PAE_SUPPORT -DNO_GABC_SUPPORT -DNO_DARMS_SUPPORT -DNO_MXL_SUPPORT -DNO_EDIT_SUPPORT -DNO_RUNTIME)
for folder in include include/{hum,utf8,vrv} libmei/{dist,addons} external/{crc,json,midifile/include,miniz-cpp,pugixml/src,tuning-library/include,harfbuzz/src,woff2/include,woff2/src,brotli/c/include}; do common+=(-I "$PWD/$folder"); done
sources=(src/*.cpp libmei/dist/*.cpp libmei/addons/*.cpp tools/c_wrapper.cpp external/crc/crc.cpp external/midifile/src/*.cpp external/pugixml/src/pugixml.cpp external/harfbuzz/src/verovio-harfbuzz.cc external/woff2/src/verovio-woff2.cc external/brotli/c/verovio-brotli.c)
for place in iphoneos:arm64-apple-ios18.0 iphonesimulator:arm64-apple-ios18.0-simulator macosx:arm64-apple-macos15.0; do
  sdk="${place%%:*}"; objects="$work/build-$sdk"; mkdir -p "$objects" "$out/$sdk"
  export SDKROOT="$(xcrun --sdk $sdk --show-sdk-path)"
  print -l $sources | xargs -P "${JOBS:-6}" -I{} zsh -c 'o="$1/${2//\//_}.o"; [[ -e "$o" ]] && exit 0; shift 2; x=(-std=c++23); [[ "$1" == *.c ]] && x=(); xcrun clang -c $x -target "$2" "${@:3}" "$1" -o "$o"' _ "$objects" {} {} "${place#*:}" $common
  rm -f "$out/$sdk/libverovio.a"; xcrun libtool -static -no_warning_for_no_symbols -o "$out/$sdk/libverovio.a" "$objects"/*.o
done
mkdir -p "$out/include"; cp tools/c_wrapper.h "$out/include/verovio.h"
sed -i '' '1i\
#include <stdbool.h>
' "$out/include/verovio.h"
print 'module Verovio {\n    header "verovio.h"\n    link "verovio"\n    link "c++"\n    export *\n}' > "$out/include/module.modulemap"
cp COPYING.LESSER "$out/"
# What it reads: the measures and signs of the music fonts, and a font for words.
mkdir -p "$out/data/fonts"; cp data/fonts/{Bravura,Leipzig}{.woff2,_metadata.json} data/fonts/Tinos-{Regular,Italic,Bold,BoldItalic}.woff2 data/fonts/Tinos-{OFL.txt,METADATA.pb} "$out/data/fonts/"
ls -la "$out"/*/libverovio.a
