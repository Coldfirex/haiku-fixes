# odd.sh <bfs_shell> <bs>: fill a volume, free every other small file (odd holes), write a big file, remount, compare, checkfs
cd ~/bfsfuzz; export ASAN_OPTIONS=detect_leaks=0; B=$1; BS=$2; D=/tmp/odd; mkdir -p $D; I=$D/o.img
[ -f $D/big ] || head -c 24000000 /dev/urandom > $D/big
head -c $((4 * BS)) /dev/urandom > $D/small
rm -f $I $D/back; truncate -s $((BS * 32768)) $I; $B --initialize -n $I o "block_size $BS; noindex" > /dev/null 2>&1
awk -v d=$D 'BEGIN { for (i=0;i<7000;i++) print "cp :" d "/small /myfs/s" i; for (i=0;i<7000;i+=2) print "rm /myfs/s" i; print "sync"; print "cp :" d "/big /myfs/big"; print "sync"; print "quit" }' > $D/cmd
timeout 900 $B $I < $D/cmd > $D/out 2>&1; echo "$B bs $BS rc $?"; grep -a -v "^fssh\|^$" $D/out | sed 's/fssh:\/> //g' | grep -a -i "error\|fail\|no space\|full" | sort | uniq -c | sort -rn | cut -c1-150 | head -4
printf "ls /myfs/big\ncp /myfs/big :$D/back\ncheckfs -c /myfs\nquit\n" | timeout 300 $B $I 2>&1 | grep -a " big\|could be freed\|not allocated\|double indirect\|rror" | cut -c1-150
n=$(stat -c %s $D/back); echo "read back $n bytes, differing: $(cmp -l -n $n $D/big $D/back | wc -l)"
