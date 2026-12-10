cd ~/mct/aenc
sh mkbuild.sh gatesrc x86_gcc2 ~/mct/aenc/aenc5.diff build-drain-g2 2>&1 | grep -v MediaClient
sh mkbuild.sh gatesrc x86 ~/mct/aenc/aenc5.diff build-drain-x86 x86 2>&1 | grep -v "MediaClient\|Message"
nm build-drain-g2/lib/libmedia.so 2>/dev/null | grep -c "_ReservedEncoder1__Q38BPrivate5media7Encoder\|Flush__Q38BPrivate5media7Encoder"
P=~/config/non-packaged/add-ons/media/plugins; PX=~/config/non-packaged/add-ons/x86/media/plugins; mkdir -p $PX ~/mct/bin/lib
cp build-drain-g2/ffmpeg $P/ffmpeg; cp build-drain-x86/ffmpeg $PX/ffmpeg; cp build-drain-g2/lib/libmedia.so ~/mct/bin/lib/
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
echo "--- gcc2 (mcgen_g2), Flush and CloseFile-only"
mkdir -p dg2
for c in "mkv FLAC" "mkv AAC" "wav AC-3" "ogg FLAC"; do set -- $c
	LIBRARY_PATH="$HOME/mct/aenc/build-drain-g2/lib:$SYS" ./mcgen_g2 dg2/f-$2.$1 $1 0 25 2 x $2 2>&1 | grep -v "Qavg\|frames left\|^wrote\|Operation not supported"
	MCGEN_NOFLUSH=1 LIBRARY_PATH="$HOME/mct/aenc/build-drain-g2/lib:$SYS" ./mcgen_g2 dg2/c-$2.$1 $1 0 25 2 x $2 2>&1 | grep -v "Qavg\|frames left\|^wrote"
	echo "$1 $2: $(LIBRARY_PATH="$HOME/mct/aenc/build-drain-g2/lib:$SYS" ./mcachk_g2 dg2/f-$2.$1 2>&1 | grep 'track' | sed 's/.*track 0, //') / $(LIBRARY_PATH="$HOME/mct/aenc/build-drain-g2/lib:$SYS" ./mcachk_g2 dg2/c-$2.$1 2>&1 | grep 'track' | sed 's/.*track 0, //')"
done
echo "--- x86 (mcgen, gcc 15)"; mkdir -p dx86
for c in "mkv FLAC" "mkv AAC" "wav AC-3"; do set -- $c
	LIBRARY_PATH="$HOME/mct/aenc/build-drain-x86/lib:$SYS" ~/mct/mcgen dx86/$2.$1 $1 0 25 2 x $2 2>&1 | grep -v "Qavg\|frames left\|^wrote\|Operation not supported"
	echo "$1 $2: $(LIBRARY_PATH="$HOME/mct/aenc/build-drain-g2/lib:$SYS" ./mcachk_g2 dx86/$2.$1 2>&1 | grep 'track' | sed 's/.*track 0, //')"
done
echo "--- old gcc2 add-on with new libmedia"; mv $P/ffmpeg /tmp/ff.test
LIBRARY_PATH="$HOME/mct/aenc/build-drain-g2/lib:$SYS" ./mcgen_g2 /tmp/c1.mkv mkv 50 25 0 MPEG-4 2>&1 | tail -2
mv /tmp/ff.test $P/ffmpeg
echo "--- MediaConverter gcc2"
cd ~/mct; bash mcrun.sh ~/mct/bin/MediaConverter_main dr-g2 -f "WAV Format" -a "Dolby Digital (AC-3)" -v "No video" -- ~/mct/a10.wav 2>&1 | grep "status after\|out:" | cut -c1-170
LIBRARY_PATH="$HOME/mct/aenc/build-drain-g2/lib:$SYS" ~/mct/aenc/mcachk_g2 "$(ls -t ~/mct/run/dr-g2/* | grep -v 'a10.wav$' | head -1)" 2>&1 | grep -iv "readframes\|chunk"
rm -f $P/ffmpeg $PX/ffmpeg ~/mct/bin/lib/libmedia.so; rmdir ~/mct/bin/lib $PX ~/config/non-packaged/add-ons/x86/media ~/config/non-packaged/add-ons/x86 2>/dev/null
echo "109 plugins left: $(ls -A $P | wc -l)"
