cd ~/mct/aenc; A=$1; B=$2; G=$3; C=$4
sh mkbuild.sh $A $B ~/mct/aenc/fs2.diff build-fs2 2>&1 | grep -v "MediaClient\|Message"
P=~/config/non-packaged/add-ons/media/plugins
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
cp build-fs2/ffmpeg $P/ffmpeg; mkdir -p fs2
for c in "avi FLAC" "avi AC-3" "mkv FLAC" "wav FLAC" "ogg FLAC" "mkv AAC" "wav Raw_audio"; do set -- $c; a=$(echo $2 | tr _ ' ')
	m=$(LIBRARY_PATH="$HOME/mct/aenc/build-fs2/lib:$SYS" $G fs2/$2.$1 $1 0 25 2 x "$a" 2>&1 | grep -v "Qavg\|frames left\|^wrote\|audio Flush: Operation not supported")
	echo "$1 $2: $(stat -c %s fs2/$2.$1) B ${m:+[$m]} $(./rifflist fs2/$2.$1 2>/dev/null | grep chunks | tr -s ' ') $($C fs2/$2.$1 2>&1 | grep 'track\|ch0' | tr '\n' ' ' | sed 's/.*track [0-9]*, //' | cut -c1-70)"
done
m=$(LIBRARY_PATH="$HOME/mct/aenc/build-fs2/lib:$SYS" $G fs2/va.avi avi 250 25 10 MPEG-4 FLAC 2>&1 | grep -v "Qavg\|frames left\|^wrote\|audio Flush: Operation not supported")
echo "avi MPEG-4+FLAC 10 s: $(stat -c %s fs2/va.avi) B ${m:+[$m]} $(./rifflist fs2/va.avi | grep chunks | tr -s ' ') $($C fs2/va.avi 2>&1 | grep 'track\|ch0' | tr '\n' ' ' | sed 's/.*track [0-9]*, //' | cut -c1-70)"
rm -f $P/ffmpeg; echo "plugins left: $(ls -A $P | wc -l)"
