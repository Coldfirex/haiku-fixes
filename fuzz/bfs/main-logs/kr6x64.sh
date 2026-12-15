# kr6.sh: VM 108: current main's bfs + 20 fixes (23363e49): mkfs matrix, then every saved damaged image; panics read from previous_syslog
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad; S0=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad; O=$S/bfsk/r6x64; L=$O/log; : > $L
V() { timeout ${T:-60} sh $S/vm8.sh "$1" 2>&1 | grep -v "post-quantum\|store now\|pq.html"; }
log() { echo "$(date +%T) $*" | tee -a $L; }; alive() { for k in 1 2 3; do timeout 20 sh $S/vm8.sh true 2>/dev/null && return 0; sleep 3; done; return 1; }
V 'mkdir -p ~/bfsk/np-aside && mv /boot/home/config/non-packaged/add-ons/kernel/file_systems/bfs?* ~/bfsk/np-aside/ && echo "moved aside $(ls ~/bfsk/np-aside | wc -l)"' | tee -a $L
T=900 V "sh ~/bfsk/kmkfs.sh" > $O/mkfs.txt; log "mkfs: $(grep -c '^remount ok' $O/mkfs.txt) remount ok, $(grep -c 'MOUNT FAILED' $O/mkfs.txt) failed"
n=0; dead=0; fin=0
for img in $(V 'cd ~/bfsk/img && find . -name "*.img" | sed "s#^\./##" | sort'); do n=$((n+1)); f=$O/$(echo $img | tr / _).txt
T=300 V "sh ~/bfsk/kt.sh $img" > $f; grep -q "^done" $f && fin=$((fin+1))
if alive; then grep -q "^done" $f || log "$n $img alive, NOT FINISHED: $(grep '^step' $f | tail -n 1)"; else dead=$((dead+1)); log "$n $img VM DOWN after: $(grep '^step' $f | tail -n 1)"
sh $S0/pve/pve.sh POST /nodes/pve/qemu/108/status/reset > /dev/null; sleep 50; for j in $(seq 1 40); do timeout 15 sh $S/vm8.sh true 2>/dev/null && break; sleep 3; done
V "cat /var/log/previous_syslog" > $f.prev; log "   $(grep -a 'PANIC\|panics\|ASSERT\|Welcome to Kernel' $f.prev | tail -n 2 | tr '\n' ' ' | cut -c1-200)"; [ $dead -ge 15 ] && break; fi; done
log "images $n finished $fin down $dead KR6-DONE"
