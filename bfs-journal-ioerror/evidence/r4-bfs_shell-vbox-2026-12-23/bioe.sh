#!/bin/sh
# bioe.sh (VBox): bfs-journal-ioerror on #1718 r4. In the worktree ~/r1801w:
# main e9177c259c + pr1718-r4.diff + ioe-r4.diff -> kernel_x86_64 + bfs;
# bfs_shell "before" (main + r4) and "after" (+ ioe), both with the test-only
# fail-writes.patch; bfs_journal_ioerror_test.sh 3 times each.
export LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib
O=~/bioe; W=~/r1801w
cd $W && git checkout -q -- . && git reset -q --hard && git checkout -q --detach e9177c259c || exit 1
git apply $O/pr1718-r4.diff && git apply $O/ioe-r4.diff || { echo "diffs do not apply"; exit 1; }
echo "stat: $(git diff --stat | tail -1)"
cd generated || exit 1
s=$(date +%s); jam -q kernel_x86_64 bfs > $O/jam.log 2>&1; echo "jam=$? in $(( $(date +%s) - s )) s"
echo "warnings in bfs: $(grep 'warning:' $O/jam.log | grep -c file_systems/bfs)"
K=$(find objects -name kernel_x86_64 -type f -path '*system/kernel/*' | head -1)
B=$(find objects -name bfs -type f -path '*file_systems/bfs/bfs' | head -1)
cp $K $B $O/ && md5sum $O/kernel_x86_64 $O/bfs | cut -c1-8 | tr '\n' ' '; echo
bsh() {
	find objects -path '*bfs_shell*' -name '*.o' -delete
	find objects -path '*fs_shell*' -name '*.o' -delete
	jam -q "<build>bfs_shell" > $O/jam-$1.log 2>&1; echo "bfs_shell $1: jam=$?"
	S=$(find objects -name bfs_shell -type f -newer $O/ioe-r4.diff | head -1)
	echo "bfs_shell $1: $(md5sum < $S | cut -c1-8)"; cp $S $O/bfs_shell-$1
}
cd $W && git checkout -q -- . && git apply $O/pr1718-r4.diff && git apply $O/fw.patch || { echo "before: apply failed"; exit 1; }
cd generated && bsh before && cd ..
git apply $O/ioe-r4.diff || { echo "after: ioe on top failed"; exit 1; }
cd generated && bsh after && cd ..
for v in before after; do
	for r in 1 2 3; do
		out=$(timeout 300 sh $O/bfs_journal_ioerror_test.sh $O/bfs_shell-$v 2>&1); rc=$?
		echo "== ioerror $v run $r: rc $rc: $(echo "$out" | grep -E 'PASS|FAIL' | head -1)"
		[ $r = 1 ] && echo "$out" > $O/test-$v.txt
	done
done
cd $W && git checkout -q -- . && echo "worktree reset: $(git status --short | grep -v '^??' | wc -l) changes"
