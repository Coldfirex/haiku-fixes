#!/bin/bash
# mconce.sh <tag>...: batch of 3 files; (dir) output folder removed before converting, (multi) 3 multi-track files.
# Counts MediaConverter's windows afterwards: main window + alerts still open.
cd ~/mct
for f in 1 2 3; do cp -n ~/mpmedia/twovideo.mkv ~/mct/tv$f.mkv; cp -n ~/mct/v100.mkv ~/mct/va$f.mkv; done
for t in "$@"; do
	for c in dir multi; do
		if [ $c = dir ]; then
			timeout 300 bash mcrun.sh ~/mct/bin/MediaConverter_$t once-dir -f "Matroska movie" -v "MPEG-4 video" -T 120 -k -B 'rm -rf $R' -- ~/mct/va1.mkv ~/mct/va2.mkv ~/mct/va3.mkv | grep -E "status" | tail -1
		else
			timeout 300 bash mcrun.sh ~/mct/bin/MediaConverter_$t once-multi -f "Matroska movie" -v "MPEG-4 video" -T 120 -k -- ~/mct/tv1.mkv ~/mct/tv2.mkv ~/mct/tv3.mkv | grep -E "status" | tail -1
		fi
		n=$(timeout 5 hey -o MediaConverter count Window 2>/dev/null)
		titles=""; for i in $(seq 1 $((n-1))); do titles="$titles[$(timeout 5 hey -o MediaConverter get Title of Window $i 2>&1)]"; done
		echo "  $t $c: windows=$n alerts:$titles"
		timeout 5 hey MediaConverter quit > /dev/null 2>&1; sleep 2
		for p in $(ps | grep -E "^/boot/home/mct/bin/[M]ediaConverter" | awk '{print $(NF-3)}'); do kill -9 $p; done
		rm -f /boot/home/va[123]*.mkv*
	done
done
