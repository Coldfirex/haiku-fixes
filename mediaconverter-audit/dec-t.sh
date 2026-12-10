#!/bin/sh
# dec-t.sh: decoder drain checks on x86_64. 1. write FLAC/AAC/AC-3 test files with the encoder-drain build
# (build-drain2: complete files); 2. read them, and every file in ~/mpmedia and ~/mct/*.wav, with the system
# add-on and with the decoder-drain add-on (build-dec1): frame counts, signal, seek after end (mcseek).
cd ~/mct/aenc || exit 1
P=~/config/non-packaged/add-ons/media/plugins; G=$HOME/mct/mcgen
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
rm -rf dd; mkdir dd
cp build-drain2/ffmpeg $P/ffmpeg
for c in "mkv FLAC 2" "wav FLAC 2" "ogg FLAC 2" "mkv FLAC 0.01" "mkv FLAC 0.5" "mkv FLAC 3.3" "mkv AAC 2" "wav AC-3 2" "mkv FLAC 600"; do
	set -- $c; LIBRARY_PATH="$HOME/mct/aenc/build-drain2/lib:$SYS" $G dd/$2-$3.$1 $1 0 25 $3 x $2 2>&1 | grep -v "Qavg\|frames left\|^wrote\|Operation not supported"
done
rm -f $P/ffmpeg
g++ -o mcseek mcseek.cpp -lmedia -lbe 2>&1 | grep -i error
L=$( (ls dd/*; ls ~/mpmedia/* ~/mct/*.wav ~/mct/*.mkv 2>/dev/null; find /boot/system/data/sounds -type f) )
for pass in system dec1; do
	[ $pass = dec1 ] && cp build-dec1/ffmpeg $P/ffmpeg
	echo "=== $pass"
	echo "$L" | while read f; do
		[ -f "$f" ] || continue
		a=$(timeout 300 ./mcachk "$f" 2>&1 | grep -iv "readframes\|chunk\|resolve" | grep "track\|ch0" | tr '\n' ' ' | sed 's/^.*: track/track/')
		v=$(timeout 300 ~/mct/mcprobe "$f" 2>&1 | grep "video" | sed 's/.*decoded \([0-9]*\) frames.*/video \1/' | tr '\n' ' ')
		echo "$f | $a | $v"
	done
	echo "--- seek after end"
	for f in dd/FLAC-2.mkv dd/FLAC-0.5.mkv dd/AAC-2.mkv dd/AC-3-2.wav ~/mpmedia/twoaudio.mkv ~/mct/a10.wav "/boot/system/data/sounds/Burg's Sparkly Tones/Burg's Sparkly Tones - Startup.ogg"; do timeout 300 ./mcseek "$f" 2>&1 | grep -v resolve; done
done
rm -f $P/ffmpeg; echo "plugins left: $(ls -A $P | wc -l)"
