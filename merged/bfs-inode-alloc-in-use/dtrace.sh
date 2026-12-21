# dtrace.sh: who overwrites the inodes whose blocks the bitmap marks as free? Looks at the blocks in the image itself.
# variants: files = 3 files with one byte; mkdir = one directory; refuse = only the refused create; none = no writes
cd ~/b64/t; b() { dd if=$I bs=1 skip=$1 count=1 2>/dev/null | od -An -tu1 | tr -d ' '; }
um() { for u in 1 2 3 4 5 6; do unmount $M 2>/dev/null && return; sleep 2; done; echo "STILL BUSY"; exit 1; }
show() { for R in $L; do dd if=$I bs=2048 skip=$R count=1 2>/dev/null | od -An -tx4 -N4 | tr -d ' \n' | sed 's/3bbe0ad9/inode/; s/69f6c2e8/BTREE/'; printf ' '; done; echo "<- $1"; }
for X in none refuse files mkdir; do M=/mnt/dt$X; I=dt$X.img; mkdir -p $M; echo "== $X"
dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I dmg > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1
mount -t bfs $I $M; mkdir $M/q; for i in $(seq 1 20); do echo "old $i" > $M/q/a$i; done; L=$(for i in 16 17 18 19 20; do stat -c %i $M/q/a$i; done); echo "a16-a20:" $L; um; show before
for R in $L; do off=$((2048 + R / 8)); n=$(($(b $off) & ~(1 << (R % 8)))); printf "\\$(printf %o $n)" | dd of=$I bs=1 seek=$off conv=notrunc 2>/dev/null; done; sync
mount -t bfs $I $M; (sleep 12 < $M/q/a16) & sleep 1
case $X in refuse) echo x > $M/q/f1; echo "create rc $?";; files) for i in 1 2 3; do echo x > $M/q/f$i; echo "create $i rc $?: inode $(stat -c %i $M/q/f$i 2>/dev/null)"; done;; mkdir) for i in 1 2 3; do mkdir $M/q/d$i; echo "mkdir $i rc $?: inode $(stat -c %i $M/q/d$i 2>/dev/null)"; done;; esac
wait; sync; sleep 1; um; show "after writing"; mount -t bfs $I $M
checkfs $M 2>&1 | grep -a "not allocated\|already set\|freed\|inode =" | tr '\n\t' '  '; echo; ok=0; for i in $(seq 1 20); do [ "$(cat $M/q/a$i 2>/dev/null)" = "old $i" ] && ok=$((ok+1)) || echo "a$i wrong or gone"; done; echo "files right after repair: $ok of 20"
um; mount -t bfs $I $M; checkfs -c $M 2>&1 | grep -a "not allocated\|already set\|freed" | tr '\n\t' '  '; echo "<- second check"; um; done; echo DTRACEEND
