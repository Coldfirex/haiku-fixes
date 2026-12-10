cd ~/mct/aenc
P=~/config/non-packaged/add-ons/media/plugins; PX=~/config/non-packaged/add-ons/x86/media/plugins
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
setarch x86 g++ -o mcseek_x86 mcseek.cpp -lmedia -lbe 2>&1 | grep -i error | head -3
rm -rf dd; mkdir dd; cp build-drain-g2/ffmpeg $P/ffmpeg
for c in "mkv FLAC 2" "ogg FLAC 0.5" "mkv FLAC 0.01" "mkv AAC 2"; do set -- $c
	LIBRARY_PATH="$HOME/mct/aenc/build-drain-g2/lib:$SYS" ./mcgen_g2 dd/$2-$3.$1 $1 0 25 $3 x $2 2>&1 | grep -v "Qavg\|frames left\|^wrote\|Operation not supported"
done
rm -f $P/ffmpeg
for pass in system dec; do
	if [ $pass = dec ]; then mkdir -p $PX; cp build-dec-g2/ffmpeg $P/ffmpeg; cp build-dec-x86/ffmpeg $PX/ffmpeg; fi
	echo "=== $pass"
	for f in dd/* ~/mpmedia/twoaudio.mkv "/boot/system/data/sounds/Burg's Sparkly Tones/Burg's Sparkly Tones - Startup.ogg"; do
		echo "gcc2: $(./mcseek_g2 "$f" 2>&1 | grep -v resolve | sed 's/.*track/track/')"
		[ -x mcseek_x86 ] && echo "x86:  $(./mcseek_x86 "$f" 2>&1 | grep -v resolve | sed 's/.*track/track/')"
	done
	./mcachk_g2 dd/FLAC-2.mkv 2>&1 | grep -iv "readframes\|chunk\|resolve"
done
rm -f $P/ffmpeg $PX/ffmpeg; rmdir $PX ~/config/non-packaged/add-ons/x86/media ~/config/non-packaged/add-ons/x86 2>/dev/null
echo "109 plugins left: $(ls -A $P | wc -l)"
