#!/bin/sh
# slt.sh <label>: long symlinks without memory for the file map (fmfail) or the file cache (fcfail); needs the
# TEST ONLY kernel (fcinj.patch). A kernel without the fix panics at the first fcfail step.
L=$1; D=~/rt; M=/mnt/rt; mkdir -p $D $M; I=$D/img-sl; S=~/jr/sl
um() { local i; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do unmount $M 2>/dev/null && return 0; sleep 1; done; echo "UNMOUNT FAILED"; return 1; }
cf() { checkfs -c $M > $D/cf.out 2>&1; rc=$?; tr '\r' '\n' < $D/cf.out | grep -av '^ *$'; echo "checkfs rc=$rc"; }
there() { [ -L $M/$1 ] && echo "SLT: $1 exists, target length $(readlink $M/$1 | tr -d '\n' | wc -c | tr -d ' ')" || echo "SLT: $1 absent"; }
echo "=== $L symlinks: bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
rm -f $I; dd if=/dev/zero of=$I bs=1M count=32 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I sl > /dev/null 2>&1; mount -t bfs $I $M || { echo "MOUNT FAILED"; exit 1; }
$S plain 100 $M/short; there short; $S plain 143 $M/l143; there l143; $S plain 144 $M/l144; there l144; $S plain 1000 $M/long; there long
$S fcfail 100 $M/fcshort; there fcshort
$S fmfail 300 $M/fm; there fm; sync; sleep 1; echo "before fcfail"; sync; sleep 1
$S fcfail 300 $M/fc; there fc
i=0; ok=0; while [ $i -lt 200 ]; do i=$((i+1)); $S fcfail 300 $M/r$i > /dev/null && ok=$((ok+1)); $S fmfail 300 $M/s$i > /dev/null && ok=$((ok+1)); done; echo "SLT: 400 forced failures, $ok succeeded (want 0), left: $(ls $M | grep -c '^[rs][0-9]')"
$S plain 300 $M/fc; there fc; $S plain 300 $M/fm; there fm; i=0; while [ $i -lt 50 ]; do i=$((i+1)); dd if=/dev/urandom of=$M/f$i bs=1k count=64 2>/dev/null; done; md5sum $M/f* > $D/slmd5; sync; cf
um || exit 1; diskimage unregister $I > /dev/null 2>&1; mount -t bfs $I $M || { echo "REMOUNT FAILED"; exit 1; }
for l in short l143 l144 long fcshort fm fc; do there $l; done; echo "SLT: $(md5sum -c $D/slmd5 2>/dev/null | grep -vc ': OK$') of 50 files changed"; cf; um; diskimage unregister $I > /dev/null 2>&1; rm -f $I
grep -a "KERN: bfs\|PANIC\|ASSERT" /var/log/syslog | tail -n 6; echo "SLT-END $L"
