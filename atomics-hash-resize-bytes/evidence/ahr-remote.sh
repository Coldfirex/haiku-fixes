#!/bin/bash
# ahr-remote.sh: entry cache cost and correctness on /boot (BFS), three rounds in new directories
W=~/ahr; L=$W/ahr.log; exec > $L 2>&1; bad=0
echo "kernel $(md5sum < $(ls /boot/system/kernel_x86* | head -1) | cut -c1-8) $(uptime)"
for r in 1 2 3; do echo "== round $r"; $W/ecbench ~/ahr/d$r 140000 || bad=$((bad+1)); done
s=$(date +%s); find /boot/system/ -name nothing > /dev/null 2>&1; echo "EC find /boot/system: $(( $(date +%s) - s )) s"
echo "panics $(cat /var/log/syslog* | grep -ciE 'PANIC|ASSERT F')"; echo "AHR-END bad $bad"
