# zrepro.sh: VM 109 rolled back to the plain nightly (snapshot tclaude stays); BFS image file on the BFS boot volume under full.sh until it stops answering
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad; S0=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad; cd $S/bfsidx; Q=/nodes/pve/qemu/109
P() { sh $S0/pve/pve.sh "$@"; }; V() { timeout ${T:-60} sh $S/v109.sh "$1" 2>&1 | grep -v "post-quantum\|store now\|pq.html"; }; say() { echo "$(date +%T) $*"; }
P POST $Q/status/stop > /dev/null; for i in $(seq 1 30); do sleep 3; P GET $Q/status/current | grep -q '"status":"stopped"' && break; done
P POST $Q/snapshot/tclaude/rollback > /dev/null; for i in $(seq 1 60); do sleep 5; P GET $Q/config | grep -q '"lock"' || break; done; P POST $Q/status/start > /dev/null; sleep 50; for j in $(seq 1 60); do timeout 15 sh $S/v109.sh true 2>/dev/null && break; sleep 3; done
V "uptime; md5sum /boot/system/add-ons/kernel/file_systems/bfs /boot/system/kernel_x86 | cut -c1-8; mkdir -p ~/tk"
V "md5sum /boot/system/add-ons/kernel/file_systems/bfs" | grep -q aa58bc87 || { say "not the nightly bfs"; exit 1; }
cat full.sh | V "cat > ~/tk/full.sh"; V "(nohup sh -c 'for r in 1 2 3 4 5 6; do for b in 4096 1024 2048; do sh ~/tk/full.sh \$b 30; done; done; echo RUNDONE' > ~/tk/full.out 2>&1 &)"
dead=0; for i in $(seq 1 420); do sleep 15; o=$(V "echo ALIVE; cat ~/tk/full.out"); if echo "$o" | grep -q ALIVE; then dead=0; echo "$o" | grep -v ALIVE > zrepro.txt; else dead=$((dead+1)); fi; [ $dead -ge 4 ] && { say "NO ANSWER after $(grep -c '^cycle' zrepro.txt) cycles, left as it is for the debugger"; tail -n 1 zrepro.txt | cut -c1-120; exit 0; }; grep -q RUNDONE zrepro.txt && break; done
say "cycles $(grep -c '^cycle' zrepro.txt), wrong $(grep -c ', WRONG |' zrepro.txt), no deadlock"
