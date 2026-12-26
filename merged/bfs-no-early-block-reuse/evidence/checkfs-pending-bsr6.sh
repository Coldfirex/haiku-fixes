#!/bin/sh
# bsr6.sh: bfs_shell from #1718 r5 081620ca36 + r6-fix.patch, then repro4 for stock/r5/r6
export LIBRARY_PATH=$LIBRARY_PATH:/boot/system/lib
cd ~/k1448/src || exit 1
git checkout -q -f . && git checkout -q -f --detach 081620ca36890f8eec6397b940fcae099ff8fe93 || exit 1
git apply ~/pfrep/r6-fix.patch || { echo "PATCH FAILED"; exit 1; }
git diff --stat | tail -1
cd generated; . /boot/system/boot/SetupEnvironment 2>/dev/null
find objects -path "*build*" -path "*bfs*" -name "*.o" -delete 2>/dev/null
jam -q -j2 '<build>bfs_shell' > ~/pfrep/jam-r6.log 2>&1; rc=$?
echo "r6 jam rc=$rc, warnings: $(grep -c 'warning:' ~/pfrep/jam-r6.log)"
[ $rc = 0 ] || { tail -8 ~/pfrep/jam-r6.log; exit 1; }
f=$(find objects -name bfs_shell -type f -perm -u+x | head -1); cp $f ~/pfrep/bin/bfs_shell-r6 || exit 1
cd ..; git checkout -q -f .
cd ~/pfrep; md5sum bin/*; echo "r6 _MarkUnappliedFrees: $(nm -C bin/bfs_shell-r6 | grep -c _MarkUnappliedFrees)"
for b in stock r5 r6; do for s in no yes; do for f in no yes; do echo "=== $b stray=$s fill=$f"; sh repro4.sh ~/pfrep/bin/bfs_shell-$b $b $s $f 2>&1 | grep -a "exit\|not allocated\|already set\|could be freed\|used blocks\|rror\|PANIC"; done; done; done
