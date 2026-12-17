# b99.sh: main c95e3026c6; ea = main, eb = #1136, ec = #1546, ed = #1546 + the modified flag of #1136, ee = all our patches + #1136
# every build compiles the changed files again, and the size of lock_memory_etc() shows whether the flag is in (859) or not (841)
export LIBRARY_PATH=/boot/system/non-packaged/develop/lib:/boot/system/develop/lib:/boot/system/lib
cd ~/b64/src || exit 1; G=generated/objects/haiku/x86_64/release/system/kernel; K=$G/kernel_x86_64; R=c95e3026c6; W=~/b64/b91/w
FC=src/system/kernel/cache/file_cache.cpp; VM=src/system/kernel/vm/vm.cpp; IO=src/system/kernel/fs/vfs_request_io.cpp; VF=src/system/kernel/fs/vfs.cpp; QH=src/system/kernel/vm/ModifiedPageQueue.h; PW=src/system/kernel/vm/vm_page_writer.cpp; ALL="$FC $VM $IO $VF $QH $PW"
for f in $ALL; do n=$(basename $f); [ -s $W/our/$n ] && git show $R:$f | cmp -s - $W/main/$n || { echo "$n: wrong saved copy, APPLYFAILED"; exit 1; }; done
set_main() { for f in $ALL; do cp $W/main/$(basename $f) $f; done; }
mk() { # <name> <expected size of lock_memory_etc>
	touch $ALL; rm -f $G/vm/vm.o $G/vm/kernel_vm.o $G/vm/vm_page_writer.o $G/cache/*.o $G/fs/vfs.o $G/fs/vfs_request_io.o $G/fs/kernel_fs.o $K; sleep 2
	(cd generated; jam -q -j3 kernel_x86_64 > ~/b64/jam-$1.log 2>&1); r=$?; echo "$1 rc $r"; [ $r = 0 ] || { grep -m3 error ~/b64/jam-$1.log; exit 1; }; cp $K ~/b64/out/$1
	s=$(nm -S --defined-only $K | grep " T lock_memory_etc" | cut -d' ' -f2 | sed 's/^0*//'); echo "$1: lock_memory_etc $s, cache_io $(nm -S --defined-only $K | grep "_ZL8cache_io" | cut -d' ' -f2 | sed 's/^0*//')"; [ "$s" = $2 ] || { echo "$1 is not what it should be, APPLYFAILED"; exit 1; }; }
ap() { git apply ~/b64/b99/$1.diff || { echo APPLYFAILED; exit 1; }; }
set_main; mk kernel.ea 841; set_main; ap 1136; mk kernel.eb 859; set_main; ap 1546; mk kernel.ec 841; ap vmonly; mk kernel.ed 859
set_main; ap 1136; for f in $IO $VF $QH $PW; do cp $W/our/$(basename $f) $f; done; mk kernel.ee 859
for f in $ALL; do cp $W/our/$(basename $f) $f; touch $f; done
cd ~/b64; [ $(md5sum out/kernel.e[abcde] | cut -d' ' -f1 | sort -u | wc -l) = 5 ] || { echo "SAME KERNEL, APPLYFAILED"; exit 1; }
pk() { rm -rf pkgdir; mkdir pkgdir; package extract -C pkgdir /system/packages/haiku-r1*.hpkg; cp out/kernel.$1 pkgdir/kernel_x86_64; cp out/stack.fix pkgdir/add-ons/kernel/network/stack; cp out/tcp.stock pkgdir/add-ons/kernel/network/protocols/tcp; cp out/bfs.st pkgdir/add-ons/kernel/file_systems/bfs; sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$2/" pkgdir/.PackageInfo; package create -C pkgdir haiku-$1.hpkg > pkg.log 2>&1; echo "pkg $1 rc $?"; }
pk ea 9721; pk eb 9722; pk ec 9723; pk ed 9724; pk ee 9725; md5sum out/* | cut -c1-8,33-; sync; echo B64END
