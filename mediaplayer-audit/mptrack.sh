#!/bin/bash
# mptrack.sh <MediaPlayer binary> [runs]: play test media and switch tracks with mpsend; after each step check that
# MediaPlayer is alive and answers scripting (a crash leaves the team stopped in the debugger, so it stops answering).
BIN=$1; RUNS=${2:-3}
R=/boot/home/ptest/run; mkdir -p $R; cp "$BIN" $R/MediaPlayer
M=/boot/home/mpmedia; SEND=/boot/home/ctest/mpsend
H() { timeout 4 hey "$@" 2>/dev/null; }
ok() { H MediaPlayer count PlaylistTrack of Window 0 | grep -q "result" && echo ok || echo DEAD; }
killmp() { for p in $(ps | grep -E "[p]test/run/MediaPlayer|[h]ey " | awk '{print $(NF-3)}'); do kill -9 $p; done 2>/dev/null; sleep 1; }
# case: file, then a sequence of message codes (hex) sent 3 s apart
run() {
	name=$1; file=$2; shift 2
	for r in $(seq $RUNS); do
		killmp
		$R/MediaPlayer "$M/$file" > /tmp/mpt-$name.log 2>&1 &
		sleep 4; H MediaPlayer do Play of Window 0 > /dev/null
		sleep 2; res="start:$(ok)"
		for w in "$@"; do $SEND $w > /dev/null 2>&1; sleep 3; res="$res $w:$(ok)"; done
		echo "$name run $r: $res"
	done
	killmp
}
cd /boot/home
run twovideo twovideo.mkv 10001 10000 10001 10000
run smallimg smallimg.mkv 10001 10000 10001
run bigimg bigimg.mkv 10001 10000 10001
run twoaudio twoaudio.mkv 801 802 800 801
