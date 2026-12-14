# build.sh: build the bfs kernel add-on from main's BFS and from main + fixes
cd ~/Desktop/sources/haiku || exit 1
D=src/add-ons/kernel/file_systems/bfs
test -z "$(git status --porcelain $D)" || { echo "bfs dir not clean, stop"; exit 1; }
cd generated && . /boot/system/boot/SetupEnvironment
for v in main fixed; do
	(cd .. && rm -rf $D && tar xf ~/bfsk/bfs-$v.tar) || { echo "extract failed"; break; }
	find objects -path '*file_systems/bfs*' -name '*.o' -delete
	jam -q -j2 bfs > ~/bfsk/jam-$v.log 2>&1; echo "$v jam rc $?"
	grep -i "warning\|error" ~/bfsk/jam-$v.log | head -5
	cp objects/haiku/x86_gcc2/release/add-ons/kernel/file_systems/bfs/bfs ~/bfsk/bfs-$v
done
cd .. && git checkout -- $D && git clean -fdq $D && echo "restored, dirty: $(git status --porcelain $D | wc -l)"
find generated/objects -path '*file_systems/bfs*' -name '*.o' -delete
md5sum ~/bfsk/bfs-main ~/bfsk/bfs-fixed /boot/system/add-ons/kernel/file_systems/bfs
