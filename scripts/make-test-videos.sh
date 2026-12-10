#!/bin/bash
# Makes the gray H.264 test videos in Tests/VoiceoverCoreTests/Resources with ffmpeg and libx264.
#
# The tests copy these files, so they do not need a video encoder, and every run uses the same
# video samples.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
folder="${root}/Tests/VoiceoverCoreTests/Resources"
mkdir -p "${folder}"
for seconds in 1 2; do
	ffmpeg -v error -y -f lavfi -i "color=c=gray:s=64x64:r=10:d=${seconds}" \
		-c:v libx264 -pix_fmt yuv420p -map_metadata -1 -fflags +bitexact -flags:v +bitexact \
		-movflags +faststart "${folder}/gray-${seconds}s.mp4"
done
