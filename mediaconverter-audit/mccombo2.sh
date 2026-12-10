#!/bin/bash
# mccombo2.sh <binary> <input>: audio-only format / codec combinations
B=$1; IN=$2; cd ~/mct
try() { timeout 120 bash mcrun.sh "$B" combo -f "$1" -a "$2" -v "No video" -- "$IN" 2>&1 | grep -E "status after|out: |WARN|log:" | sed "s|^|[$1 / $2] |"; }
try "WAV Format" "Raw audio"
try "Matroska movie" "Free Lossless Audio Codec (FLAC)"
try "Matroska movie" "Raw audio"
try "Matroska movie" "Dolby Digital (AC-3)"
try "AVI (Audio Video Interleaved)" "Free Lossless Audio Codec (FLAC)"
