#!/usr/bin/env bash
# Build the moving background from the interactive cut, with an offline lens
# and shutter. The system's libEGL and libGLESv2 provide the headless context.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p film/out
export WIDTH=${WIDTH:-1920} FPS=60 SAMPLES=${SAMPLES:-8}
size=${WIDTH}x$((WIDTH*9/16))
if [[ ${DEVICE:-0} != -1 ]]; then
  lib=$(ldconfig -p | awk '/libEGL.so.1 / && !found {print $NF; found=1}')
  "${CC:-cc}" -shared -fPIC -O2 film/device.c "$lib" -o film/out/device.so
fi
encode=(-c:v libx264 -preset veryfast -crf 14 -threads 4)
if [[ ${ENCODER:-} == nvenc ]]; then encode=(-c:v h264_nvenc -preset p4 -qp 13); fi
target=${1:-film/out/garnet.mp4}
node --experimental-ffi film/plate.mjs |
  ffmpeg -v error -y -f rawvideo -pixel_format rgba -s:v "$size" -framerate "$FPS" -i - \
    -an -vf 'vflip,scale=out_color_matrix=bt709:out_range=tv,format=yuv420p' \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
    "${encode[@]}" -g 12 -bf 0 -movflags +faststart "$target.part.mp4"
mv "$target.part.mp4" "$target"
