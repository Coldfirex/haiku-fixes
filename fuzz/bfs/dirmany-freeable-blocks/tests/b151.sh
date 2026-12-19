# b151.sh (VBox VM, x86_64) in ~/b133/src: bfs = main 76688df9fd + #1511 (882bbaf1d6, 2 commits) -> bfs.c; + #1495 (5995331f2d) -> bfs.d.
set -x; export LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib; cd ~/b133/src || exit 1; git checkout -q -- . && git log --oneline -1
B=objects/haiku/x86_64/release/add-ons/kernel/file_systems/bfs; cd generated
git -C .. apply --3way ~/b151/p/a/*.patch 2>&1 | tail -2; git -C .. diff --stat | tail -1; git -C .. diff --name-only --diff-filter=U | grep . && { echo APPLYFAILED; exit 1; }
rm -f $B/*.o $B/bfs; jam -q bfs > ../../jam-151c.out 2>&1; cp $B/bfs ~/b151/bfs.c || { echo BUILDFAILED c; grep -m8 error ../../jam-151c.out; exit 1; }
echo "bfs.c warnings: $(grep -c 'warning:' ../../jam-151c.out)"
git -C .. apply --3way ~/b151/p/b/*.patch 2>&1 | tail -2; git -C .. diff --stat | tail -1; git -C .. diff --name-only --diff-filter=U | grep . && { echo APPLYFAILED; exit 1; }
rm -f $B/*.o $B/bfs; jam -q bfs > ../../jam-151d.out 2>&1; cp $B/bfs ~/b151/bfs.d || { echo BUILDFAILED d; grep -m8 error ../../jam-151d.out; exit 1; }
echo "bfs.d warnings: $(grep -c 'warning:' ../../jam-151d.out)"; git -C .. reset -q; git -C .. checkout -q -- .; git -C .. status --short | head -3
md5sum ~/b151/bfs.*; git -C .. log --oneline -1; echo B151END
