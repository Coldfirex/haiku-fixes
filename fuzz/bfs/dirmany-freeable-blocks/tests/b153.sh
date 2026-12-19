# b153.sh (VBox VM, x86_64) in ~/b133/src: DIAGNOSTIC bfs (not for submission) = main 76688df9fd + #1511 + checkfs block printer (t152)
# + allocation trace in BlockAllocator (every allocate/free with inode, transaction, callers), dumped by checkfs for leaked blocks.
set -x; export LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib; cd ~/b133/src || exit 1; git reset -q; git checkout -q -- . && git log --oneline -1
B=objects/haiku/x86_64/release/add-ons/kernel/file_systems/bfs; D=src/add-ons/kernel/file_systems/bfs; cd generated
git -C .. apply --3way ~/b153/p/0*.patch 2>&1 | tail -2; git -C .. diff --name-only --diff-filter=U | grep . && { echo APPLYFAILED; exit 1; }
perl ~/b153/p/diag.pl ~/b153/p/diag.txt < ../$D/CheckVisitor.cpp | perl ~/b153/p/ck.pl > ../$D/CheckVisitor.cpp.new && mv ../$D/CheckVisitor.cpp.new ../$D/CheckVisitor.cpp || { echo "CK APPLYFAILED"; exit 1; }
perl ~/b153/p/trace.pl ~/b153/p/trace.txt < ../$D/BlockAllocator.cpp > ../$D/BlockAllocator.cpp.new && mv ../$D/BlockAllocator.cpp.new ../$D/BlockAllocator.cpp || { echo "TRACE APPLYFAILED"; exit 1; }
grep -c DIAG ../$D/CheckVisitor.cpp ../$D/BlockAllocator.cpp; git -C .. diff > ~/b153/diag-full.diff
rm -f $B/*.o $B/bfs; jam -q bfs > ../../jam-153.out 2>&1; cp $B/bfs ~/b153/bfs.diag2 || { echo BUILDFAILED; grep -m12 "error" ../../jam-153.out; exit 1; }
echo "warnings in bfs: $(grep 'warning:' ../../jam-153.out | grep -c file_systems/bfs)"; grep 'warning:' ../../jam-153.out | grep file_systems/bfs | head -5
nm -C ~/b153/bfs.diag2 | grep -c "diag_record\|bfs_diag_dump_block"; git -C .. reset -q; git -C .. checkout -q -- .; git -C .. status --short | head -3
md5sum ~/b153/bfs.diag2; git -C .. log --oneline -1; echo B153END
