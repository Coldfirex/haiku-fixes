#!/bin/bash
# mcq.sh <input> <tag>...: output size per video quality slider value, Matroska / MPEG-4, per build
IN=$1; shift; cd ~/mct
for t in "$@"; do
	line="$t:"
	for q in 1 5 10 20 30 50 75 100; do
		timeout 300 bash mcrun.sh ~/mct/bin/MediaConverter_$t qs -f "Matroska movie" -v "MPEG-4 video" -q $q -- "$IN" > /tmp/qs.txt 2>&1
		size=$(grep -o "out: [^:]*: [0-9]* bytes" /tmp/qs.txt | head -1 | grep -o "[0-9]* bytes" | grep -o "[0-9]*")
		line="$line q$q=$size"
	done
	echo "$line"
done
