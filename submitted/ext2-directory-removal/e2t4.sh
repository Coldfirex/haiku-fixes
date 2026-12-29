#!/bin/sh
# e2t4.sh <label>: removing, replacing and moving directories on ext2/ext4. Uses images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; I=$D/img; mkdir -p $D $M || exit 1; OK=0; WRONG=0; C=0
gcc -O2 -o $D/op ~/jr/e2op.c || { echo BUILD FAILED; exit 1; }
res() { [ "$2" = "$3" ] && { v=CORRECT; OK=$((OK+1)); } || { v=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $v"; }
um() { for i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
there() { [ "$(cat "$1" 2>/dev/null)" = data ] && echo there || echo lost; }
op() { # <name> <expected> <call> <args>
	n=$1; e=$2; shift 2; o=$($D/op "$@"); echo "  $1: $o"; res "$t $n" "${o%%:*}" $e; }
ino() { ls -di "$1" | awk "{print \$1}"; }
dotdot() { # new directories in dq: does one with the old number $di lead to dq?
	dn=0; dw=0; for dk in 1 2 3 4 5 6 7 8; do mkdir $M/dq/$1$dk; [ "$(ino $M/dq/$1$dk)" = "$di" ] && dn=$((dn+1)); [ "$(ino $M/dq/$1$dk/..)" = "$(ino $M/dq)" ] || dw=$((dw+1)); done
	echo "  $1: number used again $dn times"; res "$t .. of new directories, $1" "$dw wrong" "0 wrong"; }
f() { mkdir -p $M/$1; echo data > $M/$1/f; }
(cd $D && tar xzf ~/jr/e2img.tgz) || exit 1
for t in ext2-1 ext2-2 ext4-1 ext4-2; do echo "--- trial $t"
	cp $D/${t%-*}.img $I; mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }
	mkdir $M/c1 $M/c2 $M/c3 $M/c4; op "control: rmdir empty" done rmdir $M/c1; op "control: remove() empty" done remove $M/c2; op "control: rename onto empty" done rename $M/c3 $M/c4
	echo data > $M/cf; echo data > $M/cg; op "control: rename file onto file" done rename $M/cf $M/cg; op "control: unlink file" done unlink $M/cg; echo x > $M/ch; op "control: remove() file" done remove $M/ch
	mkdir $M/dp $M/dq $M/dp/d $M/de; ls -di $M/dp/d/.. > /dev/null; di=$(ino $M/dp/d); op "rename onto looked up" done rename $M/de $M/dp/d; dotdot replaced
	mkdir $M/dr; di=$(ino $M/dr); (cd $M/dr && rmdir ../dr && ls -di .. > /dev/null 2>&1); dotdot removed
	f a1; op "rmdir full" refused rmdir $M/a1; res "$t rmdir full, file" $(there $M/a1/f) there
	f a2; op "unlink full" refused unlink $M/a2; res "$t unlink full, file" $(there $M/a2/f) there
	f a3; op "remove() full" refused remove $M/a3; res "$t remove() full, file" $(there $M/a3/f) there
	mkdir $M/a4; f a4/x; op "rmdir with a subdirectory" refused rmdir $M/a4; res "$t rmdir with a subdirectory, file" $(there $M/a4/x/f) there
	mkdir $M/s5; f a5; op "rename onto full" refused rename $M/s5 $M/a5; res "$t rename onto full, file" $(there $M/a5/f) there
	f a6; mkdir $M/a6/x; op "rename over its own parent" refused rename $M/a6/x $M/a6; res "$t own parent, file" $(there $M/a6/f) there
	f a7; : > $M/a7/empty; op "rmdir of an empty file" refused rmdir $M/a7/empty; res "$t rmdir of an empty file, other file" $(there $M/a7/f) there
	f a8; op "rmdir of a file" refused rmdir $M/a8/f; res "$t rmdir of a file, file" $(there $M/a8/f) there
	mkdir $M/a9; echo data > $M/mv; o=$(cd $M/a9 && rmdir $M/a9 && $D/op rename ../mv mv); echo "  rename: $o"; res "$t rename into a removed directory" "${o%%:*}" refused; res "$t moved file" $(there $M/mv) there
	# link counts: a replaced subdirectory, then the parent is removed while it is in use
	mkdir $M/b1 $M/b1/x $M/b1/y; op "control: replace a subdirectory" done rename $M/b1/x $M/b1/y; op "control: remove the replaced one" done rmdir $M/b1/y
	echo data > $M/mv2; o=$(cd $M/b1 && rmdir $M/b1 && $D/op rename ../mv2 mv2); echo "  rename: $o"; res "$t rename into a removed directory that had a replaced one" "${o%%:*}" refused; res "$t moved file 2" $(there $M/mv2) there
	mkdir $M/b2 $M/b2/x $M/b3 $M/b3/y; op "control: replace in another directory" done rename $M/b2/x $M/b3/y; op "control: rmdir the old parent" done rmdir $M/b2
	mkdir $M/big; perl -e 'for (1..1500) { open(F, ">", "$ARGV[0]/a_longer_file_name_$_") or die; close(F) }' $M/big; op "rmdir with 1500 files" refused rmdir $M/big; res "$t files left" "$(ls $M/big | wc -l | tr -d ' ')" 1500
	perl -e 'unlink("$ARGV[0]/a_longer_file_name_$_") for (1..1500)' $M/big; [ $L != m ] && op "control: rmdir big, emptied" done rmdir $M/big
	mkdir $M/p1 $M/p2 $M/p1/x; ls $M/p1/x/.. > /dev/null; op "control: move a directory" done rename $M/p1/x $M/p2/x; echo data > $M/p2/f; res "$t .. after a move" $(there $M/p2/x/../f) there
	mkdir $M/mp $M/mq; cp $D/ext2.img $D/inner; mount -t ext2 $D/inner $M/mp && { op "rmdir of a mount point" refused rmdir $M/mp; op "rename onto a mount point" refused rename $M/mq $M/mp; for i in 1 2 3; do unmount $M/mp && break; sleep 1; done; }; echo data > $M/mp/f; res "$t file in the former mount point" $(there $M/mp/f) there; res "$t the other directory" "$([ -d $M/mq ] && echo there)" there
	sync; ls -l $M; um || { echo UNMOUNT FAILED; exit 1; }
	gzip -c $I > ~/jr/e2after-$t.gz
	mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }; for x in a1 a3 a5 a7; do res "$t $x/f after remount" $(there $M/$x/f) there; done; um
done
for t in reuse-ext2-1 reuse-ext4-1 reuse-ext2-2 reuse-ext4-2 reuse-ext2-3 reuse-ext4-3; do echo "--- $t"
	x=${t#reuse-}; cp $D/${x%-*}.img $I; mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }
	perl -e 'my $m = shift; for my $d (1..5) { mkdir("$m/d$d") or die; for (1..400) { open(F, ">", "$m/d$d/a_longer_file_name_$_") or die; close(F) } }
		for my $d (1..5) { unlink("$m/d$d/a_longer_file_name_$_") or die for (1..400); rmdir("$m/d$d") or die "rmdir: $!" } mkdir("$m/n") or die;
		for (1..200) { open(F, ">", "$m/n/$_") or die; print F "data\n"; close(F) }' $M || echo "WRITING FAILED"
	g() { n=0; for i in $M/n/*; do [ "$(cat $i)" = data ] && n=$((n+1)); done; echo $n; }
	res "$t new files" $(g) 200; sync; um || { echo UNMOUNT FAILED; exit 1; }; mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }
	res "$t new files after remount" $(g) 200; um; gzip -c $I > ~/jr/e2after-$t.gz
done; rm -f $I; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
