#!/bin/sh
# shs.sh: bfs_shell's checkfs on an image whose files shared blocks and are both deleted in bfs_shell itself (mounting corrects used_blocks)
D=~/rt; M=/mnt/rt; mkdir -p $D $M; I=$D/img-shs; B=~/jr/b/bfs_shell
rm -f $I; dd if=/dev/zero of=$I bs=1M count=32 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I wt >/dev/null 2>&1; mount -t bfs $I $M || { echo "MOUNT FAILED"; exit 1; }
dd if=/dev/urandom of=$M/xl_a bs=1k count=256 2>/dev/null; dd if=/dev/urandom of=$M/xl_b bs=1k count=256 2>/dev/null; sync; sleep 2
unmount $M || { echo "UNMOUNT FAILED"; exit 1; }; diskimage unregister $I >/dev/null 2>&1; echo "linked $(perl ~/jr/xl.pl $I xl_a xl_b)"
mount -t bfs $I $M || { echo "MOUNT FAILED"; exit 1; }; checkfs $M | grep "could be freed"; sync; sleep 4
unmount $M || { echo "UNMOUNT FAILED"; exit 1; }; diskimage unregister $I >/dev/null 2>&1
printf "rm /myfs/xl_a\nrm /myfs/xl_b\ncheckfs -c\ncheckfs\ncheckfs -c\nquit\n" | timeout 60 $B $I 2>&1 | tr "\r" "\n" | grep -a "blocks\|completed\|rror\|PANIC\|reports\|rm"
rm -f $I; echo "SHS-END"
