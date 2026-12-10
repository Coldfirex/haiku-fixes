P=~/config/non-packaged/add-ons/media/plugins; cp ~/mct/aenc/build-hdr-g2/ffmpeg $P/ffmpeg
cd ~/mct
mkdir -p ~/mct/bin/lib; cp ~/mct/aenc/build-hdr-g2/lib/libmedia.so ~/mct/bin/lib/
run() {
	timeout 150 bash mcrun.sh ~/mct/bin/MediaConverter_main $1 -f "$2" -a "$3" -v "No video" -- ~/mct/a10.wav 2>&1 | grep "status after\|out:"
	f=$(ls -t ~/mct/run/$1/* | grep -v "a10.wav$" | head -1); [ -n "$f" ] && ~/mct/aenc/mcachk_g2 "$f" 2>&1 | grep -iv "readframes\|chunk"
}
run tl-wav "WAV Format" "Raw audio"
run tl-mkv "Matroska movie" "Free Lossless Audio Codec (FLAC)"
run tl-mkva "Matroska movie" "Advanced Audio Coding (AAC)"
grep -h "resolve symbol\|runtime_loader" /tmp/mc-tl-*.log | sort | uniq -c
rm -f $P/ffmpeg ~/mct/bin/lib/libmedia.so; rmdir ~/mct/bin/lib; echo "plugins left: $(ls -A $P | wc -l)"
