#!/bin/sh
# e2sl.sh <label>: symbolic links made by Linux, with targets around 60 bytes. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
(cd $D && tar xzf ~/jr/sl.tgz) || exit 1
for t in ext2 ext4; do echo "--- $t"; mount -t ext2 $D/sl-$t.img $M || { echo MOUNT FAILED; exit 1; }
for n in 59 60 61; do w=$(perl -e 'print "t" x $ARGV[0]' $n)
r=$(perl -e 'my $l = readlink($ARGV[0]); print defined $l ? ($l eq $ARGV[1] ? "right" : "other text") : "error"' $M/linux$n $w); res "$t target, $n bytes" "$r" right
echo "data$n" > $M/$w; res "$t file through the link, $n bytes" "$(cat $M/linux$n 2>/dev/null)" "data$n"; done
rm $M/linux60 && r=yes || r=no; res "$t link with 60 bytes removed" $r yes; um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $D/sl-$t.img > ~/jr/e2after-sl-$t.gz; rm -f $D/sl-$t.img; done
echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
