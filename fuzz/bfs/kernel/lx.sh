# lx.sh: build the BIOS loader from ~/tk/src (current main's bfs + 20 fixes) and install it as a package
cd ~/tk/src || exit 1; exec > ~/tk/lx.out 2>&1
[ -f /boot/system/boot/SetupEnvironment ] && . /boot/system/boot/SetupEnvironment
grep -c "_MaxNodes" src/add-ons/kernel/file_systems/bfs/BPlusTree.cpp
(cd generated && jam -q -j4 haiku_loader.bios_ia32 > ../../jam-lx.log 2>&1); echo "loader rc $? warnings $(grep -c 'warning:' ~/tk/jam-lx.log) in bfs $(grep 'warning:' ~/tk/jam-lx.log | grep -c '/bfs/')"; grep -c "BPlusTree" ~/tk/jam-lx.log
L=$(find generated/objects -name 'haiku_loader.bios_ia32' -type f | head -1); ls -la $L; [ -n "$L" ] || { tail -20 ~/tk/jam-lx.log; echo LXDONE; exit 1; }
cd ~/tk; P=$(ls -t /system/packages/haiku_loader*.hpkg | head -1); mkdir -p lc && package extract -C lc $P && find lc -type f | xargs ls -la
T=$(find lc -name 'haiku_loader.bios_ia32' | head -1); [ -n "$T" ] || { echo "no loader in package"; echo LXDONE; exit 1; }
cp src/$L $T && sed -i 's/^\(version[[:space:]].*\)-[0-9]*$/\1-9026/' lc/.PackageInfo && grep '^version' lc/.PackageInfo
package create -0 -C lc haiku_loader-lx.hpkg > /dev/null; package list haiku_loader-lx.hpkg | tail -4; md5sum src/$L; echo LXDONE
