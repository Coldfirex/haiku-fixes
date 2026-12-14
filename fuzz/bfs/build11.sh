# VM 101: fix11 = fix10 + B+tree walk bound (c11 HANG)
cd ~/bfsfuzz/src || exit 1
export PATH=~/bin:$PATH ASAN_OPTIONS=detect_leaks=0
SAN="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1"
git apply ../fix/walk-bound.diff && echo applied || exit 1
(cd generated && jam -q -j2 -sCCFLAGS="$SAN" -sC++FLAGS="$SAN" -sLINKFLAGS="-fsanitize=address,undefined" '<build>bfs_shell' > ~/bfsfuzz/jam-fix11.log 2>&1); echo "jam rc $?"
cp generated/objects/linux/x86_64/release/tools/bfs_shell/bfs_shell ~/bfsfuzz/bfs_shell.fix11 && md5sum ~/bfsfuzz/bfs_shell.fix11
cd ~/bfsfuzz; bash regress.sh ./bfs_shell.stock ./bfs_shell.fix11 2>&1 | tail -n 4
echo build8 done
cd ~/bfsfuzz; export ASAN_OPTIONS=detect_leaks=0
echo "c11 image: $(timeout 120 python3 bfsfuzz.py -r ./bfs_shell.fix11 c11/s101-i2050-a7a3a74f4e.img 2>&1 | grep '^replay:'); $(python3 runfull.py ./bfs_shell.fix11 c11/s101-i2050-a7a3a74f4e.img 2>&1 | grep -m1 -o 'runtime error.*')"
T=/tmp/b9; rm -rf $T; mkdir -p $T; head -c 300000 /dev/urandom > $T/f
for p in "1024 4" "2048 64" "4096 300" "8192 1024" "1024 102400"; do set -- $p; for opt in "" "; noindex"; do
  rm -f $T/v.img; truncate -s ${2}M $T/v.img
  i=$(./bfs_shell.fix11 --initialize -n $T/v.img t "block_size $1$opt" 2>&1 | grep -o "failed.*" | head -1)
  r=$(printf "cp :%s/f /myfs/f\nmkdir /myfs/d\nsync\nquit\n" $T | ./bfs_shell.fix11 $T/v.img 2>&1 | grep -o "invalid superblock\|Mounting FS failed.*\|AddressSan[a-zA-Z:-]*\|runtime error.*\|another block_run" | head -1)
  m=$(printf "checkfs -c /myfs\nquit\n" | ./bfs_shell.fix11 $T/v.img 2>&1 | grep -o "volume reports.*\|invalid superblock\|another block_run" | head -1)
  echo "init bs $1 ${2}M${opt:+ noindex}: ${i:-ok} ${r:-ok} ${m:-ok}"
done; done; rm -f $T/v.img
bash replay.sh ./bfs_shell.fix11 c1 c2 c3 c4 c5 c8 c9 c11 > replay-fix11.txt 2>&1; echo "replay fix11 not-no-crash: $(grep -v 'no crash' replay-fix11.txt | grep -v '^ *[0-9]* |$')"
echo build9 all done
