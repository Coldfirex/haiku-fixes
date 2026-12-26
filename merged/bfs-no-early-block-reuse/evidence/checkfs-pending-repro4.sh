#!/bin/sh
# repro4.sh <bfs_shell> <label> <stray yes|no> <fill yes|no>
# checkfs repair vs pending frees (#1718), design 4: make the allocator scan
# the bitmap into the range a repairing checkfs cleared for a removed file
# whose free is still pending (not yet in the log).
# Layout (64 MiB image, 2 KiB blocks, one allocation group = 32 MiB):
#   300 small files (inode + 1 data block each), every second one removed and
#   synced -> 1-block holes before file a, so fFirstFree is before a;
#   file a (4 MiB); with "fill" the rest of the volume is filled, so the
#   group's largest free range is small and only a scan finds a long one.
# Then: rm a (pending), checkfs (repair; "stray" sets one used-but-unowned
# bit so it writes the bitmap back), cp b (3 MiB) before any sync, sync,
# checkfs -c. If b got blocks from a's cleared range, the log write applies
# a's pending free over them: "blocks not allocated" > 0.
BS=$1; L=$2-$3-$4; D=/tmp/pfrep4; mkdir -p $D; I=$D/img-$L
rm -f $I; dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null
$BS --initialize -n $I pf4 "block_size 2048" > $D/init-$L.txt 2>&1 \
	|| { echo "init failed"; cat $D/init-$L.txt; exit 1; }
bsz=$(od -An -tu4 -j552 -N4 $I | tr -d " ")
[ "$bsz" = 2048 ] || { echo "block size $bsz, not 2048: stop"; exit 1; }
if [ ! -f $D/a ]; then
	dd if=/dev/urandom of=$D/a bs=1M count=4 2>/dev/null
	dd if=/dev/urandom of=$D/b bs=1M count=3 2>/dev/null
	dd if=/dev/urandom of=$D/fill bs=1M count=58 2>/dev/null
	dd if=/dev/urandom of=$D/s bs=2048 count=1 2>/dev/null
fi
# the stray bit: the last block of the volume (marked used, owned by no file)
[ "$3" = yes ] && printf '\200' | dd of=$I bs=1 seek=$((2048 + 2047)) \
	conv=notrunc 2>/dev/null
{
	i=1; while [ $i -le 300 ]; do echo "cp :$D/s /myfs/s$i"; i=$((i+1)); done
	echo "cp :$D/a /myfs/a"
	[ "$4" = yes ] && echo "cp :$D/fill /myfs/fill"
	echo sync
	i=1; while [ $i -le 300 ]; do echo "rm /myfs/s$i"; i=$((i+2)); done
	echo sync
	echo sync
	echo info
	echo "rm /myfs/a"
	echo checkfs
	echo "cp :$D/b /myfs/b"
	echo info
	echo sync
	echo "checkfs -c"
	echo "cp /myfs/b :$D/bout-$L"
	echo quit
} > $D/cmds-$L.txt
$BS $I < $D/cmds-$L.txt > $D/out-$L.txt 2>&1
echo "bfs_shell exit $?; b read back: $(md5sum < $D/bout-$L 2>/dev/null | cut -c1-8) source $(md5sum < $D/b | cut -c1-8)"
grep -v "^fssh:/> *$" $D/out-$L.txt | tr '\r' '\n' \
	| grep -aE "nodes checked|not allocated|already set|could be freed|free blocks|used blocks|rror|No space|bfs:|PANIC|ASSERT"
