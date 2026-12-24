#!/bin/sh
# wt2.sh <bfs_shell> <label>: a 256 KiB file gets S_ATTR in its mode (wrong type in a directory).
# Session 1: checkfs -c. Session 2: checkfs (repair), then rm of the file (only there if the removal failed), sync.
# Session 3+4: checkfs -c twice. A leak shows as "blocks could be freed".
BS=$1; L=$2; D=/tmp/nxwt; mkdir -p $D; I=$D/img-$L
rm -f $I; dd if=/dev/zero of=$I bs=1M count=16 2>/dev/null
$BS --initialize -n $I wt "block_size 2048" > /dev/null 2>&1 || { echo "init failed"; exit 1; }
dd if=/dev/urandom of=$D/v bs=1k count=256 2>/dev/null; echo keep > $D/k
printf 'cp :%s/v /myfs/wt_victim\ncp :%s/k /myfs/keep\nsync\nquit\n' $D $D | $BS $I > $D/mk-$L.txt 2>&1
n=$(perl ~/nx/wt.pl $I); echo "$L: inodes changed: $n (want 1)"; [ "$n" = 1 ] || exit 1
run() { echo "--- $L: $*"; printf '%s\nls /myfs\nquit\n' "$@" | $BS $I > $D/out-$L.txt 2>&1
	grep -a -iE "checkfs status|wrong type|rror|fail|not allocated|already set|could be freed|wt_victim|keep|rm:" $D/out-$L.txt | grep -v "^fssh:/> *$"; }
run "checkfs -c"
run "checkfs" "rm /myfs/wt_victim" "sync"
run "checkfs -c"
run "checkfs -c"
