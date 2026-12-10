#!/bin/bash
# mcbufprobe.sh: run MediaConverter_bufprobe (main + PROBE prints) on audio/video inputs, show buffer sizes
cd ~/mct; B=~/mct/bin/MediaConverter_bufprobe
p() { echo "== $*"; timeout 200 bash mcrun.sh $B bp "$@" 2>&1 | grep -E "PROBE|status after" | sed 's/^ *log: *[0-9]* //'; }
p -f "Matroska movie" -a "Free Lossless Audio Codec (FLAC)" -v "No video" -- ~/mpmedia/twoaudio.mkv
p -f "Matroska movie" -a "Dolby Digital (AC-3)" -v "No video" -- ~/mpmedia/twoaudio.mkv
p -f "Matroska movie" -a "Raw audio" -v "No video" -- ~/mpmedia/twoaudio.mkv
p -f "WAV Format" -a "Raw audio" -v "No video" -- ~/mct/a10.wav
p -f "Matroska movie" -a "Free Lossless Audio Codec (FLAC)" -v "No video" -- ~/mct/a10.wav
p -f "Matroska movie" -a "Dolby Digital (AC-3)" -v "No video" -- ~/mct/a10.wav
for f in ~/mct/v100.mkv ~/mpmedia/twovideo.mkv ~/mpmedia/twoaudio.mkv ~/mpmedia/smallimg.mkv ~/mpmedia/bigimg.mkv; do
	p -f "Matroska movie" -v "MPEG-4 video" -- $f
	p -f "Matroska movie" -v "Theora video" -- $f
done
