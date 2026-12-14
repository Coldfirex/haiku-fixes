#!/bin/bash
# Make the BFS seed images for bfsfuzz.py with bfs_shell (VM 101).
# File contents are zeros, so the non-zero blocks are the metadata.
set -e
SH=$1; OUT=$2; AA=$(dirname $1)/addattr
mkdir -p $OUT; cd $OUT
H=$OUT/host; rm -rf $H; mkdir -p $H/dir $H/big $H/deep/a/b/c/d $H/frag
head -c 100 /dev/zero > $H/small
head -c 300000 /dev/zero > $H/medium
for i in $(seq 1 20); do head -c $((i * 37)) /dev/zero > $H/dir/f$i; done
for i in $(seq 1 400); do : > $H/big/entry_with_a_longer_name_$i; done
for i in $(seq 1 5); do : > $H/deep/a/b/c/d/x$i; done
ln -s small $H/link
: > $H/attrs
# attributes through the build host attribute layer (as bfs_shell reads them)
$AA -t string small_attr hello $H/attrs
$AA -t string big_attr "$(head -c 2000 /dev/zero | tr "\\0" a)" $H/attrs
$AA -t int32 num_attr 42 $H/attrs
$AA -t string f1_attr x $H/dir/f1
for i in $(seq 1 60); do head -c 3000 /dev/zero > $H/frag/p$i; done
head -c 3000000 /dev/zero > $H/huge

mk() {	# name, size MB, block size
	rm -f $1.img; dd if=/dev/zero of=$1.img bs=1M count=$2 status=none
	$SH --initialize -n $1.img fuzz "block_size $3" > /dev/null
	# fragment the free space: copy 60 small files, delete every other one,
	# then copy the large files into the holes (indirect, double indirect)
	{
		echo "cp -r :$H/frag /myfs/frag"
		for i in $(seq 2 2 60); do echo "rm /myfs/frag/p$i"; done
		for f in small medium attrs dir big deep; do
			echo "cp -r :$H/$f /myfs/$f"
		done
		echo "cp :$H/huge /myfs/huge"
		echo "ln -s small /myfs/link"
		echo "ln -s /myfs/dir/f1 /myfs/deep/abslink"
		echo "mkindex -t string fuzz_str"
		echo "sync"
		echo "quit"
	} | $SH $1.img > $1.log 2>&1
	echo "$1: $(echo 'ls /myfs
listattr -l /myfs/attrs
quit' | $SH $1.img 2>&1 | tr '\n' ' ' | cut -c1-200)"
}
mk seed1k 8 1024
mk seed2k 16 2048
mk seed4k 24 4096
# small volume: few allocation groups, bitmap and log close together
mk seed1k-small 4 1024

# a volume with an unreplayed log: start a write session and kill it
cp seed1k.img seed1k-log.img
( { echo "mkdir /myfs/logtest"; for i in $(seq 1 40); do echo "touch /myfs/logtest/t$i"; done; sleep 4; } | $SH seed1k-log.img > /dev/null 2>&1 ) &
sleep 3; pkill -9 -f "bfs_shell seed1k-log.img" || true; wait
python3 - <<'PY'
import struct
for n in ["seed1k", "seed1k-log"]:
	d = open(n + ".img", "rb").read(1024)
	s, e = struct.unpack_from("<qq", d, 512 + 96)
	flags = struct.unpack_from("<i", d, 512 + 84)[0]
	print("%s: log_start %d log_end %d flags 0x%x" % (n, s, e, flags))
PY
ls -l *.img
