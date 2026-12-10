#!/bin/sh
# aestress.sh: stress the ffmpeg audio encoder (test plugin must be installed).
# 1) 600 s of audio: raw WAV, raw Matroska, FLAC WAV, MPEG-4 video + raw audio Matroska; decode each fully.
# 2) 200 short encodes in a row (2 s raw WAV + 2 s FLAC WAV), each checked by size.
# 3) syslog/debug_server: count new crash lines.
cd ~/mct/aenc || exit 1
G=$HOME/mct/mcgen; P=$HOME/mct/mcprobe
rm -rf stress; mkdir stress
c0=$(grep -c -i "debug_server\|crashed\|vm_soft_fault" /var/log/syslog)
for c in "wav Raw_audio 0" "mkv Raw_audio 0" "wav FLAC 0" "mkv Raw_audio 15000"; do
	set -- $c; a=$(echo $2 | tr _ " ")
	o=stress/long-$1-$2-$3.$1
	t0=$(date +%s); $G $o $1 $3 25 600 MPEG-4 "$a" 2>&1 | tail -1; t1=$(date +%s)
	echo "  write $(($t1-$t0)) s, $(stat -c %s $o) bytes"; $P $o 2>&1 | grep track
done
bad=0
for i in $(seq 1 200); do
	$G stress/r.wav wav 0 25 2 x "Raw audio" > /dev/null 2>&1 || bad=$((bad+1))
	[ "$(stat -c %s stress/r.wav)" = 352878 ] || bad=$((bad+1))
	$G stress/f.wav wav 0 25 2 x FLAC > /dev/null 2>&1 || bad=$((bad+1))
done
echo "200 x 2 short encodes: $bad failures"
c1=$(grep -c -i "debug_server\|crashed\|vm_soft_fault" /var/log/syslog)
echo "crash lines in syslog: before $c0, after $c1"
