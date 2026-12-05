#!/bin/sh
# fs_shell_touch_test.sh <bfs_shell>: "touch" on a fresh volume (the first file
# bfs_shell opens gets file descriptor 0) must succeed and must not keep the
# file open: the volume has to unmount cleanly afterwards.
BFS_SHELL=$1
DIR=$(mktemp -d /tmp/fssh_touch.XXXXXX) || exit 1
trap 'rm -rf "$DIR"' EXIT
dd if=/dev/zero of="$DIR/image" bs=1048576 count=16 2> /dev/null
"$BFS_SHELL" --initialize "$DIR/image" touch > /dev/null 2>&1 || { echo "FAIL: initialize"; exit 1; }
printf 'touch /myfs/file\nquit\n' | "$BFS_SHELL" "$DIR/image" > "$DIR/out" 2>&1
status=$?
if grep -q "Failed to make file\|Unmounting FS failed" "$DIR/out" || [ $status -ne 0 ]; then
	echo "FAIL (exit $status): $(grep "Error" "$DIR/out" | tr '\n' ' ')"; exit 1
fi
printf 'ls /myfs\nquit\n' | "$BFS_SHELL" "$DIR/image" 2>&1 | grep -q "file" || { echo "FAIL: file missing after remount"; exit 1; }
echo "PASS: touch created the file, volume unmounted cleanly"
