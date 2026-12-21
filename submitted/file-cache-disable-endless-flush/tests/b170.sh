# b170.sh (VBox VM, x86_64) in ~/b133/src: kernel.m = main 76688df9fd (vm_page_writer.cpp same as 5e6e94a9e7);
# kernel.we = main + vm-write-error-alone (4030c3d499). Objects deleted first; tree back to main.
set -x; export LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib; cd ~/b133/src || exit 1; git reset -q; git checkout -q -- . && git log --oneline -1
K=objects/haiku/x86_64/release/system/kernel; cd generated
for out in m we; do git -C .. reset -q; git -C .. checkout -q -- .
 if [ $out = we ]; then ls ~/b170/p/*.patch > /dev/null 2>&1 || { echo "NO PATCHES, APPLYFAILED"; exit 1; }; git -C .. apply --3way ~/b170/p/*.patch 2>&1 | tail -2
  git -C .. diff --name-only --diff-filter=U | grep . && { echo APPLYFAILED; exit 1; }; [ -n "$(git -C .. diff HEAD --name-only)" ] || { echo "NOTHING CHANGED, APPLYFAILED"; exit 1; }; fi
 git -C .. diff HEAD --stat | tail -1; grep -c "B_PARTIAL_WRITE" ../src/system/kernel/vm/vm_page_writer.cpp | sed "s/^/$out B_PARTIAL_WRITE lines: /"
 rm -f $K/kernel_x86_64 $K/vm/vm_page_writer.o $K/kernel_core.o; jam -q -j3 kernel_x86_64 > ../../jam-170-$out.out 2>&1; cp $K/kernel_x86_64 ~/b170/kernel.$out || { echo BUILDFAILED $out; grep -m8 error ../../jam-170-$out.out; exit 1; }
 echo "$out warnings in vm/: $(grep 'warning:' ../../jam-170-$out.out | grep -c 'kernel/vm/')"; nm -S $K/kernel_x86_64 | grep " vm_page_write_modified_page_range$" | awk '{print "size", $2}'; done
git -C .. reset -q; git -C .. checkout -q -- .; rm -f $K/kernel_x86_64 $K/vm/vm_page_writer.o $K/kernel_core.o; git -C .. status --short | head -3; md5sum ~/b170/kernel.*; echo B170END
