# dmg3.sh: bitmap marks the blocks of the last 5 files of a directory as free (joined with the free space behind); the first of them is open while files are created
cd ~/nfix/t; M=/mnt/e$$; mkdir -p $M; I=e$$.img; um() { for u in 1 2 3 4 5 6; do unmount $M 2>/dev/null && { echo "$1: unmounted, try $u"; return; }; sleep 2; done; echo "$1: STILL BUSY"; exit 1; }
b() { dd if=$I bs=1 skip=$1 count=1 2>/dev/null | od -An -tu1 | tr -d ' '; }
dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I dmg > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1
mount -t bfs $I $M; mkdir $M/q; for i in $(seq 1 20); do echo "old $i" > $M/q/a$i; done; L=$(for i in 16 17 18 19 20; do stat -c %i $M/q/a$i; done); echo "inodes a16-a20:" $L; um healthy
for R in $L; do off=$((2048 + R / 8)); n=$(($(b $off) & ~(1 << (R % 8)))); printf "\\$(printf %o $n)" | dd of=$I bs=1 seek=$off conv=notrunc 2>/dev/null; done; sync
mount -t bfs $I $M; (sleep 20 < $M/q/a16) & sleep 1
if [ "$1" = create ]; then for i in 1 2 3; do echo x > $M/q/f$i; echo "create $i rc $?: $(stat -c %i $M/q/f$i 2>/dev/null)"; done; mkdir $M/q/d1; echo "mkdir $(stat -c %i $M/q/d1)"; fi; wait; mkdir $M/other; echo "q $(stat -c %i $M/q)"
tail -n 80 /var/log/syslog | grep -a "InodeAllocator" | tail -4; echo "content: $(cat $M/q/a16), $(cat $M/q/a17), $(cat $M/q/a20)"
echo "--- checkfs"; checkfs $M 2>&1 | grep -a -v "^$" | head -30; echo "--- second"; checkfs $M 2>&1 | grep -a "not allocated\|already set\|inode ="; ls -i $M/q | tr "\n" " "; echo; sync; um damaged; mount -t bfs $I $M; ls $M/q | tr "\n" " "; checkfs -c $M 2>&1 | grep -a "not allocated\|already set"; um again; echo DMG4END
