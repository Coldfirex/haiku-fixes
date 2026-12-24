# tt291.sh <label> [k] (VM 109 or 108): bfs-check-incomplete-repair. injrem (INJECT* files/dir checkfs can't open in an
# injected build, repair, remount, fill, remount, compare), late (a damaged size index + one file not openable only while
# indices are rebuilt: INJLATE1; control name plain1), checkfs -c /boot x2. Images on /boot, removed after.
L=$1; K=${2:-kernel_x86}; B=$(dirname $0); O=$B/res-$L; rm -rf $O; mkdir -p $O/t; exec > $O/out.txt 2>&1; cd $O/t
echo "kernel $(md5sum < /boot/system/$K | cut -c1-8) bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
um() { for u in 1 2 3 4 5 6; do unmount $M 2>/dev/null && return; sleep 2; done; echo "STILL BUSY"; }
mk() { dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I $1 > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1; mkdir -p $M; mount -t bfs $I $M; }
# injrem
M=/mnt/inr290; I=inr.img; mk inj
for i in 1 2 3 4 5; do yes "file $i" | head -c 900000 > $M/INJECTf$i; done; mkdir $M/INJECTd; for i in 1 2 3 4 5; do yes "dir $i" | head -c 900000 > $M/INJECTd/a$i; done; for i in 1 2 3; do yes "plain $i" | head -c 900000 > $M/p$i; done; sync
cmpall() { w=0; for i in 1 2 3 4 5; do yes "file $i" | head -c 900000 | cmp -s - $M/INJECTf$i || w=$((w+1)); yes "dir $i" | head -c 900000 | cmp -s - $M/INJECTd/a$i || w=$((w+1)); done; for i in 1 2 3; do yes "plain $i" | head -c 900000 | cmp -s - $M/p$i || w=$((w+1)); done; echo "  $1: $w of 13 files wrong"; }
echo "== injrem"; cmpall before
checkfs -c $M > injc.out 2>&1; rc=$?; echo "  checking checkfs, FULL output:"; tr '\r' '\n' < injc.out | grep -av "^ *$\|nodes processed" | sed 's/^/    /'; echo "  checking checkfs exit $rc"
checkfs $M > inj.out 2>&1; rc=$?; echo "  repairing checkfs, FULL output:"; tr '\r' '\n' < inj.out | grep -av "^ *$\|nodes processed" | sed 's/^/    /'; echo "  repairing checkfs exit $rc"
echo "  syslog: $(tail -n 80 /var/log/syslog | grep -a 'not all inodes\|Could not open' | tail -3 | tr '\n' '|')"
um; mount -t bfs $I $M; for i in $(seq 1 70); do yes "new $i" | head -c 1000000 > $M/n$i 2>/dev/null || break; done; echo "  filled: $i files"; sync; um; mount -t bfs $I $M; cmpall "after remount, fill, remount"
checkfs -c $M > injc2.out 2>&1; rc=$?; echo "  final checkfs -c: $(tr '\r' '\n' < injc2.out | grep -a 'not allocated\|already set\|could be freed\|could not' | tr -d '\t' | tr '\n' ' ') exit $rc"; um; rm -f $I
# late
for n in INJLATE1 plain1; do M=/mnt/late290; I=late.img; mk late
 for i in $(seq 1 600); do head -c 77 /dev/urandom > $M/f$i; done; head -c 77 /dev/urandom > $M/$n; s=$(cat $M/f* $M/$n | md5sum); sync; um; perl $B/idxdmg.pl $I size > /dev/null; mount -t bfs $I $M
 checkfs $M > late.out 2>&1; rc=$?; echo "== late $n: repairing checkfs exit $rc, FULL output:"; tr '\r' '\n' < late.out | grep -av "^ *$\|nodes processed" | sed 's/^/    /'
 echo "  query size==77: $(query -v $M 'size==77' | wc -l) of 601; $( [ "$s" = "$(cat $M/f* $M/$n | md5sum)" ] && echo contents unchanged || echo CONTENTS CHANGED)"; um; rm -f $I
done
# dmg: one inode with a broken magic (B_BAD_DATA): checking run, then repairing run (removes it), the other files must stay
M=/mnt/dmg290; I=dmg.img; mk dmg; for i in 1 2 3 4 5; do yes "keep $i" | head -c 900000 > $M/k$i; done; yes victim | head -c 900000 > $M/victim; id=$(ls -i $M/victim | awk "{print \$1}"); sync; um
printf "\0\0\0\0" | dd of=$I bs=1 seek=$((id*2048)) conv=notrunc 2>/dev/null; mount -t bfs $I $M
for m in -c ""; do checkfs $m $M > dmg.out 2>&1; rc=$?; echo "== dmg (inode $id) checkfs $m exit $rc, FULL output:"; tr "\r" "\n" < dmg.out | grep -av "^ *$\|nodes processed" | sed "s/^/    /"; done
w=0; for i in 1 2 3 4 5; do yes "keep $i" | head -c 900000 | cmp -s - $M/k$i || w=$((w+1)); done; echo "  kept files wrong: $w of 5; victim entry: $(ls $M/victim > /dev/null 2>&1 && echo present || echo gone)"; um; mount -t bfs $I $M; checkfs -c $M > dmg2.out 2>&1; rc=$?; echo "  after remount checkfs -c: $(tr "\r" "\n" < dmg2.out | grep -a "not allocated\|already set\|could be freed\|could not" | tr -d "\t" | tr "\n" " ") exit $rc"; um; rm -f $I
echo "== checkfs -c /boot"; for r in 1 2; do checkfs -c /boot > boot.out 2>&1; rc=$?; echo "  round $r, FULL output:"; tr "\r" "\n" < boot.out | grep -av "^ *$\|nodes processed" | sed "s/^/    /"; echo "  round $r exit $rc"; done
echo "PANIC lines: $(grep -ac 'PANIC\|ASSERT' /var/log/syslog)"; cd /; rm -rf $O/t; echo TT291END
