cd ~/mct/aenc
sh mkbuild.sh gatesrc x86_gcc2 ~/mct/aenc/dec2.diff build-dec2-g2 2>&1 | grep -v MediaClient; sh mkbuild.sh gatesrc x86 ~/mct/aenc/dec2.diff build-dec2-x86 x86 2>&1 | grep -v "MediaClient\|Message"; setarch x86 g++ -o mcchunk_x86 mcchunk.cpp -lmedia -lbe; g++ -o mcchunk_g2 mcchunk.cpp -lmedia -lbe
P=~/config/non-packaged/add-ons/media/plugins
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
run() { # $1 label, $2 libmedia dir or "", plugin already set
	oom=0; bad=0; n=0
	for k in $(seq 1 25); do for f in de/F-0.01.mkv de/F-0.01.ogg de/F-0.05.mkv de/F-0.15.mkv de/F-0.01.wav de/A-0.01.mkv de/C-0.01.wav dd/FLAC-2.mkv; do
		if [ -n "$2" ]; then o=$(LIBRARY_PATH="$2:$SYS" ./mcseek_g2 $f 2>&1); else o=$(./mcseek_g2 $f 2>&1); fi
		n=$((n+1)); echo "$o" | grep -q "Out of memory" && oom=$((oom+1))
		echo "$o" | grep -q "first pass" || bad=$((bad+1))
	done; done
	echo "$1: $n reads, $oom with Out of memory, $bad without a result"
	for f in de/F-0.01.mkv de/F-0.05.mkv dd/FLAC-2.mkv de/A-0.01.mkv; do
		if [ -n "$2" ]; then o=$(LIBRARY_PATH="$2:$SYS" ./mcseek_g2 $f 2>&1); else o=$(./mcseek_g2 $f 2>&1); fi
		echo "  $f: $(echo "$o" | grep "first pass" | sed 's/.*track/track/')"
	done
}
cp build-dec2-g2/ffmpeg $P/ffmpeg
run "decoder drain v2, system libmedia" ""
run "decoder drain v2 + chunk cache fix" "$HOME/mct/aenc/build-cc-g2/lib"
rm -f $P/ffmpeg
run "system add-on + chunk cache fix" "$HOME/mct/aenc/build-cc-g2/lib"
run "system add-on, system libmedia" ""
echo "--- chunk reads after the end (stock add-on), 30 runs per file and libmedia"
for lib in "" "$HOME/mct/aenc/build-cc-g2/lib"; do for f in de/F-0.15.mkv dd/FLAC-2.mkv ~/mct/a10.wav ~/mpmedia/twoaudio.mkv; do
	for d in 0 200; do r=$(for k in $(seq 1 30); do if [ -n "$lib" ]; then LIBRARY_PATH="$lib:$SYS" ./mcchunk_g2 $f $d; else ./mcchunk_g2 $f $d; fi 2>&1 | sed "s/.*after the end://"; done | sort | uniq -c | tr -s " " | tr "\n" "/"); echo "${lib:+cc-fix} ${lib:-system} $f delay $d: $r"; done
done; done
echo "--- x86 decoder drain (mcseek_x86)"; PX=~/config/non-packaged/add-ons/x86/media/plugins; mkdir -p $PX; cp build-dec2-x86/ffmpeg $PX/ffmpeg
oom=0; for k in $(seq 1 25); do for f in de/F-0.01.mkv de/F-0.05.mkv de/F-0.01.ogg dd/FLAC-2.mkv; do ./mcseek_x86 $f 2>&1 | grep -q "Out of memory" && oom=$((oom+1)); done; done; echo "x86: 100 reads, $oom Out of memory"
for f in de/F-0.01.mkv dd/FLAC-2.mkv dd/AAC-2.mkv; do ./mcseek_x86 $f 2>&1 | grep "first pass" | sed "s/.*track/track/"; done
rm -f $PX/ffmpeg; rmdir $PX ~/config/non-packaged/add-ons/x86/media ~/config/non-packaged/add-ons/x86 2>/dev/null
echo "109 plugins left: $(ls -A $P | wc -l)"
