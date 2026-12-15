# t2.sh <bs> <chunk> <N...>: frag on a fresh BFS image with block size bs; progress synced to ~/tk/t2.out
BS=$1; CH=$2; shift 2; cd ~/tk; M=/mnt/tt; mkdir -p $M; I=/boot/home/tk/tt.img; O=~/tk/t2.out
log() { echo "$(date +%T) $*" >> $O; sync; }
for N in "$@"; do
	rm -f $I; dd if=/dev/zero of=$I bs=1M count=0 seek=512 2>/dev/null
	dev=$(diskimage register $I | grep -o "/dev/disk/virtual/files/[0-9]*/raw")
	mkfs -t bfs -q -o "block_size $BS" $dev tt > /dev/null 2>&1 || { log "mkfs failed"; exit 1; }
	mount -t bfs $dev $M || { log "mount failed"; exit 1; }; mkdir $M/d
	log "bs $BS chunk $CH N=$N start ($(df $M | grep -i 'block size' | tr -s ' '))"
	./frag $M/d $N $CH >> $O 2>&1; log "frag rc $? riodbg max: $(grep -a riodbg /var/log/syslog | tail -n 1 | cut -c1-80)"
	for u in 1 2 3 4 5 6 7 8 9 10; do unmount $M 2>/dev/null && break; sleep 2; done; diskimage unregister $I > /dev/null; log "N=$N unmounted"
done
log "DONE"
