#!/bin/bash
# ns-remote.sh: many threads replace, remove, and read the same files on ntfs,
# first with enough memory, then with almost none, so that the VFS evicts nodes.
export LC_ALL=C
W=/boot/home/fstest; MNT=$W/mnt; LOG=$W/fstest.log; I=$W/ns.img; P=0; N=0
SECS=${SECS:-120}; ROUNDS=${ROUNDS:-1 low1 low2 low3 low4 low5 low6}; mkdir -p $MNT; cd $W || exit 1; : > $LOG
say() { echo "$*" >> $LOG; sync; }
is() { if [ "$2" = "$3" ]; then P=$((P+1)); say "PASS $1: $2"; else N=$((N+1)); say "FAIL $1: got '$2', want '$3'"; fi; }
mounted() { [ "$(stat -c %d $MNT)" != "$(stat -c %d $W)" ]; }
um() { local k; cd $W; for k in $(seq 1 60); do unmount $MNT > /dev/null 2>&1; mounted || { echo yes; return; }; sleep 1; done; echo no; }
sys() { cat /var/log/syslog* 2>/dev/null | grep -ac "ntfs: TEST: waited"; }
test_lines() { cat $(ls -rt /var/log/syslog*) 2>/dev/null | grep -aE "ntfs: TEST|not becoming unbusy" | sed "s/^/LOG /" | cut -c1-200; }
dd if=/dev/zero of=$I bs=1M count=600 2>/dev/null; D=$(diskimage register $I 2>&1 | grep -oE "/dev/disk/[^ \"]*" | head -1)
for k in 1 2 3; do mkfs -q -t ntfs "$D" nstest > /dev/null 2>&1 < /dev/null && break; sleep 3; done
mount -t ntfs "$D" $MNT && mounted || { say "FAIL setup"; say "passed 0 failed 1"; say FSTEST-END; exit 1; }
w0=$(sys "ntfs: TEST: waited")
seen=$(test_lines | wc -l)
for r in $ROUNDS; do
	say "RUN  round $r"; w=$(sys "ntfs: TEST: waited"); hog=0
	[ $r = low1 ] && say "INFO first use of all memory: $(./memhog 24 420)"
	case $r in low*) ./memhog ${FREE:-3} $((SECS+8)) > hog.out 2>&1 & hog=$!; sleep 8;; esac
	./nrs run $MNT $SECS > nrs.out 2>&1; e=$?
	[ $hog = 0 ] || { wait $hog; say "INFO $(cat hog.out)"; }
	cat nrs.out >> $LOG; is "round $r: nothing bad" $e 0
	say "INFO round $r: waited for a node $(( $(sys "ntfs: TEST: waited") - w )) times"
	./nrs check $MNT > nrs.out 2>&1; e=$?; cat nrs.out >> $LOG; is "round $r: files right" $e 0
	test_lines > now.txt; tail -n +$((seen+1)) now.txt | tail -150 >> $LOG; seen=$(wc -l < now.txt)
	is "round $r: unmount" "$(um)" yes; mount -t ntfs "$D" $MNT && mounted || { say "FAIL mount"; N=$((N+1)); break; }
	./nrs check $MNT > nrs.out 2>&1; e=$?; cat nrs.out >> $LOG; is "round $r: files right after mounting again" $e 0
done
say "INFO waited for a node $(( $(sys "ntfs: TEST: waited") - w0 )) times in all rounds"
grep -a "ntfs" /var/log/syslog | grep -av "TEST" | cut -c1-150 | sed 's/.*KERN: //' | sort | uniq -c | sort -rn | head -5 >> $LOG
is "last unmount" "$(um)" yes; diskimage unregister "$D" > /dev/null 2>&1
say "passed $P failed $N"; say FSTEST-END
