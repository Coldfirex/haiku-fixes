#!/bin/bash
# jde-remote.sh: 10 min; a growing BFS write that holds the journal asks for 512 MB more than there is (test-only bfs), while the low
# resource manager frees directories with preallocated blocks and stress-ng holds all memory but 40 MB.
L=~/jdl.log; D=/boot/home/jdld; exec > $L 2>&1
fr() { sysinfo 2>/dev/null | grep -aoE "[0-9]+ bytes free" | head -1 | awk '{print int($1/1048576)}'; }
echo "bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8) start $(date +%T)"; ls -la ~/nf/tgrow; mkdir -p ~/jdls $D/1; sync; echo "before: $(df /boot | grep "Free Blocks")"
(e=$((SECONDS+600)); n=0; while [ $SECONDS -lt $e ]; do n=$((n+1)); mkdir $D/1/$n; for f in $(seq 1 60); do echo x > $D/1/$n/a_file_with_a_longer_name_$f; done; ls -l $D/* > /dev/null 2>&1; [ $n -gt 20 ] && rm -rf /boot/home/jdld/1/$((n-20)); done; echo "directories $n") & s=$!
~/nf/tgrow /boot/home/jdld/tg 4000 600 & g=$!
stress-ng --hdd 3 --hdd-bytes 256m --dentry 1 -t 600 --temp-path ~/jdls > /dev/null 2>&1 & h=$!
f=$(fr); stress-ng --vm 4 --vm-bytes $((f-40))m --vm-keep --vm-method write64 -t 1800 > ~/jde-vm.log 2>&1 & v=$!
for m in $(seq 1 10); do sleep 60; echo "minute $m $(date +%T) free MB $(fr)"; sync; done
wait $s $g $h; kill $v; wait $v; tail -n 3 ~/jde-vm.log
grep -ah "jdftest\|oom_killer: [^o]\|xoom\|OOM\|out of memory" /var/log/syslog.old /var/log/syslog 2>/dev/null | tail -40
sync; rm -rf /boot/home/jdls /boot/home/jdld; sync; echo "after: $(df /boot | grep "Free Blocks")"; echo JDL-END
