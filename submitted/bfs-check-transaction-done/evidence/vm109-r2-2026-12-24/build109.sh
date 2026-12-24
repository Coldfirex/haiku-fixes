#!/bin/sh
# build109.sh (32-bit): bfs_shell for #2010 r2 test: base = main cf3514884f93aaa0c2e2abe2dd7b67bf9cc0b524 + #2010 (f190ed22df), each with/without the fix bc767bb285, fault = rename forced to fail
O=~/ctd2; cd ~/j1448/src || exit 1
test -z "$(git status --short | grep -v '^??')" || { echo "tree not clean"; exit 1; }
H=$(git rev-parse HEAD); echo "tree HEAD before: $(git log -1 --format=%h)"
trap 'cd ~/j1448/src && git checkout -q -- . && git checkout -q --detach $H && echo "restored: $(git log -1 --format=%h) changes $(git status --short | grep -v "^??" | wc -l)"' EXIT
git cat-file -e cf3514884f93aaa0c2e2abe2dd7b67bf9cc0b524 2>/dev/null || git fetch -q https://github.com/RenkuOS/Source.git cf3514884f93aaa0c2e2abe2dd7b67bf9cc0b524 || git fetch -q origin main || { echo "fetch failed"; exit 1; }
B=generated/objects; C=src/add-ons/kernel/file_systems/bfs/CheckVisitor.cpp
build() { # name fix(0/1) fault(0/1)
	git checkout -q -- . && git checkout -q --detach cf3514884f93aaa0c2e2abe2dd7b67bf9cc0b524 || exit 1
	git apply $O/pr.diff || { echo "pr.diff failed"; exit 1; }
	[ $2 = 1 ] && { git apply $O/fix.diff || { echo "fix.diff failed"; exit 1; }; }
	[ $3 = 1 ] && { sed -i '/status_t status = inode->SetName(transaction, treeName);/a\
				if (status == B_OK)\
					status = B_IO_ERROR;	// TEST ONLY' $C; grep -c "TEST ONLY" $C; }
	sed -i "s/^\treturn result.status;\$/\tfssh_dprintf(\"checkfs status: %s\\\\n\", fssh_strerror(result.status));\t\/\/ TEST ONLY\n\treturn result.status;/" src/tools/bfs_shell/command_checkfs.cpp; grep -c "TEST ONLY" src/tools/bfs_shell/command_checkfs.cpp
	echo "$1: $(git diff --stat | tail -1)"
	touch $O/marker-$1; sleep 1
	find $B -path '*bfs_shell*' -name '*.o' -delete
	(cd generated && env LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib jam -q "<build>bfs_shell" > $O/jam-$1.log 2>&1); echo "build $1: jam=$?, warnings in bfs: $(grep 'file_systems/bfs' $O/jam-$1.log | grep -c 'warning:')"
	S=$(find $B -name bfs_shell -type f -newer $O/marker-$1 | head -1)
	[ -n "$S" ] || { echo "no new bfs_shell for $1"; tail -15 $O/jam-$1.log; exit 1; }
	cp $S $O/bfs_shell-$1; echo "bfs_shell $1: $(md5sum < $O/bfs_shell-$1 | cut -c1-8) RepairFailed syms $(nm $O/bfs_shell-$1 | grep -c _RepairFailed)"
}
build base-fault 0 1
build fix-fault 1 1
build fix 1 0
addon() { # kernel add-on for the x86_gcc2 target, without test patches: name fix(0/1)
	git checkout -q -- . && git checkout -q --detach cf3514884f93aaa0c2e2abe2dd7b67bf9cc0b524 && git apply $O/pr.diff || exit 1; [ $2 = 1 ] && { git apply $O/fix.diff || exit 1; }
	find generated/objects/haiku -path "*file_systems/bfs/*" -type f -delete 2>/dev/null
	(cd generated && . /boot/system/boot/SetupEnvironment 2>/dev/null; env LIBRARY_PATH=$LIBRARY_PATH:/boot/system/lib jam -q -j2 bfs > $O/jam-addon-$1.log 2>&1); echo "addon $1: jam=$?, bfs warnings $(grep file_systems/bfs $O/jam-addon-$1.log | grep -c warning:)"
	A=$(find generated/objects/haiku -path "*file_systems/bfs/bfs" -type f | head -1); echo "addon $1: $A $(md5sum < $A | cut -c1-8) RepairFailed syms $(nm $A | grep -c _RepairFailed)"; }
addon base 0
addon fix 1
for v in base-fault fix-fault fix; do echo "==================== $v"; sh $O/name.sh $O/bfs_shell-$v $v; done
echo BUILD-AND-TEST-DONE
