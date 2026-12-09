#!/bin/sh
# racetest.sh <variant> <rounds> [env...]: browse ~/sitest quickly with the given ShowImage build; count crashes.
V=$1; R=$2; shift 2
B=~/showimg/v/$V/ShowImage
crashes() { grep -c "ShowImage.*entered the debugger\|ShowImage.*was killed\|ShowImage.*: Segment" /var/log/syslog; }
quitsi() { timeout 5 hey ShowImage quit >/dev/null 2>&1; for i in $(seq 1 20); do [ -z "$(ps -o comm 2>/dev/null | grep -x ShowImage)" ] && ! ps | grep -q "^/boot/home/showimg/v/.*ShowImage" && return; sleep 1; done; for p in $(ps | grep "^/boot/home/showimg/v/.*ShowImage" | awk '{print $(NF-3)}'); do kill -9 $p; done; }
win() { for i in 0 1 2; do timeout 5 hey ShowImage get Title of Window $i 2>/dev/null | grep -q 'sitest' && { echo $i; return; }; done; echo 1; }
total=0
for r in $(seq 1 $R); do
	quitsi; c0=$(crashes)
	env "$@" $B ~/sitest/img00.jpg >/dev/null 2>&1 &
	sleep 6; w=$(win)
	for i in $(seq 1 39); do timeout 5 hey ShowImage mFLN of Window $w >/dev/null 2>&1; sleep 0.4; done
	for i in $(seq 1 39); do timeout 5 hey ShowImage mFLP of Window $w >/dev/null 2>&1; sleep 0.4; done
	sleep 3
	alive=$(ps | grep -c "^/boot/home/showimg/v/$V/ShowImage")
	title=$(timeout 5 hey ShowImage get Title of Window $w 2>/dev/null | grep result | sed 's/.*sitest.//; s/"//')
	c1=$(crashes); n=$((c1 - c0)); total=$((total + n))
	echo "$V round $r: crashes $n, alive $alive, at $title"
	[ $n -gt 0 ] && { grep -A6 "entered the debugger" /var/log/syslog | grep -a "ShowImage\|_ZN" | tail -4 | cut -c1-200; for p in $(ps | grep "^/boot/home/showimg/v/.*ShowImage" | awk "{print \$(NF-3)}"); do kill -9 $p; done; sleep 2; }
done
quitsi
echo "$V: $total crashes in $R rounds"
