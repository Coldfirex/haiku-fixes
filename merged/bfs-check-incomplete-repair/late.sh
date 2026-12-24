# late.sh: damaged size index, and a file that cannot be opened only while the indices are rebuilt
cd ~/b64/t; M=/mnt/late$$; I=late$$.img; mkdir -p $M; um() { for u in 1 2 3 4 5 6; do unmount $M 2>/dev/null && return; sleep 2; done; echo "STILL BUSY"; exit 1; }
dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I late > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1; mount -t bfs $I $M
for i in $(seq 1 600); do head -c 77 /dev/urandom > $M/f$i; done; head -c 77 /dev/urandom > $M/$1; s=$(cat $M/* | md5sum); sync; um; perl ../idxdmg.pl $I size; mount -t bfs $I $M
checkfs $M > late.out 2>&1; echo "$1: repairing checkfs rc $?: $(grep -a "could not\|b+tree\|Recreating\|ailed\|not allocated\|be freed" late.out | tr -d "\t" | tr "\n" " ")"
echo "query size==77: $(query -v $M "size==77" | wc -l) of 601"; [ "$s" = "$(cat $M/* | md5sum)" ] && echo "contents unchanged" || echo "CONTENTS CHANGED"; um; echo LATEEND
