#!/bin/sh
# repro2.sh <bfs_shell> <label> <repair yes|no>: like repro.sh, but the disk
# is filled so that file b (3 MiB) can only get space from removed file a
# (4 MiB). With "no" there is no stray bit, so checkfs does not write back
# (control).
BS=$1; L=$2-$3; D=/tmp/cfpend2; mkdir -p $D; I=$D/img-$L
rm -f $I; dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null
$BS --initialize -n $I cfpend "block_size 2048" > $D/init-$L.txt 2>&1 || { echo "init failed"; cat $D/init-$L.txt; exit 1; }
bsz=$(od -An -tu4 -j552 -N4 $I | tr -d " "); [ "$bsz" = 2048 ] || { echo "block size $bsz, not 2048: stop"; exit 1; }
[ -f $D/a ] || { dd if=/dev/urandom of=$D/a bs=1M count=4 2>/dev/null; dd if=/dev/urandom of=$D/b bs=1M count=3 2>/dev/null; dd if=/dev/urandom of=$D/fill bs=1M count=54 2>/dev/null; }
[ "$3" = yes ] && printf '\200' | dd of=$I bs=1 seek=$((2048 + 2047)) conv=notrunc 2>/dev/null
# stray bit is block 16383: the filler may want it; it is marked used, so the
# allocator skips it, and checkfs counts it as "could be freed".
$BS $I > $D/out-$L.txt 2>&1 <<CMDS
cp :$D/a /myfs/a
sync
cp :$D/fill /myfs/fill
sync
info
rm /myfs/a
checkfs
cp :$D/b /myfs/b
info
sync
checkfs -c
quit
CMDS
echo "bfs_shell exit $?"
grep -v "^fssh:/> *$" $D/out-$L.txt | grep -E "nodes checked|not allocated|already set|could be freed|free|used|rror|weren't|b \.|a \.|fill \.|No space|bfs:" 
