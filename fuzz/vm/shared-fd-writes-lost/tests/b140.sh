# b140.sh (VM 109, x86_gcc2): all on main 76688df9fd. kernel.main/.fdpos; bfs.main/.1658/.attr/.append; nvme_disk.base/.fix (+ GCC 15 fix f1a3959524 in both)
export LIBRARY_PATH="%A/lib:/boot/system/lib"; . /boot/system/boot/SetupEnvironment 2>/dev/null
cd ~/b140 || exit 1; rm -rf src out; mkdir -p out; git clone -q --no-checkout ~/perf32/tree src && cd src || { echo APPLYFAILED; exit 1; }; git config core.autocrlf false
git config user.name t; git config user.email t@localhost
git fetch -q https://github.com/RenkuOS/Source.git main || { echo "fetch APPLYFAILED"; exit 1; }
git fetch -q ~/b140/b140.bundle refs/heads/vfs-fd-position-lock:refs/heads/fd refs/heads/bfs-append-atomic:refs/heads/app refs/heads/bfs-attr-read-gap:refs/heads/attr refs/heads/nvme-lost-completion-main:refs/heads/nv || { echo "bundle APPLYFAILED"; exit 1; }
git checkout -q -b vmain 76688df9fd || { echo "base APPLYFAILED"; exit 1; }
git checkout -q -b vnvb 76688df9fd && git am -q ~/b140/gcc15.patch || { echo "gcc15 base APPLYFAILED"; exit 1; }
git checkout -q -b vnvf nv && git am -q ~/b140/gcc15.patch || { echo "gcc15 fix APPLYFAILED"; exit 1; }
for b in fd app attr nv; do echo "$b $(git rev-parse --short=10 $b) on base: $(git merge-base --is-ancestor 76688df9fd $b && echo yes)"; done
mkdir generated && cp -r ~/perf32/tree/generated/download ~/perf32/tree/generated/build_packages generated/ && (cd generated && ../configure > ~/b140/configure.log 2>&1; echo "configure rc $?")
J() { (cd generated; for i in 1 2 3; do jam -q -j2 $1 > ~/b140/jam-$2.log 2>&1 && return 0; done; return 1); }
F() { find generated/objects -path "$1" -type f | head -1; }
W() { grep 'warning:' ~/b140/jam-$1.log | grep "$2" | sed -e 's/:[0-9]*:[0-9]*:/:/' | sort > ~/b140/w-$1.txt; }
# variant: branch, jam target, object path pattern, output name, warning filter
for v in "vmain kernel_x86 */system/kernel/kernel_x86 kernel.main system/kernel/fs/" "fd kernel_x86 */system/kernel/kernel_x86 kernel.fdpos system/kernel/fs/" \
  "vmain bfs */kernel/file_systems/bfs/bfs bfs.main file_systems/bfs" "attr~1 bfs */kernel/file_systems/bfs/bfs bfs.1658 file_systems/bfs" \
  "attr bfs */kernel/file_systems/bfs/bfs bfs.attr file_systems/bfs" "app bfs */kernel/file_systems/bfs/bfs bfs.append file_systems/bfs" \
  "vnvb nvme_disk */drivers/disk/nvme/nvme_disk nvme_disk.base disk/nvme" "vnvf nvme_disk */drivers/disk/nvme/nvme_disk nvme_disk.fix disk/nvme"; do
 set -- $v; git checkout -q -f $1 || { echo "checkout $1 APPLYFAILED"; exit 1; }
 case $2 in kernel_x86) find generated/objects -path '*system/kernel/fs/*' -name '*.o' -delete; rm -f "$(F "$3")";; bfs) find generated/objects -path '*file_systems/bfs/*' -type f -delete;; nvme_disk) find generated/objects -path '*drivers/disk/nvme/*' -type f -delete;; esac
 J $2 $4 || { grep -m8 'error' ~/b140/jam-$4.log; echo "$4 BUILDFAILED"; exit 1; }
 cp "$(F "$3")" ~/b140/out/$4 || { echo "$4 COPYFAILED"; exit 1; }; W $4 $5; echo "$4 built from $1 $(git rev-parse --short=10 HEAD), warnings in $5: $(wc -l < ~/b140/w-$4.txt)"; done
for p in "kernel.main kernel.fdpos" "bfs.main bfs.1658" "bfs.main bfs.attr" "bfs.main bfs.append" "nvme_disk.base nvme_disk.fix"; do set -- $p; echo "new warnings $2 vs $1: $(comm -13 ~/b140/w-$1.txt ~/b140/w-$2.txt | wc -l)"; comm -13 ~/b140/w-$1.txt ~/b140/w-$2.txt | head -3; done
cd ~/b140/out; echo "pos_lock refs: fdpos $(strings kernel.fdpos | grep -c 'fd position') main $(strings kernel.main | grep -c 'fd position'); Append: $(nm bfs.append | grep -c Append) main $(nm bfs.main | grep -c 'Inode.*Append'); ReadFileAt 1658 $(nm bfs.1658 | grep -c ReadFileAt)"
for k in kernel.main kernel.fdpos; do nm -D --defined-only $k | awk '{print $3}' | sed 's/@.*//' | sort -u > k.txt; for b in bfs.main bfs.1658 bfs.attr bfs.append nvme_disk.base nvme_disk.fix; do echo "$b on $k missing: [$(nm -D --undefined-only $b | awk '$1!="w" && $1!="v" {print $2}' | sed 's/@.*//' | sort -u | comm -23 - k.txt | tr '\n' ' ')]"; done; done; rm k.txt
cd ~/b140; setarch x86 g++ -O2 -o out/atg atg.cpp -lpthread && setarch x86 gcc -O2 -Wno-format-truncation -o out/pwr pwr.c -lpthread && echo "tools built: $(file out/atg | cut -c1-60)"
md5sum out/* | cut -c1-8,33-; rm -rf src; sync; echo B140END
