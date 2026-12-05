#!/bin/sh
# bfs_zero_log_test.sh <bfs_shell>
#
# A superblock whose log has zero blocks (a damaged or crafted disk: nothing
# validates log_blocks.length) must not crash the mount; the volume should
# mount read-only. ReplayLog() computing positions modulo the log size
# divided by zero there.
BFS_SHELL=$1
[ -x "$BFS_SHELL" ] || { echo "usage: $0 <bfs_shell>"; exit 2; }
DIR=$(mktemp -d /tmp/bfs_zerolog.XXXXXX) || exit 1
trap 'rm -rf "$DIR"' EXIT

dd if=/dev/zero of="$DIR/image" bs=1048576 count=16 2> /dev/null || exit 1
"$BFS_SHELL" --initialize "$DIR/image" zerolog > /dev/null 2>&1 \
	|| { echo "FAIL: could not initialize the image"; exit 1; }
# superblock at byte 512, log_blocks (block_run) at +88, its length (uint16) at +94
printf '\000\000' | dd of="$DIR/image" bs=1 seek=606 conv=notrunc 2> /dev/null
[ "$(od -A n -t u2 -j 606 -N 2 "$DIR/image" | tr -d ' ')" = 0 ] \
	|| { echo "FAIL: could not set the log length to 0"; exit 1; }

printf 'ls /myfs\nquit\n' | timeout -s KILL 60 "$BFS_SHELL" "$DIR/image" \
	> "$DIR/out" 2>&1
status=$?
if [ $status -ge 128 ]; then
	echo "FAIL: bfs_shell died with signal $((status - 128)) mounting a volume with a zero-length log"
	tail -3 "$DIR/out"
	exit 1
fi
grep -q "Mounting FS failed" "$DIR/out" && { echo "FAIL: the volume does not mount at all"; tail -3 "$DIR/out"; exit 1; }
grep -q "\.\.$" "$DIR/out" || { echo "FAIL: no directory listing (exit $status)"; tail -5 "$DIR/out"; exit 1; }
echo "PASS: a volume with a zero-length log mounts (read-only) without crashing"
exit 0
