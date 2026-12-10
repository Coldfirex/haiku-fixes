#!/bin/sh
# lossy-t.sh <build>: Vorbis / Opus / MP3 encoders: encoder lists, then 2 s of 16-bit stereo 440 Hz with every
# writable format x lossy encoder (mcgen), decoded and measured (mcachk); A/V combos; MediaConverter conversions.
cd ~/mct/aenc || exit 1
B=$1; P=~/config/non-packaged/add-ons/media/plugins
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
cp $B/ffmpeg $P/ffmpeg; export LIBRARY_PATH="$HOME/mct/aenc/$B/lib:$SYS"
./mclsenc2 | grep audio | cut -f1,3
T=lossy-$B; rm -rf $T; mkdir -p $T
for e in mp3 mkv ogg mpg avi wav dv; do for c in Vorbis MP3; do
	o=$T/$e-$c.$e; m=$(timeout 60 ~/mct/mcgen $o $e 0 25 2 x "$c" 2>&1 | grep -v "^wrote\|Qavg\|frames left" | sort -u | tr '\n' ' ' | cut -c1-110)
	printf "%-4s %-6s %7s B %s| %s\n" $e $c "$(stat -c %s $o 2>/dev/null)" "${m:+[$m] }" "$(./mcachk $o 2>&1 | grep 'track\|ch0' | tr '\n' ' ' | sed 's/.*track [0-9]*, //' | cut -c1-75)"
done; done
for c in "mkv MPEG-4 Vorbis" "ogv Theora Vorbis" "avi MPEG-4 MP3" "mpg MPEG-1 MP3"; do set -- $c
	o=$T/va-$2-$3.$1; m=$(timeout 120 ~/mct/mcgen $o $1 250 25 10 $2 $3 2>&1 | grep -v "^wrote\|Qavg\|frames left" | sort -u | tr '\n' ' ' | cut -c1-110)
	echo "A/V $1 $2+$3: $(stat -c %s $o 2>/dev/null) B ${m:+[$m]}"; timeout 60 ~/mct/mcprobe $o 2>&1 | grep track | cut -c1-140; ./mcachk $o 2>&1 | grep 'track\|ch0' | tr '\n' ' '; echo
done
rm -f $P/ffmpeg; echo "plugins left: $(ls -A $P | wc -l)"
# MediaConverter (only on x86_64: MediaConverter_all + mcrun.sh)
[ -x ~/mct/bin/MediaConverter_all ] && [ "$(uname -m)" = x86_64 ] || exit 0
cp $B/ffmpeg $P/ffmpeg; cd ~/mct
for c in "Ogg Audio (Xiph.Org Foundation)|Vorbis" "MPEG Layer 3|MPEG Layer 3 (MP3)" "Matroska movie|Vorbis"; do f=${c%|*}; a=${c#*|}; k=la-$(echo $f | cut -c1-3)
	bash mcrun.sh ~/mct/bin/MediaConverter_all $k -f "$f" -a "$a" -v "MPEG-4 video" -- ~/mpmedia/twoaudio.mkv 2>&1 | grep "format=\|status after\|out:" | cut -c1-150
	for o in ~/mct/run/$k/twoaudio.[mo]*; do ~/mct/aenc/mcachk "$o" 2>&1 | grep "track\|ch0" | tr '\n' ' '; echo; done
done
bash mcbase.sh ~/mct/bin/MediaConverter_all la > ~/mct/aenc/suite-all-la.txt 2>&1
rm -f $P/ffmpeg; echo "plugins left: $(ls -A $P | wc -l)"
