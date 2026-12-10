#!/bin/bash
# mcnight.sh: the follow-up runs on VM 108 after the main suite
cd ~/mct
cp v100.mkv .hid; cp v100.mkv clip.v2.mkv
B() { timeout 400 bash mcrun.sh ~/mct/bin/MediaConverter_$1 "$1-$2" "${@:3}"; echo; }
for t in main err name all; do
	B $t outdir-gone -f "Matroska movie" -v "MPEG-4 video" -T 60 -B 'rm -rf $R' -- ~/mct/v100.mkv
	B $t outdir-gone2 -f "Matroska movie" -v "MPEG-4 video" -T 120 -A 'rm -rf $R' -- ~/mct/v9000.mkv ~/mct/v100.mkv
	B $t name-dots -f "Matroska movie" -v "MPEG-4 video" -- ~/mct/.hid ~/mct/clip.v2.mkv
done > res-new.txt 2>&1
bash mcq.sh ~/mpmedia/twoaudio.mkv main q all > res-qsweep.txt 2>&1
sh mcbuild108.sh ~/mct/diffs/bufprobe.diff bufprobe > res-bufprobe.txt 2>&1
bash mcbufprobe.sh >> res-bufprobe.txt 2>&1
for t in main minor all; do bash mcro.sh ~/mct/bin/MediaConverter_$t $t; done > res-ro.txt 2>&1
for t in main minor; do timeout 200 bash mcrun.sh ~/mct/bin/MediaConverter_$t mk -f "Matroska movie" -v "MPEG-4 video" -k -- ~/mpmedia/twovideo.mkv | grep -E "status|alert"; echo "$t windows after: $(hey -o MediaConverter count Window) title 1: $(hey -o MediaConverter get Title of Window 1)"; hey MediaConverter quit > /dev/null 2>&1; sleep 2; done >> res-ro.txt 2>&1
echo night-done >> res-bufprobe.txt
