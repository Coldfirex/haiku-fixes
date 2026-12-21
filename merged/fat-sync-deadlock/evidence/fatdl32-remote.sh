#!/bin/bash
# fatdl-remote.sh <device> <minutes> <label>: FAT sync deadlock test. stress-ng revio + copies on a FAT
# scratch volume, sync every 2 s; a sync that does not return within 120 s is a hang (volume stays stuck).
# FAT32 (FATOPT, default "fat 32"); DEV may be a partition.
DEV=$1; MIN=$2; L=$3; M=/fatdl; S=~/fatdl-$L.log
echo "== $L $(date +%T) fat image: $(listimage 1 | grep -E '/fat$' | awk '{print $NF}' | head -1)"
df | grep -q "$DEV" && { echo "scratch disk is mounted, stopping"; echo "FATDL-END $L error"; exit 1; }
mkfs -t fat -q -o "${FATOPT:-fat 32}" $DEV FATDL > /dev/null 2>&1 || { echo "mkfs failed"; echo "FATDL-END $L error"; exit 1; }
mkdir -p $M && mount -t fat $DEV $M || { echo "mount failed"; echo "FATDL-END $L error"; exit 1; }
echo "fat image after mount: $(listimage 1 | grep -E '/fat$' | awk '{print $NF}')"
mkdir $M/s; head -c 16m /dev/urandom > ~/fatdl.src
stress-ng --revio 2 --timeout ${MIN}m --temp-path $M/s --metrics-brief > $S 2>&1 < /dev/null &
SP=$!
( while kill -0 $SP 2>/dev/null; do for k in 0 1 2 3; do cp ~/fatdl.src $M/c$k 2>/dev/null; done; done ) > /dev/null 2>&1 < /dev/null &
CP=$!
end=$(( $(date +%s) + MIN * 60 )); n=0; hang=0
while [ $(date +%s) -lt $end ]; do
	sync > /dev/null 2>&1 < /dev/null & y=$!; w=0
	while kill -0 $y 2>/dev/null && [ $w -lt 120 ]; do sleep 1; w=$((w+1)); done
	if kill -0 $y 2>/dev/null; then hang=$y; break; fi
	n=$((n+1)); sleep 2
done
if [ $hang != 0 ]; then
	echo "HANG: sync $hang did not return in 120 s after $n syncs, $(date +%T)"
	ps | grep -E "stress-ng|sync|cp " | grep -v grep
	echo "FATDL-END $L hang $hang"; exit 0
fi
wait $SP; kill $CP 2>/dev/null; wait $CP 2>/dev/null; sleep 5
grep -E "passed:|failed:" $S | sed 's/.*\] //' | tr '\n' ' '; echo
grep -E "fail|error" $S | head -8
ok=1; for k in 0 1 2 3; do [ -f $M/c$k ] || continue; [ "$(md5sum < $M/c$k)" = "$(md5sum < ~/fatdl.src)" ] || { echo "c$k differs"; ok=0; }; done
rm -rf $M/s; sync; unmount $M && echo unmounted || echo "unmount failed"
rm -f ~/fatdl.src; echo "FATDL-END $L ok syncs $n copies-same $ok"
