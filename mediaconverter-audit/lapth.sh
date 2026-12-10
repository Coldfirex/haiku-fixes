#!/bin/bash
# lapth.sh: encoder slice threads (Trac #11657 (a)). Every video encoder, 300 frames 1280x720 (DV 720x576)
# into Matroska, with the stock add-on and the test add-on (~/mct/th/ffmpeg): wall time, CPUs (mccpu), size,
# PSNR against mcgen's frames (mcpsnr); then a MediaConverter conversion with the test add-on.
cd ~/mct || exit 1
P=~/config/non-packaged/add-ons/media/plugins; mkdir -p $P ~/mct/th/out
run() { # run <tag> <codec> <size>
	o=~/mct/th/out/$1-$2.mkv; rm -f $o
	( ./mccpu mcgen 500 > /tmp/cpu-$1-$2.txt & ); sleep 0.3
	t0=$(date +%s.%N); m=$(MCGEN_SIZE=$3 ./mcgen $o mkv 300 25 0 $2 2>&1 | grep -v "^wrote\|Last buffer" | sort -u | tr '\n' ' ' | cut -c1-80); t1=$(date +%s.%N)
	sleep 1
	printf "%-6s %-7s %-9s %6.2f s %s %9s B  %s %s\n" $1 $2 $3 $(echo "$t1 - $t0" | bc) "$(tail -1 /tmp/cpu-$1-$2.txt | sed 's/.*= \([0-9.]*\) CPUs average, peak \([0-9.]*\).*/\1 avg \2 peak CPUs/')" "$(stat -c %s $o 2>/dev/null)" "$(./mcpsnr $o 2>&1 | sed 's/.*, \([0-9]* frames\)/\1/')" "${m:+[$m]}"
}
for c in "MPEG-4 1280x720" "MPEG-1 1280x720" "MPEG-2 1280x720" "MJPEG 1280x720" "Theora 1280x720" "DV 720x576"; do set -- $c
	rm -f $P/ffmpeg; run stock $1 $2
	cp ~/mct/th/ffmpeg $P/ffmpeg; run thread $1 $2
done
rm -f $P/ffmpeg
echo "== MediaConverter with the test add-on: 30 s 720p MPEG-4 -> Matroska MPEG-4"
MCGEN_SIZE=1280x720 ./mcgen ~/mct/th/hd.mkv mkv 750 25 0 MPEG-4 > /dev/null 2>&1
for t in stock thread; do
	[ $t = thread ] && cp ~/mct/th/ffmpeg $P/ffmpeg
	bash mcrun.sh /boot/system/apps/MediaConverter th-$t -f "Matroska movie" -a "No audio" -v "MPEG-4 video" -B "(~/mct/mccpu mct/bin/MediaConverter 1000 > /tmp/cpu-mc-$t.txt &)" -- ~/mct/th/hd.mkv 2>&1 | grep "status after\|out:" | cut -c1-150
	sleep 2; echo "$t: $(tail -1 /tmp/cpu-mc-$t.txt | cut -c1-200)"; ./mcpsnr "$HOME/mct/run/th-$t/hd.mkv 1" 2>&1
	rm -f $P/ffmpeg
done
rm -rf ~/mct/run/th-* ~/mct/th/out ~/mct/th/hd.mkv /tmp/cpu-*.txt
echo "plugins left: $(ls -A $P 2>/dev/null | wc -l)"
