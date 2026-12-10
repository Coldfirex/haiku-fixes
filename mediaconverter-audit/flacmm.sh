cp ~/mct/aenc/build-drain2/ffmpeg ~/config/non-packaged/add-ons/media/plugins/ffmpeg
export LIBRARY_PATH="$HOME/mct/aenc/build-drain2/lib:%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
cd ~/mct/aenc; i=0; m=0
while [ $i -lt 300 ]; do
	i=$((i+1)); ms=$(( ($(od -An -N2 -tu2 /dev/urandom) % 4950) + 50 )); s=$(echo "$ms" | awk '{printf "%.3f", $1/1000}')
	~/mct/mcgen sd/s.mkv mkv 0 25 $s x FLAC > /dev/null 2>&1
	n=$(./mcachk sd/s.mkv 2>&1 | grep "track 0" | sed 's/.*track 0, \([0-9]*\) frames.*/\1/'); want=$(( ms * 441 / 10 ))
	[ -n "$n" ] && [ $n -eq $(( want / 4608 * 4608 )) ] || { m=$((m+1)); echo "ms=$ms want=$want blocks=$((want/4608)) rest=$((want%4608)) got=${n:-none} size=$(stat -c %s sd/s.mkv)"; }
done
echo "$m mismatches of 300"
rm -f ~/config/non-packaged/add-ons/media/plugins/ffmpeg; echo "plugins left: $(ls -A ~/config/non-packaged/add-ons/media/plugins | wc -l)"
