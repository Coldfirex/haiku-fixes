#!/bin/bash
# lapfat2.sh: laptop, real hardware: FAT sync deadlock fix (#1615, fat d9ca9897 built from e4542959e7 = PR content)
# on an 8 GiB FAT32 partition of the USB disk (the whole 2 TB disk mounts read-only: the driver refuses writes above
# 2 TB). Stock 2732, no reboot: fat as non-packaged add-on (loaded at mount, checked), MBR written with dd, rescan
# through BDiskDeviceRoster. 3 x 10 min fatdl32-remote.sh. After: add-on removed, sector 0 zeroed (BIOS boot stop).
P=$SCRATCH; cd $P; export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0; H=user@<laptop>
V="timeout 2400 ssh -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=15 -o ServerAliveCountMax=8 $H"
NP=/boot/system/non-packaged/add-ons/kernel/file_systems; RAW=/dev/disk/usb/0/0/raw; PART=/dev/disk/usb/0/0/0; F=d9ca9897; O=lapfat2
[ "$($V 'md5sum < /boot/system/kernel_x86_64 | cut -c1-8')" = d4292f36 ] || { echo "laptop not on stock 2732"; exit 1; }
$V "ls $NP 2>/dev/null | grep -c fat" | grep -q '^0$' || { echo "a non-packaged fat is there already"; exit 1; }
$V "df | sed 's/\x1b\[[0-9;]*m//g' | grep -c usb/0/0" | grep -q '^0$' || { echo "the USB disk is mounted"; exit 1; }
$V 'uptime; df | grep -E "/boot"; ps | grep -cE "stress-ng|jam"'
$V '[ ! -e ~/lfat ] && mkdir ~/lfat' || { echo "~/lfat is there already"; exit 1; }
$V 'cat > ~/lfat/fat' < fatbin/fat-fix-x86_64; $V 'cat > ~/lfat/rescan.cpp' < rescan.cpp; tr -d '\r' < fatdl32-remote.sh | $V 'cat > ~/lfat/fatdl.sh'
[ "$($V 'md5sum < ~/lfat/fat | cut -c1-8')" = $F ] || { echo "COPY MISMATCH"; exit 1; }
$V 'cd ~/lfat && g++ -O1 -I/boot/system/develop/headers/private/storage -I/boot/system/develop/headers/private/shared -o rescan rescan.cpp -lbe' || { echo "rescan build failed"; exit 1; }
$V "~/lfat/rescan $RAW" | tee $O.out; grep -q "^block size 512," $O.out || { echo "not 512-byte blocks, stopping"; exit 1; }
# Intel partition map with one 8 GiB FAT32 (LBA) partition at 1 MiB, through the disk device API (kernel sees it)
$V "~/lfat/rescan $RAW make; ls -la $PART" 2>&1 | tee -a $O.out
grep -q "partition 0: offset 1048576 size 8589934592" $O.out || { echo "PARTITION NOT SEEN"; $V "~/lfat/rescan $RAW remove; dd if=/dev/zero of=$RAW bs=512 count=1 conv=notrunc 2>&1 | tail -1"; exit 1; }
$V "mkdir -p $NP && cp ~/lfat/fat $NP/fat && sync; md5sum < $NP/fat | cut -c1-8"
for r in 1 2 3; do $V "bash ~/lfat/fatdl.sh $PART 10 lapfix$r" 2>&1 | tee $O-$r.out
	grep -q "fat image after mount: $NP/fat" $O-$r.out || { echo "FAT NOT LOADED FROM $NP"; break; }
	grep -q "Read-only" $O-$r.out && { echo "READ-ONLY AGAIN"; break; }
	[ $r = 1 ] && $V "dd if=$PART bs=512 count=1 2>/dev/null | od -c -j82 -N8 | head -1" | tee -a $O.out
	grep -q "FATDL-END lapfix$r ok" $O-$r.out || { echo "ROUND $r NOT OK, laptop left as it is"; exit 1; }; done
$V "df | sed 's/\x1b\[[0-9;]*m//g' | grep -c usb/0/0" | grep -q '^0$' || { echo "still mounted, cleanup skipped"; exit 1; }
$V "rm -f $NP/fat; ~/lfat/rescan $RAW remove; dd if=/dev/zero of=$RAW bs=512 count=1 conv=notrunc 2>&1 | tail -1; sync; dd if=$RAW bs=512 count=1 2>/dev/null | od -An -tx1 -j510 -N2; ls $NP 2>&1 | grep -c fat; rm -rf ~/lfat ~/fatdl-*.log" | tee -a $O.out
echo LAPFAT2-DONE
