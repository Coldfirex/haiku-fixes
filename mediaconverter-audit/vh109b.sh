cd ~/mct/aenc
P=~/config/non-packaged/add-ons/media/plugins; PX=~/config/non-packaged/add-ons/x86/media/plugins; mkdir -p $PX
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
cp build-la-g2/ffmpeg $P/ffmpeg; cp build-la-x86/ffmpeg $PX/ffmpeg; mkdir -p vhb; rm -f vhb/*
for c in "ogv Theora Vorbis" "mkv Theora Vorbis" "avi MPEG-4 AC-3" "mkv MPEG-4 FLAC" "mpg MPEG-1 MP3"; do set -- $c
	LIBRARY_PATH="$HOME/mct/aenc/build-la-g2/lib:$SYS" ./mcgen_g2 vhb/g2-$2-$3.$1 $1 50 25 2 $2 $3 > /dev/null 2>&1
	LIBRARY_PATH="$HOME/mct/aenc/build-la-x86/lib:$SYS" ~/mct/mcgen vhb/x86-$2-$3.$1 $1 50 25 2 $2 $3 > /dev/null 2>&1
done
cp build-vh-g2/ffmpeg $P/ffmpeg
for f in $(ls vh); do echo "$f: before $(stat -c %s vhb/$f 2>/dev/null || echo -) after $(stat -c %s vh/$f) $(cmp -s vhb/$f vh/$f && echo same || echo "DIFF($(cmp -l vhb/$f vh/$f 2>/dev/null | wc -l))") $(LIBRARY_PATH="$HOME/mct/aenc/build-vh-g2/lib:$SYS" ~/mct/mcprobe vh/$f 2>&1 | grep 'track [0-9]:' | sed 's/CountFrames.*decoded/decoded/; s/ frames in.*//; s/  track/;/' | tr -d '\n' | cut -c1-110)"; done
rm -f $P/ffmpeg $PX/ffmpeg; rmdir $PX ~/config/non-packaged/add-ons/x86/media ~/config/non-packaged/add-ons/x86 2>/dev/null
echo "109 plugins left: $(ls -A $P | wc -l)"
