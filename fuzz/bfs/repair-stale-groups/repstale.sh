# repstale.sh: the bitmap marks the blocks of 10 files as free; a repairing checkfs corrects it; then new files are written, with or without a remount before
cd ~/b64/t; M=/mnt/rs$$; I=rs$$.img; mkdir -p $M; um() { for u in 1 2 3 4 5 6; do unmount $M 2>/dev/null && return; sleep 2; done; echo "STILL BUSY"; exit 1; }
w() { for i in $(seq 1 10); do yes "$1 $i" | head -c 300000 > $M/q/$1$i || echo "write $1$i failed"; done; }
c() { n=0; for i in $(seq 1 10); do yes "$1 $i" | head -c 300000 | cmp -s - $M/q/$1$i || n=$((n+1)); done; echo "  $1: $n of 10 files wrong"; }
for mode in remount direct; do echo "mode $mode"
	dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I rep > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1
	mount -t bfs $I $M; mkdir $M/q; w keep; sync; um; dd if=$I of=rs.map bs=2048 skip=1 count=2 2>/dev/null
	mount -t bfs $I $M; w victim; sync; um; dd if=rs.map of=$I bs=2048 seek=1 count=2 conv=notrunc 2>/dev/null; sync
	mount -t bfs $I $M; c victim; checkfs $M 2>&1 | grep -a "not allocated\|already set" | sed 's/^/  repair: /'
	[ $mode = remount ] && { um; mount -t bfs $I $M; }
	echo "  writing new files"; sync; w new; sync; um; mount -t bfs $I $M; c keep; c victim; c new
	checkfs -c $M 2>&1 | grep -a "not allocated\|already set\|freed" | tr -d '\t' | tr '\n' ' '; echo; um; rm -f $I rs.map; done; echo REPEND
