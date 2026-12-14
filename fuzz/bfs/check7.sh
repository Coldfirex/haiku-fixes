# VM 101: fix7: stock-made volumes (with/without indices) on fix7, seeds regress, replay; then c8
cd ~/bfsfuzz; export ASAN_OPTIONS=detect_leaks=0
T=/tmp/c7x; rm -rf $T; mkdir -p $T
for opt in "" "; noindex"; do
  rm -f $T/v.img; truncate -s 64M $T/v.img
  ./bfs_shell.stock --initialize -n $T/v.img t "block_size 2048$opt" > /dev/null 2>&1
  echo "stock-made${opt:+ noindex} on fix7: $(printf 'mkdir /myfs/x\nmkindex -t string zz\nls /myfs\ncheckfs -c /myfs\nquit\n' | ./bfs_shell.fix7 $T/v.img 2>&1 | grep -o 'invalid superblock\|Mounting FS failed.*\|AddressSan[a-zA-Z:-]*\|runtime error.*\|volume reports.*' | head -1)"
done
bash regress.sh ./bfs_shell.stock ./bfs_shell.fix7 2>&1 | tail -n 6
bash replay.sh ./bfs_shell.fix7 c1 c2 c3 c4 c5 c6 c7 > replay-fix7.txt 2>&1; echo "replay fix7: $(grep -vc 'no crash' replay-fix7.txt) not 'no crash'"; grep -v "no crash" replay-fix7.txt
tail -n 1 c7-w61.txt c7-w62.txt; ls c7
