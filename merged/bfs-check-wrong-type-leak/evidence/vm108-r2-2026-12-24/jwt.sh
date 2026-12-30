#!/bin/bash
# jwt.sh <vmid> <steps>: #2073 review tests (12akakor): checkfs removes a wrong-type entry on a mounted volume.
# m = main bac79fed01, r1 = 93b97d266b, r2 = be95dad957; every variant has the TEST ONLY probe wt-probe-m.diff / wt-probe-r2.diff (bfs_remove_vnode deletes an inode still in the removed list).
# Steps: snap build install:<v> rt:<v> finish
ID=$1; shift; case $ID in 109) PA=x86_gcc2; K=kernel_x86; IP=120; TREE=j1448;; 108) PA=x86_64; K=kernel_x86_64; IP=133; TREE=k1448;; *) exit 9;; esac
X=<scratchpad>; D=$X/jr; cd $D || exit 9
STEPS=("$@"); sed '/^log "=== #1448 test/,$d' $X/i1448/t1448.sh > lib.sh; set -- $ID; . ./lib.sh; set +u
rmdir $OUT 2>/dev/null; OUT=$X/jr/wt-out3-$ID; mkdir -p $OUT; SNAP=wt-claude; MAIN=bac79fed019e76064667a069dc19e0b795502f11; VARS="m r1 r2"
VQ() { timeout ${T:-150} sh $H/vm$ID.sh "$1" 2>&1 | clean; }
die() { log "STOP: $*"; exit 1; }
booked() { tac $S/t15585/COORDINATION.md | grep -m1 "VM $ID.*BOOKED\|VM $ID.*RELEASED" | grep -q "bfs-reset.*VM $ID BOOKED" || die "VM $ID is not booked by me"; }
up() { # upload <file>: sent through ssh, checked by md5
	SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0 timeout 120 ssh -o LogLevel=ERROR user@<lan> "mkdir -p ~/jr; cat > ~/jr/$1" < $1
	[ "$(VQ "md5sum < ~/jr/$1" | cut -c1-32)" = "$(md5sum < $1 | cut -c1-32)" ] || die "upload of $1 failed"; }
dosnap() { VQ sync; waittask "$($PVE POST /nodes/pve/qemu/$ID/snapshot -d snapname=$SNAP -d vmstate=0 -d description=wt-2073-bfs-reset)" || die "snapshot failed"; log "snapshot $SNAP taken"; $PVE PUT /nodes/pve/qemu/$ID/config -d vga=std >/dev/null; cold snap-vga; log "vga std (KDL visible), cold restarted"; }
build() {
	up wt-r1.diff; up wt-r2.diff; up wt-probe-m.diff; up wt-probe-r2.diff; up rt.sh; up wtn.pl; up wta.pl; up wth.cpp
	local cxx=g++; [ $ID = 109 ] && cxx="setarch x86 g++"
	VQ "cd ~/jr && $cxx -O2 -Wall -o wth wth.cpp -lbe 2>&1 | head -5; ls -l wth | wc -l" | tail -1 | grep -q 1 || die "wth build"; log "wth built"
	T=14000 VQ "export LIBRARY_PATH=\$LIBRARY_PATH:/boot/system/lib; cd ~/$TREE/src || exit 1
git checkout -q -f . ; { git cat-file -e $MAIN || git fetch -q https://github.com/RenkuOS/Source.git $MAIN; } && git checkout -q --detach $MAIN || { echo CHECKOUT FAILED; exit 1; }
[ \"\$(git rev-parse HEAD)\" = $MAIN ] || { echo WRONG SOURCE; exit 1; }
cd generated; . /boot/system/boot/SetupEnvironment; mkdir -p ~/jr/b
for v in $VARS; do
 (cd .. && git checkout -q -f -- src/add-ons/kernel/file_systems/bfs && { [ \$v = m ] || patch -p1 -s < ~/jr/wt-\$v.diff; } && { p=m; [ \$v = r2 ] && p=r2; patch -p1 -s < ~/jr/wt-probe-\$p.diff; }) || { echo PATCH \$v FAILED; exit 1; }
 echo \"\$v source: \$(cd .. && git diff --stat | tail -1)\"
 find objects/haiku/$PA/release/add-ons/kernel/file_systems/bfs -type f -delete 2>/dev/null
 for t in 1 2; do jam -q -j2 $K bfs > ~/jr/jam-\$v.log 2>&1; rc=\$?; [ \$rc = 0 ] && break; done
 echo \"\$v jam rc=\$rc, bfs warnings: \$(grep 'file_systems/bfs' ~/jr/jam-\$v.log | grep -c 'warning:')\"; [ \$rc = 0 ] || { tail -8 ~/jr/jam-\$v.log; exit 1; }
 cp objects/haiku/$PA/release/add-ons/kernel/file_systems/bfs/bfs ~/jr/b/bfs-\$v || exit 1
done
(cd .. && git checkout -q -f -- .)
F=\$(find objects/haiku/$PA/release/system/kernel -name $K -type f); [ \$(echo \$F | wc -w) = 1 ] || { echo \"KERNEL FILES: \$F\"; exit 1; }; cp \$F ~/jr/b/kernel
cd ~/jr; md5sum b/*; P=\$(ls /system/packages/haiku-r1*-$PA.hpkg | head -1); n=9330; for v in $VARS; do n=\$((n+1)); rm -rf c; mkdir c; package extract -C c \$P || exit 1
 [ -f c/$K ] && [ -f c/add-ons/kernel/file_systems/bfs ] || { echo WRONG PATHS; exit 1; }
 rm -f c/$K c/add-ons/kernel/file_systems/bfs; cp b/kernel c/$K; cp b/bfs-\$v c/add-ons/kernel/file_systems/bfs
 sed -i 's/^version\t\(.*\)-[0-9]*\$/version\t\1-'\$n'/' c/.PackageInfo; mkdir -p p-\$v; rm -f p-\$v/*; package create -C c p-\$v/haiku-jr.hpkg > /dev/null && echo package \$v ok; done; rm -rf c; sync; echo BUILD-DONE" | tee -a $OUT/log
	grep -q BUILD-DONE $OUT/log || die "build failed"
	for v in $VARS; do VQ "cd ~/jr/b; echo \"\$(md5sum < kernel | cut -c1-32)  /boot/system/$K\"; echo \"\$(md5sum < bfs-$v | cut -c1-32)  /boot/system/add-ons/kernel/file_systems/bfs\"" > manifest-$ID-$v; done
	[ "$(cat manifest-$ID-m manifest-$ID-r1 manifest-$ID-r2 | sort -u | wc -l)" = 4 ] || die "variants are not all different"; log "manifests written"
	local v s; for v in $VARS; do s=$(VQ "nm -S -C ~/jr/b/bfs-$v | grep -E ' (CheckVisitor::VisitInode|CheckVisitor::WriteBackCheckBitmap|bfs_remove_vnode|Inode::~Inode)\(' | awk '{printf \"%s=%s \", \$4, \$2}'"); log "sizes $v: $s"; echo "$s" > sizes-$ID-$v; done
	cmp -s sizes-$ID-m sizes-$ID-r1 && die "m and r1 have the same sizes"; cmp -s sizes-$ID-r1 sizes-$ID-r2 && die "r1 and r2 have the same sizes"
	VQ "strings ~/jr/b/bfs-m | grep -c bfs-probe; strings ~/jr/b/bfs-r2 | grep -c bfs-probe" | tr '\n' ' ' | grep -q "^1 1 " || die "probe missing"; log "probe in all builds, sizes differ"; }
verify() { local o rc; o=$(VERIFY_REBOOTED=$([ "$(cat rebooted-$ID 2>/dev/null)" = $1 ] && echo 1 || echo 0) bash <test-tools>/verifyload.sh "$VM" manifest-$ID-$1 loaded 2>&1); rc=$?; echo "$o" | sed "s/^/verify $1: /" | tee -a $OUT/log; [ $rc = 0 ] || die "WRONG BUILD"; }
install_() { [ -s manifest-$ID-$1 ] || die "no manifest for $1"
	rm -f rebooted-$ID; log "install $1: $(VQ "pkgman install -y ~/jr/p-$1/haiku-jr.hpkg 2>&1 | tail -1; sync")"; VQ '(shutdown -r -q </dev/null >/dev/null 2>&1 &)'; sleep 70; waitssh 90 || { shot nossh-$1; die "no ssh after install $1"; }; local u; u=$(VQ 'perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e "print int(clock_gettime(CLOCK_MONOTONIC))"' | tail -1); case "$u" in ''|*[!0-9]*) die "no uptime";; esac
	[ $u -lt 200 ] || die "up for $u s: did not restart after the install"; log "restarted, up for $u s"; echo $1 > rebooted-$ID; verify $1; }
regs() { local i; for i in 1 2 3; do $ROOT "echo 'info registers' | timeout 30 qm monitor $ID 2>&1" | grep -oE "RIP=[0-9a-f]+|RFL=[0-9a-f]+|RDI=[0-9a-f]+" | tr "\n" " "; sleep 1; done; }
rt() { # <variant> <req2|noreq2>
	verify $1; local f=$OUT/rt-$1-$2.txt
	T=1800 VQ "sh ~/jr/rt.sh $1 $2 > ~/jr/rt-$1-$2.log 2>&1; cat ~/jr/rt-$1-$2.log" > $f
	log "rt $1: $(grep -a '^=== \|OPENED\|OPEN FAILED\|WROTE\|CLOSED\|^OPEN RESULT\|inodes changed\|bfs-probe\|could be f\|already set\|not alloc\|checkfs rc\|PANIC\|FAILED\|RT-END' $f | tr -s '\t ' ' ' | tr '\n' '|')"
	grep -q RT-END $f && return 0
	log "rt $1 $2 did not finish: VM $(alive)"; [ "$(alive)" = NO ] || return 1
	shot rt-$1-$2; log "registers: $(regs)"
	$ROOT "echo system_reset | timeout 30 qm monitor $ID" > /dev/null 2>&1; sleep 75; waitssh 90 || { log "no ssh after the warm reset"; return 1; }
	VQ "cat ~/jr/rt-$1-$2.log" > $f.log; VQ "grep -a 'bfs\\|PANIC\\|vm_page_fault\\|<bfs>\\|<kernel' /var/log/previous_syslog | grep -v 'identify\\|devfs\\|disk system' | tail -60" > $f.panic
	log "rt $1 $2 after the warm reset: $(grep -a PANIC $f.panic | head -2 | tr "\n" "|") log: $(grep -a -e "^OPEN RESULT" -e "^--- checkfs" -e "could be f" -e "bfs-probe" $f.log | tr -s "\t " " " | tail -8 | tr "\n" "|")"; return 1; }
dofinish() { waittask "$($PVE POST /nodes/pve/qemu/$ID/status/stop)"; sleep 5; waittask "$($PVE POST /nodes/pve/qemu/$ID/snapshot/$SNAP/rollback)" && log "rolled back" || die "rollback failed"
	waittask "$($PVE DELETE /nodes/pve/qemu/$ID/snapshot/$SNAP)" && log "snapshot deleted"; waittask "$($PVE POST /nodes/pve/qemu/$ID/status/start)"; sleep 40; waitssh 60 && log "up: $(VQ 'uname -v; md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8; ls ~/rt 2>&1 | head -2')"; }
shot() { $ROOT "cat > /tmp/shotvm.sh; bash /tmp/shotvm.sh $ID >/dev/null; rm -f /tmp/shotvm.sh /tmp/shot$ID.ppm" < $X/i1448/shotvm.sh; scp -q -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes root@<lan>:/tmp/shot$ID.png $OUT/$1.png && log "screenshot $1"; $ROOT "rm -f /tmp/shot$ID.png"; }
booked; log "=== jwt VM $ID: ${STEPS[*]}"
fail=0
for s in "${STEPS[@]}"; do IFS=: read -r a v n <<< "$s"
	# after a failed test step, skip to finish: the VM is rolled back in any case
	[ $fail = 1 ] && [ $a != finish ] && { log "skipped $s"; continue; }
	case $a in snap) dosnap;; build) build;; install) install_ $v;; rt) rt $v $n || fail=1;; finish) dofinish;; *) die "unknown step $s";; esac; done; log "=== done"
