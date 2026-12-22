# t243c.sh: t243b plus a kernel debugger capture over the Proxmox monitor when the load hangs (15 min): waiting threads
# (mutex, cvar, rw), bt of the vnode undertaker, low resource manager, 2 busy page writers, 3 stress-ng, then the
# holders of the 3 most-waited mutexes; continue, then the t243b kill/capture steps. Serial log kept.
S=$SCRATCH; W=$S/lapn/b243; C=$SCRATCH0/t15585/COORDINATION.md; SN=nvmm243c-claude; IP=HOST; SL=/var/lib/vz/images/108/nvmm243c-serial.log
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/vm8.sh "$1" < /dev/null 2>/dev/null; }; Vin() { timeout 180 sh $S/vm8.sh "$1" 2>/dev/null; }
pingok() { ping -n 1 -w 2000 $IP | grep -c "TTL="; }; banner() { timeout 6 bash -c "exec 3<>/dev/tcp/$IP/22; head -c 7 <&3" 2>/dev/null; }
upw() { for i in $(seq 1 ${1:-40}); do sleep 5; [ "$(V 'echo up')" = up ] && return 0; done; return 1; }
rel() { echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 108 RELEASED: $1" >> $C; }
cfgmd5() { P "awk '/^\\[/{exit} {print}' /etc/pve/qemu-server/108.conf | grep -vE '^(meta|vmgenid|parent):' | md5sum | cut -c1-8"; }
l=$(grep -E "VM 108 (BOOKED|RELEASED)" $C | tail -1); case "$l" in *RELEASED*) ;; *) echo "VM 108 NOT RELEASED"; exit 1;; esac
[ "$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8')" = ea0c935c ] || { echo "NOT STOCK, stop"; exit 1; }
P 'qm listsnapshot 108' | grep -v "pre-base-update-claude\|current" | grep -q '\->' && { echo "OTHER SNAPSHOT, stop"; exit 1; }
A0=$(P "qm config 108 | sed -n 's/^args: //p'"); case "$A0" in *nvmtest*) ;; *) echo "UNEXPECTED ARGS, stop"; exit 1;; esac; cfg0=$(cfgmd5)
P "qm config 108" | grep -qE "^(sata[1-3]|virtio[0-3]|scsi[01]|unused)" && { echo "EXTRA DISKS ALREADY THERE, stop"; exit 1; }
v0=$(P "pvesm list local-lvm | awk '/vm-108-/{print \$1}' | sort | tr '\n' ' '"); echo "volumes before: $v0"
echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 108 BOOKED for about 2 h (stock 3365 checked, no other snapshot): t243c, many-disks load hang KDL capture (9 extra 2 GiB disks: sata1-3, virtio0-3, scsi0-1 on local-lvm, serial log; kernel main + #1511 + #1613); own snapshot $SN, rollback and the new volumes freed after." >> $C
V sync; T=300 P "qm shutdown 108 --timeout 120 > /dev/null 2>&1; qm snapshot 108 $SN --description 'nvmm-audit (alan-be) t243c many disks; delete after' > /dev/null 2>&1; qm listsnapshot 108" | grep -q $SN || { echo "NO SNAPSHOT"; P 'qm start 108'; rel "t243c stopped before any change."; exit 1; }
T=600 P "qm set 108 --sata1 local-lvm:2 --sata2 local-lvm:2 --sata3 local-lvm:2 --virtio0 local-lvm:2 --virtio1 local-lvm:2 --virtio2 local-lvm:2 --virtio3 local-lvm:2 --scsi0 local-lvm:2 --scsi1 local-lvm:2 2>&1 | tail -2; rm -f $SL; qm set 108 --args '$A0 -serial file:$SL' > /dev/null; qm config 108 | grep -E '^(sata|virtio|scsi[0-9])'"
v1=$(P "pvesm list local-lvm | awk '/vm-108-/{print \$1}' | sort | tr '\n' ' '"); NEW=$(for v in $v1; do case " $v0 " in *" $v "*) ;; *) echo $v;; esac; done | tr '\n' ' '); echo "new volumes: $NEW"; echo "$NEW" > $W/new-volumes.txt
P 'qm start 108'; upw 40 || echo "NOT UP after adding disks"
BAD=; V 'rm -rf ~/b243; mkdir -p ~/b243'; for f in kernel_x86_64 bfs scsi symcheck.sh load.sh; do Vin "cat > ~/b243/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b243/$f | cut -c1-8"); echo "copy $f: $l $r"; [ -n "$l" ] && [ "$l" = "$r" ] || BAD=1; done
for m in bfs scsi; do s=$(V "bash ~/b243/symcheck.sh ~/b243/$m ~/b243/kernel_x86_64"); echo "sym $m: $s"; echo "$s" | grep -q SYMOK || BAD=1; done
[ -z "$BAD" ] && { T=600 V 'cd ~/b243; H=$(ls /boot/system/packages/haiku-r1*3365*x86_64.hpkg); rm -rf d; mkdir d; package extract -C d $H && cp kernel_x86_64 d/kernel_x86_64 && cp bfs d/add-ons/kernel/file_systems/bfs && cp scsi d/add-ons/kernel/bus_managers/scsi && sed -i "s/^\(version[[:space:]].*\)-[0-9]*$/\1-9843/" d/.PackageInfo && package create -C d haiku-md.hpkg && rm -rf d && echo PKGOK' | grep -q PKGOK || BAD=1; }
if [ -z "$BAD" ]; then
 T=300 V "pkgman install -y ~/b243/haiku-md.hpkg 2>&1 | tail -1; sync"; P "qm shutdown 108 --timeout 120 > /dev/null 2>&1 || qm stop 108; qm start 108"; upw 40
 v=$(V 'for f in kernel_x86_64:/boot/system/kernel_x86_64 bfs:/boot/system/add-ons/kernel/file_systems/bfs scsi:/boot/system/add-ons/kernel/bus_managers/scsi; do b=${f%%:*}; l=${f#*:}; [ "$(md5sum < ~/b243/$b)" = "$(md5sum < $l)" ] && echo "LOADED $b $(md5sum < $l | cut -c1-8)" || echo "MISMATCH $b"; done'); echo "$v"
 if [ "$(echo "$v" | grep -c ^LOADED)" = 3 ]; then
  echo "== $(date +%T) 1 boot"; hang=
  for n in 1; do P 'qm shutdown 108 --timeout 90 > /dev/null 2>&1 || qm stop 108'; s0=$(P "wc -c < $SL"); t0=$(date +%s); P 'qm start 108' > /dev/null; ok=0
   while [ $(( $(date +%s) - t0 )) -lt 180 ]; do [ "$(T=8 V 'echo up')" = up ] && { ok=1; break; }; sleep 3; done; t=$(( $(date +%s) - t0 ))
   if [ $ok = 1 ]; then echo "boot $n: ok ${t}s, 2.0G disks $(V 'mountvolume -lh 2>/dev/null | grep -c "2.0G ("'), PANIC lines $(V 'grep -a -c PANIC /var/log/syslog')"
   else echo "boot $n: NO SSH after ${t}s, ping $(pingok), banner '$(banner)', serial PANIC $(P "tail -c +$s0 $SL | grep -ac 'PANIC\|ASSERT'")"; P "tail -c +$s0 $SL" | tr -d '\r\033' > $W/boot$n-serial.txt; for k in 1 2; do P "echo 'info registers -a' | qm monitor 108" | grep -E "^CPU|RIP=|RDI=|EFL=" | cut -c1-110; sleep 3; done; hang=$n; break; fi
  done
  if [ -z "$hang" ]; then
   D=$(V "mountvolume -lh 2>/dev/null | grep '2.0G (' | sed 's/.*(\(.*\)\/raw).*/\/dev\/disk\/\1/' | tr '\n' ' '"); echo "== $(date +%T) load on: $D"
   V "(DISKS='$D' T=300 nohup sh ~/b243/load.sh > ~/b243/load.out 2>&1 &)"; miss=0; t0=$(date +%s)
   capt() { V "ps -as > ~/b243/ps$1.txt 2>&1; for f in /tmp/md*.sng /tmp/md*.cp; do echo \"== \$f\"; cat \$f; done > ~/b243/sng$1.txt 2>&1; tail -c 30000 /var/log/syslog > ~/b243/sys$1.txt"; for x in ps sng sys; do V "cat ~/b243/$x$1.txt" > $W/$x$1.txt; done; echo "[$(date +%T)] capture $1: $(grep -c . $W/ps$1.txt) ps lines, stress-ng threads $(grep -c stress-ng $W/ps$1.txt), busy lines in serial $(P "grep -ac 'is busy!' $SL")"; }
   Pin() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1"; }
   keys() { for w in "$@"; do for ((i=0;i<${#w};i++)); do c=${w:i:1}; case "$c" in " ") echo "sendkey spc";; _) echo "sendkey shift-minus";; -) echo "sendkey minus";; "|") echo "sendkey shift-backslash";; :) echo "sendkey shift-semicolon";; /) echo "sendkey slash";; *) echo "sendkey $c";; esac; done; echo "sendkey ret"; done; }
   kdl() { keys "$@" | T=900 Pin "while read -r l; do echo \"\$l\"; sleep 0.12; done | qm monitor 108 > /dev/null"; sleep 4; }
   kdlcap() { local b0 pw sn addrs a h; b0=$(P "wc -c < $SL")
    pw=$(grep "page writer: /dev/disk/\(scsi/1\|virtual\)" $W/ps1.txt | sort -k6 -n -r | awk '{print $(NF-4)}' | head -2 | tr '\n' ' ')
    sn=$(grep "^stress-ng " $W/ps1.txt | awk '{print $(NF-4)}' | head -3 | tr '\n' ' ')
    echo "[$(date +%T)] KDL: page writers $pw, stress-ng $sn"; P "qm sendkey 108 alt-sysrq-d"; sleep 5; echo "in KDL? ping $(pingok)"
    kdl "waiting | grep mutex" "waiting | grep cvar" "waiting | grep rw" "bt 17" "bt 12"; for t in $pw $sn; do kdl "bt $t"; done
    sleep 3; P "tail -c +$((b0+1)) $SL" | tr -d '\r\033' > $W/kdl-a.txt
    addrs=$(grep -a -o "mutex *0x[0-9a-f]*" $W/kdl-a.txt | awk '{print $NF}' | sort | uniq -c | sort -rn | awk '{print $2}' | head -3)
    for a in $addrs; do kdl "mutex $a"; sleep 2; h=$(P "tail -c +$((b0+1)) $SL" | tr -d '\r\033' | grep -a -A3 "kdebug> mutex $a" | grep -a -o "holder: *[0-9]*" | head -1 | awk '{print $NF}'); [ -n "$h" ] && [ "$h" != 0 ] && [ "$h" != -1 ] && kdl "bt $h"; done
    kdl "continue"; sleep 5; P "tail -c +$((b0+1)) $SL" | tr -d '\r\033' > $W/kdl-t243c.txt
    echo "[$(date +%T)] KDL done: $(grep -a -c 'kdebug>' $W/kdl-t243c.txt) prompts, $(wc -l < $W/kdl-t243c.txt) lines, mutexes: $(echo $addrs); ssh after continue: $(V 'echo up')"; }
   cap=0; while :; do sleep 30; o=$(V 'echo ALIVE; tail -1 ~/b243/load.out'); if echo "$o" | grep -q ALIVE; then miss=0; echo "$o" | grep -q MDLOAD-DONE && break; else miss=$((miss+1)); echo "[$(date +%T)] ssh miss $miss: ping $(pingok), banner '$(banner)'"; [ $miss -ge 10 ] && break; fi; e=$(( $(date +%s) - t0 ))
    [ $cap = 0 ] && [ $e -ge 900 ] && { echo "== load not done after 15 min"; capt 1; kdlcap; cap=1; }
    [ $cap = 1 ] && [ $e -ge 1020 ] && { capt 2; echo "[$(date +%T)] killing every stress-ng and the copy loops"; V 'touch /tmp/md-stop; for i in 1 2 3; do kill -9 $(ps | grep "/stress-ng " | grep -v grep | awk "{print \$(NF-3)}") 2>/dev/null; sleep 2; done; ps | grep -c "/stress-ng "'; cap=2; }
    [ $cap = 2 ] && [ $e -ge 1200 ] && { capt 3; cap=3; }
    [ $e -ge 1800 ] && { echo "LOAD TIMEOUT"; capt 4; break; }; done
   if [ $miss -ge 10 ]; then echo "VM SILENT during load: serial PANIC $(P "grep -ac 'PANIC\|ASSERT' $SL")"; P "tail -c 40000 $SL" | tr -d '\r\033' > $W/load-serial-tail.txt; grep -a -m1 -A20 "PANIC\|ASSERT" $W/load-serial-tail.txt | cut -c1-160; for k in 1 2; do P "echo 'info registers -a' | qm monitor 108" | grep -E "^CPU|RIP=|RDI=|EFL=" | cut -c1-110; sleep 3; done
   else V 'cat ~/b243/load.out' > $W/load.out; grep -v "^ *$" $W/load.out | cut -c1-220 | tail -30; fi
  fi
 else echo "WRONG BUILD, no tests"; fi
else echo "COPY/SYM/PACKAGE FAILED, no install"; fi
P "tail -c 3000000 $SL" | tr -d '\r\033' > $W/serial-all.txt; echo "serial: $(grep -ac 'PANIC\|ASSERT' $W/serial-all.txt) PANIC/ASSERT, $(grep -ac 'is busy!' $W/serial-all.txt) 'vnode is busy', $(grep -ac 'Could not find value in index' $W/serial-all.txt) 'Could not find value in index'"
echo "== $(date +%T) rollback"; T=600 P "qm stop 108; sleep 2; qm rollback 108 $SN > /dev/null 2>&1 && echo rolled back; qm delsnapshot 108 $SN > /dev/null 2>&1; rm -f $SL; qm config 108 | grep -E '^(sata|virtio|scsi[0-9]|unused)'"
for v in $(cat $W/new-volumes.txt); do T=300 P "pvesm free $v 2>&1 | tail -1"; done
T=60 P "awk 'BEGIN{s=0} /^\[/{s=1} s||!/^unused[0-9]+: local-lvm:vm-108-disk-([2-9]|1[0-9])\$/' /etc/pve/qemu-server/108.conf > /tmp/108.new && cat /tmp/108.new > /etc/pve/qemu-server/108.conf; rm -f /tmp/108.new; grep -c '^unused' /etc/pve/qemu-server/108.conf"
P 'qm start 108'; upw 40; k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); s=$(P 'qm listsnapshot 108' | grep -c $SN); cfg=$(cfgmd5); left=$(P "pvesm list local-lvm | awk '/vm-108-/{print \$1}' | sort | tr '\n' ' '")
echo "after: kernel $k (want ea0c935c), snapshot left $s, config $cfg (want $cfg0), volumes now: $left (before: $v0)"
[ "$k" = ea0c935c ] && [ "$s" = 0 ] && [ "$cfg" = "$cfg0" ] && [ "$left" = "$v0" ] && rel "rolled back to stock 3365 (kernel ea0c935c), config as before, snapshot $SN deleted, the 9 test volumes freed, serial log removed." || echo "CHECK FAILED, not released"
echo T243CEND
