#!/bin/zsh
# Prints every setting there is, with its place, its other names and the switch it needs, as JSON. The app is compiled for this Mac and ends before it has a window; it draws nothing, so the libraries for that stay open.
# list-settings.sh <file>, after a build for the simulator, whose files it reads (build/dd)
file=${1:a}; cd ${0:h}/..; out=build/list; mkdir -p $out
export DEVELOPER_DIR=/Applications/Xcode-27.2.0.app/Contents/Developer
sdk=$(xcrun --sdk macosx --show-sdk-path)
nice -n 20 xcrun -sdk macosx swiftc -swift-version 5 -O -wmo -module-name PianoTraining -target arm64-apple-ios18.0-macabi -Fsystem $sdk/System/iOSSupport/System/Library/Frameworks -I $sdk/System/iOSSupport/usr/lib/swift -L $sdk/System/iOSSupport/usr/lib/swift \
    -I Verovio/include -I PhotoScore/include -Xlinker -undefined -Xlinker dynamic_lookup PianoTraining/*.swift -o $out/list > $out.log 2>&1 || { grep -E "error:" $out.log | sort -u | cut -c1-240 | head -20; exit 1 }
app=(build/dd/Build/Products/*/PianoTraining.app(N))
for one in $app[1]/*(.); do [[ ${one:t} == (PianoTraining|Info.plist) ]] || ln -sf ${one:a} $out/; done
rm -f $file
$out/list -listSettings $file || exit 1
python3 -I -c 'import collections, json, sys
all = json.load(open(sys.argv[1])); twice = [i for i, n in collections.Counter(x["id"] for x in all).items() if n > 1]
print(f"{len(all)} entries, {len(twice)} places named twice"); print("\n".join(twice[:40]))' $file
