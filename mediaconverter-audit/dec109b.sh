cd ~/mct/aenc
P=~/config/non-packaged/add-ons/media/plugins
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
rm -rf de; mkdir de; cp build-drain-g2/ffmpeg $P/ffmpeg
for c in "mkv 0.01" "mkv 0.05" "mkv 0.15" "wav 0.01" "wav 0.15" "ogg 0.01"; do set -- $c
	LIBRARY_PATH="$HOME/mct/aenc/build-drain-g2/lib:$SYS" ./mcgen_g2 de/F-$2.$1 $1 0 25 $2 x FLAC > /dev/null 2>&1
done
LIBRARY_PATH="$HOME/mct/aenc/build-drain-g2/lib:$SYS" ./mcgen_g2 de/A-0.01.mkv mkv 0 25 0.01 x AAC > /dev/null 2>&1
LIBRARY_PATH="$HOME/mct/aenc/build-drain-g2/lib:$SYS" ./mcgen_g2 de/C-0.01.wav wav 0 25 0.01 x AC-3 > /dev/null 2>&1
rm -f $P/ffmpeg; ls -l de | awk '{print $5, $NF}' | tr '\n' ' '; echo
for pass in system dec; do
	[ $pass = dec ] && cp build-dec-g2/ffmpeg $P/ffmpeg
	echo "=== $pass"
	for f in de/*; do for k in 1 2; do echo "$f #$k: $(./mcseek_g2 $f 2>&1 | grep -v "resolve\|Last buffer" | tr '\n' ' ' | sed 's/de\/[^ ]* //')"; done; done
done
rm -f $P/ffmpeg; echo "109 plugins left: $(ls -A $P | wc -l)"
