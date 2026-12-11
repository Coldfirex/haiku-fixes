#!/bin/sh
# vmcmd.sh <smp> <command line> : boot Alpine under NVMM, run the command line in the guest,
# print its output. Log in ~/nvmm/results/vmcmd.log. PROF="profile ..." runs qemu under it.
SMP=$1; shift; CMD="$*"
R=~/nvmm/results; ISO=~/nvmm/vm/alpine-virt-3.25.0-x86_64.iso; LOG=$R/vmcmd.log
now() { date +%s; }
wait_for() { end=$(( $(now) + $3 )); while [ $(now) -lt $end ]; do grep -q "$2" "$1" 2>/dev/null && return 0; sleep 1; done; return 1; }
rm -f $R/vmcmd.in; mkfifo $R/vmcmd.in
$PROF qemu-system-x86_64 -accel nvmm -smp $SMP -m 1024 -nographic -no-reboot -cdrom $ISO -boot d < $R/vmcmd.in > $LOG 2>&1 &
QPID=$!
sleep 100000 > $R/vmcmd.in & HOLD=$!
wait_for $LOG "login:" 180 || { echo "no login"; kill -9 $QPID $HOLD; exit 1; }
printf 'root\r' > $R/vmcmd.in; sleep 3
printf '%s\r' "echo CMD-BEGIN; $CMD; echo CMD-END" > $R/vmcmd.in
wait_for $LOG "^CMD-END" 600 || echo "timeout"
printf 'poweroff\r' > $R/vmcmd.in
end=$(( $(now) + 60 )); while kill -0 $QPID 2>/dev/null && [ $(now) -lt $end ]; do sleep 1; done
kill -9 $QPID 2>/dev/null; kill $HOLD 2>/dev/null
tr -d '\r' < $LOG | sed -n '/^CMD-BEGIN/,/^CMD-END/p'
