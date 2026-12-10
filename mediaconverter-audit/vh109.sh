cd ~/mct/aenc
sh mkbuild.sh gatesrc x86_gcc2 ~/mct/aenc/vh1.diff build-vh-g2 2>&1 | grep -v MediaClient
sh mkbuild.sh gatesrc x86 ~/mct/aenc/vh1.diff build-vh-x86 x86 2>&1 | grep -v "MediaClient\|Message"
P=~/config/non-packaged/add-ons/media/plugins; PX=~/config/non-packaged/add-ons/x86/media/plugins; mkdir -p $PX
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
cp build-vh-g2/ffmpeg $P/ffmpeg; cp build-vh-x86/ffmpeg $PX/ffmpeg; mkdir -p vh; rm -f vh/*
for c in "ogv Theora Vorbis" "mkv Theora Vorbis" "avi MPEG-4 AC-3" "mkv MPEG-4 FLAC" "mpg MPEG-1 MP3"; do set -- $c
	LIBRARY_PATH="$HOME/mct/aenc/build-vh-g2/lib:$SYS" ./mcgen_g2 vh/g2-$2-$3.$1 $1 50 25 2 $2 $3 2>&1 | grep -v "Qavg\|frames left\|^wrote\|Flush: Operation not supported\|compliant\|Like DVD\|VBV"
	LIBRARY_PATH="$HOME/mct/aenc/build-vh-x86/lib:$SYS" ~/mct/mcgen vh/x86-$2-$3.$1 $1 50 25 2 $2 $3 2>&1 | grep -v "Qavg\|frames left\|^wrote\|Flush: Operation not supported\|compliant\|Like DVD\|VBV"
	for a in g2 x86; do f=vh/$a-$2-$3.$1; echo "$a $1 $2+$3: $(stat -c %s $f) B $(LIBRARY_PATH= ~/mct/mcprobe $f 2>&1 | grep 'track [0-9]:' | sed 's/CountFrames.*decoded/decoded/; s/ frames in.*//; s/  track/;/' | tr -d '\n' | cut -c1-120) $(./mcachk_g2 $f 2>&1 | grep ch0)"; done
done
rm -f $P/ffmpeg $PX/ffmpeg; rmdir $PX ~/config/non-packaged/add-ons/x86/media ~/config/non-packaged/add-ons/x86 2>/dev/null
echo "109 plugins left: $(ls -A $P | wc -l)"
