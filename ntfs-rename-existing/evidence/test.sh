#!/bin/bash
# nr-remote.sh over|target|unlink|open|evict|all: files on ntfs that are renamed over others or removed.
# The unfixed version is expected to crash in each of the first three, so they run one per boot there.
export LC_ALL=C
W=/boot/home/fstest; MNT=$W/mnt; LOG=$W/fstest.log; NM=$W/nmop; I=$W/nr.img; P=0; N=0; MODE=$2
mkdir -p $MNT; cd $W || exit 1; : > $LOG
say() { echo "$*" >> $LOG; sync; }
is() { if [ "$2" = "$3" ]; then P=$((P+1)); say "PASS $1: $2"; else N=$((N+1)); say "FAIL $1: got '$2', want '$3'"; fi; }
mounted() { [ "$(stat -c %d $MNT)" != "$(stat -c %d $W)" ]; }
um() { local k; cd $W; for k in $(seq 1 30); do unmount $MNT > /dev/null 2>&1; mounted || { echo yes; return; }; sleep 1; done; echo no; }
again() { is "unmount" "$(um)" yes; mount -t ntfs "$D" $MNT && mounted || say "FAIL mount"; }
all() { ls -A $1 | tr '\n' ' '; }
want() { [ "$MODE" = all ] || [ "$MODE" = $1 ]; }
rm -f $I; dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null; D=$(diskimage register $I 2>&1 | grep -oE "/dev/disk/[^ \"]*" | head -1)
[ -n "$D" ] && mkfs -q -t ntfs "$D" nrtest > /dev/null 2>&1 && mount -t ntfs "$D" $MNT && mounted || { say "FAIL setup"; say "passed 0 failed 1"; say FSTEST-END; exit 1; }
mkdir $MNT/e; E=$MNT/e
if want over; then mkdir $E/o; echo A > $E/o/a; echo B > $E/o/b; sync
	say "RUN  over: rename a file over one that was just written"; is "over: rename" "$($NM off rename $E/o/a $E/o/b 2>&1) $(cat $E/o/b) $(all $E/o)" "OK A b "; fi
if want target; then mkdir $E/t $E/t2; echo A > $E/t/a; echo B > $E/t2/b; again
	say "RUN  target: rename over a file that isn't in memory"; is "target: rename" "$($NM off rename $E/t/a $E/t2/b 2>&1) $(cat $E/t2/b) $(all $E/t)$(all $E/t2)" "OK A b "; fi
if want unlink; then mkdir $E/u; echo A > $E/u/a; echo B > $E/u/b; mkdir $E/u/d; again
	say "RUN  unlink: remove a file that isn't in memory"; is "unlink: remove" "$($NM off unlink $E/u/a 2>&1) $(all $E/u)" "OK b d "
	again; say "RUN  unlink: remove a folder that isn't in memory"; is "unlink: remove a folder" "$($NM off rmdir $E/u/d 2>&1) $(all $E/u)" "OK b "; fi
if want open; then mkdir $E/p
	say "RUN  a file that is open is replaced"; echo old > $E/p/b; echo new > $E/p/a; exec 7< $E/p/b
	is "open: rename" "$($NM off rename $E/p/a $E/p/b 2>&1) $(cat <&7) $(cat $E/p/b)" "OK old new"; exec 7<&-; is "open: nothing left after closing" "$(all $E/p)" "b "
	say "RUN  the same, file loaded by the rename's own lookup"; echo old2 > $E/p/c; echo new2 > $E/p/d; again; exec 7< $E/p/c
	is "open 2: rename" "$($NM off rename $E/p/d $E/p/c 2>&1) $(cat <&7) $(cat $E/p/c)" "OK old2 new2"; exec 7<&-; is "open 2: nothing left after closing" "$(all $E/p)" "b c "
	say "RUN  open file replaced from another folder"; mkdir $E/q $E/q2; echo old3 > $E/q2/b; echo new3 > $E/q/a; exec 7< $E/q2/b
	is "open 3: rename" "$($NM off rename $E/q/a $E/q2/b 2>&1) $(cat <&7) $(cat $E/q2/b)" "OK old3 new3"; exec 7<&-; is "open 3: nothing left after closing" "$(all $E/q)$(all $E/q2)" "b "; fi
if want evict; then mkdir $E/g; again; G=.ghost-ntfs-3g-0000000000000000000; echo G1 > $E/g/${G}1; echo G2 > $E/g/${G}2; echo X > $E/g/x
	say "RUN  old hidden names: remove one"; is "hidden: remove the first" "$($NM off unlink $E/g/${G}1 2>&1) $(cat $E/g/${G}2) $(all $E/g)" "OK G2 ${G}2 x "
	is "hidden: remove another file" "$($NM off unlink $E/g/x 2>&1) $(cat $E/g/${G}2) $(all $E/g)" "OK G2 ${G}2 "; is "hidden: files can be created" "$(for k in 1 2 3; do echo n$k > $E/g/n$k; done 2>&1; cat $E/g/n?|tr '\n' ' ')" "n1 n2 n3 "
	mkdir $E/v; echo A > $E/v/a; echo B > $E/v/b; echo C > $E/v/c; sync; T0=$(grep -ac "ntfs: TEST: evicting" /boot/system/var/log/syslog)
	say "RUN  evict: remove a file whose node is being evicted"; rm -f ms; is "evict: remove" "$($NM evict unlink $E/v/a 2>&1) $(all $E/v)" "OK b c "; say "TIME evict: remove $(cat ms) ms"
	say "RUN  evict: the name can be used again"; echo A2 > $E/v/a; is "evict: same name again" "$(cat $E/v/a) $(all $E/v)" "A2 a b c "
	say "RUN  evict: rename over a file whose node is being evicted"; rm -f ms; is "evict: rename" "$($NM evict rename $E/v/b $E/v/c 2>&1) $(cat $E/v/c) $(all $E/v)" "OK B a c "; say "TIME evict: rename $(cat ms) ms"
	echo S > $E/v/s; sync; say "RUN  slow: remove a file whose node takes 60 s to evict"; rm -f ms; is "slow: remove" "$($NM slow unlink $E/v/s 2>&1) $(all $E/v)" "OK a c "; say "TIME slow: remove $(cat ms) ms"
	L0=$(grep -ac "ntfs: TEST: loading" /boot/system/var/log/syslog); echo D > $E/v/d; sync; say "RUN  load: remove a file whose node is being loaded"; rm -f ms; is "load: remove" "$($NM load unlink $E/v/d 2>&1) $(all $E/v)" "OK a c "; T=$(cat ms); say "TIME load: remove $T ms"; is "load: waited for the lock once, 5 to 15 s" "$([ $T -ge 5000 ] && [ $T -lt 15000 ] && echo yes || echo no)" yes
	sleep 2; L1=$(grep -ac "ntfs: TEST: loading" /boot/system/var/log/syslog); is "load: the node was loaded meanwhile" "$([ $L1 -gt $L0 ] && echo yes || echo no)" yes
	sleep 2; T1=$(grep -ac "ntfs: TEST: evicting" /boot/system/var/log/syslog); is "evict: nodes were evicted" "$([ $((T1-T0)) -ge 2 ] && echo yes || echo "no ($((T1-T0)))")" yes; again; is "evict: same after mounting again" "$(all $E/v)$(cat $E/v/a $E/v/c | tr '\n' ' ')" "a c A2 B "; fi
if [ "$MODE" = all ]; then
	say "RUN  open empty folder is replaced"; mkdir $E/g1 $E/g2; echo in > $E/g1/x; exec 7< $E/g2; is "open folder replaced" "$($NM off rename $E/g1 $E/g2 2>&1) $(all $E/g2)" "OK x "; exec 7<&-
	say "RUN  an open file is removed"; echo gone > $E/p/g; exec 7< $E/p/g; is "removed while open" "$($NM off unlink $E/p/g 2>&1) $(cat <&7)" "OK gone"; exec 7<&-; is "nothing left after closing" "$(all $E/p)" "b c "
	say "RUN  folder over an empty folder"; mkdir $E/f1 $E/f2; echo in > $E/f1/x; is "folder over folder" "$($NM off rename $E/f1 $E/f2 2>&1) $(all $E/f2)$(cd $E/f2 && /bin/pwd -P)" "OK x $E/f2"
	mkdir $E/f3; say "RUN  folder over a folder that isn't empty"; r="$($NM off rename $E/f3 $E/f2 2>&1)"; is "refused" "$(echo $r | grep -c OK) $(all $E/f2)" "0 x "
	say "RUN  300 renames over the same file"; c=0; echo 0 > $E/p/n; for k in $(seq 1 300); do echo $k > $E/p/m; [ "$($NM off rename $E/p/m $E/p/n 2>&1) $(cat $E/p/n)" = "OK $k" ] && c=$((c+1)); done; is "300 renames" "$c $(all $E/p)" "300 b c n "
	say "RUN  missing file"; is "missing" "$($NM off unlink $E/p/zz 2>&1)" "No such file or directory"
	L="$(cd $MNT; find . | sort | tr '\n' ' ')"; again; is "same files after mounting again" "$(cd $MNT; find . | sort | tr '\n' ' ')" "$L"; is "contents" "$(cat $E/p/b $E/p/c $E/p/n $E/f2/x | tr '\n' ' ')" "new new2 300 in "; fi
is "last unmount" "$(um)" yes; diskimage unregister "$D" > /dev/null 2>&1
say "passed $P failed $N"; say FSTEST-END
