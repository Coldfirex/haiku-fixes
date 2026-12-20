#!/bin/bash
# jublk.sh <vmid> <steps>: bfs-journal-ioerror step 2 under the kernel with QEMU blkdebug; ust = main + #1718 v5 + #1656, ucf = + ioe-v5 (bfs only)
#  snap | build | install:<v> | reset:<v>:<n> | soak:<v> | speed:<v>:<n> | fulld:<v> | grow:<v> | finish    v = stock, ab3m (main + #1563 + PR 2 v3), v4 (PR 3 series rebased: #1495 + #1563 + PR 2 v3 + series)
# One kernel (main 76688df9fd) for both variants; only the bfs add-on differs.
ID=$1; shift; case $ID in 109) PA=x86_gcc2; K=kernel_x86; IP=120; TREE=j1448;; 108) PA=x86_64; K=kernel_x86_64; IP=133; TREE=k1448;; *) exit 9;; esac
X=<scratchpad>; D=$X/jr; cd $D || exit 9
STEPS=("$@"); sed '/^log "=== #1448 test/,$d' $X/i1448/t1448.sh > lib.sh; set -- $ID; . ./lib.sh; set +u
rmdir $OUT 2>/dev/null; OUT=$X/jr/outblk-$ID; mkdir -p $OUT; SNAP=jr-claude; MAIN=76688df9fdfa3db326e004c6b4aceabbe6459b25
VQ() { timeout ${T:-150} sh $H/vm$ID.sh "$1" 2>&1 | clean; }
case $ID in 108) MAC=bc:24:11:7c:00:cc;; 109) MAC=bc:24:11:49:01:07;; esac
# clones of VMs 108/109 share their ssh host keys: check that the right VM answers at the address
macok() { local m; m=$($ROOT "ping -c1 -W2 <lan-prefix>.$IP >/dev/null 2>&1; ip neigh show <lan-prefix>.$IP" | awk '{print tolower($5)}'); [ "$m" = "$MAC" ] && return 0; log "WRONG VM at .$IP: MAC '$m', expected $MAC"; return 1; }
waitssh() { for i in $(seq 1 $1); do $VM true 2>/dev/null && { macok; return $?; }; sleep 2; done; return 1; }
die() { log "STOP: $*"; exit 1; }
booked() { tac $S/t15585/COORDINATION.md | grep -m1 -E ": VM $ID (BOOKED|RELEASED)" | grep -q "bfs-reset.*VM $ID BOOKED" || die "VM $ID is not booked by me"; }
up() { # upload <file>: sent through ssh, checked by md5
	SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0 timeout 120 ssh -o LogLevel=ERROR user@<lan-prefix>.$IP "mkdir -p ~/jr; cat > ~/jr/$1" < $1
	[ "$(VQ "md5sum < ~/jr/$1" | cut -c1-32)" = "$(md5sum < $1 | cut -c1-32)" ] || die "upload of $1 failed"; }
dosnap() { VQ sync; waittask "$($PVE POST /nodes/pve/qemu/$ID/snapshot -d snapname=$SNAP -d vmstate=0 -d description=BFS-PR3-tests-bfs-reset)" || die "snapshot failed"; log "snapshot $SNAP taken"; $PVE PUT /nodes/pve/qemu/$ID/config -d vga=std >/dev/null; cold snap-vga; log "vga std (KDL visible), cold restarted"; }
build() {
	up ub-st.diff; up ub-cf.diff; up bi.sh; up nvme32.diff
	T=14000 VQ "export LIBRARY_PATH=\$LIBRARY_PATH:/boot/system/lib; cd ~/$TREE/src || exit 1
git checkout -q -f . ; { git cat-file -e $MAIN || git fetch -q https://github.com/RenkuOS/Source.git 76688df9fdfa3db326e004c6b4aceabbe6459b25; } && git checkout -q --detach $MAIN || { echo CHECKOUT FAILED; exit 1; }
[ \"\$(git rev-parse HEAD)\" = $MAIN ] || { echo WRONG SOURCE; exit 1; }
patch -p1 -s < ~/jr/nvme32.diff || { echo NVME PATCH FAILED; exit 1; }
rm -rf generated/objects/haiku/$PA/release/add-ons/kernel/drivers/disk/nvme
cd generated; . /boot/system/boot/SetupEnvironment; mkdir -p ~/jr/b
for v in ust ucf; do
 (cd .. && git checkout -q -f -- src/add-ons/kernel/file_systems/bfs src/system/kernel/fs && { case \$v in ust) d=ub-st;; ucf) d=ub-cf;; esac; patch -p1 -s < ~/jr/\$d.diff; }) || { echo PATCH \$v FAILED; exit 1; }
 find objects/haiku/$PA/release/add-ons/kernel/file_systems/bfs -type f -delete 2>/dev/null
 for t in 1 2; do jam -q -j2 $K bfs nvme_disk > ~/jr/jam-\$v.log 2>&1; rc=\$?; [ \$rc = 0 ] && break; done
 echo \"\$v jam rc=\$rc, bfs warnings: \$(grep 'file_systems/bfs' ~/jr/jam-\$v.log | grep -c 'warning:')\"; [ \$rc = 0 ] || { tail -8 ~/jr/jam-\$v.log; exit 1; }
 cp objects/haiku/$PA/release/add-ons/kernel/file_systems/bfs/bfs ~/jr/b/bfs-\$v || exit 1
done
(cd .. && git checkout -q -f -- .)
F=\$(find objects/haiku/$PA/release/system/kernel -name $K -type f); [ \$(echo \$F | wc -w) = 1 ] || { echo \"KERNEL FILES: \$F\"; exit 1; }; cp \$F ~/jr/b/kernel
N=\$(find objects/haiku/$PA/release/add-ons/kernel/drivers -name nvme_disk -type f); [ \$(echo \$N | wc -w) = 1 ] || { echo \"NVME FILES: \$N\"; exit 1; }; cp \$N ~/jr/b/nvme_disk
cd ~/jr; md5sum b/*; P=\$(ls /system/packages/haiku-r1*-$PA.hpkg | head -1); n=9300; for v in ust ucf; do n=\$((n+1)); rm -rf c; mkdir c; package extract -C c \$P || exit 1
 [ -f c/$K ] && [ -f c/add-ons/kernel/file_systems/bfs ] && [ -f c/add-ons/kernel/drivers/disk/nvme_disk ] || { echo WRONG PATHS; exit 1; }
 rm -f c/$K c/add-ons/kernel/file_systems/bfs; cp b/kernel c/$K; cp b/bfs-\$v c/add-ons/kernel/file_systems/bfs; rm -f c/add-ons/kernel/drivers/disk/nvme_disk; cp b/nvme_disk c/add-ons/kernel/drivers/disk/nvme_disk
 sed -i 's/^version\t\(.*\)-[0-9]*\$/version\t\1-'\$n'/' c/.PackageInfo; mkdir -p p-\$v; rm -f p-\$v/*; package create -C c p-\$v/haiku-jr.hpkg > /dev/null && echo package \$v ok; done; rm -rf c; sync; echo BUILD-DONE" | tee -a $OUT/log
	grep -q BUILD-DONE $OUT/log || die "build failed"
	for v in ust ucf; do VQ "cd ~/jr/b; echo \"\$(md5sum < kernel | cut -c1-32)  /boot/system/$K\"; echo \"\$(md5sum < bfs-$v | cut -c1-32)  /boot/system/add-ons/kernel/file_systems/bfs\"; echo \"\$(md5sum < nvme_disk | cut -c1-32)  /boot/system/add-ons/kernel/drivers/disk/nvme_disk\"" > manifest-$ID-$v; done
	[ "$(cat manifest-$ID-ust manifest-$ID-ucf | sort -u | wc -l)" = 4 ] || die "variants are not all different"; log "manifests written"
	local a b; a=$(VQ "strings ~/jr/b/bfs-ust | grep -c 'switching to read-only mode'" | tr -dc 0-9); b=$(VQ "strings ~/jr/b/bfs-ucf | grep -c 'switching to read-only mode'" | tr -dc 0-9)
	[ "${a:-0}" = 0 ] && [ "${b:-0}" -ge 1 ] || die "symbol check: read-only message $a/$b (want 0/1+)"; log "symbol check ok (read-only message only in ucf: $a/$b)"; }
verify() { local o rc; o=$(VERIFY_REBOOTED=$([ "$(cat rebooted-$ID 2>/dev/null)" = $1 ] && echo 1 || echo 0) bash <test-tools>/verifyload.sh "$VM" manifest-$ID-$1 loaded 2>&1); rc=$?; echo "$o" | sed "s/^/verify $1: /" | tee -a $OUT/log; [ $rc = 0 ] || die "WRONG BUILD"; }
install_() { [ -s manifest-$ID-$1 ] || die "no manifest for $1"
	rm -f rebooted-$ID; log "install $1: $(VQ "pkgman install -y ~/jr/p-$1/haiku-jr.hpkg 2>&1 | tail -1; sync")"; VQ '(shutdown -r -q </dev/null >/dev/null 2>&1 &)'; sleep 70; waitssh 90 || { shot nossh-$1; die "no ssh after install $1"; }; local u; u=$(VQ 'perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e "print int(clock_gettime(CLOCK_MONOTONIC))"' | tail -1); case "$u" in ''|*[!0-9]*) die "no uptime";; esac
	[ $u -lt 200 ] || die "up for $u s: did not restart after the install"; log "restarted, up for $u s"; echo $1 > rebooted-$ID; verify $1; }
hreset() { waittask "$($PVE POST /nodes/pve/qemu/$ID/status/reset)" || die "reset failed"; sleep 22; waitssh 60 || { shot nossh-$1; die "no ssh after a reset, VM left as it is"; }; }
DEVCHK='DEV=/dev/disk/scsi/0/0/0/raw; df | grep -q scsi/0/0/0 && { echo REFUSED: mounted; exit 1; }; [ "$(dd if=$DEV bs=1048576 skip=4095 count=2 2>/dev/null | wc -c)" -eq 1048576 ] || { echo REFUSED: not 4 GiB; exit 1; }'
CF=$(cat cf.inc); grep -q '^real()' cf.inc || die "cf.inc missing"
series() { # <variant> <number>
	local v=$1 n=$2 r o f; verify $v
	for r in 0 1 2 3 4 5 6 7 8 9 10 11 last; do f=$OUT/reset-$v-$n-$r.txt
		T=900 VQ "$DEVCHK; M=/mnt/cr; mkdir -p \$M; $CF; echo \"bfs \$(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)\"; [ $r = 0 ] && mkfs -t bfs -q -o 'block_size 2048' \$DEV cr >/dev/null 2>&1
mount -t bfs \$DEV \$M || { echo DOES NOT MOUNT; exit 1; }; real; cf; grep -a 'bfs: .*eplay\|PANIC' /var/log/syslog | tail -3; [ $r = last ] && { unmount \$M; echo UNMOUNTED; exit 0; }
cd \$M; for s in filerace rename dentry metamix; do (nohup stress-ng --\$s 1 -t 60 --temp-path \$M > /dev/null 2>&1 &); done; sleep 1; echo LOADED \$(ps | grep -c '[s]tress-ng')" > $f
		log "$v $n round $r: $(grep -a 'checkfs rc\|nodes checked\|not alloc\|already set\|could be f\|DOES NOT\|REFUSED\|LOADED' $f | tr -s '\t ' ' ' | tr '\n' ' ') COMPLAINTS $(grep -a -c '(inode = ' $f) $(grep -a '^UNREADABLE' $f | tr '\n' ' ')other: $(sed '1,/checkfs rc/d;/CFEND/,$d' $f | grep -av '(inode = \|nodes checked\|not alloc\|already set\|could be f' | head -3 | cut -c1-120 | tr '\n' '|')"
		grep -q "LOADED\|UNMOUNTED" $f || { shot bad-$v-$n-$r; log "SERIES ENDED EARLY"; return 1; }
		[ $r = last ] && break; sleep $((20 + r * 3)); hreset $v-$n-$r; done; }
soak() { verify $1; local f=$OUT/soak-$1.txt s r
	VQ "$DEVCHK; mkdir -p /mnt/sk; mkfs -t bfs -q -o 'block_size 2048' \$DEV sk >/dev/null 2>&1; mount -t bfs \$DEV /mnt/sk && echo MOUNTED" | grep -q MOUNTED || die "soak volume"
	for s in filerace dir rename xattr dentry metamix; do for r in 1 2; do
		T=900 VQ "M=/mnt/sk; $CF; cd \$M; stress-ng --$s 2 -t 60 --temp-path \$M 2>&1 | grep -a 'successful\|fail\|unsucc\|skipped' | tail -2; cd /; echo == $s $r; real; cf" > /tmp/soak.part; cat /tmp/soak.part >> $f
		log "soak $1 $s $r: $(grep -a "successful\|checkfs rc\|not alloc\|already set\|could be f\|^UNREADABLE" /tmp/soak.part | tr -s "\t " " " | cut -c1-110 | tr "\n" " ") COMPLAINTS $(grep -a -c "(inode = " /tmp/soak.part)"
		grep -q CFEND /tmp/soak.part || { shot soak-$1; die "no answer in the soak"; }; done; done; VQ 'unmount /mnt/sk; echo unmount rc=$?' | tee -a $OUT/log; }
ufr() { # <variant> <n>: n filerace runs of 60 s on a fresh volume, counting the U messages each run
	verify $1; local f=$OUT/ufr-$1.txt i
	VQ "$DEVCHK; mkdir -p /mnt/uf; mkfs -t bfs -q -o 'block_size 2048' \$DEV uf >/dev/null 2>&1; mount -t bfs \$DEV /mnt/uf && echo MOUNTED" | grep -q MOUNTED || die "ufr volume"
	for i in $(seq 1 $2); do
		T=900 VQ "M=/mnt/uf; $CF; L=\$(wc -l < /var/log/syslog); cd \$M; stress-ng --filerace 2 --metamix 1 -t 60 --temp-path \$M 2>&1 | grep -a 'successful\|fail\|unsucc' | tail -2; cd /; tail -n +\$((L+1)) /var/log/syslog > /tmp/u.log; echo \"REQUESTED \$(grep -c 'requested!' /tmp/u.log) MISSES \$(grep -c 'Could not find value' /tmp/u.log) ABORTS \$(grep -c 'udiag: abort reload' /tmp/u.log)\"; grep -a 'index miss\|requested!\|udiag: bad\|udiag:   #' /tmp/u.log | head -80; for n in \$(grep -a 'index miss' /tmp/u.log | awk '{for(i=1;i<NF;i++) if(\$i==\"inode\") print \$(i+1)}' | sort -u | head -8); do echo HISTORY \$n; grep -a \"inode \$n \" /tmp/u.log | head -30; done; echo == run $i; cf" > /tmp/ufr.part; cat /tmp/ufr.part >> $f
		log "ufr $1 $i: $(grep -a "successful\|^REQUESTED\|checkfs rc\|not alloc\|already set" /tmp/ufr.part | tr -s "\t " " " | cut -c1-110 | tr "\n" " ")"
		grep -q CFEND /tmp/ufr.part || { shot ufr-$1; die "no answer in ufr"; }; done; VQ 'unmount /mnt/uf; echo unmount rc=$?' | tee -a $OUT/log; }
crace() { # <variant> <n>: n rounds of cerace (60 s) on a fresh volume: user-visible errors and bad inode ids
	verify $1; local f=$OUT/crace-$1.txt i
	local cc=gcc; [ "$ID" = 109 ] && cc="setarch x86 gcc"
	VQ "cd ~/jr && $cc -O2 -Wall -o cerace cerace.c -lpthread 2>&1 | head -5; ls -l cerace | wc -l" | tail -1 | grep -q 1 || die "cerace build"
	VQ "$DEVCHK; mkdir -p /mnt/cr; mkfs -t bfs -q -o 'block_size 2048' \$DEV cr >/dev/null 2>&1; mount -t bfs \$DEV /mnt/cr && mkdir -p /mnt/cr/d && echo MOUNTED" | grep -q MOUNTED || die "crace volume"
	for i in $(seq 1 $2); do
		T=600 VQ "M=/mnt/cr; $CF; L=\$(wc -l < /var/log/syslog); ~/jr/cerace \$M/d 60; tail -n +\$((L+1)) /var/log/syslog > /tmp/c.log; echo \"REQUESTED \$(grep -c 'requested!' /tmp/c.log)\"; grep -a 'udiag: bad' /tmp/c.log | head -10; echo \"BFSLINES \$(grep -a -c 'bfs' /tmp/c.log)\"; grep -a 'bfs' /tmp/c.log | grep -v 'udiag' | sort | uniq -c | sort -rn | head -15; echo == run $i; cf" > /tmp/cr.part; cat /tmp/cr.part >> $f
		log "crace $1 $i: $(grep -a "^CERACE\|^REQUESTED\|checkfs rc\|not alloc\|already set" /tmp/cr.part | tr -s "\t " " " | tr "\n" " ")"
		grep -q CFEND /tmp/cr.part || { shot crace-$1; die "no answer in crace"; }; done; VQ 'unmount /mnt/cr; echo unmount rc=$?' | tee -a $OUT/log; }
dofinish() { waittask "$($PVE POST /nodes/pve/qemu/$ID/status/stop)"; sleep 5; waittask "$($PVE POST /nodes/pve/qemu/$ID/snapshot/$SNAP/rollback)" && log "rolled back" || die "rollback failed"
	waittask "$($PVE DELETE /nodes/pve/qemu/$ID/snapshot/$SNAP)" && log "snapshot deleted"; waittask "$($PVE POST /nodes/pve/qemu/$ID/status/start)"; sleep 40; waitssh 60 && log "up: $(VQ 'uname -v; ls /system/packages | grep ^haiku-')"; }
speed() { # <variant> <n>: normal free space, fresh 4 GiB volume, 2 KiB blocks
	verify $1; local f=$OUT/speed-$1-$2.txt
	T=1800 VQ "$DEVCHK; M=/mnt/sp; mkdir -p \$M; $CF; mkfs -t bfs -q -o 'block_size 2048' \$DEV sp >/dev/null 2>&1; mount -t bfs \$DEV \$M || { echo DOES NOT MOUNT; exit 1; }
perl ~/jr/speed.pl \$M; real; unmount \$M; mount -t bfs \$DEV \$M && cf; unmount \$M; echo UNMOUNTED" > $f
	log "speed $1 $2: $(grep -a '^create\|^delete\|^write1g\|^rm1g\|^copy\|^rmtree\|^mixsteps\|checkfs rc\|not alloc\|already set\|could be f\|^UNREADABLE' $f | tr -s '\t ' ' ' | tr '\n' ' ')"
	grep -q SPEED-END $f && grep -q UNMOUNTED $f || { shot speed-$1-$2; die "speed run incomplete"; }; }
fulld() { # <variant>: nearly full volume, 240 s
	verify $1; local f=$OUT/fulld-$1.txt
	T=1200 VQ "$DEVCHK; M=/mnt/fd; mkdir -p \$M; $CF; mkfs -t bfs -q -o 'block_size 2048' \$DEV fd >/dev/null 2>&1; mount -t bfs \$DEV \$M || { echo DOES NOT MOUNT; exit 1; }
perl ~/jr/fulld.pl \$M 240; unmount \$M; mount -t bfs \$DEV \$M && cf; unmount \$M; grep -a -c PANIC /var/log/syslog; echo UNMOUNTED" > $f
	log "fulld $1: $(grep -a '^RESULT\|checkfs rc\|not alloc\|already set\|could be f' $f | tr -s '\t ' ' ' | tr '\n' ' ')"
	grep -q UNMOUNTED $f || { shot fulld-$1; die "fulld run incomplete"; }; }
grow() { # <variant>: grow a mounted volume (BFS_IOCTL_RESIZE), image files on /boot
	verify $1; local f=$OUT/grow-$1.txt
	T=5400 VQ "rm -f ~/grow.log; bash ~/jr/grow-test.sh /boot/home/jr $1 </dev/null >/dev/null 2>&1; cat ~/grow.log" > $f
	log "grow $1: $(grep -a 'checkfs\|not alloc\|already\|could be\|could not free\|bad=' $f | tr -s '\t ' ' ' | cut -c1-80 | tr '\n' '|' | cut -c1-600)"
	grep -q GROW-END $f || { shot grow-$1; die "grow run incomplete"; }; }
reuse2() { # <variant>: files with another file's data after a hard reset, 2 free sizes x 4 times
	local v=$1 F s o; verify $v; up reuse2.pl
	for F in ${RUF:-150}; do for s in 2 3 4 6; do
		o=$(T=1500 VQ "$DEVCHK; M=/mnt/ru; mkdir -p \$M; mkfs -t bfs -q -o 'block_size 2048' \$DEV ru >/dev/null 2>&1; mount -t bfs \$DEV \$M || exit 1; FREE=$F perl ~/jr/reuse2.pl setup \$M; (nohup perl ~/jr/reuse2.pl run \$M >/tmp/ru.out 2>&1 &); sleep 0.3; cat /tmp/ru.out")
		case "$o" in *"setup done"*RUNNING*) log "$(echo "$o" | grep "setup done")";; *) die "reuse setup: $o";; esac
		sleep $s; log "progress at about $s s (file, failed writes): $(VQ 'tail -1 /tmp/ru.out')"; hreset reuse2-$v-$F-$s
		o=$(T=900 VQ "$DEVCHK; M=/mnt/ru; mkdir -p \$M; mount -t bfs \$DEV \$M || exit 1; perl ~/jr/reuse2.pl check \$M; checkfs -c \$M 2>&1 | tr '\\r' '\\n' | grep -a 'not alloc\|already set\|could be f\|(inode =' | head -8; unmount \$M"); echo "== $v $F $s" >> $OUT/reuse2-$v.txt; echo "$o" >> $OUT/reuse2-$v.txt
		log "reuse2 $v free $F MiB, $s s: $(echo "$o" | grep "^old files\|not alloc\|already set\|could be f" | tr -s '\t ' ' ' | tr '\n' ' ')"; echo "$o" | grep -q "^old files" || die "no result"; done; done; }
# screenshot through the Proxmox monitor (lib.sh shot() points at another host)
shot() { $ROOT "cat > /tmp/shotvm.sh; bash /tmp/shotvm.sh $ID >/dev/null; rm -f /tmp/shotvm.sh /tmp/shot$ID.ppm" < $X/i1448/shotvm.sh; scp -q -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes root@<lan-prefix>.240:/tmp/shot$ID.png $OUT/$1.png && log "screenshot $1"; $ROOT "rm -f /tmp/shot$ID.png"; }
# blkdebug step: extra 256 MiB NVMe drive; prep and check boots plain, err boot with write EIO on chosen sectors
HD=/var/lib/vz/images/$ID; RAW=$HD/bfsioe-claude.raw; CONF=$HD/bfsioe-claude.conf; SER=$HD/bfsioe-claude-serial.log
ORIG=${ORIGARGS:-$($ROOT "qm config $ID" | sed -n "s/^args: //p")}
setargs() { local f=$RAW; [ $1 = err ] && f=blkdebug:$CONF:$RAW
	$ROOT "qm set $ID --args '$ORIG -drive file=$f,if=none,id=bfsioe,format=raw -device nvme,serial=bfsioe01,drive=bfsioe -serial file:$SER'" > /dev/null || die "qm set failed"; }
bootas() { # <plain|err> <tag>
	T=60 VQ sync > /dev/null 2>&1; $ROOT "qm stop $ID" > /dev/null 2>&1; sleep 3; setargs $1; $ROOT "rm -f $SER; qm start $ID" > /dev/null 2>&1; sleep 40
	waitssh 60 && return 0; shot nossh-$2; log "$2: NO SSH (serial: $($ROOT "grep -a 'PANIC\|panic' $SER | head -2" | tr '\n' ' '))"; return 1; }
blk() { # <variant> <A|B>
	local v=$1 c=$2 f=$OUT/blk-$1-$2.txt o s1 s2
	verify $v; up bi.sh
	$ROOT "rm -f $RAW; truncate -s 256M $RAW" || die "raw"
	bootas plain prep-$v-$c || die "no boot (prep)"
	o=$(T=300 VQ "sh ~/jr/bi.sh prep"); echo "$o" > $f; log "blk $v $c prep: $(echo "$o" | grep 'PREP\|SECTORS\|FAIL\|NODEV' | tr '\n' ' ')"
	s1=$(echo "$o" | sed -n 's/^SECTORS bitmap \([0-9]*\) root \([0-9]*\)$/\1/p'); s2=$(echo "$o" | sed -n 's/^SECTORS bitmap \([0-9]*\) root \([0-9]*\)$/\2/p')
	[ -n "$s1" ] && [ -n "$s2" ] || die "prep failed"
	printf '[inject-error]\nevent = "write_aio"\nerrno = "5"\nsector = "%s"\n\n[inject-error]\nevent = "write_aio"\nerrno = "5"\nsector = "%s"\n' $s1 $s2 | $ROOT "cat > $CONF"
	bootas err err-$v-$c || die "no boot (err)"
	verify $v
	o=$(T=1200 VQ "sh ~/jr/bi.sh err $c" 2>&1); echo "== err" >> $f; echo "$o" >> $f
	if [ "$(alive)" = NO ]; then sleep 5; $ROOT "cat $SER" > $OUT/serial-$v-$c.log; shot dead-$v-$c; log "blk $v $c err: VM DOWN: $(grep -a 'PANIC\|panic' $OUT/serial-$v-$c.log | head -3 | tr '\n' ' ')"
	else log "blk $v $c err: $(echo "$o" | grep 'cp rc\|cp2 rc\|sync\|creates\|ops rc\|after the failure\|unmount rc\|STILL\|MOUNT FAILED' | tr '\n' '|')"
		log "blk $v $c err syslog: $(echo "$o" | sed -n '/^--- syslog/,$p' | grep -v '^---' | tr -s ' ' | head -8 | tr '\n' '|' | cut -c1-700)"; fi
	bootas plain check-$v-$c || die "no boot (check)"
	o=$(T=600 VQ "sh ~/jr/bi.sh check $c" 2>&1); echo "== check" >> $f; echo "$o" >> $f
	log "blk $v $c check: $(echo "$o" | grep 'intact\|DAMAGED\|missing\|many:\|checkfs exit\|not allocated\|already set\|could be freed\|invalid\|MOUNT FAILED' | tr -s '\t ' ' ' | tr '\n' '|')"; }
blkd() { # <variant>: case B with the creates in the background; at the stall, KDL stacks through the monitor
	local v=$1 f=$OUT/blkd-$1.txt o s1 s2 p last same=0 t=0 team ids kd=$OUT/kdl-$1
	verify $v; up bi.sh
	$ROOT "rm -f $RAW; truncate -s 256M $RAW" || die "raw"
	bootas plain prep-$v-d || die "no boot (prep)"
	o=$(T=300 VQ "sh ~/jr/bi.sh prep"); echo "$o" > $f; log "blkd $v prep: $(echo "$o" | grep 'PREP\|SECTORS\|FAIL\|NODEV' | tr '\n' ' ')"
	s1=$(echo "$o" | sed -n 's/^SECTORS bitmap \([0-9]*\) root \([0-9]*\)$/\1/p'); s2=$(echo "$o" | sed -n 's/^SECTORS bitmap \([0-9]*\) root \([0-9]*\)$/\2/p')
	[ -n "$s1" ] && [ -n "$s2" ] || die "prep failed"
	printf '[inject-error]\nevent = "write_aio"\nerrno = "5"\nsector = "%s"\n\n[inject-error]\nevent = "write_aio"\nerrno = "5"\nsector = "%s"\n' $s1 $s2 | $ROOT "cat > $CONF"
	bootas err err-$v-d || die "no boot (err)"
	verify $v
	VQ "rm -f /tmp/bprog ~/jr/errB.out; (nohup sh ~/jr/bi.sh err B > ~/jr/errB.out 2>&1 &); sleep 2; echo started" > /dev/null
	while [ $t -lt 900 ]; do sleep 20; t=$((t+20)); p=$(VQ "cat /tmp/bprog 2>/dev/null; grep -c 'creates rc' ~/jr/errB.out" | tr '\n' ' ')
		case "$p" in *" 1 "*|*" 1") log "blkd $v: creates finished: $p"; break;; esac
		if [ "$p" = "$last" ]; then same=$((same+20)); [ $same -ge 60 ] && break; else same=0; last=$p; fi; done
	log "blkd $v: progress (last create, failed creates, done) '$p' after $t s, unchanged for $same s"
	o=$(VQ "cat ~/jr/errB.out; echo '--- syslog'; tail -400 /var/log/syslog | grep -a 'bfs-test\|bfs:\|journal\|transaction\|could not write\|nvme' | tail -40; echo '--- ps'; ps | grep -a 'perl\|sync\| sh ' | grep -v grep")
	echo "== err (live)" >> $f; echo "$o" >> $f; log "blkd $v: detach notes $(echo "$o" | grep -c 'bfs-test: detached'), log: $(echo "$o" | sed -n '/^--- syslog/,/^--- ps/p' | grep -v '^---' | tail -4 | tr -s ' ' | tr '\n' '|' | cut -c1-400)"
	team=$(echo "$o" | sed -n '/^--- ps/,$p' | grep -a '^/boot/system/bin/perl' | head -1 | awk '{print $(NF-3)}')
	log "blkd $v: perl team '$team'; entering KDL"
	bash kdlrun.sh $ID $SER $kd-1.txt "<enter-kdl>" "  " "threads $team " "threads 1 " > /dev/null
	ids=$( { grep -a "^0x[0-9a-f]* *[0-9]* .* $team  *[^ ]*$" $kd-1.txt ; grep -a "bfs log flusher\|block notifier\|page writer: /dev/disk/nvme/1" $kd-1.txt; } | awk '{print $2}' | sort -un | tr '\n' ' ')
	log "blkd $v: threads to trace: $ids"
	set -- ; for i in $ids; do set -- "$@" "bt $i "; done
	bash kdlrun.sh $ID $SER $kd-2.txt "  " "$@" "block_caches " > /dev/null
	local cv obj; cv=$(grep -a "^0x[0-9a-f]* *[0-9]* *waiting *cvar:I/O *0x[0-9a-f]* .* $team  *perl$" $kd-1.txt | awk "{print \$5}" | head -1)
	if [ -n "$cv" ]; then bash kdlrun.sh $ID $SER $kd-4.txt "  " "cvar $cv " > /dev/null; obj=$(grep -ao "object: *0x[0-9a-f]*" $kd-4.txt | grep -o "0x[0-9a-f]*" | head -1); log "blkd $v: perl waits on cvar $cv, object $obj"; [ -n "$obj" ] && bash kdlrun.sh $ID $SER $kd-5.txt "  " "io_request $obj " > /dev/null; log "blkd $v: request: $(grep -a ":" $kd-5.txt 2>/dev/null | tr -s " " | tr "\n" "|" | cut -c1-700)"; fi
	set -- ; for i in $(sed -n "/block_caches/,\$p" $kd-2.txt | grep -ao "0x[0-9a-f]\{16\}" | sort -u | head -4); do set -- "$@" "block_cache -t $i "; done
	[ $# -gt 0 ] && bash kdlrun.sh $ID $SER $kd-2b.txt "  " "$@" > /dev/null
	bash kdlrun.sh $ID $SER $kd-3.txt "  " "continue " > /dev/null
	log "blkd $v: KDL saved ($(cat $kd-*.txt | wc -l) lines): $(grep -a ' <kernel\| </boot' $kd-2.txt | grep -av 'reschedule\|thread_block\|x86_64_syscall\|common_thread' | awk '{$1=$2=$3=$4=""; print}' | head -14 | tr -s ' ' | tr '\n' '|' | cut -c1-900)"
	bootas plain check-$v-d || die "no boot (check)"
	o=$(T=600 VQ "sh ~/jr/bi.sh check B" 2>&1); echo "== check" >> $f; echo "$o" >> $f
	log "blkd $v check: $(echo "$o" | grep 'intact\|DAMAGED\|missing\|many:\|checkfs exit\|not allocated\|already set\|could be freed\|invalid\|MOUNT FAILED' | tr -s '\t ' ' ' | tr '\n' '|')"; }
argscheck() { local now; now=$($ROOT "qm config $ID" | sed -n 's/^args: //p'); [ "$now" = "$ORIG0" ] && log "args restored" || log "ARGS DIFFER: '$now'"; $ROOT "rm -f $RAW $CONF $SER"; log "test drive files removed"; }
ORIG0=${ORIGARGS:-$($ROOT "qm config $ID" | sed -n "s/^args: //p")}
booked; macok || die "wrong VM at the address"; log "=== jr VM $ID: ${STEPS[*]}"
for s in "${STEPS[@]}"; do IFS=: read -r a v n <<< "$s"; case $a in snap) dosnap;; blk) blk $v $n;; blkd) blkd $v;; drive) $ROOT "rm -f $RAW; truncate -s 256M $RAW" || die "raw"; bootas plain drive || die "no boot (drive)"; log "test drive attached";; argscheck) argscheck;; build) build;; install) install_ $v;; reset) series $v $n;; soak) soak $v;; ufr) ufr $v $n;; crace) crace $v $n;; speed) speed $v $n;; fulld) fulld $v;; grow) grow $v;; reuse2) reuse2 $v;; finish) dofinish;; *) die "unknown step $s";; esac; done; log "=== done"
