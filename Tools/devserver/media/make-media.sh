#!/usr/bin/env bash
# Rebuilds the test media in this folder: ten 6-second segments cut from one
# continuous 60-second clip (so the on-screen seconds counter runs through all
# ten), plus the two pictures. Needs ffmpeg with libx264.
set -euo pipefail
out=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d)

ffmpeg -hide_banner -loglevel error -y \
  -f lavfi -i "testsrc=size=320x180:rate=15:duration=60" \
  -f lavfi -i "sine=frequency=440:sample_rate=22050:duration=60" \
  -af volume=0.05 \
  -c:v libx264 -profile:v baseline -level 3.0 -pix_fmt yuv420p -preset veryslow -crf 34 \
  -g 90 -keyint_min 90 -sc_threshold 0 -c:a aac -b:a 16k -ac 1 \
  -f hls -hls_time 6 -hls_playlist_type vod -hls_segment_type mpegts \
  -hls_flags independent_segments -hls_segment_filename "$out/seg%d.ts" "$tmp/clip.m3u8"

for size in wide:1920x1080 small:640x360; do
  ffmpeg -hide_banner -loglevel error -y -f lavfi -i "testsrc2=size=${size#*:}" \
    -frames:v 1 -q:v 10 "$out/${size%%:*}.jpg"
done
