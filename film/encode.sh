#!/usr/bin/env bash
# Both editions are encoded directly from Bloodshot's RGB + PCM master.
set -euo pipefail
cd "$(dirname "$0")/out"
in=announcement.rgb.mov
base=blood-ruby-${VERSION:-$(python3 -c 'import json;print(json.load(open("../../results/single.json"))["versions"]["blood-ruby"].split()[1])')}
video='scale=out_color_matrix=bt709:out_range=tv:flags=spline+accurate_rnd,format=yuv420p,noise=c0s=2:c0f=t+u,fade=t=out:start_frame=2382:nb_frames=17'
args=(-v error -nostdin -y -i "$in" -map 0:v:0 -vf "$video" -pix_fmt yuv420p
      -c:v libx264 -preset slow -tune film -profile:v high -level:v 4.2
      -color_primaries bt709 -color_trc bt709 -colorspace bt709 -color_range tv
      -threads 6 -g 120 -force_key_frames '0,2,4,8,12,16,20,24,28,32,36')
audio=(-map 0:a:0 -c:a aac -b:a 192k -ar 48000 -movflags +faststart+write_colr
       -metadata title="blood-ruby / A Ruby interpreter written in Blood" -metadata artist=Spaceghost)
# Allow the original to retain the grain texture. Give the streaming cut a
# 25 MiB ceiling, including audio and the fast-start MP4 index.
ffmpeg "${args[@]}" -crf 16 "${audio[@]}" "$base-hq.mp4"
delivery=(-b:v 4350k -maxrate:v 8800k -bufsize:v 13200k -passlogfile print)
ffmpeg "${args[@]}" "${delivery[@]}" -an -pass 1 -f null -
ffmpeg "${args[@]}" "${delivery[@]}" -pass 2 "${audio[@]}" "$base.mp4"
[[ $(wc -c < "$base.mp4") -lt 26214400 ]]
ffmpeg -v error -nostdin -y -ss 5.85 -i "$base-hq.mp4" -frames:v 1 -q:v 2 -update 1 poster.jpg
for movie in "$base-hq.mp4" "$base.mp4"; do
  ffprobe -v error -show_streams -of json "$movie" | python3 -c '
import json,sys
v,a=json.load(sys.stdin)["streams"]
assert (v["codec_name"],v["width"],v["height"],v["pix_fmt"])==("h264",1920,1080,"yuv420p")
assert (int(v["nb_frames"]),v["avg_frame_rate"],v["color_space"])==(2400,"60/1","bt709")
assert a["codec_name"]=="aac" and int(a["sample_rate"])==48000 and a["channels"]==2
assert abs(float(a["duration"])-40)<0.025 and float(v["duration"])==40'
  ffmpeg -v error -xerror -nostdin -i "$movie" -f null -
done
sha256sum "$base-hq.mp4" "$base.mp4" announcement.vtt announcement.json > film-SHA256SUMS
cat film-SHA256SUMS
