#!/bin/bash
# mpquit.sh: open a folder of N fresh media files (no cached duration attribute), quit MediaPlayer after D seconds.
# A crash shows up as a debugger report / a MediaPlayer team that does not exit.
N=${1:-400}; D=${2:-1}; RUNS=${3:-5}
src="/boot/system/data/sounds/Burg's Sparkly Tones/Burg's Sparkly Tones - Window open.ogg"
for r in $(seq $RUNS); do
	T=/boot/home/mpt/many; rm -rf "${T:?}"; mkdir -p $T
	for i in $(seq -w $N); do cat "$src" > $T/s$i.ogg; done
	ls /boot/home/config/settings/MediaPlayer* /boot/home/*.report 2>/dev/null > /dev/null
	before=$(ls /boot/home/Desktop/*MediaPlayer* 2>/dev/null | wc -l)
	/boot/system/apps/MediaPlayer $T > /dev/null 2>&1 &
	pid=$!; sleep $D
	timeout 5 hey MediaPlayer quit > /dev/null 2>&1
	for i in $(seq 20); do kill -0 $pid 2>/dev/null || break; sleep 1; done
	if kill -0 $pid 2>/dev/null; then state="STILL RUNNING after 20 s"; kill -9 $pid; else wait $pid; state="exit $?"; fi
	after=$(ls /boot/home/Desktop/*MediaPlayer* 2>/dev/null | wc -l)
	echo "run $r (N=$N, quit after ${D}s): $state; new crash reports on Desktop: $((after-before))"
	sleep 2
done
