# kl1.sh: on a fresh BFS disk image: an attribute too short for its index (int32 index, 2-byte string value), then remove it.
I=~/kl1.img; M=/kl1; md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8; unmount $M 2>/dev/null; rm -f $I
dd if=/dev/zero of=$I bs=1048576 count=64 2>/dev/null; D=$(diskimage register $I | grep -o '/dev/disk/virtual/files/[0-9]*/raw')
echo "device $D"; mkfs -t bfs -q $D kl1 > /dev/null 2>&1; mkdir -p $M; mount -t bfs $D $M || { echo NOMOUNT; exit 1; }
mkindex -d $M -t int32 shortkey; mkindex -d $M -t int64 longkey; touch $M/f; lsindex -d $M | tr '\n' ' '; echo
addattr -t string shortkey a $M/f; echo "addattr short rc $?"; addattr -t string longkey abc $M/f; echo "addattr long rc $?"
listattr $M/f
rmattr shortkey $M/f; echo "rmattr shortkey rc $?"; rmattr longkey $M/f; echo "rmattr longkey rc $?"; listattr $M/f
addattr -t int32 shortkey 5 $M/f; query -a "shortkey==5" -v $M | head -3; rm $M/f; echo "rm rc $?"
cd /; unmount $M; checkfs -c $D 2>&1 | tr '\r' '\n' | grep -v '^ *$\|nodes processed'; echo "checkfs exit"; diskimage unregister $I; rm -f $I; echo KL1END
