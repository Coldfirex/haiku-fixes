#!/bin/sh
# wt3.sh <bfs_shell> <label>: three cases, each its own 16 MiB image with 2 KiB blocks; the victim gets S_ATTR in its mode (wrong type in a directory):
# file = 256 KiB file; attr = 256 KiB file with a 3000 byte attribute (own attribute directory and inode); dir = directory holding a 256 KiB file.
# checkfs (repair) removes the entry; checkfs -c afterwards shows a leak as "blocks could be freed".
BS=$1; L=$2; D=/tmp/wt3; mkdir -p $D
dd if=/dev/urandom of=$D/v bs=1k count=256 2>/dev/null; echo keep > $D/k
cp $D/v $D/va; addattr -t string bigattr "$(head -c 3000 /dev/zero | tr '\0' x)" $D/va; echo "attr on host: $(catattr bigattr $D/va 2>/dev/null | wc -c)"
for c in file attr dir; do
	I=$D/img-$L-$c; rm -f $I; dd if=/dev/zero of=$I bs=1M count=16 2>/dev/null
	$BS --initialize -n $I wt "block_size 2048" > /dev/null 2>&1 || { echo "init failed"; exit 1; }
	case $c in
	file) cmds="cp :$D/v /myfs/wt_victim";;
	attr) cmds="cp :$D/va /myfs/wt_victim";;
	dir) cmds="mkdir /myfs/wt_victim
cp :$D/v /myfs/wt_victim/child";;
	esac
	printf '%s\ncp :%s/k /myfs/keep\nsync\nquit\n' "$cmds" $D | $BS $I > $D/mk.txt 2>&1; grep -a -i "error\|fail" $D/mk.txt
	n=$(perl ~/wt3/wtn.pl $I wt_victim); echo "=== $L $c: inodes changed: $n (want 1)"; [ "$n" = 1 ] || continue
	for k in "checkfs" "checkfs -c"; do printf '%s\nls /myfs\nquit\n' "$k" | $BS $I > $D/out.txt 2>&1
		echo "--- $L $c: $k"; grep -a -iE "checkfs status|wrong type|rror|fail|not allocated|already set|could be freed|wt_victim|keep|panic|assert" $D/out.txt | grep -v "^fssh:/> *$"; done
done
