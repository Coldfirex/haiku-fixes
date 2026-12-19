# b140b.sh (VM 109, x86_gcc2): bfs.1658s = main 76688df9fd + #1658 + #1511 (170c9c6191); bfs.attrs = + attribute fix + #1511 (57f7f8f078)
export LIBRARY_PATH="%A/lib:/boot/system/lib"; . /boot/system/boot/SetupEnvironment 2>/dev/null
cd ~/b140 || exit 1; rm -rf src; git clone -q --no-checkout ~/perf32/tree src && cd src || { echo APPLYFAILED; exit 1; }; git config core.autocrlf false
git fetch -q https://github.com/RenkuOS/Source.git main || { echo "fetch APPLYFAILED"; exit 1; }
git fetch -q ~/b140/b140b.bundle refs/heads/t1658-1511:refs/heads/s1658 refs/heads/t-attr-1511:refs/heads/sattr || { echo "bundle APPLYFAILED"; exit 1; }
git checkout -q -f s1658 || exit 1; mkdir generated && cp -r ~/perf32/tree/generated/download ~/perf32/tree/generated/build_packages generated/ && (cd generated && ../configure > ~/b140/configure-b.log 2>&1; echo "configure rc $?")
for v in "s1658 bfs.1658s" "sattr bfs.attrs"; do set -- $v; git checkout -q -f $1 || { echo "checkout APPLYFAILED"; exit 1; }; find generated/objects -path '*file_systems/bfs/*' -type f -delete 2>/dev/null
 (cd generated; for i in 1 2 3; do jam -q -j2 bfs > ~/b140/jam-$2.log 2>&1 && break; done)
 cp "$(find generated/objects -path '*kernel/file_systems/bfs/bfs' -type f | head -1)" ~/b140/out/$2 || { grep -m8 error ~/b140/jam-$2.log; echo "$2 BUILDFAILED"; exit 1; }
 grep 'warning:' ~/b140/jam-$2.log | grep file_systems/bfs | sed -e 's/:[0-9]*:[0-9]*:/:/' | sort > ~/b140/w-$2.txt; echo "$2 built from $1 $(git rev-parse --short=10 HEAD), bfs warnings $(wc -l < ~/b140/w-$2.txt), new vs bfs.main: $(comm -13 ~/b140/w-bfs.main.txt ~/b140/w-$2.txt | wc -l)"; done
cd ~/b140/out; nm -D --defined-only kernel.main | awk '{print $3}' | sed 's/@.*//' | sort -u > k.txt; for b in bfs.1658s bfs.attrs; do echo "$b on kernel.main missing: [$(nm -D --undefined-only $b | awk '$1!="w" && $1!="v" {print $2}' | sed 's/@.*//' | sort -u | comm -23 - k.txt | tr '\n' ' ')]"; done; rm k.txt
echo "OpenRemovedInodeFailed (1511): 1658s $(nm bfs.1658s | grep -c OpenRemovedInodeFailed) attrs $(nm bfs.attrs | grep -c OpenRemovedInodeFailed) 1658 $(nm bfs.1658 | grep -c OpenRemovedInodeFailed)"
md5sum bfs.1658s bfs.attrs | cut -c1-8,33-; rm -rf ~/b140/src; sync; echo B140BEND
