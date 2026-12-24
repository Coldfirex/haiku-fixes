# run333.sh: wait for bfs-reset's VM 109 release (after its 06:51 booking), book, build ds.msg3 (b333x, own clone, before the snapshot), t333.
S=LOCAL; W=$S/lapn/b330; cd $W; export SCRATCH=$S SCRATCH0=LOCAL; C=$SCRATCH0/t15585/COORDINATION.md
last() { grep -aE "^- 2026-12-24 .*VM 109 (BOOKED|RELEASED)" $C | tail -1; }
for i in $(seq 1 360); do case "$(last)" in *bfs-reset:*RELEASED*) break;; esac; sleep 60; done
case "$(last)" in *bfs-reset:*RELEASED*) echo "VM 109 free: $(last | cut -c1-120)";; *) echo "VM 109 not released by bfs-reset within 6 h, stop"; exit 1;; esac
sleep 30; case "$(last)" in *bfs-reset:*RELEASED*) ;; *) echo "someone booked VM 109 first: $(last | cut -c1-120)"; exit 1;; esac
st=$(timeout 40 sh $S/v109.sh 'md5sum /boot/system/kernel_x86 | cut -c1-8; ps | grep -c "[j]am\|[s]tress-ng"' < /dev/null 2>/dev/null); [ "$(echo "$st" | head -1)" = 0433ef4d ] && [ "$(echo "$st" | sed -n 2p)" = 0 ] || { echo "VM 109 not stock/idle: $st"; exit 1; }
echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 109 BOOKED about 45 min (queued 06:45; checked: released by bfs-reset, stock 3596, idle): 32-bit retest of the checkfs message final commit: add-on build in ~/b333 (own clone), then t333 (own snapshot nvmm333-claude, 1 test package), rollback; perf-scaling next." >> $C
timeout 30 sh $S/v109.sh 'rm -rf ~/b333; mkdir -p ~/b333' < /dev/null > /dev/null 2>&1
for f in b333x.sh 0001-bfs-don-t-repair-the-block-bitmap-when-inodes-could-.patch 0002c.patch; do tr -d '\r' < $W/$f > $W/.cp; timeout 60 sh $S/v109.sh "cat > ~/b333/$f" < $W/.cp; [ "$(md5sum < $W/.cp | cut -c1-8)" = "$(timeout 30 sh $S/v109.sh "md5sum < ~/b333/$f | cut -c1-8" < /dev/null 2>/dev/null | tail -1)" ] || { echo "COPY FAILED $f"; echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 109 RELEASED: t333 copy failed, nothing changed." >> $C; exit 1; }; done; rm -f $W/.cp
timeout 3600 sh $S/v109.sh 'bash ~/b333/b333x.sh 2>&1' < /dev/null > b333x.out 2>&1; cat b333x.out; grep -q B333XEND b333x.out || { timeout 30 sh $S/v109.sh 'rm -rf ~/b333' < /dev/null; echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 109 RELEASED: b333 build failed, ~/b333 removed, nothing else changed." >> $C; exit 1; }
bash t333.sh > t333.out 2>&1; grep -av "^    " t333.out | tail -30
