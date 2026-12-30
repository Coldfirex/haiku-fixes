#!/bin/bash
# nr-remote.sh over|target|unlink|open|evict|source|links|names|all: files on ntfs that are renamed over others or removed.
# The unfixed version is expected to crash in each of the first three, so they run one per boot there.
export LC_ALL=C
W=/boot/home/fstest; MNT=$W/mnt; LOG=$W/fstest.log; NM=$W/nmop; I=$W/nr.img; P=0; N=0; MODE=$1
mkdir -p $MNT; cd $W || exit 1; : > $LOG
case "$MODE" in over|target|unlink|open|evict|source|links|names|all) true;; *) echo "FAIL unknown mode '$MODE'" >> $LOG; echo "passed 0 failed 1" >> $LOG; echo FSTEST-END >> $LOG; exit 1;; esac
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
if want source; then mkdir $E/w $E/w2; for k in 1 2 3 4; do echo S$k > $E/w/s$k; done; echo T > $E/w/t4; sync
	T0=$(grep -ac "ntfs: TEST: evicting" /boot/system/var/log/syslog); L0=$(grep -ac "ntfs: TEST: loading" /boot/system/var/log/syslog)
	src() { rm -f ms; say "RUN  source: $1"; is "source: $1" "$($NM $2 rename $3 $4 2>&1) old:$([ -e $3 ] && echo there || echo gone) $(cat $4 2>&1)" "OK old:gone $5"; say "TIME source: $(cat ms) ms"; }
	src "rename a file whose node is being evicted" source $E/w/s1 $E/w/n1 S1
	src "move it to another folder" source $E/w/s2 $E/w2/n2 S2
	src "rename a file whose node is being loaded" sourceload $E/w/s3 $E/w/n3 S3
	src "rename it over another file" source $E/w/s4 $E/w/t4 S4
	is "source: folders" "$(all $E/w)$(all $E/w2)" "n1 n3 t4 n2 "; sleep 2
	T1=$(grep -ac "ntfs: TEST: evicting" /boot/system/var/log/syslog); L1=$(grep -ac "ntfs: TEST: loading" /boot/system/var/log/syslog); is "source: nodes were evicted and loaded" "$([ $((T1-T0)) -ge 4 ] && [ $L1 -gt $L0 ] && echo yes || echo "no $((T1-T0)) $((L1-L0))")" yes
	again; is "source: same after mounting again" "$(all $E/w)$(all $E/w2)$(cat $E/w/* $E/w2/* | tr '\n' ' ')" "n1 n3 t4 n2 S1 S3 S4 S2 "; fi
if want links; then mkdir $E/h; for k in 1 2 3; do echo L$k > $E/h/a$k; is "links: make b$k" "$($NM link rename $E/h/a$k $E/h/b$k 2>&1)" OK; done; again
	say "RUN  links: rename a file to another link of itself, not in memory"; is "links: not in memory" "$($NM off rename $E/h/a1 $E/h/b1 2>&1) $(cat $E/h/a1 $E/h/b1 2>&1 | tr '\n' ' ')" "OK L1 L1 "
	say "RUN  links: the same, in memory"; cat $E/h/a2 > /dev/null; is "links: in memory" "$($NM off rename $E/h/a2 $E/h/b2 2>&1) $(cat $E/h/a2 $E/h/b2 2>&1 | tr '\n' ' ')" "OK L2 L2 "
	say "RUN  links: the same, open"; exec 7< $E/h/b3; is "links: open" "$($NM off rename $E/h/a3 $E/h/b3 2>&1) $(cat <&7) $(cat $E/h/a3 $E/h/b3 2>&1 | tr '\n' ' ')" "OK L3 L3 L3 "; exec 7<&-
	say "RUN  links: replace one link by another file"; echo N > $E/h/n; is "links: replace one" "$($NM off rename $E/h/n $E/h/b1 2>&1) $(cat $E/h/a1 $E/h/b1 2>&1 | tr '\n' ' ')" "OK L1 N "
	is "links: folder" "$(all $E/h)" "a1 a2 a3 b1 b2 b3 "; again; is "links: same after mounting again" "$(all $E/h)$(cat $E/h/* | tr '\n' ' ')" "a1 a2 a3 b1 b2 b3 L1 L2 L3 N L2 L3 "
	mkdir $E/h2; echo L5 > $E/h/a5; is "links: make one in another folder" "$($NM link rename $E/h/a5 $E/h2/b5 2>&1)" OK; again
	say "RUN  links: rename to a link in another folder"; is "links: other folder" "$($NM off rename $E/h/a5 $E/h2/b5 2>&1) $(cat $E/h/a5 $E/h2/b5 2>&1 | tr '\n' ' ')" "OK L5 L5 "
	say "RUN  links: rename the last name while open"; exec 7< $E/h/a5; is "links: remove one, rename the other" "$($NM off unlink $E/h2/b5 2>&1) $($NM off rename $E/h/a5 $E/h2/c5 2>&1) $(cat <&7) $(all $E/h2 | sed -E "s/[.]ghost-ntfs-3g-[0-9]+/HIDDEN/")" "OK OK L5 HIDDEN c5 "; exec 7<&-; is "links: hidden name gone after closing" "$(all $E/h2)" "c5 "
	say "RUN  links: change only the case"; echo C > $E/h2/Foo; is "links: case only" "$($NM off rename $E/h2/Foo $E/h2/foo 2>&1) $(all $E/h2)" "OK c5 foo "; again; is "links: other folder after mounting again" "$(all $E/h2)$(cat $E/h2/* | tr '\n' ' ')" "c5 foo L5 C "; fi
if want names; then mkdir $E/s; WA="$W/nmwatch $E/s"; LF=$E/s/LongFileName.txt; SF=$E/s/LONGFI~1.TXT; no="No such file or directory"
	for k in short long; do echo $k > $LF; is "names: make a short name" "$($NM dos rename $LF $SF 2>&1)" OK; again; [ $k = short ] && r=$SF || r=$LF
	say "RUN  names: remove a file by its $k name"; is "names: both work" "$(cat $LF $SF 2>&1 | tr '\n' ' ')" "$k $k "; is "names: removed by the $k name" "$($WA "$NM off unlink $r" 2>&1 | tr '\n' ' ')" "OK  removed:LongFileName.txt end "
	for j in 1 2 3 4; do echo NEW > $E/s/new$j; done; is "names: neither name finds a new file" "$(cat $LF 2>&1 | grep -c "$no") $(cat $SF 2>&1 | grep -c "$no")" "1 1"; rm $E/s/new?; done
	echo L > $E/s/A; for k in B C; do is "names: make $k" "$($NM link rename $E/s/A $E/s/$k 2>&1)" OK; done; again
	say "RUN  names: a removal that fails"; exec 7< $E/s/C; is "names: remove A while open" "$($WA "$NM off unlink $E/s/A" 2>&1 | tr '\n' ' ')" "OK  removed:A end "
	is "names: removing B fails" "$($WA "$NM failrm unlink $E/s/B" 2>&1 | grep -v '^OK' | sed 's/^.*rror/ERROR/' | tr '\n' ' ') $(cat $E/s/B)" "ERROR  end  L"; is "names: remove B" "$($WA "$NM off unlink $E/s/B" 2>&1 | tr '\n' ' ')" "OK  removed:B end "; exec 7<&-
	for k in short long; do echo $k > $LF; is "names: make a short name again" "$($NM dos rename $LF $SF 2>&1)" OK; again; [ $k = short ] && r=$SF || r=$LF; exec 7< $LF
	say "RUN  names: remove an open file by its $k name"; is "names: open, removed by the $k name" "$($WA "$NM off unlink $r" 2>&1 | tr '\n' ' ') $(cat <&7) $(cat $LF $SF 2>&1 | grep -c "$no")" "OK  removed:LongFileName.txt end  $k 2"; exec 7<&-; is "names: nothing left of it" "$(all $E/s)" "C "; done
	for k in short long; do echo $k > $LF; is "names: make a short name to replace" "$($NM dos rename $LF $SF 2>&1)" OK; again; [ $k = short ] && { r=$SF; o=$LF; } || { r=$LF; o=$SF; }; echo N > $E/s/n
	say "RUN  names: rename over a file by its $k name"; is "names: replaced by the $k name" "$($NM off rename $E/s/n $r 2>&1) $(cat $r 2>&1) $(cat $o 2>&1 | grep -c "$no")" "OK N 1"; again; is "names: replaced, after mounting again" "$(cat $r 2>&1) $(cat $o 2>&1 | grep -c "$no")" "N 1"; rm $r; done
	is "names: folder" "$(all $E/s)" "C "; again; is "names: same after mounting again" "$(all $E/s)$(cat $E/s/C)" "C L"; fi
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
