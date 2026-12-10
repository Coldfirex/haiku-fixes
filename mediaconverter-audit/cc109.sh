cd ~/mct/aenc
sh mkbuild.sh gatesrc x86_gcc2 ~/mct/aenc/cc1.diff build-cc-g2 2>&1 | grep -v MediaClient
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
cp build-dec-g2/ffmpeg $P/ffmpeg
run "decoder drain, system libmedia" ""
run "decoder drain + chunk cache fix" "$HOME/mct/aenc/build-cc-g2/lib"
rm -f $P/ffmpeg
run "system add-on + chunk cache fix" "$HOME/mct/aenc/build-cc-g2/lib"
run "system add-on, system libmedia" ""
echo "109 plugins left: $(ls -A $P | wc -l)"
