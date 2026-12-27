#!/usr/bin/env bash
# Run this in the Bloodshot checkout. Keep the high precision RGB signal
# through the print pass and convert to Rec. 709 just once.
set -euo pipefail
src=${1:-$(cd "$(dirname "$0")" && pwd)}
cd "${BLOODSHOT:-.}"
dir=target
cc -std=c11 -O3 -Wall -Wextra -Werror "$src/press.c" -o "$dir/press"
ff=(ffmpeg -hide_banner -nostats -nostdin -loglevel error -y)
raw=(-pixel_format rgb24 -video_size 1920x1080 -framerate 60 -f rawvideo -i -)
for pair in 0:activesupport 609:engines; do
    name=${pair#*:}
    "${ff[@]}" -i "$dir/still-${pair%:*}.png" -pix_fmt rgb24 -f rawvideo - |
        "$dir/press" |
        "${ff[@]}" "${raw[@]}" -frames:v 1 "$dir/$name.png" -frames:v 1 -q:v 2 -pix_fmt yuvj444p "$dir/$name.jpg"
done
"${ff[@]}" -i "$dir/card.rgb.mov" -map 0:v:0 -pix_fmt rgb24 -f rawvideo - |
    "$dir/press" |
    "${ff[@]}" "${raw[@]}" -i "$dir/card.rgb.mov" -map 0:v -map 1:a:0 \
        -vf 'scale=out_color_matrix=bt709:out_range=tv:flags=spline+accurate_rnd,format=yuv420p' \
        -c:v libx264 -profile:v high -level:v 4.2 -preset medium -threads:v 4 \
        -crf 16 -maxrate 10700k -bufsize 12400k -g 120 -bf 2 -force_key_frames 0,4,8,12 \
        -color_primaries bt709 -color_trc bt709 -colorspace bt709 -c:a aac -b:a 192k -ar 48000 \
        -movflags +faststart+write_colr -metadata title="blood-ruby / ActiveSupport" -metadata artist=Spaceghost \
        "$dir/activesupport.mp4"
ffprobe -v error -show_streams -show_format -of json "$dir/activesupport.mp4" >"$dir/av-check.json"
python3 - "$dir/av-check.json" <<'PY'
import json, sys
info = json.load(open(sys.argv[1]))
v,a = info["streams"]
assert (v["codec_name"], v["width"], v["height"], v["pix_fmt"]) == ("h264", 1920, 1080, "yuv420p")
assert int(v["nb_frames"]) == 960 and v["avg_frame_rate"] == "60/1"
assert (a["codec_name"], a["channels"], int(a["sample_rate"])) == ("aac", 2, 48000)
assert all(abs(float(t["duration"]) - 16) < 0.025 for t in (v,a))
assert int(info["format"]["size"]) < 25 * 1024 * 1024
PY
"${ff[@]}" -xerror -i "$dir/activesupport.mp4" -f null -
ls -lh "$dir"/{activesupport.{jpg,png,mp4},engines.jpg}
