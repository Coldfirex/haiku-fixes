#!/bin/sh
# prof.sh : profile QEMU (kernel frames too) during long guest workloads, 4 vCPUs
cd ~/nvmm/results && mkdir -p prof
t0=$(date +%s)
PROF="profile -k -S -i 250 -o prof/serial-smp4.txt" ~/nvmm/vmcmd.sh 4 'seq 1 100000' | tail -2
echo "serial run: $(( $(date +%s) - t0 )) s"
t0=$(date +%s)
PROF="profile -k -S -i 250 -o prof/fork-smp4.txt" ~/nvmm/vmcmd.sh 4 'for i in $(seq 20000); do /bin/true; done' | tail -2
echo "fork run: $(( $(date +%s) - t0 )) s"
t0=$(date +%s)
PROF="profile -k -S -i 250 -o prof/idle-smp4.txt" ~/nvmm/vmcmd.sh 4 'sleep 20' | tail -2
echo "idle run: $(( $(date +%s) - t0 )) s"
