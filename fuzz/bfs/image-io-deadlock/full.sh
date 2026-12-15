# full.sh <block size> <cycles>: fill a 64 MB BFS image from 4 writers until ENOSPC, remove part, fill again.
# The free space shown before the unmount must be the free space after the remount.
BS=$1; N=$2; I=~/tk/full.img; M=/mnt/full; bad=0
md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8
free() { sync; sleep 1; df -b $M 2>/dev/null | grep -i "free blocks" | tr -s " \t" " "; }
dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null; mkfs -t bfs -q -o "block_size $BS" $I full > /dev/null 2>&1 || { echo NOMKFS; exit 1; }
mkdir -p $M; mount -t bfs $I $M || { echo NOMOUNT; exit 1; }
c=1; while [ $c -le $N ]; do
	e=0; rm -f ~/tk/full.err
	for w in 1 2 3 4; do (f=0; while [ $f -lt 400 ]; do dd if=/dev/zero of=$M/w$w.$f bs=$((1500 + w * 977 + c * 131)) count=$((40 + (f * 37 + w) % 200)) 2>> ~/tk/full.err || break; f=$((f+1)); done) & done; wait
	for w in 1 2 3 4; do mkdir $M/d$w.$c 2>/dev/null; cat ~/tk/full.err >> $M/w$w.0 2>/dev/null; done
	e=$(grep -c "No space\|space left\|full" ~/tk/full.err)
	l=$(checkfs -c $M 2>&1 | grep -a "not allocated\|already set\|could be freed\|rror" | tr -s "\t " " " | tr "\n" ","); a=$(free); unmount $M || { echo "cycle $c UNMOUNT FAILED"; exit 1; }
	mount -t bfs $I $M || { echo "cycle $c REMOUNT FAILED"; exit 1; }
	b=$(free); k=$(checkfs -c $M 2>&1 | grep -a "not allocated\|already set\|could be freed\|rror" | tr -s '\t ' ' ' | tr '\n' ',')
	case "$l" in *" 0 blocks not allocated"*" 0 blocks already set"*" 0 blocks could be freed"*) r=ok;; *) r=WRONG; bad=$((bad+1));; esac
	echo "cycle $c: $e ENOSPC, $r | $a | $b | live: $l | after: $k"
	rm -f $M/w$((c % 4 + 1)).* $M/w*.1? $M/w*.*5; c=$((c+1))
done
unmount $M; echo "FULL-END bad $bad of $N"
