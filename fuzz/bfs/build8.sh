# VM 101: fix8 = fix7 + bfs-grow-failure-count; B2 reproducer, seeds regress
cd ~/bfsfuzz/src || exit 1
export PATH=~/bin:$PATH ASAN_OPTIONS=detect_leaks=0
SAN="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1"
git apply ../fix/grow-failure.diff && echo applied || exit 1
(cd generated && jam -q -j2 -sCCFLAGS="$SAN" -sC++FLAGS="$SAN" -sLINKFLAGS="-fsanitize=address,undefined" '<build>bfs_shell' > ~/bfsfuzz/jam-fix8.log 2>&1); echo "jam rc $?"
cp generated/objects/linux/x86_64/release/tools/bfs_shell/bfs_shell ~/bfsfuzz/bfs_shell.fix8 && md5sum ~/bfsfuzz/bfs_shell.fix8
for b in stock fix8; do echo "== $b"; B=$b bash /tmp/b2.sh 1000000 3500000 3900000 5000000; done
cd ~/bfsfuzz; bash regress.sh ./bfs_shell.stock ./bfs_shell.fix8 2>&1 | tail -n 4
echo build8 done
