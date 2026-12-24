#!/bin/sh
# wt.sh <bfs_shell> <label>: a regular file gets S_ATTR in its mode (wrong type in a directory); checkfs removes it; does a recheck find its blocks unowned?
BS=$1; L=$2; D=/tmp/ctd2wt; mkdir -p $D; I=$D/img-$L
rm -f $I; dd if=/dev/zero of=$I bs=1M count=16 2>/dev/null
$BS --initialize -n $I wt "block_size 2048" > /dev/null 2>&1 || { echo "init failed"; exit 1; }
dd if=/dev/urandom of=$D/v bs=1k count=256 2>/dev/null; echo keep > $D/k
$BS $I > $D/mk-$L.txt 2>&1 <<CMDS
cp :$D/v /myfs/wt_victim
cp :$D/k /myfs/keep
sync
quit
CMDS
n=$(perl ~/ctd2/wt.pl $I); echo "$L: inodes changed: $n (want 1)"; [ "$n" = 1 ] || exit 1
for c in "checkfs -c" "checkfs" "checkfs -c" "checkfs" "checkfs -c"; do
	$BS $I > $D/out-$L.txt 2>&1 <<CMDS
$c
ls /myfs
quit
CMDS
	echo "--- $L: $c"; grep -a -iE "checkfs status|wrong|type|rror|fail|not allocated|already set|could be freed|wt_victim|keep|bfs:" $D/out-$L.txt | grep -v "^fssh:/> *$"
done
