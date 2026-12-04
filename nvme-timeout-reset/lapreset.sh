#!/bin/bash
# lapreset.sh prep|test: NVMe reset fix v3 on the real SK hynix PC300 (OS disk). prep (no laptop change): build -19 = laptop original package + v3 test driver on VM 108, copy it and kdlcmd to the laptop. test (USER PRESENT ONLY): install -19, reboot, 3 raw-read rounds + 1 write round with "nvme_stall reset" (one real controller reset each), restore.
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
export SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
OUT=$S/t15585/lap/lapreset-$1.txt; H=192.168.250.130; D=/dev/disk/usb/0/0/raw; LD=$S/t15585/lap
lap() { timeout ${T:-900} ssh -o LogLevel=ERROR -o ServerAliveInterval=30 -o ConnectTimeout=8 user@$H "$@" </dev/null; }
kcheck() { k=$(lap 'md5sum /boot/system/kernel_x86_64' | cut -c1-8); [ "$k" = "$1" ] || { echo "running kernel $k, expected $1; stopping" >> $OUT; exit 1; }; echo "kernel $k ok" >> $OUT; }
pkg() { r=$(lap '. /boot/system/boot/SetupEnvironment; pkgman install -y $HOME/t15585/kpkg/'"$1"' 2>&1'); echo "$r" | grep -i "upgrade\|error\|fail" >> $OUT; echo "$r" | grep -qi "upgrade package" || { echo "install of $1 failed; stopping" >> $OUT; exit 1; }; }
STREAM=$LD/jt/syslog-stream-$(date +%m%d-%H%M).txt
stream_start() { ( while true; do timeout 7200 ssh -o LogLevel=ERROR -o ServerAliveInterval=10 -o ServerAliveCountMax=3 -o ConnectTimeout=5 user@$H 'echo "=== stream $(date +%T) up $(uptime | sed "s/.*up *//; s/,.*//")"; tail -n 0 -F /var/log/syslog' </dev/null >> $STREAM 2>/dev/null; sleep 5; done ) & SPID=$!; }
stream_stop() { kill $SPID 2>/dev/null; pkill -f "tail -n 0 -F /var/log/syslog" 2>/dev/null; }
trap stream_stop EXIT
boottime() { T=20 lap 'shutdown -r -q' >/dev/null 2>&1; sleep 25; for i in $(seq 1 300); do u=$(timeout 6 ssh -o LogLevel=ERROR -o ConnectTimeout=2 user@$H '~/t15585/systime' </dev/null 2>/dev/null) && [ -n "$u" ] && { echo "boot $1: ssh ready at kernel uptime $((u / 1000000)).$(( (u / 100000) % 10 )) s" >> $OUT; sleep 30; return 0; }; sleep 1; done; echo "boot $1: laptop did not come back; stopping" >> $OUT; exit 1; }
echo "$(date '+%F %T') lapapst4 (kernel log stream: $STREAM)" > $OUT
stream_start
kcheck eaec3364
V=192.168.250.133
vm() { timeout ${T:-900} ssh -o LogLevel=ERROR -o ServerAliveInterval=30 -o ConnectTimeout=8 user@$V "$@" </dev/null; }
W=$LD/apst; PK=haiku-r1~beta6_hrev60072_1418-19-x86_64.hpkg
echo "$(date '+%F %T') lapreset $1" > $OUT
kcheck eaec3364
if [ "$1" = prep ]; then
	timeout 120 scp -q -r -o LogLevel=ERROR $LD/v3 user@$V:t15585/apst/ </dev/null || { echo "copy to VM failed" >> $OUT; exit 1; }
	T=3000 vm '. /boot/system/boot/SetupEnvironment; A=$HOME/t15585/apst; P=src/add-ons/kernel/drivers/disk/nvme; cd ~/t15585/ut/src || exit 1; echo "vm clone changes before: $(git status --short --untracked-files=no | wc -l)"
		for p in slab-dump-object-null inet-ntop-prototypes math-nan-infinity; do git apply $HOME/t15585/$p.patch || exit 1; done
		cp $A/v3/test/nvme_disk.cpp $P/; cp $A/v3/test/libnvme/* $P/libnvme/
		find generated/objects -path "*disk/nvme/*" -type f -exec rm -f {} \;
		(cd generated; jam -q nvme_disk > $A/jam-reset3.log 2>&1); echo "build reset3 errors: $(grep -c "error:" $A/jam-reset3.log), warnings: $(grep -c "warning:" $A/jam-reset3.log)"
		D=$(find generated/objects -path "*disk/nvme/nvme_disk" -type f | head -1); [ -n "$D" ] && cp $D $A/nvme_disk-reset3
		git checkout -q -- .; echo "vm clone changes after: $(git status --short --untracked-files=no | wc -l)"
		cd $A && rm -rf xr && mkdir xr && package extract -C xr orig-haiku.hpkg || exit 1
		echo "reset3 driver $(md5sum nvme_disk-reset3 | cut -c1-8), kernel $(md5sum xr/kernel_x86_64 | cut -c1-8)"
		cp nvme_disk-reset3 xr/add-ons/kernel/boot/nvme_disk && cp nvme_disk-reset3 xr/add-ons/kernel/drivers/disk/nvme_disk
		sed -i "s/^version\tr1~beta6_hrev60072_1418-[0-9]*$/version\tr1~beta6_hrev60072_1418-19/" xr/.PackageInfo
		rm -f '$PK'; package create -C xr '$PK' >/dev/null && echo vm-packaged' >> $OUT 2>&1
	grep -q "^build reset3 errors: 0, warnings: 12" $OUT && grep -q "^vm clone changes after: 0" $OUT && grep -q "kernel eaec3364$" $OUT && tail -1 $OUT | grep -q "^vm-packaged" || { echo "VM build/package failed; stopping" >> $OUT; exit 1; }
	timeout 300 scp -q -o LogLevel=ERROR user@$V:t15585/apst/$PK $W/ </dev/null && timeout 300 scp -q -o LogLevel=ERROR $W/$PK user@$H:t15585/kpkg/ </dev/null || { echo "copy to laptop failed" >> $OUT; exit 1; }
	[ "$(md5sum $W/$PK | cut -c1-8)" = "$(lap "md5sum ~/t15585/kpkg/$PK" | cut -c1-8)" ] || { echo "laptop copy differs" >> $OUT; exit 1; }
	timeout 60 scp -q -o LogLevel=ERROR $LD/kdlcmd.c user@$H:t15585/ </dev/null && lap 'cd ~/t15585 && gcc -o kdlcmd kdlcmd.c && echo "kdlcmd built on laptop"' >> $OUT 2>&1
	grep "^reset3 driver" $OUT | sed 's/,.*//' > $W/reset3-driver.txt
	echo "$(date '+%F %T') prep done: $PK on the laptop, not installed" >> $OUT; exit 0
fi
[ "$1" = test ] || { echo "usage: lapreset.sh prep|test" >> $OUT; exit 1; }
DR=$(sed 's/.* //' $W/reset3-driver.txt)
stream_start
echo "### install the test driver (-19, $DR)" >> $OUT
if [ "$(lap "md5sum /boot/system/add-ons/kernel/drivers/disk/nvme_disk" | cut -c1-8)" = "$DR" ]; then echo "test driver already active" >> $OUT; else pkg $PK; boottime reset3; fi; kcheck eaec3364
[ "$(lap 'md5sum /boot/system/add-ons/kernel/drivers/disk/nvme_disk' | cut -c1-8)" = "$DR" ] || { echo "test driver not active; restoring" >> $OUT; pkg orig-haiku.hpkg; boottime restore; exit 1; }
lap 'grep -a -h "apst disabled for this controller" /var/log/syslog.1 /var/log/syslog | tail -1' >> $OUT
# one round: everything the round needs is read once first, so it runs from memory while the disk is stalled
round() { T=400 lap 'K=$HOME/t15585/kdlcmd; R=/dev/disk/nvme/0/raw; F=$HOME/t15585/rs-fill; for b in dd date sleep sync md5sum ls tail grep; do which $b >/dev/null; done; $K "nvme_stall 0" >/dev/null
		sync; sleep 5; SL=$(wc -l < /var/log/syslog); s=$(date +%s)
		$K "nvme_stall reset"
		if [ '$2' = read ]; then dd if=$R of=/dev/null bs=1048576 count=64 skip='$3' 2>/dev/null; r=$?; else dd if=/dev/urandom of=$F bs=1048576 count=64 2>/dev/null && sync; r=$?; fi
		e=$(( $(date +%s) - s )); $K "nvme_stall 0" >/dev/null
		echo "round '$1' ('$2'): exit $r after $e s"
		tail -n +$((SL + 1)) /var/log/syslog | grep -a "nvme_disk\|libnvme\|PANIC" | grep -av "initial commands" | sed "s/LBA [0-9]* of [0-9]*/LBA n of n/" | sort | uniq -c
		if [ '$2' = write ]; then md5sum < $F > $F.md5; sync; echo "write md5 $(cut -c1-8 $F.md5)"; fi; true' >> $OUT 2>&1 || { echo "$(date '+%T') round $1: no answer (reset failed on real hardware?); stopping, laptop needs a manual power cycle" >> $OUT; exit 1; }
	grep -q "^round $1 ($2): exit 0" $OUT && grep -q "controller reset$" <(sed -n "/^round $1 /,\$p" $OUT) || { echo "round $1: not clean; stopping before the next round" >> $OUT; break_out=1; }; }
break_out=0
round 1 read 4096; [ $break_out = 0 ] && sleep 30 && round 2 read 12288
[ $break_out = 0 ] && sleep 30 && round 3 read 20480
[ $break_out = 0 ] && sleep 30 && round 4 write
[ $break_out = 0 ] && lap 'F=$HOME/t15585/rs-fill; sync; echo "write re-read md5 $(md5sum < $F | cut -c1-8) (expected $(cut -c1-8 $F.md5))"; rm -f $F $F.md5' >> $OUT
echo "### restore the original package" >> $OUT
pkg orig-haiku.hpkg; boottime restore; kcheck eaec3364
lap 'md5sum /boot/system/add-ons/kernel/drivers/disk/nvme_disk | cut -c1-8' >> $OUT
echo "$(date '+%F %T') done" >> $OUT
