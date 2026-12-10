export LIBRARY_PATH="$HOME/mct/aenc/build-drain2/lib:%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
cd ~/mct
for c in "dr-wavac3|WAV Format|Dolby Digital (AC-3)|No video|a10.wav" "dr-mkvflac|Matroska movie|Free Lossless Audio Codec (FLAC)|MPEG-4 video|twoaudio.mkv" "dr-mkvaac|Matroska movie|Advanced Audio Coding (AAC)|MPEG-4 video|twoaudio.mkv"; do
	tag=$(echo "$c" | cut -d"|" -f1); f=$(echo "$c" | cut -d"|" -f2); a=$(echo "$c" | cut -d"|" -f3); v=$(echo "$c" | cut -d"|" -f4); in=$(echo "$c" | cut -d"|" -f5)
	src=~/mct/$in; [ -f $src ] || src=~/mpmedia/$in
	bash mcrun.sh ~/mct/bin/MediaConverter_all $tag -f "$f" -a "$a" -v "$v" -- $src 2>&1 | grep "status after\|out:" | cut -c1-170
	o=$(ls -t ~/mct/run/$tag/* | grep -v "/$in\$" | head -1); ~/mct/aenc/mcachk "$o" 2>&1 | grep -iv "readframes\|chunk"
done
bash mcbase.sh ~/mct/bin/MediaConverter_all drain > ~/mct/aenc/suite-all-drain.txt 2>&1; echo suite done
sh ~/mct/aenc/aestress-drain.sh
rm -f ~/config/non-packaged/add-ons/media/plugins/ffmpeg; echo "108 plugins left: $(ls -A ~/config/non-packaged/add-ons/media/plugins | wc -l)"
