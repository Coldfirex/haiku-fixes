#!/bin/bash
# mccombo.sh <binary> <input>: which format / codec combinations work
B=$1; IN=$2; cd ~/mct
try() { timeout 120 bash mcrun.sh "$B" combo -f "$1" -a "$2" -v "$3" -- "$IN" 2>&1 | grep -E "status after|out: |WARN" | sed "s|^|[$1 / $2 / $3] |"; }
try "AVI (Audio Video Interleaved)" "Free Lossless Audio Codec (FLAC)" "MPEG-4 video"
try "AVI (Audio Video Interleaved)" "Dolby Digital (AC-3)" "MPEG-4 video"
try "Matroska movie" "Raw audio" "MPEG-4 video"
try "Matroska movie" "Advanced Audio Coding (AAC)" "MPEG-4 video"
try "Matroska movie" "Dolby Digital (AC-3)" "MPEG-4 video"
try "Matroska movie" "Free Lossless Audio Codec (FLAC)" "No video"
try "WAV Format" "Raw audio" "No video"
