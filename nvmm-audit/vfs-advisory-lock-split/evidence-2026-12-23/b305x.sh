# b305x.sh (VM 109, x86_gcc2h): kernel_x86 of main fe316a2968 without (kernel_x86.base) and with (kernel_x86.lk) the two
# lock fixes (TEST ONLY). Own clone, removed after.
export LIBRARY_PATH="%A/lib:/boot/system/lib"; . /boot/system/boot/SetupEnvironment 2>/dev/null
mkdir -p ~/b305/out; cd ~/b305 || exit 1; rm -rf src; git clone -q --no-checkout ~/perf32/tree src && cd src || { echo "clone FAILED"; exit 1; }; git config core.autocrlf false
git cat-file -e fe316a2968^{commit} 2>/dev/null || git fetch -q https://github.com/RenkuOS/Source.git main || { echo "fetch FAILED"; exit 1; }
git checkout -q -b t fe316a2968 || { echo "base FAILED"; exit 1; }
mkdir generated && cp -r ~/perf32/tree/generated/download ~/perf32/tree/generated/build_packages generated/ && (cd generated && ../configure > ~/b305/configure.log 2>&1; echo "configure rc $?")
F() { find generated/objects -path "*$1" -type f | head -1; }; O=~/b305/out
J() { (cd generated; for i in 1 2 3; do jam -q -j2 kernel_x86 > ~/b305/jam-$1.log 2>&1 && exit 0; done; exit 1) || { grep -m8 error ~/b305/jam-$1.log; echo "BUILDFAILED $1"; exit 1; }; }
echo "$(date +%T) base"; J base; cp "$(F system/kernel/kernel_x86)" $O/kernel_x86.base
git -c user.name=t -c user.email=t@t am -q ~/b305/0001-*.patch ~/b305/0002-*.patch || { echo "am FAILED"; exit 1; }; echo "applied, marks $(grep -c 'take it before the cut\|const bool shared = flock->l_type == F_RDLCK' src/system/kernel/fs/vfs.cpp)"
rm -f "$(F system/kernel/fs/vfs.o)"; echo "$(date +%T) lk"; J lk; cp "$(F system/kernel/kernel_x86)" $O/kernel_x86.lk; echo "warnings in vfs.cpp: $(grep warning: ~/b305/jam-lk.log | grep -c 'fs/vfs.cpp')"
cd $O; md5sum kernel_x86.base kernel_x86.lk | cut -c1-8,33-; cmp -s kernel_x86.base kernel_x86.lk && echo "SAME BINARY (bad)"; cd ~/b305; rm -rf src; echo B305XEND
