#!/bin/sh
# vh-t.sh <before build> <after build>: video codec header. Every writable format x video encoder, 50 frames
# video only (mcgen), with both builds: byte compare + probe; Theora+Vorbis A/V; MediaConverter; suite (x86_64).
cd ~/mct/aenc || exit 1
A=$1; B=$2; P=~/config/non-packaged/add-ons/media/plugins
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
G=${MCGEN:-$HOME/mct/mcgen}
rm -rf vh-$A vh-$B; mkdir -p vh-$A vh-$B
for b in $A $B; do cp $b/ffmpeg $P/ffmpeg; export LIBRARY_PATH="$HOME/mct/aenc/$b/lib:$SYS"
	for e in avi mkv mpg ogv ogg dv; do for v in MPEG-4 MPEG-1 MPEG-2 Theora DV MJPEG; do
		timeout 60 $G vh-$b/$e-$v.$e $e 50 25 0 $v > vh-$b/$e-$v.log 2>&1
	done; done
	for c in "ogv Theora Vorbis" "mkv Theora Vorbis" "ogv Theora FLAC"; do set -- $c
		timeout 120 $G vh-$b/va-$1-$2-$3.$1 $1 250 25 10 $2 $3 > vh-$b/va-$1-$2-$3.log 2>&1; done
done
for f in $(cd vh-$B; ls | grep -v "\.log$"); do
	sa=$(stat -c %s vh-$A/$f 2>/dev/null || echo -); sb=$(stat -c %s vh-$B/$f 2>/dev/null || echo -)
	if cmp -s vh-$A/$f vh-$B/$f; then same="same"; else same="DIFF"; fi
	l=$(grep -v "Qavg\|frames left\|^wrote\|Flush: Operation not supported" vh-$B/${f%.*}.log | sort -u | tr '\n' ' ' | cut -c1-70)
	pr=$(timeout 30 ~/mct/mcprobe vh-$B/$f 2>&1 | grep "track [0-9]:" | sed 's/CountFrames.*decoded/decoded/; s/ frames in.*//; s/  track/;/' | tr -d '\n' | cut -c1-110)
	printf "%-26s %8s %8s %-4s %s %s\n" $f $sa $sb $same "${l:+[$l]}" "$pr"
done
for f in vh-$B/va-*; do case $f in *.log) continue;; esac; ./mcachk $f 2>&1 | grep "track\|ch0" | tr '\n' ' '; echo; done
[ "$(uname -m)" = x86_64 ] || { rm -f $P/ffmpeg; echo "plugins left: $(ls -A $P | wc -l)"; exit 0; }
cp $B/ffmpeg $P/ffmpeg; export LIBRARY_PATH="$HOME/mct/aenc/$B/lib:$SYS"; cd ~/mct
bash mcrun.sh ~/mct/bin/MediaConverter_all vh-ogv -f "Ogg Video (Xiph.Org Foundation)" -a "Vorbis" -v "Theora video" -- ~/mpmedia/twoaudio.mkv 2>&1 | grep "format=\|status after\|out:" | cut -c1-150
~/mct/aenc/mcachk ~/mct/run/vh-ogv/twoaudio.ogv 2>&1 | grep "track\|ch0" | tr '\n' ' '; echo
bash mcbase.sh ~/mct/bin/MediaConverter_all vh > ~/mct/aenc/suite-all-vh.txt 2>&1
rm -f $P/ffmpeg; echo "plugins left: $(ls -A $P | wc -l)"
