#!/bin/sh
# fs-t.sh: audio frame size for the writer (AVI + FLAC). Matrix with the encoder-drain build (build-drain2) and
# the frame-size build (build-fs1): sizes, AVI chunk layout, decoded signal; MediaConverter AVI conversions.
cd ~/mct/aenc || exit 1
P=~/config/non-packaged/add-ons/media/plugins
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
for b in build-drain2 build-fs1; do
	cp $b/ffmpeg $P/ffmpeg; export LIBRARY_PATH="$HOME/mct/aenc/$b/lib:$SYS"
	t=m-$b; sh aenc.sh $t > /dev/null 2>&1
	echo "=== $b"
	for f in $t/*; do printf "%-28s %9s  %s\n" "$f" "$(stat -c %s $f)" "$(./mcachk $f 2>&1 | grep 'track\|ch0' | tr '\n' ' ' | sed 's/.*track [0-9]*, //' | cut -c1-80)"; done
	./rifflist $t/avi-FLAC.avi | grep "movi\|idx1\|chunks\|strh\|strf"
	$HOME/mct/mcgen $t/va-FLAC.avi avi 250 25 10 MPEG-4 FLAC 2>&1 | grep -v "Qavg\|Operation not supported" | tail -1
	echo "  $(stat -c %s $t/va-FLAC.avi) B: $(./rifflist $t/va-FLAC.avi | grep chunks)"; ~/mct/mcprobe $t/va-FLAC.avi 2>&1 | grep "track" | cut -c1-150
	./mcachk $t/va-FLAC.avi 2>&1 | grep "track\|ch0"
	unset LIBRARY_PATH
done
export LIBRARY_PATH="$HOME/mct/aenc/build-fs1/lib:$SYS"; cp build-fs1/ffmpeg $P/ffmpeg
cd ~/mct
bash mcrun.sh ~/mct/bin/MediaConverter_all fs-avi -f "AVI (Audio Video Interleaved)" -v "MPEG-4 video" -a "Free Lossless Audio Codec (FLAC)" -- ~/mpmedia/twoaudio.mkv 2>&1 | grep "status after\|out:" | cut -c1-170
o=$(ls -t ~/mct/run/fs-avi/* | grep -v "twoaudio.mkv$" | head -1); ls -l "$o" | awk '{print $5}'; ~/mct/aenc/mcachk "$o" 2>&1 | grep "track\|ch0"
rm -f $P/ffmpeg; echo "108 plugins left: $(ls -A $P | wc -l)"
