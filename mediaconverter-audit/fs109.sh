cd ~/mct/aenc; gcc -o rifflist rifflist.c
sh mkbuild.sh gatesrc x86_gcc2 ~/mct/aenc/fs1.diff build-fs-g2 2>&1 | grep -v MediaClient
sh mkbuild.sh gatesrc x86 ~/mct/aenc/fs1.diff build-fs-x86 x86 2>&1 | grep -v "MediaClient\|Message"
P=~/config/non-packaged/add-ons/media/plugins; PX=~/config/non-packaged/add-ons/x86/media/plugins; mkdir -p $PX
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
cp build-fs-g2/ffmpeg $P/ffmpeg; cp build-fs-x86/ffmpeg $PX/ffmpeg; mkdir -p fs
for c in "avi FLAC" "avi AC-3" "mkv FLAC" "wav FLAC"; do set -- $c
	LIBRARY_PATH="$HOME/mct/aenc/build-fs-g2/lib:$SYS" ./mcgen_g2 fs/g2-$2.$1 $1 0 25 2 x $2 2>&1 | grep -v "Qavg\|frames left\|^wrote\|Operation not supported"
	LIBRARY_PATH="$HOME/mct/aenc/build-fs-x86/lib:$SYS" ~/mct/mcgen fs/x86-$2.$1 $1 0 25 2 x $2 2>&1 | grep -v "Qavg\|frames left\|^wrote\|Operation not supported"
	for a in g2 x86; do echo "$a $1 $2: $(stat -c %s fs/$a-$2.$1) B $(./rifflist fs/$a-$2.$1 2>/dev/null | grep chunks) $(./mcachk_g2 fs/$a-$2.$1 2>&1 | grep 'track\|ch0' | tr '\n' ' ' | sed 's/.*track [0-9]*, //' | cut -c1-70)"; done
done
rm -f $P/ffmpeg $PX/ffmpeg; rmdir $PX ~/config/non-packaged/add-ons/x86/media ~/config/non-packaged/add-ons/x86 2>/dev/null
echo "109 plugins left: $(ls -A $P | wc -l)"
