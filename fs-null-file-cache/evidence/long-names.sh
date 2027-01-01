#!/bin/bash
# long-remote.sh: what a rename does when the file itself can't be loaded; only prints the results, to compare two drivers
export LC_ALL=C
W=/boot/home/fstest; MNT=$W/mnt; LOG=$W/fstest.log; NM=$W/nmop; I=$W/lg.img; mkdir -p $MNT; cd $W || exit 1; : > $LOG
say() { echo "$*" >> $LOG; sync; }
mounted() { [ "$(stat -c %d $MNT)" != "$(stat -c %d $W)" ]; }
um() { local k; cd $W; for k in $(seq 1 30); do unmount $MNT > /dev/null 2>&1; mounted || return 0; sleep 1; done; say "FAIL unmount"; }
again() { um; mount -t ntfs "$D" $MNT && mounted || say "FAIL mount"; }
dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null; D=$(diskimage register $I 2>&1 | grep -oE "/dev/disk/[^ \"]*" | head -1)
[ -n "$D" ] && mkfs -q -t ntfs "$D" lgtest > /dev/null 2>&1 && mount -t ntfs "$D" $MNT && mounted || { say "FAIL setup"; say "passed 0 failed 1"; say FSTEST-END; exit 1; }
mkdir $MNT/i; echo two > $MNT/i/f1; again
say "RUN  no memory for the name while the file is loaded"; say "INFO rename: $($NM init rename $MNT/i/f1 $MNT/i/f3 2>&1), folder: $(ls $MNT/i | tr '\n' ' ')"
say "INFO read: $(cat $MNT/i/f1 $MNT/i/f3 2>&1 | tr '\n' ' ')"
l=$(printf "%0120d" 0); mkdir -p $MNT/d/e; echo deep > $MNT/d/e/$l; mv $MNT/d/e $MNT/d/$l; mv $MNT/d $MNT/$l; again
s() { sed "s/$l/L/g"; }
say "RUN  path of 362 bytes"; say "INFO read: $(cat $MNT/$l/$l/$l 2>&1 | s)"; say "INFO rename in the folder: $($NM off rename $MNT/$l/$l/$l $MNT/$l/$l/x$l 2>&1 | s), folder: $(ls $MNT/$l/$l | s)"
n=$(ls $MNT/$l/$l | head -n 1); say "INFO move to the root: $($NM off rename $MNT/$l/$l/$n $MNT/short 2>&1 | s), folder: $(ls $MNT/$l/$l | s), $(cat $MNT/short 2>&1)"
um; diskimage unregister "$D" > /dev/null 2>&1; say "passed 1 failed 0"; say FSTEST-END
