#!/bin/zsh
# Builds the reader of photographed sheet music as a static library for the iPad and its simulator, into PhotoScore/ beside
# this repository's project file, and fetches homr's models into PianoTraining/ (160 MB).   make.sh
# Needs Rust 1.98 or newer with the targets aarch64-apple-ios and aarch64-apple-ios-sim.
set -euo pipefail
here="${0:A:h}"; root="${here:h:h}"; out="$root/PhotoScore"; target="${CARGO_TARGET_DIR:-$here/target}"
export IPHONEOS_DEPLOYMENT_TARGET=18.0 CARGO_TARGET_DIR="$target"
for place in iphoneos:aarch64-apple-ios iphonesimulator:aarch64-apple-ios-sim; do
  (cd "$here" && cargo ${RUST:+"+$RUST"} build --release --locked --lib --target "${place#*:}")
  mkdir -p "$out/${place%%:*}"; cp "$target/${place#*:}/release/libphoto.a" "$out/${place%%:*}/"
done
mkdir -p "$out/include"; cp "$here/photoscore.h" "$out/include/"
print 'module PhotoScore {\n    header "photoscore.h"\n    link "photo"\n    export *\n}' > "$out/include/module.modulemap"
cp "$here/LICENSE" "$out/"
from=https://github.com/liebharc/homr/releases/download/onnx_checkpoints
for model in segnet:segnet_308-3296ccd40960f90ca6ab9c035cca945675d30a0f staff_pieces:staff_pieces_h1-165e413e0edb2d8d2486e2bface8f345e6641ec9 staff_relations:staff_relations_pdmx2-cc40992a36690003f7ed2bebe197016f19242fa6 \
  encoder:encoder_pytorch_model_617-b37c78a93962ecd3b4d64c17c1e4e9452e695497 decoder:decoder_pytorch_model_617-b37c78a93962ecd3b4d64c17c1e4e9452e695497; do
  file="$root/PianoTraining/${model%%:*}.onnx"
  [[ -e "$file" ]] && continue
  work="$(mktemp -d)"; curl -fsSL -o "$work/model.zip" "$from/${model#*:}.zip"; unzip -q -d "$work" "$work/model.zip"; mv "$work/${model#*:}.onnx" "$file"
done
ls -la "$out"/*/libphoto.a "$root"/PianoTraining/*.onnx
