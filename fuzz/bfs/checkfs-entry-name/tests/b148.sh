# b148.sh (VM 109, x86_gcc2): <disk_system>bfs from c95e3026c6 (source of the stock 2732 package) without (.c95) and with (.c95fix) the
# BFSAddOn.cpp hunk of bfs-check-report-entry; the add-on from main needs libbe symbols that 2732 doesn't have.
export LIBRARY_PATH="%A/lib:/boot/system/lib"; . /boot/system/boot/SetupEnvironment 2>/dev/null
cd ~/b148 || exit 1; rm -rf src out; mkdir -p out; git clone -q --no-checkout ~/perf32/tree src && cd src || { echo APPLYFAILED; exit 1; }; git config core.autocrlf false
git fetch -q https://github.com/RenkuOS/Source.git main || { echo "fetch APPLYFAILED"; exit 1; }; git checkout -q -b v95 c95e3026c6 || { echo "base APPLYFAILED"; exit 1; }
mkdir generated && cp -r ~/perf32/tree/generated/download ~/perf32/tree/generated/build_packages generated/ && (cd generated && ../configure > ~/b148/configure.log 2>&1; echo "configure rc $?")
J() { (cd generated; for i in 1 2 3; do jam -q -j2 "<disk_system>bfs" > ~/b148/jam-$1.log 2>&1 && return 0; done; return 1); }
F() { find generated/objects -path '*add-ons/disk_systems/bfs/bfs' -type f | head -1; }
J c95 || { grep -m8 error ~/b148/jam-c95.log; echo BUILDFAILED; exit 1; }; cp "$(F)" ~/b148/out/ds.c95 || { echo COPYFAILED; exit 1; }
git apply ~/b148/ds-hunk.patch && git diff --stat | tail -1 || { echo "hunk APPLYFAILED"; exit 1; }
find generated/objects -path '*add-ons/disk_systems/bfs/*' -type f -delete; J c95fix || { grep -m8 error ~/b148/jam-c95fix.log; echo BUILDFAILED; exit 1; }; cp "$(F)" ~/b148/out/ds.c95fix || { echo COPYFAILED; exit 1; }
for v in c95 c95fix; do echo "$v warnings in disk_systems/bfs: $(grep 'warning:' ~/b148/jam-$v.log | grep -c disk_systems/bfs)"; done
cd ~/b148/out; cmp -s ds.c95 ds.c95fix && echo "IDENTICAL (hunk not in binary?)"; echo "stock installed add-on $(md5sum < /boot/system/add-ons/disk_systems/bfs | cut -c1-8), ds.c95 $(md5sum < ds.c95 | cut -c1-8), ds.c95fix $(md5sum < ds.c95fix | cut -c1-8)"
cd ~/b148; rm -rf src; sync; echo B148END
