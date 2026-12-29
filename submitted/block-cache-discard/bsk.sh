#!/bin/sh
# bsk.sh <label>: stress-ng on BFS image files with a small and a large log; unmount, mount and checkfs -c after every run, compare 200 kept files. Images in /boot/home/bsk only.
L=$1; S=50; D=/boot/home/bsk; M=$D/mnt; mkdir -p $D $M || exit 1; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do unmount $M 2>/dev/null && return 0; sleep 3; done; return 1; }
count() { cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -a TESTCOUNT | tail -n 1; }
for z in 40 1024; do I=$D/b$z.img; rm -f $I; dd if=/dev/zero of=$I bs=1048576 count=$z 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I bsk > /dev/null 2>&1 || { echo MKFS FAILED; exit 1; }
	mount -t bfs $I $M || { echo MOUNT FAILED; exit 1; }
	mkdir $M/keep; perl -e 'for my $i (1..200) { open(F, ">", "$ARGV[0]/$i") or die "keep: $!"; print F "file $i\n" x (5 * $i); close(F) or die "keep: $!" }' $M/keep; k=$(cat $M/keep/* | cksum)
	for s in filerace dir rename dentry metamix filerace dir metamix; do echo "--- ${z}M $s $(date +%T)"; mkdir $M/w && cd $M/w || { res "$z $s test folder created" no yes; break; }
		timeout -k 5 $((S + 90)) stress-ng --$s 3 -t $S --temp-path $M/w 2>&1 | grep -a "successful\|fail\|unsucc\|skipped" | head -8; cd /
		rm -rf $M/w; [ -e $M/w ] && r=no || r=yes; res "$z $s removed" $r yes; count
		um || { echo UNMOUNT FAILED; exit 1; }; mount -t bfs $I $M || { echo MOUNT FAILED; exit 1; }
		res "$z $s kept files" "$(cat $M/keep/* | cksum)" "$k"
		checkfs -c $M > $D/cf.txt 2>&1; rc=$?; tr '\r' '\n' < $D/cf.txt | grep -av '^ *$'; res "$z $s checkfs exit" $rc 0; done
	um || { echo UNMOUNT FAILED; exit 1; }; rm -f $I; done
echo "PANIC lines: $(cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -a -c PANIC)"; echo "write errors: $(cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -a -c 'could not write back')"; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
