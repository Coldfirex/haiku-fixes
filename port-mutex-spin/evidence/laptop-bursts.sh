#!/bin/bash
# soak-burst.sh BURSTS: the G6 VM load mix in 60 s bursts with cooling pauses; burst cut at 90 C, everything ended within 5 C of a limit
cd ~/at || exit 1; exec > ~/at/soak.log 2>&1; mkdir -p st; W=
read1() { local f o; for f in /dev/power/acpi_thermal/[0-9] /dev/power/intel_cpu_thermal/0 /dev/power/pch_thermal/0; do
	o=$(timeout 5 head -c 600 $f | tr -d '\0' | awk '/Critical Temp/ { c = $3 } /Current Temp/ { t = $3 } END { if (t != "" && c != "") printf "%s/%s", t, c }'); echo -n "$(echo $f | sed 's,/dev/power/,,')=${o:-none} "; done; }
cputemp() { echo "$1" | grep -o 'intel_cpu_thermal/0=[0-9]*' | sed 's/.*=//'; }
endload() { local k; kill -INT $W 2>/dev/null; for k in $(seq 1 20); do kill -0 $W 2>/dev/null || return; sleep 1; done; kill -TERM $W; sleep 5; }
finish() { echo "STOP $1"; echo "bursts $full full, $cut cut short, $fail failed, highest processor temperature $max"; echo "left running: $(ps | grep -c '[s]tress-ng')"; rm -rf st; sync; echo AT-END; exit 0; }
full=0; cut=0; fail=0; max=0; bad=0; echo "== kernel $(uname -v), $(sysinfo -cpu | grep -c 'CPU #') CPUs"
r=$(read1); echo "idle $r"; [ "$(echo "$r" | grep -o '=[0-9.]*/[0-9.]*' | wc -l)" -ge 8 ] || finish "sensors not readable"
for b in $(seq 1 $1); do
	echo "== burst $b $(date +%T)"; c=no
	stress-ng --temp-path ~/at/st --fork 2 --vfork 1 --pthread 2 --mutex 2 --sem 1 --mmap 1 --vm 1 --vm-bytes 12% --dentry 1 --dir 1 --poll 2 --verify -t 60 > load.txt 2>&1 & W=$!
	s=$(date +%s)
	while kill -0 $W 2>/dev/null; do
		r=$(read1); t=$(cputemp "$r"); [ "${t:-0}" -gt $max ] && max=$t; echo "$(date +%T) load $r"; sync
		[ -n "$t" ] && bad=0 || bad=$((bad+1))
		hot=$(echo "$r" | tr ' ' '\n' | awk -F'[=/]' 'NF >= 4 && $NF + 0 > 0 && $(NF - 1) + 5 >= $NF + 0 { print $0 }' | tr '\n' ' ')
		[ -n "$hot" ] && { endload; finish "near limit: $hot"; }
		[ $bad -ge 3 ] && { endload; finish "sensors not readable"; }
		[ $(( $(date +%s) - s )) -gt 150 ] && { endload; finish "the load did not end"; }
		[ "${t:-0}" -ge 90 ] && { c=yes; endload; break; }; sleep 2
	done
	wait $W; x=$?; grep -E "passed:|failed:|fail:|completed" load.txt | cut -c1-170; echo "stress-ng exit $x, cut $c"
	if [ $c = yes ]; then cut=$((cut+1)); elif [ $x = 0 ]; then full=$((full+1)); else fail=$((fail+1)); cat load.txt | tail -n 20; fi
	for k in $(seq 1 30); do sleep 4; r=$(read1); t=$(cputemp "$r"); [ "${t:-99}" -le 65 ] && break; done; echo "$(date +%T) pause end $r"
done
finish "all bursts done"
