# VM 101: fix14 = fix13 + TreeCheck level limit (c12 SIGNAL9)
cd ~/bfsfuzz/src || exit 1
export PATH=~/bin:$PATH ASAN_OPTIONS=detect_leaks=0
SAN="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1"
git apply ../fix/treecheck-levels.diff && echo applied || exit 1
(cd generated && jam -q -j2 -sCCFLAGS="$SAN" -sC++FLAGS="$SAN" -sLINKFLAGS="-fsanitize=address,undefined" '<build>bfs_shell' > ~/bfsfuzz/jam-fix14.log 2>&1); echo "jam rc $?"
cp generated/objects/linux/x86_64/release/tools/bfs_shell/bfs_shell ~/bfsfuzz/bfs_shell.fix14 && md5sum ~/bfsfuzz/bfs_shell.fix14
cd ~/bfsfuzz; bash regress.sh ./bfs_shell.stock ./bfs_shell.fix14 2>&1 | tail -n 4
echo build8 done
cd ~/bfsfuzz; export ASAN_OPTIONS=detect_leaks=0
echo "c11 image: $(timeout 120 python3 bfsfuzz.py -r ./bfs_shell.fix14 c12/s121-i9337-fc9ff3e17f.img 2>&1 | grep '^replay:'); $(python3 runfull.py ./bfs_shell.fix14 c12/s121-i9337-fc9ff3e17f.img 2>&1 | grep -m1 -o 'runtime error.*')"
T=/tmp/b9; rm -rf $T; mkdir -p $T; head -c 300000 /dev/urandom > $T/f
for p in "1024 4" "2048 64" "4096 300" "8192 1024" "1024 102400"; do set -- $p; for opt in "" "; noindex"; do
  rm -f $T/v.img; truncate -s ${2}M $T/v.img
  i=$(./bfs_shell.fix14 --initialize -n $T/v.img t "block_size $1$opt" 2>&1 | grep -o "failed.*" | head -1)
  r=$(printf "cp :%s/f /myfs/f\nmkdir /myfs/d\nsync\nquit\n" $T | ./bfs_shell.fix14 $T/v.img 2>&1 | grep -o "invalid superblock\|Mounting FS failed.*\|AddressSan[a-zA-Z:-]*\|runtime error.*\|another block_run" | head -1)
  m=$(printf "checkfs -c /myfs\nquit\n" | ./bfs_shell.fix14 $T/v.img 2>&1 | grep -o "volume reports.*\|invalid superblock\|another block_run" | head -1)
  echo "init bs $1 ${2}M${opt:+ noindex}: ${i:-ok} ${r:-ok} ${m:-ok}"
done; done; rm -f $T/v.img
bash replay.sh ./bfs_shell.fix14 c1 c2 c3 c4 c5 c8 c9 c11 c12 > replay-fix14.txt 2>&1; echo "replay fix14 not-no-crash: $(grep -v 'no crash' replay-fix14.txt | grep -v '^ *[0-9]* |$')"
echo build9 all done
bash rr.sh ./bfs_shell.fix14
cp c12/s121-i9337-fc9ff3e17f.img /tmp/m.img; printf "checkfs -c /myfs\nquit\n" > /tmp/ck.txt
for b in fix13 fix14; do cp c12/s121-i9337-fc9ff3e17f.img /tmp/m.img; /usr/bin/time -o /tmp/t.txt -f "%M KB %e s" timeout 60 ./bfs_shell.$b /tmp/m.img < /tmp/ck.txt > /tmp/ck-$b.txt 2>&1; echo "checkfs c12 image $b: $(cat /tmp/t.txt | tail -n1); $(grep -a -o 'max levels.*\|maximum level surpassed.*' /tmp/ck-$b.txt | head -2 | tr '\n' ';')"; done
for s in seeds/*.img; do cp $s /tmp/m.img; echo "checkfs $s fix14: $(./bfs_shell.fix14 /tmp/m.img < /tmp/ck.txt 2>&1 | grep -a -c 'level')"; done
