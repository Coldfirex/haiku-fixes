# tt330.sh <label> [k]: checkfs message (981e5b73e0) on the #1959 review cases on an injected build (inject.pl + inject4.pl): (1) root B+tree not openable
# while the indices are rebuilt (volume "injroot"), (2) an inode that can't be added to a rebuilt index (INJIDX1), with
# plain controls; (3) checkfs -c on a read-only volume with a file checkfs can't open (INJECT1). Images on /boot, removed.
L=$1; K=${2:-kernel_x86}; B=$(dirname $0); O=$B/res330-$L; rm -rf $O; mkdir -p $O/t; exec > $O/out.txt 2>&1; cd $O/t
echo "kernel $(md5sum < /boot/system/$K | cut -c1-8) bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
um() { for u in 1 2 3 4 5 6; do unmount $M 2>/dev/null && return; sleep 2; done; echo "STILL BUSY"; }
mk() { dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I $1 > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1; mkdir -p $M; mount -t bfs $I $M; }
full() { tr '\r' '\n' < $1 | grep -av "^ *$\|nodes processed" | sed 's/^/    /'; }
# (1), (2): damaged size index, so the repairing checkfs rebuilds the indices
for c in "injroot INJIDXnot" "late INJIDX1" "late plain1"; do set -- $c; M=/mnt/c330; I=c330.img; mk $1
 for i in $(seq 1 300); do head -c 77 /dev/urandom > $M/f$i; done; head -c 77 /dev/urandom > $M/$2; s=$(cat $M/f* $M/$2 | md5sum); sync; um; perl $B/idxdmg.pl $I size > /dev/null; mount -t bfs $I $M
 checkfs $M > c.out 2>&1; rc=$?; echo "== volume $1, file $2: repairing checkfs exit $rc, FULL output:"; full c.out
 echo "  syslog: $(tail -n 40 /var/log/syslog | grep -a 'not all inodes\|Could not open b+tree' | tail -2 | tr '\n' '|')"
 echo "  query size==77: $(query -v $M 'size==77' | wc -l) of 301; $( [ "$s" = "$(cat $M/f* $M/$2 | md5sum)" ] && echo contents unchanged || echo CONTENTS CHANGED)"; um; rm -f $I
done
# (3) read-only
M=/mnt/ro330; I=ro330.img; mk ro; for i in 1 2 3; do yes "file $i" | head -c 900000 > $M/INJECTf$i; done; yes plain | head -c 900000 > $M/p1; sync; um; mount -ro -t bfs $I $M
echo "== read-only mount: $(df $M | grep -a -o 'read-only' | head -1)"; checkfs -c $M > ro.out 2>&1; rc=$?; echo "  checkfs -c exit $rc, FULL output:"; full ro.out; um; rm -f $I
# (4) read-write repair with files checkfs can't open (bitmap pass incomplete)
M=/mnt/rw330; I=rw330.img; mk rw; for i in 1 2 3; do yes "file $i" | head -c 900000 > $M/INJECTf$i; done; yes plain | head -c 900000 > $M/p1; sync
checkfs $M > rw.out 2>&1; rc=$?; echo "== read-write repairing checkfs exit $rc, FULL output:"; full rw.out; um; rm -f $I
# (5) healthy volumes: no message
M=/mnt/ok330; I=ok330.img; mk ok; for i in 1 2 3; do yes "file $i" | head -c 900000 > $M/f$i; done; sync; checkfs $M > ok.out 2>&1; rc=$?; echo "== healthy repairing checkfs exit $rc, FULL output:"; full ok.out; um; rm -f $I
checkfs -c /boot > boot.out 2>&1; rc=$?; echo "== checkfs -c /boot exit $rc, FULL output:"; full boot.out
echo "PANIC lines: $(grep -ac 'PANIC\|ASSERT' /var/log/syslog)"; cd /; rm -rf $O/t; echo TT330END
