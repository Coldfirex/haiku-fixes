# v100.sh: does filerace stall with the review fixes, with main's bfs, or with neither once the page writer is fixed? (kernel.eb = main + #1136)
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad; cd $S/lapn
O=v100.txt; : > $O; . $S/bfsidx/kdl108.sh; Q=/nodes/pve/qemu/108
V() { timeout ${T:-60} sh $S/vm8.sh "$1" 2>&1 | grep -v "post-quantum\|store now\|pq.html"; }; say() { echo "$(date +%T) $*" | tee -a $O; }
R() { for a in 1 2 3; do sh $S0/pve/pve.sh POST $Q/status/reset > /dev/null; sleep 22; for j in $(seq 1 20); do timeout 12 sh $S/vm8.sh true 2>/dev/null && return 0; sleep 3; done; done; say "VM DOES NOT COME UP"; exit 1; }
m() { grep "out/$1\$" b64.txt | cut -c1-8; }
inst() { V "pkgman install -y ~/b64/haiku-$1.hpkg 2>&1 | tail -n 1; sync; sync" > /dev/null; R; k=$(V 'md5sum /boot/system/kernel_x86_64 /boot/system/add-ons/kernel/file_systems/bfs /boot/system/add-ons/kernel/network/stack | cut -c1-8' | tr '\n' ' '); say "== $1: kernel bfs stack: $k"; for x in $2; do echo "$k" | grep -q "$(m $x)" || { say "wrong build: $x"; exit 1; }; done; }
watch() { # <tag> <script and arguments> <end word>: run detached, dump on a stall of 5 minutes
	V "(nohup sh ~/b64/t/$2 > ~/b64/t/$1.out 2>&1 &)"; last=$(date +%s); n0=0; : > o64-$1.txt
	while [ $(($(date +%s)-last)) -lt 300 ]; do sleep 10; V "cat ~/b64/t/$1.out" > o64.tmp; n=$(wc -c < o64.tmp); [ $n -gt 3 ] && [ $n != $n0 ] && { n0=$n; last=$(date +%s); cp o64.tmp o64-$1.txt; }; grep -q "$3\|REFUSED" o64-$1.txt && break; done
	cut -c1-230 o64-$1.txt >> $O; grep -q "$3" o64-$1.txt && return 0; say "$1: STALLED"; key alt-sysrq-d; sleep 5; line "paging off"; line "message"; line "bt"; line "waiting"; sleep 3; kread 66060288 1500000 | sed 's/\x1b\[[0-9;]*m//g' | tr -d '\r' > k64-$1.txt; grep -a "PANIC\|ASSERT" k64-$1.txt | tail -3 | tee -a $O; R; return 1; }
R; tar -cf - b100 | timeout 60 sh $S/vm8.sh 'cd ~/b64 && tar xf - && cp b100/fr.sh t/' 2>/dev/null; T=300 V "bash ~/b64/b100/b100.sh" > b100.txt; grep -q B64END b100.txt || { say "BUILD FAILED"; exit 1; }; cp b100.txt b64.txt
inst ax "kernel.eb bfs.all"; watch fr-ax "fr.sh 8" FREND
inst mx "kernel.eb bfs.vm"; watch fr-mx "fr.sh 8" FREND
inst ex "kernel.ee bfs.all"; watch fr-ex "fr.sh 8" FREND; say V100-DONE
