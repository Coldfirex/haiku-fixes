# VM 101: fix7 = fix6 with the corrected super block check; initialize matrix
cd ~/bfsfuzz/src || exit 1
export PATH=~/bin:$PATH ASAN_OPTIONS=detect_leaks=0
SAN="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1"
git apply ../fix/superblock-v2.diff && echo applied || exit 1
(cd generated && jam -q -j2 -sCCFLAGS="$SAN" -sC++FLAGS="$SAN" -sLINKFLAGS="-fsanitize=address,undefined" '<build>bfs_shell' > ~/bfsfuzz/jam-fix7.log 2>&1); echo "jam rc $?"
cp generated/objects/linux/x86_64/release/tools/bfs_shell/bfs_shell ~/bfsfuzz/bfs_shell.fix7 && md5sum ~/bfsfuzz/bfs_shell.fix7
T=/tmp/b7; rm -rf $T; mkdir -p $T; cd $T; head -c 300000 /dev/urandom > f
for b in stock fix6 fix7; do
  for p in "1024 4" "1024 2048" "2048 64" "4096 300" "8192 1024" "1024 102400" "2048 409600"; do
    set -- $p
    for opt in "" "; noindex"; do
      rm -f v.img; truncate -s ${2}M v.img
      i=$(~/bfsfuzz/bfs_shell.$b --initialize -n v.img t "block_size $1$opt" 2>&1 | grep -o "failed.*" | head -1)
      r=$(printf 'cp :%s/f /myfs/f\nmkdir /myfs/d\nquery name==f\nsync\nquit\n' $T | ~/bfsfuzz/bfs_shell.$b v.img 2>&1 | grep -o "invalid superblock\|Mounting FS failed.*\|AddressSan[a-zA-Z:-]*\|runtime error.*" | head -1)
      m=$(printf 'checkfs -c /myfs\nquit\n' | ~/bfsfuzz/bfs_shell.$b v.img 2>&1 | grep -o "volume reports.*\|invalid superblock" | head -1)
      echo "$b bs $1 ${2}M${opt:+ noindex}: init ${i:-ok}, use ${r:-ok}, remount ${m:-ok}"
    done
  done
done
rm -f v.img
echo build7 done
