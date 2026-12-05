#!/bin/sh
# nvfail.sh: the reset fails. Raw writes (no file system) must return an error instead of
# hanging, and later I/O must fail at once. Leaves the controller failed: reboot afterwards.
N=$HOME/t15585/nvt; D=/dev/disk/nvme/0/raw
[ "$(ls /dev/disk/nvme)" = 0 ] && cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -aq "QEMU NVMe Ctrl (nvmtest01)" || { echo "fail: not the QEMU scratch disk; stopping"; exit 1; }
df | grep -q "/dev/disk/nvme" && unmount /nvt
SL=$(wc -l < /var/log/syslog); rm -f $N/fdone
$N/kdlcmd "nvme_stall failreset"; s=$(date +%s)
( dd if=$N/part0 of=$D bs=1048576 count=16 2> $N/fdd.txt; echo "exit $?" >> $N/fdd.txt; echo ok > $N/fdone ) &
while [ ! -f $N/fdone ] && [ $(( $(date +%s) - s )) -lt 180 ]; do sleep 1; done
e=$(( $(date +%s) - s )); $N/kdlcmd "nvme_stall 0"
[ -f $N/fdone ] || { echo "fail: dd still running after $e s: HUNG"; exit 2; }
echo "fail: dd returned after $e s: $(tr '\n' ' ' < $N/fdd.txt)"
s=$(date +%s); dd if=$D of=/dev/null bs=1048576 count=1 2> $N/fdd2.txt; r=$?
echo "fail: later read exit $r after $(( $(date +%s) - s )) s: $(head -1 $N/fdd2.txt)"
tail -n +$((SL + 1)) /var/log/syslog | grep -a "nvme_disk\|libnvme\|PANIC" | sed 's/LBA [0-9]* of [0-9]*/LBA n of n/' | sort | uniq -c | head -12
