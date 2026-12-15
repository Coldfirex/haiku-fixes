# vchk.sh <N>: frag N on a fresh BFS image, unmount, remount, verify contents, checkfs; progress synced to ~/tk/vchk.out
N=${1:-1500}; cd ~/tk; M=/mnt/tt; mkdir -p $M; I=/boot/home/tk/tt.img; O=~/tk/vchk.out
log() { echo "$(date +%T) $*" >> $O; sync; }
L0=$(wc -l < /var/log/syslog); FL0=$(grep -c PageWriteWrapper /var/log/syslog)
rm -f $I; dd if=/dev/zero of=$I bs=1M count=0 seek=512 2>/dev/null
dev=$(diskimage register $I | grep -o "/dev/disk/virtual/files/[0-9]*/raw")
mkfs -t bfs -q $dev tt >/dev/null 2>&1; mount -t bfs $dev $M; mkdir $M/d; log "N=$N mounted $dev"
./frag $M/d $N >> $O 2>&1; log "frag rc $? flood+$(( $(grep -c PageWriteWrapper /var/log/syslog) - FL0 ))"
tail -n +$((L0+1)) /var/log/syslog | grep -a "bfsdbg" | head -n 30 >> $O; sync
checkfs -c $M > ~/tk/vchk.checkfs0 2>&1; log "checkfs before unmount rc $?: $(tail -n 4 ~/tk/vchk.checkfs0 | tr "\n" " ")"; grep -v "^$" ~/tk/vchk.checkfs0 | head -n 15 >> $O; sync
for u in 1 2 3 4 5; do unmount $M && break; sleep 2; done; log "unmounted"
diskimage unregister $I >/dev/null; log "unregistered"
dev=$(diskimage register $I | grep -o "/dev/disk/virtual/files/[0-9]*/raw"); mount -t bfs $dev $M && log "remounted"
log "size $(ls -l $M/d/target | awk '{print $5}') non-y $(tr -d y < $M/d/target | wc -c) x $(tr -cd x < $M/d/target | wc -c) zero $(tr -cd '\000' < $M/d/target | wc -c)"
log "fillers bad $(cat $M/d/filler* | tr -d x | wc -c) of $(cat $M/d/filler* | wc -c)"
checkfs -c $M > ~/tk/vchk.checkfs 2>&1; log "checkfs rc $?: $(tail -n 4 ~/tk/vchk.checkfs | tr '\n' ' ')"
for u in 1 2 3 4 5; do unmount $M && break; sleep 2; done; diskimage unregister $I >/dev/null
log "DONE flood total +$(( $(grep -c PageWriteWrapper /var/log/syslog) - FL0 )) (rotation may hide some)"
