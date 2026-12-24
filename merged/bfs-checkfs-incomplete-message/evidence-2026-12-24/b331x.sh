# b331x.sh (VM 109, x86_gcc2h): #1959 v4 (befd6fcdfa) + checkfs message (a568c2267b) on f3caf70166: kernel_x86,
# bfs.fix4.inj4 (inj4 = inject.pl + inject4.pl, TEST ONLY), <disk_system>bfs (gcc2) = ds.msg. Own clone, removed after.
export LIBRARY_PATH="%A/lib:/boot/system/lib"; . /boot/system/boot/SetupEnvironment 2>/dev/null
mkdir -p ~/b331/out; cd ~/b331 || exit 1; rm -rf src; git clone -q --no-checkout ~/perf32/tree src && cd src || { echo "clone FAILED"; exit 1; }; git config core.autocrlf false
git cat-file -e f3caf70166^{commit} 2>/dev/null || git fetch -q https://github.com/RenkuOS/Source.git main || { echo "fetch FAILED"; exit 1; }
git checkout -q -b t f3caf70166 || { echo "base FAILED"; exit 1; }
mkdir generated && cp -r ~/perf32/tree/generated/download ~/perf32/tree/generated/build_packages generated/ && (cd generated && ../configure > ~/b331/configure.log 2>&1; echo "configure rc $?")
F() { find generated/objects -path "*$1" -type f | head -1; }; O=~/b331/out; V=src/add-ons/kernel/file_systems/bfs/FileSystemVisitor.cpp
dl() { find generated/objects -path "*file_systems/bfs*" -name "*.o" -delete; rm -f "$(F file_systems/bfs/bfs)"; }
J() { (cd generated; for i in 1 2 3; do jam -q -j2 "$1" > ~/b331/jam-$2.log 2>&1 && exit 0; done; exit 1) || { grep -m8 error ~/b331/jam-$2.log; echo "BUILDFAILED $2"; exit 1; }; }
echo "$(date +%T) kernel"; J kernel_x86 k; cp "$(F system/kernel/kernel_x86)" $O/kernel_x86
git -c user.name=t -c user.email=t@t am -q ~/b331/0001-*.patch ~/b331/0002b.patch || { echo "am FAILED"; exit 1; }; echo "tree $(git rev-parse HEAD^{tree} | cut -c1-10) commits $(git log --oneline f3caf70166..HEAD | wc -l)"
J '<disk_system>bfs' ds; cp "$(F disk_systems/bfs/bfs)" $O/ds.msg; echo "warnings BFSAddOn: $(grep -c 'BFSAddOn.cpp.*warning' ~/b331/jam-ds.log)"
perl ~/b331/inject.pl $V && perl ~/b331/inject4.pl . || { echo "INJECT FAILED"; exit 1; }; dl; J bfs f4i; cp "$(F file_systems/bfs/bfs)" $O/bfs.fix4.inj4; git checkout -q -- src/add-ons/kernel/file_systems/bfs
echo "strings: bfs $(strings $O/bfs.fix4.inj4 | grep -c 'not all inodes could be checked'), ds $(strings $O/ds.msg | grep -c 'repaired completely')"
cd $O; md5sum kernel_x86 bfs.fix4.inj4 ds.msg | cut -c1-8,33-; cd ~/b331; rm -rf src; echo B331XEND
