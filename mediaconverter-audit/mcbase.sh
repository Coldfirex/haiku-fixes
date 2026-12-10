#!/bin/bash
# mcbase.sh <binary> <tag>: the MediaConverter test cases, one after the other.
B=$1; T=$2; cd ~/mct
run() { timeout ${RUNT:-400} bash mcrun.sh "$B" "$T-$@"; echo; }
MK='-f Matroska movie'
V='-v MPEG-4 video'
# 3: quality slider (output size by quality)
run q-untouched -f "Matroska movie" -v "MPEG-4 video" -- ~/mct/v100.mkv
run q10  -f "Matroska movie" -v "MPEG-4 video" -q 10 -- ~/mct/v100.mkv
run q50  -f "Matroska movie" -v "MPEG-4 video" -q 50 -- ~/mct/v100.mkv
run q100 -f "Matroska movie" -v "MPEG-4 video" -q 100 -- ~/mct/v100.mkv
# 2: trim of the selected file applied to the whole batch
run batch-sel -f "Matroska movie" -v "MPEG-4 video" -s 0 -- ~/mct/v100.mkv ~/mpmedia/twoaudio.mkv
# 6: selected file, prefilled start/end: tail lost?
run sel-full -f "Matroska movie" -v "MPEG-4 video" -s 0 -- ~/mct/v100.mkv
# explicit trim 1000-3000 ms
run trim -f "Matroska movie" -v "MPEG-4 video" -s 0 -S 1000 -E 3000 -- ~/mct/v100.mkv
# audio + video, multi-track
run av -f "Matroska movie" -v "MPEG-4 video" -a "Free Lossless Audio Codec (FLAC)" -- ~/mpmedia/twoaudio.mkv
# 9: cancel
run cancel -f "Matroska movie" -v "MPEG-4 video" -c 1 -- ~/mct/v9000.mkv
run multi -f "Matroska movie" -v "MPEG-4 video" -- ~/mpmedia/twovideo.mkv
# 1: reselect the file that is being converted
run info-race -f "Matroska movie" -v "MPEG-4 video" -A 'for k in 1 2 3 4 5 6 7 8; do H set Selection 1 $LIST to true > /dev/null; sleep 0.3; H set Selection 0 $LIST to true > /dev/null; sleep 0.3; done' -- ~/mct/v9000.mkv ~/mct/v100.mkv
# 8: default settings (no menu changes)
run defaults -- ~/mct/v100.mkv
# 5/9: audio write fails (ffmpeg encoder): reported? output removed?
run audio-fail -f "WAV Format" -a "Raw audio" -v "No video" -- ~/mct/a10.wav
# 10: name clash with the input itself
run name-clash -f "Matroska movie" -v "MPEG-4 video" -- ~/mct/v100.mkv
# 0004: add files from a read-only folder (no -f: just count alerts while adding)
# 10 (output-name): a dot file and a name with two dots
run name-dots -f "Matroska movie" -v "MPEG-4 video" -- ~/mct/.hid ~/mct/clip.v2.mkv
