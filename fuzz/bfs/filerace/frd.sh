# frd.sh <tag> <seconds>: stress-ng filerace on the 4 GB scratch disk; index messages, live checkfs, checkfs after a remount
T=$1; SEC=$2; M=/mnt/fr; D=/dev/disk/scsi/0/0/0/raw; cd ~/tk
df | grep -q 'scsi/0/0/0' && { echo "REFUSED mounted"; exit 1; }
dd if=$D of=/dev/null bs=1M skip=4095 count=1 2>&1 | grep -q '^1048576' || { echo "REFUSED size"; exit 1; }
dd if=$D of=/dev/null bs=1M skip=4096 count=1 2>&1 | grep -q '^0 bytes\|Invalid\|rror' || { echo "REFUSED larger"; exit 1; }
mkfs -t bfs -q -o 'block_size 2048' $D fr > /dev/null 2>&1; mkdir -p $M; mount -t bfs $D $M || { echo "NOMOUNT"; exit 1; }
mkdir $M/t; echo "FRMARK $T" > /dev/null; L0=$(cat /var/log/syslog | wc -l); S0=$(date +%s)
timeout $((SEC+90)) stress-ng --filerace 2 -t ${SEC}s --temp-path $M/t > $T.sng 2>&1; r=$?; sync; sleep 2
L1=$(cat /var/log/syslog | wc -l); if [ $L1 -ge $L0 ]; then tail -n +$((L0+1)) /var/log/syslog > $T.syslog; rot=no; else tail -n +$((L0+1)) /var/log/syslog.old /var/log/syslog.1 2>/dev/null > $T.syslog; cat /var/log/syslog >> $T.syslog; rot=yes; fi
ck() { checkfs -c $M 2>&1 | grep -a "not allocated\|already set\|could be freed\|rror" | tr -s '\t ' ' ' | tr '\n' ','; }
a=$(ck); unmount $M && mount -t bfs $D $M || echo "REMOUNT FAILED"; b=$(ck); unmount $M
echo "$T bfs $(md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8) rc $r, $(($(date +%s)-S0))s, rotated $rot, lines $(wc -l < $T.syslog), size miss $(grep -ac 'in index "size"' $T.syslog), lm miss $(grep -ac 'in index "last_modified"' $T.syslog), repeated $(grep -ac 'Last message repeated' $T.syslog), could not update $(grep -ac 'Could not update the indices' $T.syslog) | live: $a | remount: $b"
