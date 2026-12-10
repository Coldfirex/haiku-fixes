#!/bin/bash
# mcdir.sh <tag>...: output folder removed before converting; does the "Selected directory not found" alert block?
cd ~/mct
for t in "$@"; do
	echo "== $t"
	timeout 200 bash mcrun.sh ~/mct/bin/MediaConverter_$t dir -f "Matroska movie" -v "MPEG-4 video" -T 60 -k -B 'rm -rf $R' -- ~/mct/v100.mkv | grep -E "status|alert"
	echo "  windows after: $(hey -o MediaConverter count Window); title 1: $(hey -o MediaConverter get Title of Window 1 2>&1)"
	ls -la /boot/home | grep -E " v100" | sed 's/^/  in home: /'
	hey MediaConverter quit > /dev/null 2>&1; sleep 2
	for p in $(ps | grep -E "^/boot/home/mct/bin/[M]ediaConverter" | awk '{print $(NF-3)}'); do kill -9 $p; done
	rm -f /boot/home/v100*.mkv*
done
