#!/bin/zsh
# Builds Verovio (https://www.verovio.org, LGPL-3.0), which engraves the sheet music in the app, as a static library for the
# iPad, its simulator and the Mac.   make.sh [FOLDER]     into Verovio/ beside this repository's project file; about 2 minutes.
set -euo pipefail
version=6.5.0
here="${0:A:h}"; out="${1:-$here/../../Verovio}"; mkdir -p "$out"; out="${out:A}"
work="${VEROVIO_SOURCE:-$(mktemp -d)/verovio}"
[[ -d "$work" ]] || git -c advice.detachedHead=false clone -q --depth 1 --branch "version-$version" https://github.com/rism-digital/verovio.git "$work"
cd "$work"
# Changes of clef in 6.5.0: each belongs to the voice of the note after it, which was set for the first ones of the piece in place of the last ones;
# and it stands before the grace notes at its time, not after them.
perl -0pi -e 's/auto it = m_clefChangeQueue\.begin\(\); it != endIt;/auto it = m_clefChangeQueue.end() - limit; it != m_clefChangeQueue.end();/;
  s/LayerElement \*layerElement = \(--end\)->second;/--end;\n                while ((end != start) && end->second->IsGraceNote()) --end;\n                LayerElement *layerElement = end->second;/' src/iomusxmlinput.cpp
grep -q 'm_clefChangeQueue.end() - limit' src/iomusxmlinput.cpp && grep -q 'end->second->IsGraceNote()' src/iomusxmlinput.cpp || { print "the changes of clef were not found"; exit 1 }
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
