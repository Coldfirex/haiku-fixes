# gr.sh: 1 GiB volume copied to the scratch disk, grown while mounted to 1152 bitmap blocks, then used (log: 1024 blocks, first block 1153)
M=/boot/home/mnt-gr; DEV=~/b120/g.img; cd ~/b120; mkdir -p $M
dd if=/dev/zero of=g.img bs=1048576 count=1024 2>/dev/null; mkfs -t bfs -q -o "block_size 1024" g.img grow > /dev/null 2>&1; truncate -s 9663676416 g.img; ls -l g.img; sync
mount -t bfs $DEV $M || { echo "NOMOUNT FDEND"; exit 1; }; s=$(grep -ac WRAPTEST /var/log/syslog)
./grow $M 9663676416; df | grep mnt-gr; for l in 1 2 3; do (for n in $(seq 1 60); do dd if=/dev/urandom of=$M/f$l.$n bs=64k count=$((n % 20 + 1)) 2>/dev/null; cp $M/f$l.$n $M/c$l.$n; cmp $M/f$l.$n $M/c$l.$n || echo "DIFFERENT $l.$n"; mkdir -p $M/d$l/$n/a; done) & done; wait; sync
echo "too many free log blocks: $(( $(grep -ac WRAPTEST /var/log/syslog) - s )) times; $(grep -a WRAPTEST /var/log/syslog | tail -1 | sed 's/.*WRAPTEST/WRAPTEST/')"
rm -f $M/c*; for t in filerace dir rename xattr metamix; do stress-ng --$t 3 -t 30 --temp-path $M 2>&1 | grep -a 'successful\|failed:\|unsucc' | cut -c1-130 | sed "s/^/$t: /"; done
for r in 1 2; do checkfs -c $M > ck.txt 2>&1; c=$?; tr "\r" "\n" < ck.txt | grep -v 'nodes processed'; echo "checkfs rc $c"; [ $r = 1 ] && { md5sum $M/f* > m1; unmount $M && mount -t bfs $DEV $M || echo NOMOUNT; md5sum $M/f* | cmp - m1 && echo "same after remount"; }; done; unmount $M; echo FDEND
