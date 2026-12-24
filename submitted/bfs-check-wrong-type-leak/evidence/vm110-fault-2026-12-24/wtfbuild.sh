#!/bin/sh
# wtfbuild.sh: failed removal: bfs_shell main+fault, wide+fault (Remove() in _RemoveInvalidNode() forced to fail before the inode joins the transaction), wide; then wt2.sh
O=~/nx; T=~/k1448/src; [ -d $T/.git ] || T=~/j1448/src; cd $T || exit 1; echo "tree $T"
M=bac79fed019e76064667a069dc19e0b795502f11; W=93b97d266bc7e87e46daa42db56b000385138b60
test -z "$(git status --short | grep -v '^??')" || { echo "tree not clean"; exit 1; }
H=$(git rev-parse HEAD); echo "tree HEAD before: $(git log -1 --format=%h)"
trap 'cd $T && git checkout -q -- . && git checkout -q --detach $H && echo "restored: $(git log -1 --format=%h) changes $(git status --short | grep -v "^??" | wc -l)"' EXIT
for c in $M $W; do git cat-file -e $c 2>/dev/null || git fetch -q $O/wt3.bundle wt3m wt3w || { echo "fetch failed"; exit 1; }; git cat-file -e $c || { echo "no $c"; exit 1; }; done
B=generated/objects; C=src/add-ons/kernel/file_systems/bfs/CheckVisitor.cpp
build() { git checkout -q -- . && git checkout -q --detach $2 || exit 1
	[ $3 = 1 ] && { sed -i 's|^\t\tstatus = parent->Remove(transaction, name, NULL, false, true);$|\t\tstatus = B_IO_ERROR;	// TEST ONLY|' $C; echo "fault lines: $(grep -c 'TEST ONLY' $C) (want 1)"; }
	sed -i "s/^\treturn result.status;\$/\tfssh_dprintf(\"checkfs status: %s\\\\n\", fssh_strerror(result.status));\t\/\/ TEST ONLY\n\treturn result.status;/" src/tools/bfs_shell/command_checkfs.cpp
	echo "$1: $(git log -1 --format=%h) $(git diff --stat | tail -1)"; touch $O/marker-$1; sleep 1
	find $B -path '*bfs_shell*' -name '*.o' -delete
	(cd generated && env LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib jam -q "<build>bfs_shell" > $O/jam-$1.log 2>&1); echo "build $1: jam=$?, warnings in bfs: $(grep 'file_systems/bfs' $O/jam-$1.log | grep -c 'warning:')"
	S=$(find $B -name bfs_shell -type f -newer $O/marker-$1 | head -1); [ -n "$S" ] || { echo "no new bfs_shell for $1"; tail -15 $O/jam-$1.log; exit 1; }
	cp $S $O/bfs_shell-$1; echo "bfs_shell $1: $(md5sum < $O/bfs_shell-$1 | cut -c1-8)"; }
build main-fault $M 1
build wide-fault $W 1
build wide $W 0
for v in main-fault wide-fault wide; do echo "==================== $v"; sh $O/wt2.sh $O/bfs_shell-$v $v; done
echo WTF-DONE
