# VM 101: rebuild strict-put builds after the unmount exception
cd ~/bfsfuzz/src || exit 1
export PATH=~/bin:$PATH
SAN="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1"
b() { (cd generated && jam -q -j2 -sCCFLAGS="$SAN" -sC++FLAGS="$SAN" -sLINKFLAGS="-fsanitize=address,undefined" '<build>bfs_shell' > ~/bfsfuzz/jam-$1.log 2>&1); echo "$1 jam rc $?"; cp generated/objects/linux/x86_64/release/tools/bfs_shell/bfs_shell ~/bfsfuzz/bfs_shell.$1 && md5sum ~/bfsfuzz/bfs_shell.$1; }
git apply -R ../fix/bfs-visitor-vnode-refs.patch && b strict4
git apply ../fix/bfs-visitor-vnode-refs.patch && b fix5
cd ~/bfsfuzz
for s in strict4 fix5; do for i in seeds/*.img c2/s11-i1006-4a47adf5fb.img c2/s11-i11564-01976e4f87.img; do echo "== $s $i: $(python3 runfull.py ./bfs_shell.$s $i 2>&1 | grep -m1 -o 'put_vnode.*not found!\|AddressSanitizer: [A-Za-z-]*\|runtime error.*')"; done; done
echo build5b done
