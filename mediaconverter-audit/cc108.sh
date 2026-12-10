#!/bin/sh
# cc108.sh: x86_64 chunk cache fix + decoder drain (build-dec1 add-on). Chunk reads after the end (stock add-on,
# stock vs fixed libmedia); repeated short-file reads with the decoder drain; MediaConverter suite with both.
cd ~/mct/aenc || exit 1
sh mkbuild.sh allsrc x86_64 ~/mct/aenc/cc1.diff build-cc 2>&1 | grep -v MediaClient
g++ -o mcchunk mcchunk.cpp -lmedia -lbe 2>&1 | grep -i error
P=~/config/non-packaged/add-ons/media/plugins
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
LG=$HOME/mct/mcgen
cp build-drain2/ffmpeg $P/ffmpeg
for s in 0.01 0.05 0.15; do LIBRARY_PATH="$HOME/mct/aenc/build-drain2/lib:$SYS" $LG dd/F-$s.mkv mkv 0 25 $s x FLAC > /dev/null 2>&1; done
rm -f $P/ffmpeg
echo "--- chunk reads after the end (stock add-on), 30 runs"
for lib in "" "$HOME/mct/aenc/build-cc/lib"; do for f in dd/F-0.15.mkv dd/F-0.01.mkv dd/FLAC-2.mkv ~/mct/a10.wav ~/mpmedia/twoaudio.mkv; do
	r=$(for k in $(seq 1 30); do if [ -n "$lib" ]; then LIBRARY_PATH="$lib:$SYS" ./mcchunk $f; else ./mcchunk $f; fi 2>&1 | sed "s/.*after the end://"; done | sort | uniq -c | tr -s " " | tr "\n" "/")
	echo "${lib:+cc-fix}${lib:-system} $f: $r"
done; done
cp build-dec1/ffmpeg $P/ffmpeg
for lib in "" "$HOME/mct/aenc/build-cc/lib"; do
	oom=0; n=0
	for k in $(seq 1 25); do for f in dd/F-0.01.mkv dd/F-0.05.mkv dd/F-0.15.mkv dd/FLAC-2.mkv dd/FLAC-2.ogg dd/AAC-2.mkv dd/AC-3-2.wav dd/FLAC-0.01.mkv; do
		n=$((n+1)); if [ -n "$lib" ]; then o=$(LIBRARY_PATH="$lib:$SYS" ./mcseek $f 2>&1); else o=$(./mcseek $f 2>&1); fi
		echo "$o" | grep -q "Out of memory" && oom=$((oom+1))
	done; done
	echo "decoder drain ${lib:++ chunk cache fix}: $n reads, $oom Out of memory"
done
cd ~/mct; export LIBRARY_PATH="$HOME/mct/aenc/build-cc/lib:$SYS"
bash mcbase.sh ~/mct/bin/MediaConverter_all decdrain > ~/mct/aenc/suite-all-decdrain.txt 2>&1; echo suite done
for t in dr2-mkvflac; do bash mcrun.sh ~/mct/bin/MediaConverter_all $t -f "WAV Format" -a "Raw audio" -v "No video" -- ~/mct/aenc/dd/FLAC-2.mkv 2>&1 | grep "out:" | cut -c1-170; done
rm -f $P/ffmpeg; echo "108 plugins left: $(ls -A $P | wc -l)"
