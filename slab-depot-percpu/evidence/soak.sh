#!/bin/bash
# soak.sh SECONDS ROUNDS: small speed check, a mixed load with normal memory, then ROUNDS of it with memory nearly full, checkfs
cd ~/at || exit 1; exec > ~/at/soak.log 2>&1; D=${1:-600}; R=${2:-2}; N=$(sysinfo -cpu 2>/dev/null | grep -c "CPU #"); mkdir -p st
mix() { stress-ng --temp-path ~/at/st --poll 4 --pipe 2 --fork 2 --sock 2 --open 2 --dentry 1 --hdd 1 --hdd-bytes 64M --verify -t $1 --metrics-brief 2>&1 | tail -n 22; echo "stress-ng exit ${PIPESTATUS[0]}"; }
echo "== speed"; for m in poll open; do for p in 1 2 4 8; do ./sdpbench $m $p 10; done; done; sync
echo "== normal memory $(date +%T)"; mix 300; sync
for i in $(seq 1 $R); do echo "== low memory $i $(date +%T)"; ./memhog 8 $D 250 & h=$!; sleep 15; mix $((D-30)); wait $h; echo "memhog exit $?"; sleep 5; sync; done
echo "== after $(date +%T)"; ./sdpbench poll 2 10; rm -rf st; sysinfo -mem | head -n 4
echo "== checkfs"; checkfs -c /boot | tr '\r' '\n' | grep -v "nodes processed"; echo "checkfs exit ${PIPESTATUS[0]}"; sync; echo AT-END
