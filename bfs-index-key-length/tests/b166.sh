# b166.sh (VBox VM, x86_64) in ~/b133/src: bfs.kl = bfs from main 76688df9fd (bfs/ same as 59a05abda0) + bfs-index-key-length (a54bc2fd33). Objects deleted first; tree back to main.
set -x; export LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib; cd ~/b133/src || exit 1; git reset -q; git checkout -q -- . && git log --oneline -1
B=objects/haiku/x86_64/release/add-ons/kernel/file_systems/bfs; cd generated
ls ~/b166/p/*.patch > /dev/null 2>&1 || { echo "NO PATCHES, APPLYFAILED"; exit 1; }; git -C .. apply --3way ~/b166/p/*.patch 2>&1 | tail -2; git -C .. diff --name-only --diff-filter=U | grep . && { echo APPLYFAILED; exit 1; }; git -C .. diff HEAD --stat | tail -1; [ -n "$(git -C .. diff HEAD --name-only)" ] || { echo "NOTHING CHANGED, APPLYFAILED"; exit 1; }
rm -f $B/*.o $B/bfs; jam -q bfs > ../../jam-158.out 2>&1; cp $B/bfs ~/b166/bfs.kl || { echo BUILDFAILED; grep -m8 error ../../jam-158.out; exit 1; }
echo "warnings in bfs: $(grep 'warning:' ../../jam-158.out | grep -c file_systems/bfs)"; nm -S $B/Index.o | grep "Index6Update" | awk '{print "size", $2}'
git -C .. reset -q; git -C .. checkout -q -- .; rm -f $B/*.o $B/bfs; git -C .. status --short | head -3; md5sum ~/b166/bfs.kl; echo B166END
