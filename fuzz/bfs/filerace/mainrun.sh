# mainrun.sh: VM 109, current main's bfs on the nightly kernel, real scratch disk: plain, then with the 20 fixes: disk-full and filerace
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad; S0=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad; cd $S/bfsidx; O=mainrun.txt; : > $O
V() { timeout ${T:-60} sh $S/v109.sh "$1" 2>&1 | grep -v "post-quantum\|store now\|pq.html"; }
say() { echo "$(date +%T) $*" | tee -a $O; }
T=600 V "checkfs -c /boot 2>&1 | grep -a 'not allocated\|already set\|could be freed\|rror' | tr -s '\t ' ' ' | tr '\n' ','" > boot.ck; say "boot volume after the reset: $(cat boot.ck)"
for f in allmain.diff mainbfs.diff frd.sh fulld.sh bxplain.sh; do cat $f | V "cat > ~/tk/$f"; done
inst() { V "cd ~/tk/src && git checkout -q -- . && git status --porcelain -- src | head -3; patch -p1 < ../mainbfs.diff | grep -c patching; [ $2 = plain ] || patch -p1 < ../allmain.diff | grep -c patching; find src -name '*.rej' | head; rm -f ~/tk/bx.out; (nohup sh ~/tk/bxplain.sh $1 > /dev/null 2>&1 &); echo building $2" | tee -a $O
for i in $(seq 1 60); do sleep 10; V "cat ~/tk/bx.out" | grep -q BXDONE && break; done; V "grep -v Done ~/tk/bx.out; echo warnings \$(grep -c 'warning:' ~/tk/jam-bx.log); sync; sync" | tee -a $O
sh $S0/pve/pve.sh POST /nodes/pve/qemu/109/status/reset > /dev/null; sleep 50; for j in $(seq 1 40); do timeout 15 sh $S/v109.sh true 2>/dev/null && break; sleep 3; done; }
# job <tag> <command> <end pattern>: 3 minutes without an answer = hang, leave the VM as it is for the debugger
job() { V "rm -f ~/tk/job.out; (nohup sh -c '$2' > ~/tk/job.out 2>&1 &)"; dead=0; for i in $(seq 1 360); do sleep 10; o=$(V "echo ALIVE; cat ~/tk/job.out"); echo "$o" | grep -q ALIVE && { dead=0; echo "$o" | grep -v ALIVE > job-$1.txt; } || dead=$((dead+1)); grep -q "$3" job-$1.txt 2>/dev/null && return 0; [ $dead -ge 3 ] && { say "$1: VM 109 DOES NOT ANSWER, left as it is"; exit 1; }; done; say "$1: not finished after an hour"; exit 1; }
for k in "9024 plain" "9025 fixed"; do set -- $k; inst $1 $2; n=$2
for b in 1024 2048; do job $n-full$b "sh ~/tk/fulld.sh $b 12" "FULL-END\|REFUSED\|FAILED\|NOM"; say "$n full bs $b: ok $(grep -c ', ok |' job-$n-full$b.txt) wrong $(grep -c ', WRONG |' job-$n-full$b.txt) $(grep 'filler\|REFUSED\|FAILED\|NOM' job-$n-full$b.txt | head -2 | tr '\n' ' ')"; grep WRONG job-$n-full$b.txt | head -2 | cut -c1-300 | tee -a $O; done
for r in 1 2 3; do job $n-fr$r "sh ~/tk/frd.sh $n$r 90" "remount:\|REFUSED\|NOMOUNT"; say "$(cat job-$n-fr$r.txt)"; done; done; say MAINRUN-DONE
