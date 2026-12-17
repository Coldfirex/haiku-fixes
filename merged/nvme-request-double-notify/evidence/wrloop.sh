# wrloop.sh <tag> <restarts> <driver md5>: perf-scaling's write test (wr-remote.sh), a trial and 2 passes after each restart, log kept on this PC; stops at the first failure
L() { timeout ${T:-20} sh ../../lap.sh "$1" 2>/dev/null; }
cat nv/wr.sh | L 'cat > ~/wr.sh; sync'
for c in $(seq 1 $2); do T=15 L 'sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &'; sleep 30; up=0; for i in $(seq 1 40); do L true && { up=1; break; }; sleep 4; done; [ $up = 1 ] || { echo "$(date +%T) $1 $c: DOES NOT COME UP"; break; }
d=$(L 'md5sum /boot/system/add-ons/kernel/drivers/disk/nvme_disk' | cut -c1-8); [ "$d" = "$3" ] || { echo "WRONG DRIVER $d"; break; }; echo "$(date +%T) $1 $c up, driver $d"
timeout 3000 sh ../../lap.sh 'tail -n +1 -f /var/log/syslog' 2>/dev/null > nv/live-$1$c.txt & lp=$!; timeout 3000 sh ../../lap.sh "bash ~/wr.sh $1$c 3" 2>/dev/null > nv/wr-$1$c.txt &
sleep 20; grep -a 'linkctl' nv/live-$1$c.txt | tail -1 | cut -c1-120; miss=0; bad=0; b0=$(grep -a -c 'timed out waiting' nv/live-$1$c.txt); last=$(date +%s); sz=0
while :; do sleep 10; if L true; then miss=0; else miss=$((miss+1)); fi; grep -q '== end' nv/wr-$1$c.txt && break; n=$(wc -c < nv/wr-$1$c.txt); [ $n != $sz ] && { sz=$n; last=$(date +%s); }
[ "$(grep -a -c 'timed out waiting' nv/live-$1$c.txt)" -gt "$b0" ] && { bad="TIMEOUT SEEN"; break; }; grep -q 'DRIVE TROUBLE' nv/wr-$1$c.txt && { bad="DRIVE TROUBLE"; break; }; [ $miss -ge 9 ] && { bad="NO ANSWER"; break; }; [ $(($(date +%s)-last)) -gt 400 ] && { bad="NO PROGRESS"; break; }; done
grep -c ' s ' nv/wr-$1$c.txt; kill $lp 2>/dev/null; [ "$bad" != 0 ] && { echo "$(date +%T) $1 $c: $bad"; tail -3 nv/wr-$1$c.txt; grep -a 'DIAG\|timed out' nv/live-$1$c.txt | tail -30 | cut -c1-200; break; }; done; echo "$(date +%T) WRLOOPEND"
