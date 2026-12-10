#!/bin/bash
# lap11657b.sh: MediaConverter part of the #11657 measurement (stock system, video only: the stock
# add-on cannot encode mcgen's 16-bit audio). Input ~/mct/src/hd.mkv (30 s 1280x720 MPEG-4, video only).
cd ~/mct || exit 1
rm -f ~/mct/src/hd.mkv; MCGEN_SIZE=1280x720 ./mcgen ~/mct/src/hd.mkv mkv 750 25 0 MPEG-4 2>&1 | tail -1; ./mcprobe ~/mct/src/hd.mkv | cut -c1-110
C=~/mct/cpu; mkdir -p $C
echo "== 2. MediaConverter: hd.mkv -> mkv MPEG-4, 1 file"
bash mcrun.sh /boot/system/apps/MediaConverter cpu1 -f "Matroska movie" -a "No audio" -v "MPEG-4 video" -B "(~/mct/mccpu mct/bin/MediaConverter 1000 > $C/2-mc.txt &)" -- ~/mct/src/hd.mkv 2>&1 | grep "status after\|out:" | cut -c1-140
sleep 2; grep -v "^ *[0-9.]* s " $C/2-mc.txt; grep " s " $C/2-mc.txt | sed -n '3p;6p'
echo "== 3. MediaConverter batch: 4 files"
for i in 1 2 3 4; do cp ~/mct/src/hd.mkv ~/mct/src/hd$i.mkv; done
bash mcrun.sh /boot/system/apps/MediaConverter cpu4 -f "Matroska movie" -a "No audio" -v "MPEG-4 video" -T 1200 -B "(~/mct/mccpu mct/bin/MediaConverter 1000 2400 > $C/3-batch.txt &)" -- ~/mct/src/hd1.mkv ~/mct/src/hd2.mkv ~/mct/src/hd3.mkv ~/mct/src/hd4.mkv 2>&1 | grep "status after\|out: hd[0-9].mkv:\|alert" | cut -c1-140
sleep 2; grep -v "^ *[0-9.]* s " $C/3-batch.txt
echo "== 4b. decode alone (mcprobe video track of hd.mkv)"
( ./mccpu mcprobe 1000 > $C/4-dec.txt & ); ./mcprobe ~/mct/src/hd.mkv 2>&1 | grep "track 0" | cut -c1-110; sleep 2; grep -v "^ *[0-9.]* s " $C/4-dec.txt
rm -rf ~/mct/run/cpu1 ~/mct/run/cpu4 ~/mct/src/hd[1-4].mkv
