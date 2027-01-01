#!/bin/bash
# nm-remote.sh: what the ntfs driver does without memory for a node's name.
# Needs a kernel and an ntfs add-on with the test-only change. The last step
# (getcwd() in a renamed folder) is expected to crash the unfixed version, so
# the last RUN line names the step that was reached.
export LC_ALL=C
W=/boot/home/fstest; MNT=$W/mnt; LOG=$W/fstest.log; NM=$W/nmop; I=$W/nm.img; P=0; N=0
mkdir -p $MNT; cd $W || exit 1; : > $LOG
say() { echo "$*" >> $LOG; sync; }
is() { if [ "$2" = "$3" ]; then P=$((P+1)); say "PASS $1: $2"; else N=$((N+1)); say "FAIL $1: got '$2', want '$3'"; fi; }
trig() { cat /var/log/syslog.old /var/log/syslog 2>/dev/null | grep -ac "ntfs: TEST: no memory for name"; }
listing() { ls -1 $MNT | tr '\n' ' '; }
mounted() { [ "$(stat -c %d $MNT)" != "$(stat -c %d $W)" ]; }
um() { local k; cd $W; for k in $(seq 1 30); do unmount $MNT > /dev/null 2>&1; mounted || { echo yes; return; }; sleep 1; done; echo no; }
T0=$(trig)
dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null; D=$(diskimage register $I 2>&1 | grep -oE "/dev/disk/[^ \"]*" | head -1)
[ -n "$D" ] && mkfs -q -t ntfs "$D" nmtest > /dev/null 2>&1 && mount -t ntfs "$D" $MNT && mounted || { say "FAIL setup"; say "passed 0 failed 1"; say FSTEST-END; exit 1; }
say "RUN  setup"; mkdir $MNT/dir1; echo one > $MNT/dir1/one; echo two > $MNT/file1; sync
is "off: create" "$($NM off create $MNT/n1 2>&1)" OK
is "off: rename" "$($NM off rename $MNT/n1 $MNT/n2 2>&1)" OK
B="$(listing)"
say "RUN  fail: create"; is "fail: create" "$($NM fail create $MNT/bad 2>&1)" ENOMEM; is "listing after it" "$(listing)" "$B"
say "RUN  fail: mkdir"; is "fail: mkdir" "$($NM fail mkdir $MNT/badd 2>&1)" ENOMEM; is "listing after it" "$(listing)" "$B"
say "RUN  fail: 200 creates"; c=0; for k in $(seq 1 200); do [ "$($NM fail create $MNT/b$k 2>&1)" = ENOMEM ] && c=$((c+1)); done; is "200 creates refused" $c 200; is "listing after it" "$(listing)" "$B"
say "RUN  fail: rename a file"; is "fail: rename a file" "$($NM fail rename $MNT/file1 $MNT/file2 2>&1)" ENOMEM; is "listing after it" "$(listing)" "$B"
t=$(( $(trig) - T0 )); say "INFO the driver was refused memory for a name $t times"; [ $t -ge 203 ] && is "the failure was forced" yes yes || is "the failure was forced" "$t" "at least 203"
say "RUN  fail: rename a folder, then getcwd() in it"
r=$($NM fail rename $MNT/dir1 $MNT/dir2 2>&1); say "INFO rename: $r"
d=$MNT/dir1; [ -d $d ] || d=$MNT/dir2
is "getcwd() in the folder" "$(cd $d && /bin/pwd -P)" "$MNT/dir1"
is "fail: rename a folder" "$r" ENOMEM; is "listing after it" "$(listing)" "$B"
say "RUN  off: everything works again"
is "off: rename a folder" "$($NM off rename $MNT/dir1 $MNT/dir2 2>&1)" OK
is "getcwd() after it" "$(cd $MNT/dir2 && /bin/pwd -P)" "$MNT/dir2"
is "off: create" "$($NM off create $MNT/bad 2>&1)" OK; echo three > $MNT/bad
is "unmount" "$(um)" yes
mount -t ntfs "$D" $MNT && mounted; is "listing after mounting again" "$(listing)" "bad dir2 file1 n2 "
is "contents" "$(cat $MNT/bad $MNT/dir2/one $MNT/file1 | tr '\n' ' ')" "three one two "
is "unmount 2" "$(um)" yes
# "init" fails the name only while a node is loaded. After a new mount, the file isn't in memory, and nothing before the rename loads it.
mount -t ntfs "$D" $MNT && mounted || say "FAIL mount 3"; t=$(trig); B="$(listing)"
say "RUN  init: rename a file that isn't in memory"; is "init: rename a file that isn't in memory" "$($NM init rename $MNT/file1 $MNT/file3 2>&1)" ENOMEM; is "listing after it" "$(listing)" "$B"; is "old name can be opened" "$(cat $MNT/file1 2>&1)" two
is "the same with memory" "$($NM off rename $MNT/file1 $MNT/file3 2>&1) $(cat $MNT/file3)" "OK two"
say "INFO refused $(( $(trig) - t )) times"; is "it was refused memory" "$([ $(( $(trig) - t )) -ge 1 ] && echo yes)" yes
say "RUN  off: renames that work"; mkdir -p $MNT/a/sub $MNT/b; echo A > $MNT/a/f; echo B > $MNT/b/f; echo in > $MNT/a/sub/x; sync
is "over an existing file, other folder" "$($NM off rename $MNT/a/f $MNT/b/f 2>&1) $(cat $MNT/b/f) $(ls $MNT/a | tr '\n' ' ')" "OK A sub "
is "folder to another folder" "$($NM off rename $MNT/a/sub $MNT/b/sub2 2>&1) $(cd $MNT/b/sub2 && /bin/pwd -P) $(cat $MNT/b/sub2/x) $(ls $MNT/b/sub2/.. | tr '\n' ' ')" "OK $MNT/b/sub2 in f sub2 "
is "folder into itself" "$($NM off rename $MNT/b $MNT/b/sub2/b 2>&1 | grep -c OK) $(ls $MNT/b | tr '\n' ' ')" "0 f sub2 "
echo old > $MNT/o1; echo new > $MNT/o2; exec 7< $MNT/o1; r=$($NM off rename $MNT/o2 $MNT/o1 2>&1); is "over a file that is open" "$r $(cat <&7) $(cat $MNT/o1)" "OK old new"; exec 7<&-
echo keep > $MNT/p1; exec 7< $MNT/p1; r=$($NM off rename $MNT/p1 $MNT/p2 2>&1); is "a file that is open" "$r $(cat <&7) $(cat $MNT/p2)" "OK keep keep"; exec 7<&-
# The whole path of the file gets 256 bytes or longer when the folders above it are renamed.
l=$(printf "%0120d" 0); mkdir -p $MNT/d/e; echo deep > $MNT/d/e/$l; mv $MNT/d/e $MNT/d/$l; mv $MNT/d $MNT/$l; is "unmount for the long path" "$(um)" yes; mount -t ntfs "$D" $MNT && mounted || say "FAIL mount long"
is "rename a file whose path is too long" "$($NM off rename $MNT/$l/$l/$l $MNT/$l/$l/x$l 2>&1) $(ls $MNT/$l/$l)" "ENOMEM $l"
is "move it to a short path" "$($NM off rename $MNT/$l/$l/$l $MNT/short 2>&1) $(ls $MNT/$l/$l) $([ -e $MNT/short ] || echo none)" "ENOMEM $l none"
say "INFO hidden leftovers: $(cd $MNT; find . -name ".*ghost*" -o -name "*ntfs-3g*" | tr "\n" " ")"
is "missing file" "$($NM off rename $MNT/nofile $MNT/q 2>&1)" "No such file or directory"; L="$(listing)"
is "unmount 3" "$(um)" yes; mount -t ntfs "$D" $MNT && mounted || say "FAIL mount 4"
is "listing after mounting again" "$(listing)" "$L"; is "contents after mounting again" "$(cd $MNT; cat b/f b/sub2/x o1 p2 | tr '\n' ' ')" "A in new keep "
say "INFO hidden leftovers after mounting again: $(cd $MNT; find . -name ".*ghost*" -o -name "*ntfs-3g*" | tr "\n" " ")"
# The folder stays in use here, so its node can't be loaded again in between.
mkdir $MNT/held; say "RUN  fail: rename a folder that a program is in, then getcwd()"; t=$(trig)
r="$(cd $MNT/held && { $NM fail rename $MNT/held $MNT/held2 2>&1; /bin/pwd -P; })"; say "INFO refused $(( $(trig) - t )) times, answer: $(echo $r)"
is "getcwd() in the folder in use" "$(echo $r)" "ENOMEM $MNT/held"; is "unmount 4" "$(um)" yes; diskimage unregister "$D" > /dev/null 2>&1
say "passed $P failed $N"; say FSTEST-END
