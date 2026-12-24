#!/bin/sh
# build.sh: bfs_shell r7 (97b03d623b) and r8 (24be81b09d); -inj = test-only: bitmap written 1 block per transaction and every transaction writes the log
# (gBfsTestForceLogWrite, set by the write-back loop); r8-noflush-inj also without the log write before the loop. Then the add-ons, then mid.sh.
O=~/r8t; T=~/k1448/src; [ -d $T/.git ] || T=~/j1448/src; cd $T || exit 1; echo "tree $T"
R7=97b03d623b97c7864bfff8bf8a398e8580911ef0; R8=8b023ca721ec64b5ff81a2a9615d5360d6697458
test -z "$(git status --short | grep -v '^??')" || { echo "tree not clean"; exit 1; }
H=$(git rev-parse HEAD); echo "tree HEAD before: $(git log -1 --format=%h)"
trap 'cd $T && git checkout -q -- . && git checkout -q --detach $H && echo "restored: $(git log -1 --format=%h) changes $(git status --short | grep -v "^??" | wc -l)"' EXIT
git cat-file -e $R8 2>/dev/null || git fetch -q $O/r8.bundle r8tmp || { echo "fetch failed"; exit 1; }; git cat-file -e $R8 && git cat-file -e $R7 || { echo "commits missing"; exit 1; }
B=generated/objects; F=src/add-ons/kernel/file_systems/bfs
prep() { # commit inj(0/1) noflush(0/1)
	git checkout -q -- . && git checkout -q --detach $1 || exit 1
	if [ $2 = 1 ]; then
		sed -i 's|^#include "Journal.h"$|#include "Journal.h"\nbool gBfsTestForceLogWrite = false;	// TEST ONLY|; s|if (size < fMaxTransactionSize) {|if (size < fMaxTransactionSize \&\& !gBfsTestForceLogWrite) {	// TEST ONLY|' $F/Journal.cpp
		sed -i 's|^#include "CheckVisitor.h"$|#include "CheckVisitor.h"\nextern bool gBfsTestForceLogWrite;	// TEST ONLY|; s|^\t\tfor (uint32 i = 0; i < numBitmapBlocks; i += 512) {$|\t\tgBfsTestForceLogWrite = true;	// TEST ONLY\n\t\tfor (uint32 i = 0; i < numBitmapBlocks; i += 1) {	// TEST ONLY|; s|uint32 blocksToWrite = 512;|uint32 blocksToWrite = 1;	// TEST ONLY|' $F/CheckVisitor.cpp
		echo "inj: Journal $(grep -c 'TEST ONLY' $F/Journal.cpp) (want 2), CheckVisitor $(grep -c 'TEST ONLY' $F/CheckVisitor.cpp) (want 4)"
	fi
	if [ $3 = 1 ]; then sed -i "s|GetVolume()->GetJournal(0)->FlushLog(NULL, true);|;	// TEST ONLY: no log write|" $F/CheckVisitor.cpp; echo "noflush: FlushLog calls left $(grep -c 'FlushLog(NULL, true)' $F/CheckVisitor.cpp)"; fi; true; }
wsize() { nm -S -C $1 2>/dev/null | grep -i " CheckVisitor::WriteBackCheckBitmap" | awk '{print $2}' | head -1; }
build() { # name commit inj noflush
	prep $2 $3 $4
	sed -i "s/^\treturn result.status;\$/\tfssh_dprintf(\"checkfs status: %s\\\\n\", fssh_strerror(result.status));\t\/\/ TEST ONLY\n\treturn result.status;/" src/tools/bfs_shell/command_checkfs.cpp
	echo "$1: $(git diff --stat | tail -1)"
	touch $O/marker-$1; sleep 1
	find $B -path '*bfs_shell*' -name '*.o' -delete
	(cd generated && env LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib jam -q "<build>bfs_shell" > $O/jam-$1.log 2>&1); echo "build $1: jam=$?, warnings in bfs: $(grep 'file_systems/bfs' $O/jam-$1.log | grep -c 'warning:')"
	S=$(find $B -name bfs_shell -type f -newer $O/marker-$1 | head -1)
	[ -n "$S" ] || { echo "no new bfs_shell for $1"; tail -15 $O/jam-$1.log; exit 1; }
	cp $S $O/bfs_shell-$1; echo "bfs_shell $1: $(md5sum < $O/bfs_shell-$1 | cut -c1-8) WriteBackCheckBitmap size $(wsize $O/bfs_shell-$1)"
}
build r7 $R7 0 0
build r8 $R8 0 0
build r7-inj $R7 1 0
build r8-inj $R8 1 0
build r8-noflush-inj $R8 1 1
addon() { prep $2 0 0
	find generated/objects/haiku -path "*file_systems/bfs/*" -type f -delete 2>/dev/null
	(cd generated && . /boot/system/boot/SetupEnvironment 2>/dev/null; env LIBRARY_PATH=$LIBRARY_PATH:/boot/system/lib jam -q -j2 bfs > $O/jam-addon-$1.log 2>&1); echo "addon $1: jam=$?, bfs warnings $(grep file_systems/bfs $O/jam-addon-$1.log | grep -c warning:)"
	A=$(find generated/objects/haiku -path "*file_systems/bfs/bfs" -type f | head -1); echo "addon $1: $A $(md5sum < $A | cut -c1-8) WriteBackCheckBitmap size $(wsize $A)"; }
addon r7 $R7
addon r8 $R8
for v in r7 r8 r7-inj r8-inj r8-noflush-inj; do echo "==================== $v"; sh $O/mid.sh $O/bfs_shell-$v $v; done
echo BUILD-AND-TEST-DONE
