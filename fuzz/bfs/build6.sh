# VM 101: bfs_shell.fix6 = fix5 + bfs-visitor-dir-cycle; G2 hang images, seeds, replay
cd ~/bfsfuzz/src || exit 1
export PATH=~/bin:$PATH
SAN="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1"
git apply ../fix/bfs-visitor-dir-cycle.patch && echo applied || exit 1
(cd generated && jam -q -j2 -sCCFLAGS="$SAN" -sC++FLAGS="$SAN" -sLINKFLAGS="-fsanitize=address,undefined" '<build>bfs_shell' > ~/bfsfuzz/jam-fix6.log 2>&1); echo "jam rc $?"
grep -c "warning" ~/bfsfuzz/jam-fix6.log
cp generated/objects/linux/x86_64/release/tools/bfs_shell/bfs_shell ~/bfsfuzz/bfs_shell.fix6 && md5sum ~/bfsfuzz/bfs_shell.fix6
cd ~/bfsfuzz
for i in $(grep -l "^HANG" c*/*.log); do i=${i%.log}.img; s=$(date +%s); r=$(timeout 120 python3 bfsfuzz.py -r ./bfs_shell.fix6 $i 2>&1 | grep "^replay:"); echo "$i: $r ($(( $(date +%s) - s )) s); $(python3 runfull.py ./bfs_shell.fix6 $i 2>&1 | grep -m2 -o 'has another entry.*')"; done
for s in seeds/*.img; do echo "$s: $(python3 runfull.py ./bfs_shell.fix6 $s 2>&1 | grep -c 'not found!\|AddressSan\|runtime error\|has another')"; done
bash replay.sh ./bfs_shell.fix6 c1 c2 c3 c4 c5 > replay-fix6.txt 2>&1; grep -v "no crash" replay-fix6.txt
echo build6 done
