#!/bin/bash
# lap11657.sh: Trac #11657 measurement on the laptop (stock system). CPU use (mccpu) of encoding,
# a MediaConverter conversion, a 4-file batch, 4 parallel encodes, and audio -> WAV.
cd ~/mct || exit 1
C=~/mct/cpu; rm -rf $C; mkdir -p $C ~/mct/src
echo "== 1. mcgen: encode 30 s 1280x720 MPEG-4 + AC-3 (encoder alone)"
( ./mccpu mcgen 1000 > $C/1-mcgen.txt & ); t0=$(date +%s.%N)
MCGEN_SIZE=1280x720 ./mcgen ~/mct/src/hd.mkv mkv 750 25 30 MPEG-4 AC-3 2>&1 | tail -1
t1=$(date +%s.%N); sleep 2; echo "wall $(echo "$t1 - $t0" | bc) s"; grep -v "^ *[0-9.]* s " $C/1-mcgen.txt; grep " s " $C/1-mcgen.txt | sed -n '5p;15p'
./mcprobe ~/mct/src/hd.mkv | cut -c1-120
echo "== 2. MediaConverter: hd.mkv -> mkv MPEG-4 + AC-3"
bash mcrun.sh /boot/system/apps/MediaConverter cpu1 -f "Matroska movie" -a "Dolby Digital (AC-3)" -v "MPEG-4 video" -B "(~/mct/mccpu mct/bin/MediaConverter 1000 > $C/2-mc.txt &)" -- ~/mct/src/hd.mkv 2>&1 | grep "status after\|out:" | cut -c1-140
sleep 2; grep -v "^ *[0-9.]* s " $C/2-mc.txt; grep " s " $C/2-mc.txt | sed -n '3p;10p;20p'
echo "== 3. MediaConverter batch: 4 files"
for i in 1 2 3 4; do cp ~/mct/src/hd.mkv ~/mct/src/hd$i.mkv; done
bash mcrun.sh /boot/system/apps/MediaConverter cpu4 -f "Matroska movie" -a "Dolby Digital (AC-3)" -v "MPEG-4 video" -T 1200 -B "(~/mct/mccpu mct/bin/MediaConverter 1000 2400 > $C/3-batch.txt &)" -- ~/mct/src/hd1.mkv ~/mct/src/hd2.mkv ~/mct/src/hd3.mkv ~/mct/src/hd4.mkv 2>&1 | grep "status after\|out: hd[0-9].mkv\|alert" | cut -c1-140
sleep 2; grep -v "^ *[0-9.]* s " $C/3-batch.txt
echo "== 4. encodes: 1 alone, then 4 in parallel (same work as 4 files)"
t0=$(date +%s.%N); MCGEN_SIZE=1280x720 ./mcgen /tmp/p0.mkv mkv 750 25 30 MPEG-4 AC-3 > /dev/null 2>&1; t1=$(date +%s.%N); echo "1 encode: $(echo "$t1 - $t0" | bc) s"
t0=$(date +%s.%N); for i in 1 2 3 4; do MCGEN_SIZE=1280x720 ./mcgen /tmp/p$i.mkv mkv 750 25 30 MPEG-4 AC-3 > /dev/null 2>&1 & done; wait; t1=$(date +%s.%N); echo "4 encodes in parallel: $(echo "$t1 - $t0" | bc) s"
rm -f /tmp/p[0-4].mkv
echo "== 5. audio: 10 min AC-3 mkv -> WAV raw audio (MediaConverter)"
./mcgen ~/mct/src/long.mkv mkv 0 25 600 x AC-3 2>&1 | tail -1
bash mcrun.sh /boot/system/apps/MediaConverter cpuwav -f "WAV Format" -a "Raw audio" -B "(~/mct/mccpu mct/bin/MediaConverter 1000 > $C/5-wav.txt &)" -- ~/mct/src/long.mkv 2>&1 | grep "status after\|out:" | cut -c1-140
sleep 2; grep -v "^ *[0-9.]* s " $C/5-wav.txt
rm -rf ~/mct/run/cpu1 ~/mct/run/cpu4 ~/mct/run/cpuwav ~/mct/src/hd[1-4].mkv
