# b333x.sh (VM 109, x86_gcc2h): #1959 v4 + checkfs message final (0e4fc03f75) on f3caf70166: <disk_system>bfs = ds.msg3 only
# (kernel_x86 690fbd3a and bfs.fix4.inj4 7a9ffa8f of b331 are copied in). Own clone, removed after.
export LIBRARY_PATH="%A/lib:/boot/system/lib"; . /boot/system/boot/SetupEnvironment 2>/dev/null
mkdir -p ~/b333/out; cd ~/b333 || exit 1; rm -rf src; git clone -q --no-checkout ~/perf32/tree src && cd src || { echo "clone FAILED"; exit 1; }; git config core.autocrlf false
git cat-file -e f3caf70166^{commit} 2>/dev/null || git fetch -q https://github.com/RenkuOS/Source.git main || { echo "fetch FAILED"; exit 1; }
git checkout -q -b t f3caf70166 || { echo "base FAILED"; exit 1; }
mkdir generated && cp -r ~/perf32/tree/generated/download ~/perf32/tree/generated/build_packages generated/ && (cd generated && ../configure > ~/b333/configure.log 2>&1; echo "configure rc $?")
F() { find generated/objects -path "*$1" -type f | head -1; }; O=~/b333/out; V=src/add-ons/kernel/file_systems/bfs/FileSystemVisitor.cpp
dl() { find generated/objects -path "*file_systems/bfs*" -name "*.o" -delete; rm -f "$(F file_systems/bfs/bfs)"; }
J() { (cd generated; for i in 1 2 3; do jam -q -j2 "$1" > ~/b333/jam-$2.log 2>&1 && exit 0; done; exit 1) || { grep -m8 error ~/b333/jam-$2.log; echo "BUILDFAILED $2"; exit 1; }; }
git -c user.name=t -c user.email=t@t am -q ~/b333/0001-*.patch ~/b333/0002c.patch || { echo "am FAILED"; exit 1; }; echo "tree $(git rev-parse HEAD^{tree} | cut -c1-10) commits $(git log --oneline f3caf70166..HEAD | wc -l)"
J '<disk_system>bfs' ds; cp "$(F disk_systems/bfs/bfs)" $O/ds.msg3; echo "warnings BFSAddOn: $(grep -c 'BFSAddOn.cpp.*warning' ~/b333/jam-ds.log)"
echo "strings ds: $(strings ~/b333/out/ds.msg3 | grep -c "repaired completely")"; md5sum ~/b333/out/ds.msg3 | cut -c1-8; rm -rf ~/b333/src; echo B333XEND
