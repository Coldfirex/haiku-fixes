#!/bin/sh
# aestress-hdr.sh <build dir>: stress codec header data (#18233). Test plugin installed, LIBRARY_PATH set
# to <build dir>/lib by the caller. 600 s FLAC and AAC in Matroska (with 15000 MPEG-4 frames), FLAC in Ogg;
# 200 short AAC-in-Matroska + FLAC-in-Ogg encodes; MediaConverter AAC at audio quality 10/100;
# compatibility: new libmedia with the system plugin; syslog crash lines.
cd ~/mct/aenc || exit 1
G=$HOME/mct/mcgen; B=$1
rm -rf stressh; mkdir stressh
c0=$(grep -c -i "debug_server\|crashed\|vm_soft_fault" /var/log/syslog)
for c in "mkv FLAC 15000" "mkv AAC 15000" "ogg FLAC 0"; do
	set -- $c; o=stressh/long-$2-$3.$1
	t0=$(date +%s); $G $o $1 $3 25 600 MPEG-4 $2 2>&1 | grep -v "Qavg\|frames left" | tail -1; t1=$(date +%s)
	echo "  write $(($t1-$t0)) s, $(stat -c %s $o) bytes"; ./mcachk $o 2>&1 | grep -iv "readframes\|chunk"
	[ $3 -gt 0 ] && ~/mct/mcprobe $o 2>&1 | grep "track 0"
done
bad=0
for i in $(seq 1 200); do
	$G stressh/s.mkv mkv 0 25 2 x AAC > /dev/null 2>&1 || bad=$((bad+1))
	$G stressh/s.ogg ogg 0 25 2 x FLAC > /dev/null 2>&1 || bad=$((bad+1))
done
echo "200 x 2 short encodes: $bad failures; last AAC: $(./mcachk stressh/s.mkv 2>&1 | grep ch0)"
cd ~/mct
for q in 10 100; do
	bash mcrun.sh ~/mct/bin/MediaConverter_all hdr-q$q -f "Matroska movie" -v "MPEG-4 video" -a "Advanced Audio Coding (AAC)" -Q $q -- ~/mpmedia/twoaudio.mkv 2>&1 | grep "out:.*bytes"
done
echo "--- compatibility: new libmedia, system plugin"
P=~/config/non-packaged/add-ons/media/plugins; mv $P/ffmpeg /tmp/ffmpeg.test
$G /tmp/c1.mkv mkv 50 25 0 MPEG-4 2>&1 | tail -1; ~/mct/mcprobe /tmp/c1.mkv 2>&1 | grep "track 0" | cut -c1-90
$G /tmp/c2.wav wav 0 25 2 x "Raw audio" 2>&1 | tail -1
mv /tmp/ffmpeg.test $P/ffmpeg
c1=$(grep -c -i "debug_server\|crashed\|vm_soft_fault" /var/log/syslog)
echo "crash lines in syslog: before $c0, after $c1"
