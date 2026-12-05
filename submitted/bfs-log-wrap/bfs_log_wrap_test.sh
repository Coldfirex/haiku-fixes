#!/bin/bash
# bfs_log_wrap_test.sh <bfs_shell binary> [syncs]
#
# A BFS log entry that ends exactly at the end of the log must store the log
# end as 0, not as the log size: ReplayLog() wraps to 0 and never meets a log
# end equal to the log size, so a crash in that state replays stale entries.
#
# A 32 MB volume has a 512 block log. Each "touch; sync" writes one small log
# entry, so the log wraps every hundred or so syncs. After every sync this
# reads log_start and log_end from the superblock on disk and fails if either
# equals the log size.
BFS_SHELL=$1; N=${2:-1500}
[ -x "$BFS_SHELL" ] || { echo "usage: $0 <bfs_shell> [syncs]"; exit 2; }
DIR=$(mktemp -d /tmp/bfs_logwrap.XXXXXX) || exit 1
IMAGE=$DIR/image
trap 'rm -rf "$DIR"' EXIT

dd if=/dev/zero of="$IMAGE" bs=1048576 count=32 2> /dev/null || exit 1
"$BFS_SHELL" --initialize "$IMAGE" logwrap > "$DIR/init" 2>&1 \
	|| { echo "FAIL: could not initialize the image"; cat "$DIR/init"; exit 1; }

# superblock at byte 512: log_blocks (block_run) at +88, length at +94;
# log_start at +96, log_end at +104 (little endian on x86)
field() { od -A n -t "$1" -j "$2" -N "$3" "$IMAGE" | tr -d ' '; }
LOGSIZE=$(field u2 606 2)
[ "$LOGSIZE" -gt 0 ] 2> /dev/null || { echo "FAIL: cannot read the log size"; exit 1; }

coproc SHELL_PROC { exec "$BFS_SHELL" "$IMAGE" 2>&1; }
# every command ends with the "fssh:/> " prompt: read up to the next '>'
prompt() { IFS= read -r -d '>' -t 60 line <&"${SHELL_PROC[0]}"; }
cmd() { echo "$1" >&"${SHELL_PROC[1]}"; prompt || { echo "FAIL: no answer to '$1' (bfs_shell hung or died)"; exit 1; }; }
prompt || { echo "FAIL: bfs_shell did not start"; exit 1; }

bad=0; wraps=0; last=0
for i in $(seq 1 $N); do
	if [ $((i % 3)) = 0 ]; then cmd "mkdir /myfs/d$i"; else cmd "touch /myfs/f$i"; fi
	cmd "sync"
	start=$(field d8 608 8); end=$(field d8 616 8)
	[ "$end" -lt "$last" ] && wraps=$((wraps + 1)); last=$end
	if [ "$start" -ge "$LOGSIZE" ] || [ "$end" -ge "$LOGSIZE" ]; then
		bad=$((bad + 1))
		[ $bad -le 3 ] && echo "after sync $i: log_start $start, log_end $end (log size $LOGSIZE)"
	fi
done
echo "quit" >&"${SHELL_PROC[1]}"; wait $SHELL_PROC_PID 2> /dev/null

if [ $bad -gt 0 ]; then
	echo "FAIL: log start/end equal to the log size after $bad of $N syncs ($wraps wraps)"
	exit 1
fi
[ $wraps -ge 3 ] || { echo "FAIL: the log wrapped only $wraps times; test did not cover it"; exit 1; }
echo "PASS: $N syncs, $wraps log wraps, log start/end always below the log size ($LOGSIZE)"
