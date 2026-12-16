# widen.sh: TEST ONLY stacks that sleep 2 s in CreateDomainDatalinkIfNeeded() with the interface lock held, without and with the fix
export LIBRARY_PATH="%A/lib:/boot/system/lib"
. /boot/system/boot/SetupEnvironment 2>/dev/null
cd ~/nfix/src || exit 1; I=src/add-ons/kernel/network/stack/interfaces.cpp; D="src/add-ons/kernel/network/stack/device_interfaces.cpp src/add-ons/kernel/network/stack/device_interfaces.h"
git checkout -q HEAD -- $I
awk '{print} /fDatalinkTable.Insert\(datalink\);/ && !d {print "\n\tif (strcmp(name, \"loop\") != 0) {\n\t\tdprintf(\"WIDEN: family %d, sleeping\\n\", domain->family);\n\t\tsnooze(2000000);\n\t\tdprintf(\"WIDEN: family %d, going on\\n\", domain->family);\n\t}"; d=1}' $I > /tmp/i.cpp && cp /tmp/i.cpp $I; git diff --stat -- $I
for v in stock fix; do
	sleep 2; if [ $v = stock ]; then git checkout -q c95e3026c6 -- $D; else git checkout -q HEAD -- $D; fi; O=generated/objects/haiku/x86_gcc2/release/add-ons/kernel/network/stack; rm -f $O/*.o $O/stack ~/nfix/out/stack.w$v; (cd generated; jam -q -j2 stack > ~/nfix/jam-w$v.log 2>&1; echo "w$v rc $?"; grep "error:" ~/nfix/jam-w$v.log | head -5)
	cp generated/objects/haiku/x86_gcc2/release/add-ons/kernel/network/stack/stack ~/nfix/out/stack.w$v
	echo "w$v: $(strings ~/nfix/out/stack.w$v | grep -c WIDEN) WIDEN, $(strings ~/nfix/out/stack.w$v | grep -c "device handler") fix strings"
done
git checkout -q HEAD -- $I $D; cd ~/nfix
for k in "wstock 9051" "wfix 9052"; do set -- $k
	rm -rf c; mkdir c; package extract -C c /system/packages/haiku-r1*.hpkg; cp out/kernel_x86.stock c/kernel_x86; cp out/stack.$1 c/add-ons/kernel/network/stack; cp out/bfs.fix c/add-ons/kernel/file_systems/bfs
	sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$2/" c/.PackageInfo; rm -f haiku-$1.hpkg; package create -C c haiku-$1.hpkg > pkg.log 2>&1; echo "$1 pkg rc $?"
done; rm -rf c; md5sum out/stack.*; ls -l haiku-*.hpkg; sync; echo WIDENEND
