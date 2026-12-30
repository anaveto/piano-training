#!/bin/zsh
# Makes the pictures of README.md anew from the page tests and checks the page; docs/release.md says when.
#   release-page.sh [OUTPUT_DIR...]     those of test.sh; of several with the same test the last one counts
# Needs ImageMagick. A picture whose test is not there stays as it is.
set -u
export DEVELOPER_DIR=/Applications/Xcode-27.2.0.app/Contents/Developer
results=("${@:A}"); cd "${0:A:h}/.."; new="$(mktemp -d)"

while IFS='|' read -r picture test name; do
  result=""; for out in $results; do [[ -d "$out/$test.xcresult" ]] && result="$out/$test.xcresult"; done
  [[ -n "$result" ]] || { (( $# )) && print "$picture.png stays: no $test"; continue; }
  [[ -d "$new/$test" ]] || xcrun xcresulttool export attachments --path "$result" --output-path "$new/$test" > /dev/null
  file="$(python3 -I -c 'import json, sys
print(next((a["exportedFileName"] for t in json.load(open(sys.argv[1])) for a in t["attachments"] if a["suggestedHumanReadableName"].split("_0_")[0] == sys.argv[2]), ""))' "$new/$test/manifest.json" "$name")"
  [[ -n "$file" ]] || { print "$picture.png stays: $test has no picture \"$name\""; continue; }
  # A page on its side comes upright; 128 colors are enough for the app's pages.
  if [[ "$name" == *"on its side" ]]; then turn=(-rotate "-90<"); else turn=(); fi
  magick "$new/$test/$file" $turn -resize 1200x -colors 128 -strip "PNG8:docs/pictures/$picture.png" && print "$picture.png from $result"
done <<'END'
home|PageTests.NumbersTests|home
sight-reading|PageTests.PicturesTests|sight-reading
question|PageTests.PicturesTests|question
technique|PageTests.PicturesTests|technique
statistics|PageTests.NumbersTests|statistics
repertoire|PageTests.RepertoirePageTests|learning
print|PageTests.RepertoirePageTests|print
END

python3 -I - <<'PY'
import glob, os, re
for page in ["README.md"] + sorted(glob.glob("docs/*.md")):
    text = open(page).read()
    for link in re.findall(r"\]\(([^)\s]+)\)", text):
        if not link.startswith("http"):
            path, _, place = link.partition("#"); path = os.path.join(os.path.dirname(page), path) if path else page
            heads = [re.sub(r"[^\w\- ]", "", h).strip().lower().replace(" ", "-") for h in re.findall(r"^#+ (.*)$", open(path).read(), re.M)] if path.endswith(".md") and os.path.exists(path) else []
            if not os.path.exists(path) or place and place not in heads: print(f"{page}: {link} leads nowhere")
    if page == "README.md": print(len(re.findall(r"\S*\w\S*", re.sub(r"!\[[^]]*\]|\]\([^)]*\)", " ", text.split("## For builders")[0]))), "words before the part for builders, descriptions of pictures left out")
for picture in glob.glob("docs/pictures/*.png"):
    if os.path.getsize(picture) > 300_000: print(f"{picture}: {os.path.getsize(picture) // 1000} kB, more than 300")
PY
