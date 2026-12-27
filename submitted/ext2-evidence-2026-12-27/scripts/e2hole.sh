#!/bin/sh
# e2hole.sh <label>: files made by e2fsprogs: append to an ordinary one (g), write around and into a hole (s). Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
rd() { dd if=$M/s bs=1 skip=$1 count=7 2>/dev/null | tr '\0' '0'; }
wr() { perl -e 'my ($f, $o) = @ARGV; open(F, "+<", $f) or die "open: $!"; sysseek(F, $o, 0); my $r = syswrite(F, "NEWDATA"); print defined $r ? "written" : "refused"; close(F)' $M/s $1; }
(cd $D && tar xzf ~/jr/hole.tgz) || exit 1
echo "--- hole"; mount -t ext2 $D/hole.img $M || { echo MOUNT FAILED; exit 1; }
head -c 4096 /dev/zero | tr '\0' 'A' >> $M/g; res "blocks of the appended file" "$(stat -c %b $M/g)" 168
res "write into the hole" "$(wr 40960)" refused; sync; sleep 3; res "hole after it" "$(rd 40960)" 0000000; res "size after it" "$(stat -c %s $M/s)" 81924
res "write into the last block" "$(wr 81921)" written; sync; sleep 3; res "last block" "$(rd 81921)" NEWDATA
um || { echo UNMOUNT FAILED; exit 1; }; mount -t ext2 $D/hole.img $M || { echo MOUNT FAILED; exit 1; }
res "last block after remount" "$(rd 81921)" NEWDATA; res "hole after remount" "$(rd 40960)" 0000000; res "size after remount" "$(stat -c %s $M/s)" 81928
um; gzip -1 -c $D/hole.img > ~/jr/e2after-hole.gz; rm -f $D/hole.img; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
