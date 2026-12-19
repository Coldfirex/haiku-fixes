# b154.sh (VBox VM, x86_64) in ~/b133/src: bfs.e = main 76688df9fd + #1511 (882bbaf1d6) + #1493 (b7b7bd1fc8). Tree and index back to main after.
set -x; export LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib; cd ~/b133/src || exit 1; git reset -q; git checkout -q -- . && git log --oneline -1
B=objects/haiku/x86_64/release/add-ons/kernel/file_systems/bfs; cd generated
git -C .. apply --3way ~/b154/p/a/*.patch ~/b154/p/b/*.patch 2>&1 | tail -3; git -C .. diff --name-only --diff-filter=U | grep . && { echo APPLYFAILED; exit 1; }; git -C .. diff HEAD --stat | tail -1
rm -f $B/*.o $B/bfs; jam -q bfs > ../../jam-154.out 2>&1; cp $B/bfs ~/b154/bfs.e || { echo BUILDFAILED; grep -m8 error ../../jam-154.out; exit 1; }
echo "warnings in bfs: $(grep 'warning:' ../../jam-154.out | grep -c file_systems/bfs)"; git -C .. reset -q; git -C .. checkout -q -- .; git -C .. status --short | head -3
md5sum ~/b154/bfs.e; git -C .. log --oneline -1; echo B154END
