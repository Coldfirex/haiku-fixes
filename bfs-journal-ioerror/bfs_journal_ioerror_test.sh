#!/bin/sh
#
# Copyright 2026, Haiku, Inc. All rights reserved.
# Distributed under the terms of the MIT License.
#
# bfs_journal_ioerror_test.sh [bfs_shell]
#
# Regression test for a log write that fails (a disk that stops accepting
# writes, or is unplugged). BFS used to leave the failed transaction open
# and panic on the next one ("last transaction still open"), and it moved
# the log start past the broken entry anyway. Now the volume must:
#  - keep running and turn read-only,
#  - unmount cleanly once the device works again,
#  - pass checkfs, with everything synced before the failure still there.
#
# Uses the fs_shell "fail_writes" command to make device writes fail, and
# timeout(1) to catch a hang (the old code hangs in sync).
# Exit status 0 means pass.

BFS_SHELL=${1:-bfs_shell}
DIR=$(mktemp -d "${TMPDIR:-/tmp}/bfs_ioerror.XXXXXX") || exit 1
IMAGE=$DIR/image
trap 'rm -rf "$DIR"' EXIT

fail()
{
	echo "FAIL: $*"
	echo "--- bfs_shell output:"
	cat "$DIR/out"
	exit 1
}

# run_shell <commands>: run bfs_shell on the image, output to $DIR/out
run_shell()
{
	printf '%s\nquit\n' "$1" | timeout -s KILL 120 "$BFS_SHELL" "$IMAGE" \
		> "$DIR/out" 2>&1
}

dd if=/dev/zero of="$IMAGE" bs=1048576 count=32 2> /dev/null || exit 1
"$BFS_SHELL" --initialize "$IMAGE" ioerror > "$DIR/out" 2>&1 \
	|| fail "could not initialize the image"
head -c 300000 /dev/urandom > "$DIR/data" || exit 1

# 1. Data that is synced before the failure, then a change that cannot be
#    logged.
run_shell "mkdir /myfs/before
cp :$DIR/data /myfs/before/data
sync
fail_writes -1
mkdir /myfs/during
touch /myfs/during/file
sync
mkdir /myfs/after
fail_writes 0"
status=$?
[ $status -eq 124 ] || [ $status -eq 137 ] \
	&& fail "bfs_shell hung after the failed log write (killed after 120 s)"
grep -q "PANIC\|last transaction still open" "$DIR/out" \
	&& fail "bfs_shell panicked after the failed log write"
[ $status -eq 0 ] || fail "bfs_shell exited with status $status"

# 2. The volume must mount again (log replay), pass checkfs, and still hold
#    the data synced before the failure.
run_shell "checkfs
ls /myfs/before
cp /myfs/before/data :$DIR/data.read"
status=$?
[ $status -eq 0 ] || fail "bfs_shell exited with status $status on remount"
grep -q "PANIC" "$DIR/out" && fail "bfs_shell panicked on remount"
# checkfs always prints its counters ("0 blocks already set"): only non-zero
# counts and error messages are failures
grep -q "[1-9][0-9]* blocks not allocated\|[1-9][0-9]* blocks already set\|invalid\|could not be opened" \
	"$DIR/out" && fail "checkfs found errors"
grep -q "nodes checked" "$DIR/out" || fail "checkfs did not run"
cmp -s "$DIR/data" "$DIR/data.read" \
	|| fail "data synced before the failure is gone or damaged"

echo "PASS"
exit 0
