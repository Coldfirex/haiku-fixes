#!/bin/sh
# bfs_fsync_durability_test.sh <bfs_shell built with fsync-snapshot.patch>
#
# Data a program fsync()ed must survive a crash. This test needs no crash:
# after fsync() returns, "snapshot" copies the image as it is on disk at that
# moment (bfs_shell still has its dirty cache, nothing else is written), and
# the copy is then mounted (journal replay) and checked.
#
#  1. mkdir /myfs/d; sync          (the directory is on disk)
#  2. three files copied in, each fsync()ed: 1 KB, 64 KB, 300 KB
#  3. snapshot of the image        (= a crash right after the last fsync)
#  4. mount the snapshot, checkfs, read the three files back and compare
BFS_SHELL=$1
[ -x "$BFS_SHELL" ] || { echo "usage: $0 <bfs_shell>"; exit 2; }
DIR=$(mktemp -d /tmp/bfs_fsync.XXXXXX) || exit 1
trap 'rm -rf "$DIR"' EXIT

fail()
{
	echo "FAIL: $1"
	echo "--- bfs_shell output:"
	cat "$DIR/out"
	exit 1
}

run_shell()
{
	printf '%s\nquit\n' "$2" | timeout -s KILL 120 "$BFS_SHELL" "$1" \
		> "$DIR/out" 2>&1
}

dd if=/dev/zero of="$DIR/image" bs=1048576 count=32 2> /dev/null || exit 1
"$BFS_SHELL" --initialize "$DIR/image" fsynctest > "$DIR/out" 2>&1 \
	|| fail "could not initialize the image"
head -c 1024 /dev/urandom > "$DIR/f1"
head -c 65536 /dev/urandom > "$DIR/f2"
head -c 300000 /dev/urandom > "$DIR/f3"

run_shell "$DIR/image" "mkdir /myfs/d
sync
fsync_cp $DIR/f1 /myfs/d/f1
fsync_cp $DIR/f2 /myfs/d/f2
fsync_cp $DIR/f3 /myfs/d/f3
snapshot $DIR/snap"
[ $? -eq 0 ] || fail "bfs_shell failed while writing"
[ $(grep -c "^.*fsynced " "$DIR/out") -eq 3 ] || fail "fsync_cp did not complete"
grep -q "snapshot written" "$DIR/out" || fail "no snapshot"

run_shell "$DIR/snap" "checkfs
ls /myfs/d
cp /myfs/d/f1 :$DIR/f1.read
cp /myfs/d/f2 :$DIR/f2.read
cp /myfs/d/f3 :$DIR/f3.read"
grep -q "PANIC" "$DIR/out" && fail "panic when mounting the snapshot"
grep -q "Mounting FS failed" "$DIR/out" && fail "the snapshot does not mount"
grep -q "[1-9][0-9]* blocks not allocated\|[1-9][0-9]* blocks already set\|invalid\|could not be opened" \
	"$DIR/out" && fail "checkfs found errors in the snapshot"

lost=""
for f in f1 f2 f3; do
	cmp -s "$DIR/$f" "$DIR/$f.read" 2> /dev/null || lost="$lost $f"
done
[ -z "$lost" ] || fail "fsync()ed data lost or damaged after the crash:$lost"

echo "PASS: 3 fsync()ed files intact after the crash snapshot, checkfs clean"
exit 0
