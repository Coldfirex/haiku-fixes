#!/bin/sh
# drain-t.sh <build dir name>: encoder drain checks on x86_64 (test plugin + LIBRARY_PATH set by caller).
cd ~/mct/aenc || exit 1
G=$HOME/mct/mcgen; rm -rf dt; mkdir dt
echo "--- 2 s per encoder, Flush() path / CloseFile()-only path"
for c in "wav FLAC" "mkv FLAC" "ogg FLAC" "mkv AAC" "wav AC-3" "mkv AC-3" "wav Raw_audio" "avi AC-3"; do
	set -- $c; a=$(echo $2 | tr _ ' ')
	$G dt/f-$2.$1 $1 0 25 2 x "$a" 2>&1 | grep -v "Qavg\|frames left\|^wrote"
	MCGEN_NOFLUSH=1 $G dt/c-$2.$1 $1 0 25 2 x "$a" 2>&1 | grep -v "Qavg\|frames left\|^wrote"
	f=$(./mcachk dt/f-$2.$1 2>&1 | grep "track\|ch0" | tr '\n' ' ' | sed 's/.*track 0, //'); c2=$(./mcachk dt/c-$2.$1 2>&1 | grep "track\|ch0" | tr '\n' ' ' | sed 's/.*track 0, //')
	printf "%-4s %-10s Flush: %s | %s B\n                CloseFile: %s | %s B\n" $1 $2 "$f" $(stat -c %s dt/f-$2.$1) "$c2" $(stat -c %s dt/c-$2.$1)
done
echo "--- odd lengths (FLAC/AC-3/AAC in mkv): 0.01 s, 0.5 s, 3.3 s"
for s in 0.01 0.5 3.3; do for a in FLAC AC-3 AAC; do
	$G dt/o.mkv mkv 0 25 $s x $a 2>&1 | grep -v "Qavg\|frames left\|^wrote"; echo "  $s s $a: $(./mcachk dt/o.mkv 2>&1 | grep 'track' | sed 's/.*track 0, //')"
done; done
echo "--- WriteFrames after Flush"; MCGEN_WRITEAFTER=1 $G dt/w.mkv mkv 0 25 1 x FLAC 2>&1 | grep -v "Qavg\|^wrote"
echo "--- video + audio (mkv MPEG-4 + AAC, 250 frames)"; $G dt/va.mkv mkv 250 25 10 MPEG-4 AAC 2>&1 | tail -1; ~/mct/mcprobe dt/va.mkv 2>&1 | grep "track" | cut -c1-140
