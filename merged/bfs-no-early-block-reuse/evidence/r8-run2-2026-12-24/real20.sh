#!/bin/sh
# real20.sh <bfs_shell-r7> <bfs_shell-r8>: 12akakor's case in bfs_shell, no test changes: 20 GiB image, 1 KiB blocks (2560 bitmap blocks, 4096 block log),
# 17 x 1 GiB fillers, then a 256 MiB victim beyond 17 GiB (bitmap part 5). Delete it and run checkfs (repair) in the same session, so its frees are
# pending; a stray bit + used_blocks+1 make checkfs write the bitmap back. Then checkfs -c after a remount. r7 first, repaired, then the same with r8.
R7=$1; R8=$2; D=/boot/home/r20; mkdir -p $D; I=$D/img; rm -f $I
df -h /boot | tail -1
dd if=/dev/zero of=$I bs=1M count=1 seek=20479 2>/dev/null; ls -l $I | awk '{print "image bytes", $5}'
$R8 --initialize -n $I r20 "block_size 1024" > /dev/null 2>&1 || { echo "init failed"; exit 1; }
dd if=/dev/zero of=$D/fill bs=1M count=1024 2>/dev/null; dd if=/dev/urandom of=$D/victim bs=1M count=256 2>/dev/null; echo keep > $D/k
date; { for n in $(seq 1 17); do echo "cp :$D/fill /myfs/fill$n"; done; echo "cp :$D/victim /myfs/victim"; echo "cp :$D/k /myfs/keep"; echo sync; echo quit; } | $R8 $I > $D/mk.txt 2>&1
date; grep -a -i "error\|fail\|space" $D/mk.txt | head; df -h /boot | tail -1
run() { B=$1; L=$2; shift 2; echo "--- $L: $*"; { for c in "$@"; do echo "$c"; done; echo "ls -l /myfs/victim"; echo quit; } | $B $I > $D/out.txt 2>&1
	grep -a -iE "checkfs status|rror|fail|not allocated|already set|could be freed|victim|panic|assert" $D/out.txt | grep -v "^fssh:/> *$"; }
perl ~/r8t/dmg2.pl $I
run $R7 r7 "rm /myfs/victim" "checkfs"
run $R7 r7 "checkfs -c"
run $R8 r8-repair "checkfs"
run $R8 r8-repair "checkfs -c"
printf 'cp :%s/victim /myfs/victim\nsync\nquit\n' $D | $R8 $I > $D/mk2.txt 2>&1; grep -a -i "error\|fail" $D/mk2.txt
perl ~/r8t/dmg2.pl $I
run $R8 r8 "rm /myfs/victim" "checkfs"
run $R8 r8 "checkfs -c"
run $R8 r8 "checkfs -c"
rm -rf $D; echo REAL20-DONE
