# readd.sh <cycles>: delete and re-add the interface, IPv4 then IPv6; stop when the re-add keeps failing for 15 s
D=/dev/net/virtio/0; L=~/nfix/readd.out; i=1; s=0; echo "start stack $(md5sum /boot/system/add-ons/kernel/network/stack | cut -c1-8)" > $L
while [ $i -le $1 ]; do
	ifconfig --delete $D >> $L 2>&1; t=0
	while ! ifconfig $D inet 192.168.250.136 netmask 255.255.255.0 up 2>> $L; do t=$((t+1)); s=$((s+1)); [ $t -ge 15 ] && { echo "READD-FAILED in cycle $i" >> $L; sync; exit; }; sleep 1; done
	ifconfig $D inet6 fe80::250:136 prefixlen 64 up >> $L 2>&1; echo "cycle $i tries $((t+1))" >> $L; sync; i=$((i+1)); sleep 0.3
done
echo "READD-OK slow $s" >> $L; sync
