# oddk.sh: oddhole on a 64 MiB image, 2 KiB blocks; log ~/tk/ss.out
cd ~/tk; exec > ~/tk/ss.out 2>&1; M=/mnt/odd; mkdir -p $M; I=/boot/home/tk/odd.img; rm -f $I
md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8; uname -v
dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null; dev=$(diskimage register $I | grep -o "/dev/disk/virtual/files/[0-9]*/raw")
mkfs -t bfs -q -o "block_size 2048; noindex" $dev odd > /dev/null 2>&1; mount -t bfs $dev $M && mkdir $M/d
E0=$(grep -a -c "Failed to write page" /var/log/syslog); ./oddhole $M/d 2048; sync; sleep 3
echo "failed page writes: $(($(grep -a -c 'Failed to write page' /var/log/syslog) - E0))"; df $M | grep -i "free blocks"
checkfs -c $M 2>&1 | grep -a "could be freed\|not allocated\|double indirect\|used blocks" | tr -s '\t ' ' '; echo DONE
unmount $M; diskimage unregister $I > /dev/null
