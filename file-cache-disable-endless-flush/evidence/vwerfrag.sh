#!/bin/bash
# vwer.sh: VM 108 (x86_64), snapshot perf-claude: does fsync() report pages that could not be written, and does
# open(O_NOCACHE) return while the disk fails writes? Kernel built in ~/vwer from vm-write-error-report (fix,
# 216731bc65) and its parent (base, 5bffbec16e), both on perf-main (the 2914 source), packed into the 2914
# package (only the kernel replaced). Per build: install, restart, prove kernel md5, new BFS on the scratch disk
# (sata0), throttle sata0 to 512 B/s for 300 s and run fsyncerr meanwhile. Rollback at the end.
P=$SCRATCH; cd $P; export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
ID=108; H=user@<vm>; KM=d4292f36; DEV=/dev/disk/scsi/0/0/0/raw; M=/vwer; O=vwerfrag
V="timeout 7000 ssh -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=30 -o ServerAliveCountMax=4 $H"
R="timeout 600 ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes root@<proxmox-host>"; SL=/var/lib/vz/images/$ID/perf-claude-serial.log
up() { local i; for i in $(seq 1 40); do sleep 8; [ "$(timeout 25 ssh -o LogLevel=ERROR -o ConnectTimeout=10 $H 'echo up' 2>/dev/null)" = up ] && { sleep 20; return 0; }; done; echo "VM NOT BACK"; exit 1; }
thr() { $R "echo 'qom-set -j /objects/throttle-drive-sata0 limits {\"bps-total\": $1}' | qm monitor $ID 2>&1 | grep -vE '^Entering|^qm>' | grep -v '^\$'; echo 'qom-get /objects/throttle-drive-sata0 limits' | qm monitor $ID 2>/dev/null | tr -d ' \r\n' | grep -oE '\"bps-total\":[0-9]+' | cut -d: -f2"; }
[ "$($R "qm listsnapshot $ID" | grep -c -- '->')" = 2 ] || { echo "another snapshot is there"; exit 1; }
[ "$($V "md5sum < /boot/system/kernel_x86_64 | cut -c1-8")" = $KM ] || { echo "not plain 2732"; exit 1; }
[ "$(thr 1000000 | tail -1)" = 1000000 ] && [ "$(thr 0 | tail -1)" = 0 ] || { echo "throttle not settable"; thr 0; exit 1; }
$V sync; $R "qm snapshot $ID perf-claude --description 'perf-scaling 4b00da: fsync error report test (throttled scratch disk); rolled back after' > /dev/null 2>&1; qm listsnapshot $ID" | grep -q perf-claude || { echo "no snapshot"; exit 1; }
$V 'mkdir -p ~/vwer' && for f in vm108build.bundle vwer.bundle bench-src/hpkg/haiku-2914.hpkg fsyncerr.c frag.c ncopen.c; do $V "cat > ~/vwer/$(basename $f)" < $f || exit 1; done
$V 'bash -s' <<'REMOTE' | tee $O-build.out
export LIBRARY_PATH=/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib HAIKU_REVISION=hrev60072_2914
W=~/vwer; SRC=~/Desktop/sources/haiku; T=$W/tree; gcc -O1 -o $W/fsyncerr $W/fsyncerr.c && gcc -O1 -o $W/frag $W/frag.c && gcc -O1 -o $W/ncopen $W/ncopen.c || { echo "fsyncerr build failed"; exit 1; }
git clone -q --shared --no-checkout $SRC $T && cd $T || { echo "clone failed"; exit 1; }
git fetch -q $W/vm108build.bundle '+refs/heads/perf-main:refs/heads/perf-main' && git fetch -q $W/vwer.bundle '+refs/heads/*:refs/heads/*' || { echo "source failed"; exit 1; }
K=$T/generated/objects/haiku/x86_64/release/system/kernel; n=310
for b in fix base; do cd $T; [ $b = fix ] && c=216731bc6561a2171e565ddfb28ec163e6054ef3 || c=5bffbec16e3f0228abaa3c8640d8b46862e975af
	git checkout -q -f $c && [ "$(git rev-parse HEAD)" = $c ] || { echo "WRONG SOURCE $b"; exit 1; }; git log --oneline -1
	grep -q "return error;" src/system/kernel/vm/vm_page_writer.cpp && r=1 || r=0; echo "$b: 'return error;' in vm_page_writer.cpp: $r"
	{ [ $b = fix ] && [ $r = 1 ]; } || { [ $b = base ] && [ $r = 0 ]; } || { echo "WRONG SOURCE CONTENT $b"; exit 1; }
	sed -i -e 's/: treatAsErrors$/: 1/' -e 's/^\(\tHAIKU_CCFLAGS_.*\)-nostdinc ;/\1-nostdinc -std=gnu17 -fpermissive ;/' build/jam/ArchitectureRules
	if [ ! -d generated ]; then mkdir generated; (cd generated && ../configure > $W/configure.log 2>&1 < /dev/null) || { tail -5 $W/configure.log; exit 1; }; cp -a $SRC/generated/download generated/ 2>/dev/null; fi
	find $K -name vm_page_writer.o -delete 2>/dev/null; rm -f $K/kernel_x86_64
	cd generated; jam -q -j2 kernel_x86_64 > $W/jam-$b.log 2>&1 < /dev/null; rc=$?; echo "jam $rc $(date +%H:%M)"
	[ $rc = 0 ] && [ -f $K/kernel_x86_64 ] || { grep -aE 'error|failed' $W/jam-$b.log | head; exit 1; }
	cp $K/kernel_x86_64 $W/kernel-$b; cd $W; rm -rf k; mkdir k && package extract -C k haiku-2914.hpkg || exit 1
	[ -f k/kernel_x86_64 ] && [ ! -L k/kernel_x86_64 ] && cp $W/kernel-$b k/kernel_x86_64 || { echo "cannot place kernel"; exit 1; }
	sed -i "/^version/s/2914-1/2914-$n/" k/.PackageInfo; grep -q "2914-$n" k/.PackageInfo || exit 1; n=$((n+1)); package create -C k haiku-$b.hpkg > /dev/null || exit 1
	echo "BUILT $b kernel $(md5sum < k/kernel_x86_64 | cut -c1-8)"; rm -rf k; done; sync
REMOTE
[ $(grep -c '^BUILT' $O-build.out) = 2 ] || { echo "NO BUILD, snapshot kept"; exit 1; }
[ "$(sed -nE 's/^BUILT fix kernel ([0-9a-f]+)/\1/p' $O-build.out)" != "$(sed -nE 's/^BUILT base kernel ([0-9a-f]+)/\1/p' $O-build.out)" ] || { echo "SAME KERNEL TWICE"; exit 1; }
A=$($R "qm config $ID | sed -n 's/^args: //p'"); $R "qm set $ID --args \"$A -serial file:$SL\" > /dev/null"
for b in fix base; do KB=$(sed -nE "s/^BUILT $b kernel ([0-9a-f]+)/\1/p" $O-build.out)
	$V "pkgman uninstall -y haiku_devel > /dev/null 2>&1; pkgman install -y ~/vwer/haiku-$b.hpkg 2>&1 | grep -E 'grade|problem|requires'; sync"; $R "qm shutdown $ID --timeout 90 --forceStop 1 > /dev/null 2>&1; qm start $ID"; up
	[ "$($V 'md5sum < /boot/system/kernel_x86_64 | cut -c1-8')" = "$KB" ] || { echo "WRONG KERNEL LOADED PATH"; break; }; echo "== $b: kernel $KB in place"
	$V "M=$M DEV=$DEV b=$b bash -s" <<'TEST' 2>&1 | tee -a $O-$b.out
	mkfs -t bfs -q -o "block_size 2048" $DEV vwer > /dev/null 2>&1 && mkdir -p $M && mount -t bfs $DEV $M || { echo "MOUNT FAILED"; exit 1; }
	mkdir -p $M/f; echo "frag: $(~/vwer/frag $M/f 8192 2>&1 | tail -1)"
	grep -aE "Bad data|PageWriteWrapper|could not write" /var/log/syslog | cut -c1-80 | sort | uniq -c | sort -rn | head -3
	nohup bash -c "~/vwer/ncopen $M/f/target > ~/nco-$b.txt 2>&1" > /dev/null 2>&1 < /dev/null &
	sleep 120; echo "after 120 s: $(cat ~/nco-$b.txt 2>/dev/null)"; ps | grep -c '[n]copen' | sed 's/^/ncopen still running: /'
	top -n 1 2>/dev/null | head -0; uptime
TEST
	done
thr 0 > /dev/null
$R "qm stop $ID; sleep 2; qm rollback $ID perf-claude > /dev/null 2>&1 && echo rolled back && qm delsnapshot $ID perf-claude > /dev/null 2>&1; echo 'qom-set -j /objects/throttle-drive-sata0 limits {\"bps-total\": 0}' | qm monitor $ID > /dev/null 2>&1; rm -f $SL; qm start $ID; qm config $ID | grep -c serial; qm listsnapshot $ID | cut -c1-50"
up && [ "$($V "md5sum < /boot/system/kernel_x86_64 | cut -c1-8")" = $KM ] && echo "plain 2732 again"; echo VWER-DONE
