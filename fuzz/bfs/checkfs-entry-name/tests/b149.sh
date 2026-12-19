# b149.sh (VBox VM, x86_64) in ~/b133/src: bfs = main 76688df9fd + bfs-check-report-entry (bfs.fix); <disk_system>bfs from 535b0729ea (the
# source of the laptop's stock 3092) without (ds.535) and with (ds.535fix) the BFSAddOn hunk. Tree back to main and clean at the end.
set -x; export LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib; cd ~/b133/src || exit 1; git checkout -q -- . && git log --oneline -1
B=objects/haiku/x86_64/release/add-ons/kernel/file_systems/bfs; DS=objects/haiku/x86_64/release/add-ons/disk_systems/bfs; cd generated
git -C .. apply ~/b149/p/fix/*.patch && git -C .. diff --stat | tail -1 || { echo APPLYFAILED; exit 1; }
rm -f $B/*.o $B/bfs; jam -q bfs > ../../jam-149fix.out 2>&1; cp $B/bfs ~/b149/bfs.fix || { echo BUILDFAILED fix; grep -m8 error ../../jam-149fix.out; exit 1; }
echo "bfs.fix warnings: $(grep -c 'warning:' ../../jam-149fix.out)"; git -C .. checkout -q -- .
git -C .. checkout -q 535b0729ea && git -C .. log --oneline -1 || { echo "checkout APPLYFAILED"; exit 1; }
rm -rf $DS; jam -q '<disk_system>bfs' > ../../jam-149ds.out 2>&1; cp $DS/bfs ~/b149/ds.535 || { echo BUILDFAILED ds; grep -m8 error ../../jam-149ds.out; tail -5 ../../jam-149ds.out; exit 1; }
git -C .. apply ~/b149/p/ds-hunk.patch && git -C .. diff --stat | tail -1 || { echo "hunk APPLYFAILED"; exit 1; }
rm -rf $DS; jam -q '<disk_system>bfs' > ../../jam-149dsf.out 2>&1; cp $DS/bfs ~/b149/ds.535fix || { echo BUILDFAILED dsfix; grep -m8 error ../../jam-149dsf.out; exit 1; }
echo "ds warnings: $(grep 'warning:' ../../jam-149ds.out | grep -c disk_systems/bfs) / $(grep 'warning:' ../../jam-149dsf.out | grep -c disk_systems/bfs)"
cmp -s ~/b149/ds.535 ~/b149/ds.535fix && echo "DS IDENTICAL"; git -C .. checkout -q -- . && git -C .. checkout -q 76688df9fd 2>/dev/null || git -C .. checkout -q main
md5sum ~/b149/bfs.fix ~/b149/ds.*; git -C .. log --oneline -1; git -C .. status --short | head -3; echo B149END
