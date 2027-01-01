#!/bin/zsh
# Fetches the network that writes down the notes of piano sound into PianoTraining/ (75 MB).   make.sh
# It is the one of Qiuqiang Kong and others (https://zenodo.org/records/4034264, CC BY 4.0) in the CoreML form of Harmonia (MIT).
set -euo pipefail
root="${0:A:h:h:h}"; out="$root/PianoTraining/Transcriber.mlpackage"; commit=f1d6a31042cde4866e058ed95038b1312b89c6c4
[[ -e "$out" ]] && exit 0
work="$(mktemp -d)"; curl -fsSL -o "$work/harmonia.tar.gz" "https://github.com/SimonChen026/Harmonia/archive/$commit.tar.gz"
tar -xzf "$work/harmonia.tar.gz" -C "$work" "Harmonia-$commit/app/Sources/HarmoniaTranscriber.mlpackage"
mv "$work/Harmonia-$commit/app/Sources/HarmoniaTranscriber.mlpackage" "$out"
