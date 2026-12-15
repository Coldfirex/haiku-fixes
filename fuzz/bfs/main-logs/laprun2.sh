# laprun.sh: laptop (XPS 15 9560, x86_64), USB disk Seagate 0bc2:ab26: nightly bfs, then current main's bfs + 20 fixes
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad; cd $S/bfsidx; O=laprun2.txt; : > $O
L() { timeout ${T:-60} sh $S/lap.sh "$1" 2>&1 | grep -v "post-quantum\|store now\|pq.html"; }
say() { echo "$(date +%T) $*" | tee -a $O; }
wait_for() { dead=0; for i in $(seq 1 400); do sleep 15; o=$(L "echo ALIVE; cat $1"); if echo "$o" | grep -q ALIVE; then dead=0; echo "$o" | grep -v ALIVE > lap-$3.txt; else dead=$((dead+1)); fi; grep -q "$2" lap-$3.txt 2>/dev/null && return 0; [ $dead -ge 5 ] && { say "$3: LAPTOP DOES NOT ANSWER"; exit 1; }; done; say "$3 timeout"; exit 1; }
ss() { L "rm -f ~/bfshw/ss.out; (nohup env SS_SEED=$4 $5 sh ~/bfshw/sstress-usb.sh $2 6 10000 $3 > /dev/null 2>&1 &)"; wait_for '~/bfshw/ss.out' "DONE$\|REFUSED\|mkfs failed\|mount failed" $1; say "$1 bs $2: $(head -1 lap-$1.txt | grep -o 'bfs .*') $(grep -c 'verify.* 0 bad' lap-$1.txt) of $3 clean"; grep "PROBLEM\|  bad\|FAILED\|REFUSED\|s failed$\|mount failed$" lap-$1.txt | head -5 | cut -c1-200 | tee -a $O; }
fr() { L "rm -f ~/bfshw/fr.out; (nohup sh ~/bfshw/frd-usb.sh $1 90 > ~/bfshw/fr.out 2>&1 &)"; wait_for '~/bfshw/fr.out' "remount:\|REFUSED\|NOMOUNT" $1; say "$(cat lap-$1.txt)"; }
act() { b=$(L 'md5sum /boot/system/add-ons/kernel/file_systems/bfs' | cut -c1-8); [ "$b" = $1 ] || { say "wrong bfs active: $b, want $1"; exit 1; }; }
act 17ece6c3; ss fixed-small 1024 60 0 SS_MAX=1500000; fr fixed-fr1; fr fixed-fr2; fr fixed-fr3
ss fixed-2k 2048 30 41000 SS_CHECK=1; ss fixed-1k 1024 30 42000 SS_CHECK=1; ss fixed-4k 4096 30 43000 SS_CHECK=1
L 'pkgman install -y ~/perf/pkg/haiku-r1~beta6_hrev60072_2732-1-x86_64.hpkg 2>&1 | tail -n 2; sync; (shutdown -r > /dev/null 2>&1 &)' | tee -a $O; sleep 60; for j in $(seq 1 60); do timeout 15 sh $S/lap.sh true 2>/dev/null && break; sleep 5; done
say "rebooted: $(L 'uptime; md5sum /boot/system/add-ons/kernel/file_systems/bfs /boot/system/kernel_x86_64 | cut -c1-8; ls /system/packages/haiku-r1*' | tr '\n' ' ')"
act e4be21fa; ss nightly-small 1024 60 0 SS_MAX=1500000; fr nightly-fr1; fr nightly-fr2; say LAPRUN-DONE
