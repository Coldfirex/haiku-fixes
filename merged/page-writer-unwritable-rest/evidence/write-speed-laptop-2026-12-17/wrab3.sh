#!/bin/bash
# wrab3.sh: laptop: write speed without / with page-writer-unwritable-rest, both with alan-be's logging NVMe driver (md5 $3); boots base fix fix base base fix, then stock 2732 back
# args: kernel md5 base, kernel md5 fix, driver md5 (8 digits each)
P=/c/Users/Alan/AppData/Local/Temp/claude/s/113777346972/scratchpad; cd $P; export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0; H=user@LAPTOP
V="timeout 2400 ssh -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=15 -o ServerAliveCountMax=8 $H"; D=$3; N=/boot/system/add-ons/kernel/drivers/disk/nvme_disk; T=; mkdir -p laplogs wr3
[ ${#1} = 8 ] && [ ${#2} = 8 ] && [ ${#3} = 8 ] || { echo "md5s missing"; exit 1; }
live() { [ -n "$T" ] && kill $T 2>/dev/null; ssh -o LogLevel=ERROR -o ServerAliveInterval=60 -o ServerAliveCountMax=15 $H 'tail -n +1 -f /var/log/syslog' > laplogs/live-$1.log 2>/dev/null < /dev/null & T=$!; }
bad() { echo "$(date +%T) $1; log stays open 9 more minutes"; sleep 540; grep -aE "DIAG|timed out|PANIC" laplogs/live-$n.log | grep -avE "DIAG (health|attach)" | tail -40; kill $T 2>/dev/null; echo "WRAB3-STOPPED, stock NOT restored"; exit 1; }
up() { local i; for i in $(seq 1 40); do sleep 8; [ "$(timeout 25 ssh -o LogLevel=ERROR -o ConnectTimeout=10 $H 'echo up' 2>/dev/null)" = up ] && { sleep 30; return 0; }; done; echo "LAPTOP NOT BACK"; kill $T 2>/dev/null; exit 1; }
sw() { $V "cd ~/wrpk && pkgman install -y $* 2>&1 | grep -iE 'grade|problem|requires|fail'; sync; ls /boot/system/packages | grep -E '^haiku(_devel)?-r1'"; $V 'shutdown -r -q > /dev/null 2>&1 &' ; sleep 30; up
	[ "$($V 'md5sum < /boot/system/kernel_x86_64 | cut -c1-8')" = "$K" ] || { echo "WRONG KERNEL"; exit 1; }; $V uptime; }
$V '[ ! -e ~/wrpk ] && mkdir ~/wrpk' || { echo "~/wrpk is there already"; exit 1; }
[ "$($V "md5sum < $N | cut -c1-8")" = "$D" ] || { echo "WRONG DRIVER at the start"; exit 1; }; $V "cp $N ~/wrpk/nvme_disk"
for f in pkgs/haiku-wr-base.hpkg pkgs/haiku-wr-fix.hpkg stock/haiku-2732.hpkg stock/haiku_devel-2732.hpkg; do $V "cat > ~/wrpk/$(basename $f)" < $f; [ "$($V "md5sum < ~/wrpk/$(basename $f)" | cut -c1-32)" = "$(md5sum < $f | cut -c1-32)" ] || { echo "COPY MISMATCH $f"; exit 1; }; done
tr -d '\r' < wr-remote3.sh | $V 'cat > ~/wrpk/wr-remote.sh'
$V 'bash -s' <<'REMOTE' || { echo "REPACK FAILED"; exit 1; }
cd ~/wrpk; n=93
for b in base fix; do rm -rf k; mkdir k && package extract -C k haiku-wr-$b.hpkg || exit 1; t=k/add-ons/kernel/drivers/disk/nvme_disk; [ -f $t ] && [ ! -L $t ] || exit 1
	chmod u+w $t; cp nvme_disk $t || exit 1; sed -i "/^version/s/2914-8[34]/2914-$n/" k/.PackageInfo; grep -q "2914-$n" k/.PackageInfo || exit 1; n=$((n+1))
	package create -C k haiku-d-$b.hpkg > /dev/null || exit 1; echo "packed $b kernel $(md5sum < k/kernel_x86_64 | cut -c1-8) driver $(md5sum < $t | cut -c1-8)"; done; rm -rf k; sync
REMOTE
sleep 120; echo "first restart $(date +%T)"
$V "pkgman uninstall -y haiku_devel 2>&1 | grep -iE 'uninstall|problem' | head -3"
n=0; for k in base fix fix base base fix; do n=$((n+1)); [ $k = base ] && K=$1 || K=$2
	sw haiku-d-$k.hpkg; [ "$($V "md5sum < $N | cut -c1-8")" = "$D" ] || { echo "WRONG DRIVER"; exit 1; }; live $n
	[ $n = 1 ] && { $V "bash ~/wrpk/wr-remote.sh trial 1" | tee wr3/trial.txt; grep -q "== end trial errors new: 0" wr3/trial.txt || bad "TRIAL NOT CLEAN"; }
	$V "bash ~/wrpk/wr-remote.sh $k$n 3" | tee wr3/$k$n.txt; grep -q "== end $k$n errors new: 0" wr3/$k$n.txt || bad "RUN $k$n NOT CLEAN"; done
kill $T 2>/dev/null; K=$(cut -c1-8 stock/kernel.md5); sw haiku-2732.hpkg haiku_devel-2732.hpkg
$V 'checkfs -c /boot > /var/shared_memory/ck.txt 2>&1; echo "checkfs exit $?"; tr "\r" "\n" < /var/shared_memory/ck.txt | grep -vE "^ *$|nodes processed"; rm -r ~/wrpk; rm -rf ~/wrtest; uname -v; strings '$N' | grep -c DIAG'; echo WRAB3-DONE
