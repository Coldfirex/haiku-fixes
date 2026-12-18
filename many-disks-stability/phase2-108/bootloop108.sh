#!/bin/bash
# bootloop108.sh <n>: cold boots of VM 108; on a boot with no ssh after 180 s: screendump, ping, qm status, then stop
S=<scratch>
P="ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o LogLevel=ERROR root@<host-ip>"
out=$S/md108-boots3.txt; fails=0
for n in $(seq 1 $1); do
  $P 'qm status 108 | grep -q running && { qm shutdown 108 --timeout 90 || qm stop 108; }' >/dev/null 2>&1
  t0=$(date +%s); $P 'qm start 108' >/dev/null 2>&1; ok=0
  while [ $(( $(date +%s) - t0 )) -lt 180 ]; do timeout 6 sh $S/vm.sh <host-ip> true 2>/dev/null && { ok=1; break; }; sleep 2; done
  t=$(( $(date +%s) - t0 ))
  if [ $ok = 1 ]; then
    r=$(timeout 30 sh $S/vm.sh <host-ip> 'mountvolume -lh 2>/dev/null | grep -c "2.0G ("; grep -a -c PANIC /var/log/syslog' 2>/dev/null | tr '\n' ' ')
    echo "boot $n: ok ${t}s disks+panics: $r" | tee -a $out
  else
    fails=$((fails+1))
    pg=$(ping -n 2 -w 1000 <host-ip> | grep -c "TTL=")
    $P "echo 'screendump /tmp/b108-$n.ppm' | qm monitor 108 >/dev/null; python3 /tmp/ppm2png.py /tmp/b108-$n.ppm /tmp/b108-$n.png && rm /tmp/b108-$n.ppm && cat /tmp/b108-$n.png && rm /tmp/b108-$n.png" > $S/md108/boot$n-hang.png
    sleep 60; $P "echo 'screendump /tmp/b108-$n.ppm' | qm monitor 108 >/dev/null; python3 /tmp/ppm2png.py /tmp/b108-$n.ppm /tmp/b108-$n.png && rm /tmp/b108-$n.ppm && cat /tmp/b108-$n.png && rm /tmp/b108-$n.png" > $S/md108/boot$n-hang-60s.png
    st=$($P "qm status 108; echo 'info cpus' | qm monitor 108 | grep -c CPU" | tr '\n' ' ')
    $P "cp /root/b108-serial.log /root/b108-serial-hang$n.log"; $P "qm sendkey 108 alt-sysrq-d"; sleep 4; bash <scratch> 108 "teams" "threads" ; sleep 5; $P "cat /root/b108-serial.log" > $S/md108/boot$n-serial.txt
    echo "boot $n: NO SSH after ${t}s, ping replies $pg/2, $st, screens md108/boot$n-hang*.png" | tee -a $out
    [ $fails -ge 1 ] && { echo "hang captured, VM left in KDL, stopping"; break; }
    $P 'qm stop 108' >/dev/null 2>&1
  fi
done
echo BOOTLOOP-DONE
