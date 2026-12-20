# pf2.sh (pf1.sh for VMs: unmounts what is mounted from the scratch disk instead of refusing) <raw device> <seconds per phase>: which load makes "PageWriteWrapper: Failed to write page" (t175 freeze lead)?
# Phases on a fresh BFS each: trfs alone (pwrite+fsync vs ftruncate), stress-ng iomix alone, stress-ng hdd fsync alone.
# Counts failed page writes (tail -F of the syslog) and logs memory every 30 s; a phase stops early at 20000 failures. Refuses the boot disk.
DEV=$1; T=$2; M=/mnt/pf; O=~/b207/${4:-x}; mkdir -p $O; B=$(df /boot | grep "Device:"); case "$B" in *"$(dirname $DEV)"*) echo "REFUSED: boot disk"; exit 1;; esac
# Volumes on the scratch disk: df prints "Mounted at:/Device:" blocks on some builds, a table (mount point line, then a line
# ending in the device) on others (2732 x86_gcc2h).
vols() { df 2>/dev/null | sed "s/\x1b\[[0-9;]*m//g" | awk -v d="$(dirname $DEV)/" '/Mounted at:/ {m=$3} /Device:/ {if (index($2, d)==1) print m} /^\// {m=$1; next} $NF ~ /^\/dev\// {if (index($NF, d)==1) print m}' | sort -u; }
for v in $(vols); do echo "unmounting $v (on the scratch disk)"; unmount $v || echo "unmount $v FAILED"; done
# pkill is missing on some builds: stop by team id (ps column NF-3)
pk() { for t in $(ps | awk -v p="$1" 'index($1, p) {print $(NF-3)}'); do kill $t 2>/dev/null; done; }
echo "kernel $(md5sum /boot/system/kernel_x86_64 | cut -c1-8) bfs $(md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
mem() { sysinfo -mem 2>/dev/null | grep -iE "used|free|cache" | tr -s ' ' | tr '\n' ';' | cut -c1-160; }
phase() { # phase <name> <command...>
 n=$1; shift; unmount $M 2>/dev/null; for v in $(vols); do unmount $v 2>/dev/null; done; mkfs -t bfs -q -o "block_size 2048" $DEV pf > /dev/null 2>&1 && mkdir -p $M && mount -t bfs $DEV $M || { echo "$n NOMOUNT"; return; }
 mkdir -p $M/w; tail -n 0 -F /var/log/syslog > $O/sys-$n.log 2>/dev/null & tp=$!
 echo "== $(date +%T) $n start; mem: $(mem)"; ( cd $M/w && "$@" > $O/out-$n.txt 2>&1 ) & lp=$!
 end=$(( $(date +%s) + T + 60 )); while kill -0 $lp 2>/dev/null && [ $(date +%s) -lt $end ]; do sleep 30
  f=$(grep -a -c "Failed to write page" $O/sys-$n.log); echo "$(date +%T) $n failed pages $f; mem: $(mem)"
  [ $f -gt ${CAP:-20000} ] && { echo "$n: over ${CAP:-20000}, stopping it"; kill $lp; pk stress-ng; pk trfs; break; }; done
 kill $lp 2>/dev/null; pk stress-ng 2>/dev/null; pk trfs 2>/dev/null; sleep 5; sync & sp=$!; for i in $(seq 1 24); do kill -0 $sp 2>/dev/null || break; sleep 5; done
 kill -0 $sp 2>/dev/null && echo "$n: sync still running after 120 s"
 kill $tp 2>/dev/null; f=$(grep -a -c "Failed to write page" $O/sys-$n.log); echo "$n end $(date +%T): failed pages $f, distinct $(grep -a -o 'page 0x[0-9a-f]*' $O/sys-$n.log | sort -u | wc -l); first: $(grep -a -m1 -n 'Failed to write page' $O/sys-$n.log | cut -c1-90)"
 grep -a -v "Failed to write page\|sshd-session\|getsockopt\|slaac\|low resource" $O/sys-$n.log | tail -5 | cut -c1-140; grep -a -c "low resource pages" $O/sys-$n.log | sed "s/^/$n low resource lines: /"
 tail -n 3 $O/out-$n.txt | cut -c1-140; u=no; for i in 1 2 3; do unmount $M 2>/dev/null && { u=yes; break; }; sleep 5; done; echo "$n unmounted: $u"
 [ $u = yes ] && mount -t bfs $DEV $M && { o=$(checkfs -c $M 2>&1); rc=$?; echo "$o" | grep -v "nodes processed" | tail -4; echo "$n checkfs exit $rc"; unmount $M; } ; }
PH=${3:-trfs iomix hdd}; case " $PH " in *" trfs "*) phase trfs ~/b207/trfs $M/w $T 4;; esac
case " $PH " in *" iomix "*) phase iomix stress-ng --iomix 2 --iomix-bytes 128M -t $T --metrics-brief;; esac
case " $PH " in *" hdd "*) phase hdd stress-ng --hdd 2 --hdd-opts fsync --hdd-bytes 256M -t $T --metrics-brief;; esac
echo PF2END
