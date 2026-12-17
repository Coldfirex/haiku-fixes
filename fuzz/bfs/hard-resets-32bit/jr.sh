#!/bin/bash
# jr.sh <vmid> <step...>: BFS journal fixes, hard reset and soak runs. Steps, in order:
#  snap | build | get | install:<v> | reset:<v>:<n> | soak:<v> | finish      v = stock, ab, full
# One kernel (main f64d4b9480) for all variants; only the bfs add-on differs.
ID=$1; shift; case $ID in 109) PA=x86_gcc2; K=kernel_x86; IP=136;; 108) PA=x86_64; K=kernel_x86_64; IP=133;; *) exit 9;; esac
X=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad; D=$X/jr; cd $D || exit 9
STEPS=("$@"); sed '/^log "=== #1448 test/,$d' $X/i1448/t1448.sh > lib.sh; set -- $ID; . ./lib.sh; set +u
rmdir $OUT 2>/dev/null; OUT=$D/out-$ID; mkdir -p $OUT; SNAP=jr-claude; MAIN=f64d4b9480350bc5868630a581230496850d500f
VQ() { timeout ${T:-150} sh $H/vm$ID.sh "$1" 2>&1 | clean; }
die() { log "STOP: $*"; exit 1; }
booked() { tac $S/t15585/COORDINATION.md | grep -m1 "VM $ID.*BOOKED\|VM $ID.*RELEASED" | grep -q "headless-boot.*VM $ID BOOKED" || die "VM $ID is not booked by me"; }
up() { # upload <file>: sent through ssh, checked by md5
	SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0 timeout 120 ssh -o LogLevel=ERROR user@192.168.250.$IP "mkdir -p ~/jr; cat > ~/jr/$1" < $1
	[ "$(VQ "md5sum < ~/jr/$1" | cut -c1-32)" = "$(md5sum < $1 | cut -c1-32)" ] || die "upload of $1 failed"; }
dosnap() { VQ sync; waittask "$($PVE POST /nodes/pve/qemu/$ID/snapshot -d snapname=$SNAP -d vmstate=0 -d description=BFS-journal-tests-headless-boot)" || die "snapshot failed"; log "snapshot $SNAP taken"; }
build() {
	up ab.diff; up full.diff
	T=14000 VQ "export LIBRARY_PATH=\$LIBRARY_PATH:/boot/system/lib; cd ~/Desktop/sources/haiku || exit 1
git checkout -q -f . ; git fetch -q origin main && git checkout -q --detach $MAIN || { echo CHECKOUT FAILED; exit 1; }
[ \"\$(git rev-parse HEAD)\" = $MAIN ] || { echo WRONG SOURCE; exit 1; }
cd generated; . /boot/system/boot/SetupEnvironment; mkdir -p ~/jr/b
for v in stock ab full; do
 (cd .. && git checkout -q -f -- src/add-ons/kernel/file_systems/bfs && { [ \$v = stock ] || patch -p1 -s < ~/jr/\$v.diff; }) || { echo PATCH \$v FAILED; exit 1; }
 find objects/haiku/$PA/release/add-ons/kernel/file_systems/bfs -type f -delete 2>/dev/null
 for t in 1 2; do jam -q -j2 $K bfs > ~/jr/jam-\$v.log 2>&1; rc=\$?; [ \$rc = 0 ] && break; done
 echo \"\$v jam rc=\$rc, bfs warnings: \$(grep 'file_systems/bfs' ~/jr/jam-\$v.log | grep -c 'warning:')\"; [ \$rc = 0 ] || { tail -8 ~/jr/jam-\$v.log; exit 1; }
 cp objects/haiku/$PA/release/add-ons/kernel/file_systems/bfs/bfs ~/jr/b/bfs-\$v || exit 1
done
(cd .. && git checkout -q -f -- .)
F=\$(find objects/haiku/$PA/release/system/kernel -name $K -type f); [ \$(echo \$F | wc -w) = 1 ] || { echo \"KERNEL FILES: \$F\"; exit 1; }; cp \$F ~/jr/b/kernel
cd ~/jr; md5sum b/*; P=\$(ls /system/packages/haiku-r1*-$PA.hpkg | head -1); n=9300; for v in stock ab full; do n=\$((n+1)); rm -rf c; mkdir c; package extract -C c \$P || exit 1
 [ -f c/$K ] && [ -f c/add-ons/kernel/file_systems/bfs ] || { echo WRONG PATHS; exit 1; }
 rm -f c/$K c/add-ons/kernel/file_systems/bfs; cp b/kernel c/$K; cp b/bfs-\$v c/add-ons/kernel/file_systems/bfs
 sed -i 's/^version\t\(.*\)-[0-9]*\$/version\t\1-'\$n'/' c/.PackageInfo; mkdir -p p-\$v; rm -f p-\$v/*; package create -C c p-\$v/haiku-jr.hpkg > /dev/null && echo package \$v ok; done; rm -rf c; sync; echo BUILD-DONE" | tee -a $OUT/log
	grep -q BUILD-DONE $OUT/log || die "build failed"
	for v in stock ab full; do VQ "cd ~/jr/b; echo \"\$(md5sum < kernel | cut -c1-32)  /boot/system/$K\"; echo \"\$(md5sum < bfs-$v | cut -c1-32)  /boot/system/add-ons/kernel/file_systems/bfs\"" > manifest-$ID-$v; done
	[ "$(cat manifest-$ID-* | sort -u | wc -l)" = 4 ] || die "variants are not all different"; log "manifests written"; }
verify() { local o rc; o=$(VERIFY_REBOOTED=$REB bash /c/Users/Alan/src/test-tools/verifyload.sh "$VM" manifest-$ID-$1 loaded 2>&1); rc=$?; echo "$o" | sed "s/^/verify $1: /" | tee -a $OUT/log; [ $rc = 0 ] || die "WRONG BUILD"; }
install_() { [ -s manifest-$ID-$1 ] || die "no manifest for $1"
	log "install $1: $(VQ "pkgman install -y ~/jr/p-$1/haiku-jr.hpkg 2>&1 | tail -1; sync")"; VQ '(shutdown -r -q </dev/null >/dev/null 2>&1 &)'; sleep 70; waitssh 90 || { shot nossh-$1; die "no ssh after install $1"; }; REB=1 verify $1; }
hreset() { waittask "$($PVE POST /nodes/pve/qemu/$ID/status/reset)" || die "reset failed"; sleep 22; waitssh 60 || { shot nossh-$1; die "no ssh after a reset, VM left as it is"; }; }
DEVCHK='DEV=/dev/disk/scsi/0/0/0/raw; df | grep -q scsi/0/0/0 && { echo REFUSED: mounted; exit 1; }; [ "$(dd if=$DEV bs=1048576 skip=4095 count=2 2>/dev/null | wc -c)" -eq 1048576 ] || { echo REFUSED: not 4 GiB; exit 1; }'
CF='cf() { checkfs -c $M > /tmp/cf.out 2>&1; r=$?; echo "checkfs rc $r"; tr "\r" "\n" < /tmp/cf.out | grep -av "^[[:space:]]*[0-9]* nodes processed" | grep -av "^ *$"; echo CFEND; }'
series() { # <variant> <number>
	local v=$1 n=$2 r o f; verify $v
	for r in 0 1 2 3 4 5 6 7 8 9 10 11 last; do f=$OUT/reset-$v-$n-$r.txt
		T=900 VQ "$DEVCHK; M=/mnt/cr; mkdir -p \$M; $CF; echo \"bfs \$(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)\"; [ $r = 0 ] && mkfs -t bfs -q -o 'block_size 2048' \$DEV cr >/dev/null 2>&1
mount -t bfs \$DEV \$M || { echo DOES NOT MOUNT; exit 1; }; cf; grep -a 'bfs: .*eplay\|PANIC' /var/log/syslog | tail -3; [ $r = last ] && { unmount \$M; echo UNMOUNTED; exit 0; }
cd \$M; for s in filerace rename dentry metamix; do (nohup stress-ng --\$s 1 -t 60 --temp-path \$M > /dev/null 2>&1 &); done; sleep 1; echo LOADED \$(ps | grep -c '[s]tress-ng')" > $f
		log "$v $n round $r: $(grep -a 'checkfs rc\|nodes checked\|not alloc\|already set\|could be f\|DOES NOT\|REFUSED\|LOADED' $f | tr -s '\t ' ' ' | tr '\n' ' ') COMPLAINTS $(grep -a -c '(inode = ' $f) other: $(sed '1,/checkfs rc/d;/CFEND/,$d' $f | grep -av '(inode = \|nodes checked\|not alloc\|already set\|could be f' | head -3 | cut -c1-120 | tr '\n' '|')"
		grep -q "LOADED\|UNMOUNTED" $f || { shot bad-$v-$n-$r; log "SERIES ENDED EARLY"; return 1; }
		[ $r = last ] && break; sleep $((20 + r * 3)); hreset $v-$n-$r; done; }
soak() { verify $1; local f=$OUT/soak-$1.txt s r
	VQ "$DEVCHK; mkdir -p /mnt/sk; mkfs -t bfs -q -o 'block_size 2048' \$DEV sk >/dev/null 2>&1; mount -t bfs \$DEV /mnt/sk && echo MOUNTED" | grep -q MOUNTED || die "soak volume"
	for s in filerace dir rename xattr dentry metamix; do for r in 1 2; do
		T=900 VQ "M=/mnt/sk; $CF; cd \$M; stress-ng --$s 2 -t 60 --temp-path \$M 2>&1 | grep -a 'successful\|fail\|unsucc\|skipped' | tail -2; cd /; echo == $s $r; cf" > /tmp/soak.part; cat /tmp/soak.part >> $f
		log "soak $1 $s $r: $(grep -a 'successful\|checkfs rc\|not alloc\|already set\|could be f' /tmp/soak.part | tr -s '\t ' ' ' | cut -c1-110 | tr '\n' ' ') COMPLAINTS $(grep -a -c '(inode = ' /tmp/soak.part)"
		grep -q CFEND /tmp/soak.part || { shot soak-$1; die "no answer in the soak"; }; done; done; VQ 'unmount /mnt/sk; echo unmount rc=$?' | tee -a $OUT/log; }
dofinish() { waittask "$($PVE POST /nodes/pve/qemu/$ID/status/stop)"; sleep 5; waittask "$($PVE POST /nodes/pve/qemu/$ID/snapshot/$SNAP/rollback)" && log "rolled back" || die "rollback failed"
	waittask "$($PVE DELETE /nodes/pve/qemu/$ID/snapshot/$SNAP)" && log "snapshot deleted"; waittask "$($PVE POST /nodes/pve/qemu/$ID/status/start)"; sleep 40; waitssh 60 && log "up: $(VQ 'uname -v; ls /system/packages | grep ^haiku-')"; }
booked; log "=== jr VM $ID: ${STEPS[*]}"
for s in "${STEPS[@]}"; do IFS=: read -r a v n <<< "$s"; case $a in snap) dosnap;; build) build;; install) install_ $v;; reset) series $v $n;; soak) soak $v;; finish) dofinish;; *) die "unknown step $s";; esac; done; log "=== done"
