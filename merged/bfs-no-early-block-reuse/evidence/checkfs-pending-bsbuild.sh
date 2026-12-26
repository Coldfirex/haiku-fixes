#!/bin/sh
# bsbuild.sh: build bfs_shell from main e9177c259c (stock) and #1718 r5 081620ca36 in ~/k1448
export LIBRARY_PATH=$LIBRARY_PATH:/boot/system/lib
mkdir -p ~/pfrep/bin; cd ~/k1448/src || exit 1
git checkout -q -f . || exit 1
for v in e9177c259cd3223f30ec923e0d78716f7f28ca3b:stock 081620ca36890f8eec6397b940fcae099ff8fe93:r5; do
	c=${v%%:*}; n=${v#*:}
	git cat-file -e $c^{commit} 2>/dev/null || git fetch -q https://github.com/Coldfirex/Source.git bfs-no-early-block-reuse || exit 1
	git cat-file -e $c^{commit} 2>/dev/null || git fetch -q https://github.com/RenkuOS/Source.git main || exit 1
	git checkout -q -f --detach $c || { echo "CHECKOUT $n FAILED"; exit 1; }
	echo "$n: $(git rev-parse --short=10 HEAD)"
	cd generated; . /boot/system/boot/SetupEnvironment 2>/dev/null
	find objects -path "*bfs_shell*" -name "*.o" -delete 2>/dev/null
	find objects -path "*build*" -path "*bfs*" -name "*.o" -delete 2>/dev/null
	jam -q -j2 '<build>bfs_shell' > ~/pfrep/jam-$n.log 2>&1; rc=$?
	echo "$n jam rc=$rc, warnings: $(grep -c 'warning:' ~/pfrep/jam-$n.log)"
	[ $rc = 0 ] || { tail -8 ~/pfrep/jam-$n.log; exit 1; }
	f=$(find objects -name bfs_shell -type f -perm -u+x | head -1); cp $f ~/pfrep/bin/bfs_shell-$n || exit 1
	md5sum ~/pfrep/bin/bfs_shell-$n
	cd ..
done
git checkout -q -f .
