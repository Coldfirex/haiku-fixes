#!/bin/sh
# aestress-drain.sh: x86_64 drain stress (test plugin + LIBRARY_PATH set by caller). 600 s AC-3/AAC/FLAC in
# Matroska with 15000 MPEG-4 frames; 300 short encodes of random length (0.05..5 s) per codec, frame count
# checked against the input (AC-3/AAC: >= input; FLAC: whole 4608 blocks, the reader drops the short last one);
# MediaConverter conversions; syslog crash lines.
cd ~/mct/aenc || exit 1
G=$HOME/mct/mcgen; rm -rf sd; mkdir sd
c0=$(grep -c -i "debug_server\|crashed\|vm_soft_fault" /var/log/syslog)
for a in AC-3 AAC FLAC; do
	$G sd/long-$a.mkv mkv 15000 25 600 MPEG-4 $a 2>&1 | grep -v "Qavg\|frames left\|Flush: Operation not supported" | tail -1
	./mcachk sd/long-$a.mkv 2>&1 | grep -iv "readframes\|chunk" | head -2; ~/mct/mcprobe sd/long-$a.mkv 2>&1 | grep "track 0" | cut -c1-110
done
for a in AC-3 AAC FLAC; do
	bad=0; short=0; i=0
	while [ $i -lt 300 ]; do
		i=$((i+1)); ms=$(( ($(od -An -N2 -tu2 /dev/urandom) % 4950) + 50 )); s=$(echo "$ms" | awk '{printf "%.3f", $1/1000}')
		$G sd/s.mkv mkv 0 25 $s x $a > /dev/null 2>&1 || { bad=$((bad+1)); continue; }
		n=$(./mcachk sd/s.mkv 2>&1 | grep "track 0" | sed 's/.*track 0, \([0-9]*\) frames.*/\1/'); want=$(( ms * 441 / 10 ))
		case $a in FLAC) [ -n "$n" ] && [ $n -eq $(( want / 4608 * 4608 )) ] || short=$((short+1));;
		*) [ -n "$n" ] && [ $n -ge $want ] || short=$((short+1));; esac
	done
	echo "$a: 300 random-length encodes, $bad failed, $short with an unexpected frame count"
done
c1=$(grep -c -i "debug_server\|crashed\|vm_soft_fault" /var/log/syslog)
echo "crash lines in syslog: before $c0, after $c1"
