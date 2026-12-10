#!/bin/sh
# aestress-ac3.sh: stress the sample format conversion (16-bit -> float planar for AC-3).
# Test plugin must be installed. 600 s AC-3 in WAV and in Matroska with 15000 MPEG-4 frames, checked with
# mcachk; 200 short AC-3 encodes; syslog crash lines.
cd ~/mct/aenc || exit 1
G=$HOME/mct/mcgen
rm -rf stress3; mkdir stress3
c0=$(grep -c -i "debug_server\|crashed\|vm_soft_fault" /var/log/syslog)
for c in "wav 0" "mkv 15000"; do
	set -- $c; o=stress3/long-$1-$2.$1
	t0=$(date +%s); $G $o $1 $2 25 600 MPEG-4 AC-3 2>&1 | tail -1; t1=$(date +%s)
	echo "  write $(($t1-$t0)) s, $(stat -c %s $o) bytes"; ./mcachk $o 2>&1 | grep -iv "readframes\|chunk"
done
bad=0
for i in $(seq 1 200); do
	$G stress3/s.wav wav 0 25 2 x AC-3 > /dev/null 2>&1 || bad=$((bad+1))
done
echo "200 short AC-3 encodes: $bad failures; last: $(./mcachk stress3/s.wav 2>&1 | grep ch0)"
c1=$(grep -c -i "debug_server\|crashed\|vm_soft_fault" /var/log/syslog)
echo "crash lines in syslog: before $c0, after $c1"
