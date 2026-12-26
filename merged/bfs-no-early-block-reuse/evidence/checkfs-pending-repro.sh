#!/bin/sh
# repro.sh <bfs_shell binary> <label>: checkfs repair while freed blocks are
# still pending (#1718). Fresh image, one stray bitmap bit (a fixable "freed"
# error), file a synced then removed (its blocks pending), checkfs with
# repair, file b written (may get a's blocks), sync (pending frees applied),
# then checkfs -c must report no errors.
BS=$1; L=$2; D=/tmp/cfpend; mkdir -p $D; I=$D/img-$L
rm -f $I; dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null
$BS --initialize -n $I cfpend "block_size 2048" > $D/init-$L.txt 2>&1 || { echo "init failed"; cat $D/init-$L.txt; exit 1; }
bsz=$(od -An -tu4 -j552 -N4 $I | tr -d " "); [ "$bsz" = 2048 ] || { echo "block size $bsz, not 2048: stop"; exit 1; }
dd if=/dev/urandom of=$D/src bs=1M count=4 2>/dev/null
# stray bit: block 16383 (last bit of bitmap block 1); fresh volume leaves it free
printf '\200' | dd of=$I bs=1 seek=$((2048 + 2047)) conv=notrunc 2>/dev/null
$BS $I > $D/out-$L.txt 2>&1 <<CMDS
checkfs -c
cp :$D/src /myfs/a
sync
rm /myfs/a
checkfs
cp :$D/src /myfs/b
sync
checkfs -c
quit
CMDS
echo "bfs_shell exit $?"
cat $D/out-$L.txt
