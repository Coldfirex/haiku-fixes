cd ~/mct/aenc
P=~/config/non-packaged/add-ons/media/plugins; PX=~/config/non-packaged/add-ons/x86/media/plugins; mkdir -p $PX
cp build-hdr-g2/ffmpeg $P/ffmpeg; cp build-hdr-x86/ffmpeg $PX/ffmpeg
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
echo "--- x86 (mcgen, gcc 15)"; mkdir -p hdr-x86
for c in "mkv FLAC" "mkv AAC" "ogg FLAC" "wav FLAC" "mkv AC-3"; do set -- $c
	LIBRARY_PATH="$HOME/mct/aenc/build-hdr-x86/lib:$SYS" timeout 60 ~/mct/mcgen hdr-x86/$1-$2.$1 $1 0 25 2 x "$2" 2>&1 | grep -v "Qavg\|frames left" | tail -2
	./mcachk_g2 hdr-x86/$1-$2.$1 2>&1 | grep -iv "readframes\|chunk" | head -2
done
echo "--- MediaConverter gcc2"
cd ~/mct; LIBRARY_PATH="$HOME/mct/aenc/build-hdr-g2/lib:$SYS" timeout 300 bash -x mcrun.sh ~/mct/bin/MediaConverter_main hdr-flac -f "Matroska movie" -a "Free Lossless Audio Codec (FLAC)" -v "No video" -- ~/mct/a10.wav > ~/mct/aenc/h32b-mc.log 2>&1
grep "status after\|out:" ~/mct/aenc/h32b-mc.log; f=$(ls -t ~/mct/run/hdr-flac/* | grep -v 'a10.wav$' | head -1); [ -n "$f" ] && ~/mct/aenc/mcachk_g2 "$f" 2>&1 | grep -iv "readframes\|chunk"
rm -f $P/ffmpeg $PX/ffmpeg; rmdir $PX ~/config/non-packaged/add-ons/x86/media ~/config/non-packaged/add-ons/x86 2>/dev/null
echo "plugins removed: $(ls -A $P | wc -l)"
