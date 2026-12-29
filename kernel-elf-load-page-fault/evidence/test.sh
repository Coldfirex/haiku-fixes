#!/bin/bash
# starting programs while single page faults fail (kernel test hook: a program named elffail-<n> gets no memory for its fault n).
# With "base" the kernel is expected to crash at the first fault that isn't handled.
W=~/bcx; L=$W/bcx.log; exec > $L 2>&1; bad=0; cd $W; rm -rf ef; mkdir ef
F() { echo "FAIL $*"; bad=$((bad+1)); }; P() { echo "PASS $*"; }
boot() { cat /var/log/syslog.old /var/log/syslog 2>/dev/null | awk '/Welcome to kernel debugger output/{n=0} {a[n++]=$0} END{for(i=0;i<n;i++)print a[i]}'; }
used() { sysinfo -mem 2>/dev/null | grep -i "bytes" | head -1; }
mkdir -p ~/config/settings/system/debug_server; echo "default_action kill" > ~/config/settings/system/debug_server/settings
[ -x ./elfrun ] || F "no elfrun"; T=$(which true); [ -f "$T" ] || F "no true"
cp $T ef/elffail-0; echo "RUN list"; ./elfrun load $W/ef/elffail-0; sleep 3; boot | grep -a "ELFTEST elffail-0 " | sed 's/.*ELFTEST/ELFTEST/' > list.txt
n=$(wc -l < list.txt); [ $n -gt 5 ] && P "faults counted: $n" || F "faults counted: $n"; cat list.txt | head -150; sync
for i in $(seq 1 $n); do cp $T ef/elffail-$i; done; sync; sleep 2; started=0; refused=0
for i in $(seq 1 $n); do echo "RUN fault $i"; r=$(./elfrun load $W/ef/elffail-$i 2>&1); r2=$( (./ef/elffail-$i) > /dev/null 2>&1; echo $?); echo "fault $i: $r; from the shell: exit $r2"; done
sleep 3; m=0; for i in $(seq 1 $n); do boot | grep -aq "ELFTEST elffail-$i fault $i " && m=$((m+1)); done; [ $m = $n ] && P "every fault failed once: $m of $n" || F "faults that really failed: $m of $n"
./elfrun load $T | grep -q "No error, result 0" && P "programs still start" || F "programs do not start any more"
u0=$(used); echo "memory before: $u0"; c=0; e=$((SECONDS+400)); for k in $(seq 1 40); do for i in $(seq 1 15); do [ $i -le $n ] && [ $SECONDS -lt $e ] && { ./elfrun load $W/ef/elffail-$i > /dev/null 2>&1; c=$((c+1)); }; done; done; sleep 5; echo "memory after $c failed starts: $(used)"
echo "RUN speed"; if [ "$1" = fix ]; then cp $T ef/elfold; cp $T ef/elfnew; ./elfrun speed $W/ef/elfold $W/ef/elfnew 12 150 || F speed; fi
echo "panics $(boot | grep -aciE 'PANIC|ASSERT F')"; rm -rf ef; sync; echo "BCX-END bad $bad"
