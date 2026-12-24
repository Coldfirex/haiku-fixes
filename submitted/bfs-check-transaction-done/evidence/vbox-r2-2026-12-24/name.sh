#!/bin/sh
# name.sh <bfs_shell> <label>: inode name differs from its directory entry; checkfs repair renames it (or the rename fails)
BS=$1; L=$2; D=/tmp/ctd2; mkdir -p $D; I=$D/img-$L
rm -f $I; dd if=/dev/zero of=$I bs=1M count=16 2>/dev/null
$BS --initialize -n $I ctd2 "block_size 2048" > $D/init-$L.txt 2>&1 || { echo "init failed"; cat $D/init-$L.txt; exit 1; }
echo hello > $D/small
$BS $I > $D/mk-$L.txt 2>&1 <<CMDS
cp :$D/small /myfs/namecheck_q1
sync
quit
CMDS
# change the name stored in the inode (block starts with INODE_MAGIC1), not the b+tree key
n=$(perl ~/ctd2/fix.pl $I)
echo "$L: inode names changed: $n (want 1)"; [ "$n" = 1 ] || exit 1
for c in "checkfs" "checkfs -c"; do
	$BS $I > $D/out-$L.txt 2>&1 <<CMDS
$c
ls -l /myfs
quit
CMDS
	echo "--- $L: $c (bfs_shell exit $?)"; grep -v "^fssh:/> *$" $D/out-$L.txt | grep -a -iE "checkfs status|names|rror|fail|nodes checked|not allocated|already set|could be freed|namecheck|could not|differ"
done
