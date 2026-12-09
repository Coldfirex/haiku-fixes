#!/bin/bash
# mpshot.sh <name> <file> <what>...: play <file> with ~/ptest/MediaPlayer_<name>, screenshot after start and after
# each message sent with mpsend; quit through scripting so stdout is flushed to /tmp/shot-<name>.log.
NAME=$1; FILE=$2; shift 2
R=/boot/home/ptest/run; mkdir -p $R ~/shots; cp ~/ptest/MediaPlayer_$NAME $R/MediaPlayer
H() { timeout 4 hey "$@" 2>/dev/null; }
ok() { H MediaPlayer count PlaylistTrack of Window 0 | grep -q "result" && echo ok || echo DEAD; }
$R/MediaPlayer ~/mpmedia/$FILE > /tmp/shot-$NAME.log 2>&1 &
sleep 4; H MediaPlayer do Play of Window 0 > /dev/null; sleep 3
screenshot -s ~/shots/$NAME-${FILE%.*}-start.png > /dev/null 2>&1; res="start:$(ok)"
for w in "$@"; do
	~/ctest/mpsend $w > /dev/null 2>&1; sleep 3
	screenshot -s ~/shots/$NAME-${FILE%.*}-$w.png > /dev/null 2>&1; res="$res $w:$(ok)"
done
echo "$NAME $FILE: $res"
H MediaPlayer quit > /dev/null; sleep 2
for p in $(ps | grep -E "[p]test/run/MediaPlayer" | awk '{print $(NF-3)}'); do kill -9 $p; done 2>/dev/null
grep -c "falling back\|trying without overlays" /tmp/shot-$NAME.log | sed 's/^/overlay fallback lines: /'
