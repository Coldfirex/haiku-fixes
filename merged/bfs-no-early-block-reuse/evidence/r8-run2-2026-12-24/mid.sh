#!/bin/sh
# mid.sh <bfs_shell> <label>: 32 MiB, 1 KiB blocks (4 bitmap blocks); a 24 MiB file is deleted and checkfs (repair) runs in the same session,
# so its frees are pending; then checkfs -c twice. A leak shows as "blocks could be freed".
BS=$1; L=$2; D=/tmp/r8t; mkdir -p $D; I=$D/img-$L
rm -f $I; dd if=/dev/zero of=$I bs=1M count=32 2>/dev/null
$BS --initialize -n $I mid "block_size 1024" > /dev/null 2>&1 || { echo "init failed"; exit 1; }
dd if=/dev/urandom of=$D/big bs=1M count=24 2>/dev/null; echo keep > $D/k
printf 'cp :%s/big /myfs/big\ncp :%s/k /myfs/keep\nsync\nquit\n' $D $D | $BS $I > $D/mk-$L.txt 2>&1
grep -a -i "error\|fail" $D/mk-$L.txt
perl ~/r8t/dmg.pl $I
run() { echo "--- $L: $*"; printf '%s\n' "$@" "ls /myfs" "quit" | $BS $I > $D/out-$L.txt 2>&1
	grep -a -iE "checkfs status|rror|fail|not allocated|already set|could be freed|big|keep|panic|assert" $D/out-$L.txt | grep -v "^fssh:/> *$"; }
run "rm /myfs/big" "checkfs"
run "checkfs -c"
run "checkfs -c"
