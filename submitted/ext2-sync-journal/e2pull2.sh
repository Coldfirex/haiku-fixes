#!/bin/sh
# e2pull2.sh prep <label> <dev> <mode> | after <label> <mode> | again <label> <dev>: ext4 volume on a USB disk that is pulled while mounted.
# Modes: idle = nothing to write, direct = unmount, sync = sync then unmount, busy = forced unmount while files are still made.
P=$1; L=$2; D=/boot/home/e2p; M=$D/mnt-$2; [ $1 = again ] && M=$D/again-$2; mkdir -p $D $M || exit 1
res() { [ "$2" = "$3" ] && rv=CORRECT || rv=WRONG; echo "RESULT $L $1: got $2, expected $3: $rv"; }
lim() { rm -f $D/lim.rc; ( "$@"; echo $? > $D/lim.rc ) & lim_i=0; while [ ! -s $D/lim.rc ]; do lim_i=$((lim_i+1)); [ $lim_i -gt 90 ] && { echo "HUNG: $*"; echo "RESULT $L $1 ended: got no, expected yes: WRONG"; exit 1; }; sleep 1; done; lim_rc=$(cat $D/lim.rc); echo "rc $lim_rc after $lim_i s: $*"; }
log_() { cat /var/log/syslog.1 /var/log/syslog 2>/dev/null; }
lost() { log_ | grep -a -c "last changes are lost"; }
mounted() { [ "$(stat -c %d $M 2>/dev/null)" != "$(stat -c %d $D)" ]; }
sum() { cat $M/keep/* 2>/dev/null | cksum; }
case $P in
prep)	dev=$3; mode=$4; case $dev in /dev/disk/usb/*/raw) ;; *) echo "NOT A USB DISK: $dev"; exit 1;; esac
	df | grep "$dev" | awk '{print $1}' | while read -r a; do echo "was mounted at $a"; unmount "$a"; done
	mounted && { echo "SOMETHING IS MOUNTED"; exit 1; }
	mount -t ext2 $dev $M || { echo MOUNT FAILED; exit 1; }
	mkdir $M/keep; i=0; while [ $i -lt 40 ]; do i=$((i+1)); perl -e 'print "keep $ARGV[0]\n" x (50 * $ARGV[0])' $i > $M/keep/$i || exit 1; done
	sync; sum > $D/keep.sum; ls -lR $M > /dev/null; lost > $D/lost.before; log_ | wc -l > $D/log.before; echo 0 > $D/made; rm -f $D/wdone
	[ $mode = idle ] || ( i=0; while [ $i -lt 120 ]; do i=$((i+1)); echo "new $i" 2>/dev/null > $M/n$i && echo $i > $D/made; sleep 0.1; done; touch $D/wdone ) > /dev/null 2>&1 < /dev/null &
	echo "keep: $(cat $D/keep.sum)"; echo PREP-OK;;
after)	mode=$3; echo "files made: $(cat $D/made)"
	log_ | grep -a "Failed to unmount\|device removed" | tail -n 2; mounted && echo "still mounted after the pull" || echo "ALREADY UNMOUNTED by the system"
	case $mode in direct|sync) i=0; while [ ! -e $D/wdone ] && [ $i -lt 60 ]; do i=$((i+1)); sleep 1; done; echo "files made at the end: $(cat $D/made)";; esac
	[ $mode = sync ] && lim sync
	t=0; while mounted && [ $t -lt 4 ]; do t=$((t+1)); if [ $mode = busy ] || [ $t -gt 1 ]; then lim unmount -f $M; else lim unmount $M; fi; sleep 1; done
	mounted && r=no || r=yes; echo "tries: $t"; res "unmounted" $r yes; res "at most two tries" $((t <= 2)) 1
	sleep 3; echo "log lines about lost changes: $(( $(lost) - $(cat $D/lost.before) ))"
	log_ | tail -n +$(($(cat $D/log.before) + 1)) | grep -a -i "ext2\|unmount\|no device\|media \|device removed" | grep -v CreateFileCache | head -n 40; echo "mounts:"; df | grep -a "e2p\|usb"; mounted && echo STUCK; echo AFTER-OK;;
again)	dev=$3; case $dev in /dev/disk/usb/*/raw) ;; *) echo "NOT A USB DISK: $dev"; exit 1;; esac
	df | grep "$dev" | awk '{print $1}' | while read -r a; do echo "was mounted at $a"; unmount "$a"; done
	lim mount -t ext2 $dev $M; res "mounted after plugging in again" $lim_rc 0; [ $lim_rc = 0 ] || exit 0
	res "synced files" "$(sum)" "$(cat $D/keep.sum)"; echo "new files on the disk: $(ls $M | grep -c '^n[0-9]')"
	echo ok > $M/again; lim sync; lim unmount $M; res "unmounted after plugging in again" $lim_rc 0; echo AGAIN-OK;;
esac
