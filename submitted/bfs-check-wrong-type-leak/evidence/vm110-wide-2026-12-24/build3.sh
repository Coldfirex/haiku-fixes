#!/bin/sh
# build3.sh: bfs_shell main (bac79fed01), narrow fix (bae1f87184: VisitInode skip + flag clear), wide fix (93b97d266b: + FileSystemVisitor); add-on main/wide; then wt3.sh
O=~/wt3; T=~/k1448/src; [ -d $T/.git ] || T=~/j1448/src; cd $T || exit 1; echo "tree $T"
M=bac79fed019e76064667a069dc19e0b795502f11; N=bae1f87184355bfa0e9d9f7c82d97178efc6bfec; W=93b97d266bc7e87e46daa42db56b000385138b60
test -z "$(git status --short | grep -v '^??')" || { echo "tree not clean"; exit 1; }
H=$(git rev-parse HEAD); echo "tree HEAD before: $(git log -1 --format=%h)"
trap 'cd $T && git checkout -q -- . && git checkout -q --detach $H && echo "restored: $(git log -1 --format=%h) changes $(git status --short | grep -v "^??" | wc -l)"' EXIT
for c in $M $N $W; do git cat-file -e $c 2>/dev/null || git fetch -q $O/wt3.bundle wt3m wt3n wt3w || { echo "fetch failed"; exit 1; }; git cat-file -e $c || { echo "no $c"; exit 1; }; done
B=generated/objects
vsize() { nm -S -C $1 2>/dev/null | grep -iE " (CheckVisitor::VisitInode|FileSystemVisitor::Next)\(" | awk '{printf "%s=%s ", $4, $2}'; }
build() { git checkout -q -- . && git checkout -q --detach $2 || exit 1
	sed -i "s/^\treturn result.status;\$/\tfssh_dprintf(\"checkfs status: %s\\\\n\", fssh_strerror(result.status));\t\/\/ TEST ONLY\n\treturn result.status;/" src/tools/bfs_shell/command_checkfs.cpp
	echo "$1: $(git log -1 --format=%h) $(git diff --stat | tail -1)"; touch $O/marker-$1; sleep 1
	find $B -path '*bfs_shell*' -name '*.o' -delete
	(cd generated && env LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib jam -q "<build>bfs_shell" > $O/jam-$1.log 2>&1); echo "build $1: jam=$?, warnings in bfs: $(grep 'file_systems/bfs' $O/jam-$1.log | grep -c 'warning:')"
	S=$(find $B -name bfs_shell -type f -newer $O/marker-$1 | head -1); [ -n "$S" ] || { echo "no new bfs_shell for $1"; tail -15 $O/jam-$1.log; exit 1; }
	cp $S $O/bfs_shell-$1; echo "bfs_shell $1: $(md5sum < $O/bfs_shell-$1 | cut -c1-8) $(vsize $O/bfs_shell-$1)"; }
build main $M
build narrow $N
build wide $W
addon() { git checkout -q -- . && git checkout -q --detach $2 || exit 1
	find generated/objects/haiku -path "*file_systems/bfs/*" -type f -delete 2>/dev/null
	(cd generated && . /boot/system/boot/SetupEnvironment 2>/dev/null; env LIBRARY_PATH=$LIBRARY_PATH:/boot/system/lib jam -q -j2 bfs > $O/jam-addon-$1.log 2>&1); echo "addon $1: jam=$?, bfs warnings $(grep file_systems/bfs $O/jam-addon-$1.log | grep -c warning:)"
	A=$(find generated/objects/haiku -path "*file_systems/bfs/bfs" -type f | head -1); echo "addon $1: $(md5sum < $A | cut -c1-8) $(vsize $A)"; }
addon main $M
addon wide $W
for v in main narrow wide; do sh $O/wt3.sh $O/bfs_shell-$v $v; done
echo BUILD-AND-TEST-DONE
