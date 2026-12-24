#!/bin/sh
# step2_test.sh <bfs_shell>: bfs-journal-ioerror step 2. Device writes fail
# everywhere except the superblock block and the log, so log writes work but
# writing back the logged blocks fails. Needs fail-writes-range.patch (fs_shell)
# and detach-note.patch (bfs, test only: prints when a sub transaction is
# detached).
# Cases: A  write-back fails, device recovers before unmount
#        A2 write-back fails until unmount, then a clean remount (replay)
#        B  like A2 with 3000 creates and no sync (detached sub transaction)
# Every case: no panic/"still open"/hang; remount: checkfs clean, data synced
# before the failure intact; data logged during the failure replayed (A, A2).
BFS_SHELL=${1:-bfs_shell}
DIR=$(mktemp -d "${TMPDIR:-/tmp}/ioe2.XXXXXX") || exit 1
trap 'rm -rf "$DIR"' EXIT
IMAGE=$DIR/image; R=0
run() { printf '%s\nquit\n' "$1" | timeout -s KILL 300 "$BFS_SHELL" "$IMAGE" > "$DIR/out" 2>&1; }
bad() { echo "FAIL $C: $*"; echo "--- output (last 40 lines):"; tail -40 "$DIR/out"; R=1; }
u32() { od -An -tu4 -j $1 -N4 "$IMAGE" | tr -d ' '; }
u16() { od -An -tu2 -j $1 -N2 "$IMAGE" | tr -d ' '; }
fresh() {
	rm -f "$IMAGE"; dd if=/dev/zero of="$IMAGE" bs=1048576 count=32 2>/dev/null
	"$BFS_SHELL" --initialize "$IMAGE" ioe2 > "$DIR/out" 2>&1 || { bad "initialize"; return 1; }
	BS=$(u32 552); SHIFT=$(u32 588); AG=$(u32 600); ST=$(u16 604); LEN=$(u16 606)
	LOGOFF=$(( ((AG << SHIFT) + ST) * BS )); LOGLEN=$(( LEN * BS ))
	EXC="0 $BS $LOGOFF $LOGLEN"
	echo "  $C: block size $BS, log at byte $LOGOFF, $LEN blocks; exempt: $EXC"
}
check_run() { # <what>
	st=$1
	[ $st -eq 137 ] && { bad "hung (killed after 300 s)"; return 1; }
	grep -q "PANIC\|panic\|still open" "$DIR/out" && { bad "panic"; return 1; }
	[ $st -eq 0 ] || { bad "exit status $st"; return 1; }
	n=$(sed -n 's/^failed writes: //p' "$DIR/out" | tail -1)
	[ "${n:-0}" -gt 0 ] || { bad "no write failed (injection not active?)"; return 1; }
	echo "  $C: run ok, $n writes failed; $(grep -c 'switching to read-only' "$DIR/out") read-only switch, $(grep -c 'bfs-test: detached' "$DIR/out") detach notes"
	grep "journal:" "$DIR/out" | sort | uniq -c | head -5 | sed 's/^/    /'
}
remount() { # <files to compare...>
	run "checkfs
ls /myfs
$(for f in "$@"; do echo "cp /myfs/$f :$DIR/$(echo $f | tr / _).read"; done)"
	st=$?; [ $st -eq 0 ] || { bad "remount exit status $st"; return 1; }
	grep -q "PANIC\|panic" "$DIR/out" && { bad "panic on remount"; return 1; }
	grep -q "nodes checked" "$DIR/out" || { bad "checkfs did not run"; return 1; }
	grep -q "[1-9][0-9]* blocks not allocated\|[1-9][0-9]* blocks already set\|[1-9][0-9]* blocks could be freed\|invalid\|could not be opened" "$DIR/out" && { bad "checkfs found errors"; grep -i "blocks\|invalid\|opened" "$DIR/out" | head; return 1; }
	for f in "$@"; do cmp -s "$DIR/data" "$DIR/$(echo $f | tr / _).read" || { bad "/myfs/$f missing or damaged after replay"; return 1; }; done
	echo "  $C: remount ok, checkfs clean, intact: $*"
}
head -c 300000 /dev/urandom > "$DIR/data"

C=A; fresh && { run "mkdir /myfs/before
cp :$DIR/data /myfs/before/data
sync
fail_writes -1 $EXC
mkdir /myfs/during
cp :$DIR/data /myfs/during/data
sync
mkdir /myfs/after
touch /myfs/after/x
cp :$DIR/data /myfs/before/data2
sync
fail_writes
fail_writes 0"; check_run $? && remount before/data during/data; }

C=A2; fresh && { run "mkdir /myfs/before
cp :$DIR/data /myfs/before/data
sync
fail_writes -1 $EXC
mkdir /myfs/during
cp :$DIR/data /myfs/during/data
sync
mkdir /myfs/after
touch /myfs/after/x
sync
fail_writes"; check_run $? && remount before/data during/data; }

C=B; fresh && { run "mkdir /myfs/before
cp :$DIR/data /myfs/before/data
sync
fail_writes -1 $EXC
mkdir /myfs/many
$(i=0; while [ $i -lt 3000 ]; do echo "touch /myfs/many/file-with-a-long-name-$i"; i=$((i+1)); done)
sync
fail_writes"; check_run $? && remount before/data; }

[ $R = 0 ] && echo PASS || echo "FAILED"
exit $R
