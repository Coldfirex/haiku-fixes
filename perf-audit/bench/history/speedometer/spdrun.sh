#!/bin/bash
# spdrun.sh <passes> <iterations>: Speedometer 3.1 in WebPositive: own browser settings, no old tabs, fixed window, fresh browser per pass.
# Needs ~/spd/sp (commit 1386415be8fe) and spserve.py. One line per pass; results in ~/spd/res/. The user's WebPositive settings are moved aside and put back.
cd ~/spd || exit 1; N=${1:-5}; IT=${2:-10}; rm -rf res out; mkdir -p res out; S=~/config/settings/WebPositive; U="http://127.0.0.1:8031/?startAutomatically=true&iterationCount=$IT"
team() { ps | awk '/[a]pps\/WebPositive/{print $(NF-3); exit}'; }
quit() { (hey WebPositive quit > /dev/null 2>&1 & H=$!; sleep 8; kill $H 2>/dev/null); for i in 1 2 3 4 5; do [ -z "$(team)" ] && return; sleep 1; done; kill -9 $(team) 2>/dev/null; sleep 3; }
[ -n "$(team)" ] && quit; [ -d ~/spd/settings.user ] || { [ -d $S ] && mv $S ~/spd/settings.user; }
back() { quit; rm -rf $S; [ -d ~/spd/settings.user ] && mv ~/spd/settings.user $S; kill $SRV 2>/dev/null; }; trap back EXIT
kill $(ps | awk '/[s]pserve.py/{print $(NF-3); exit}') 2>/dev/null; sleep 1; python3 spserve.py sp out > serve.log 2>&1 < /dev/null & SRV=$!; sleep 3
echo "kernel $(md5sum /boot/system/kernel_x86* | cut -c1-8) $(uname -v | cut -c1-13) webkit $(ls /system/packages | grep -E '^haikuwebkit(_x86)?-[0-9]' | tr '\n' ' ')"
size() { for w in 3 4 5 6; do t=$(timeout 3 hey WebPositive get Title of Window $w 2>/dev/null | grep result); case "$t" in *"- WebPositive"*) timeout 5 hey WebPositive set Frame of Window $w to "BRect(10,30,1230,790)" > /dev/null 2>&1;; esac; done; }
for p in $(seq 1 $N); do
	rm -f out/*; rm -f $S/Session $S/LoaderPages; sync; sleep 5; /boot/system/apps/WebPositive "$U" > wp.log 2>&1 < /dev/null &
	sleep 4; size; last=; idle=0; t0=$(date +%s)
	while sleep 5; do [ -s out/result.json ] && break; l=$(tail -1 out/log.txt 2>/dev/null); [ "$l" = "$last" ] && idle=$((idle+1)) || idle=0; last=$l
		[ $idle -ge 24 ] && { echo "pass $p: FROZEN after $(( $(date +%s)-t0-120 )) s at: $(grep progress out/log.txt | grep / | tail -1 | cut -c1-90)"; T=$(team)
			(sleep 5; echo threads; sleep 5; for t in $(ps -a 2>/dev/null | awk '/WebPositive .main.|Heap Collector|Heap Helper|curlThread/{for(i=1;i<=NF;i++) if ($i ~ /^[0-9]+$/) {print $i; break}}') $T; do echo "thread $t"; sleep 1; echo stop; sleep 6; echo bt; sleep 12; done; echo quit; sleep 1; echo detach; sleep 2) | timeout 200 Debugger --cli --team $T > res/frozen-p$p.txt 2>&1; break; }; done; sleep 2
	cp out/log.txt res/p$p.log 2>/dev/null; cp out/result.json res/p$p.json 2>/dev/null
	python3 - $p $(( $(date +%s)-t0 )) <<'P'
import json, re, sys
p = sys.argv[1]
try: r = json.load(open("out/result.json"))
except Exception: print("pass", p, "NO RESULT"); sys.exit()
l = open("out/log.txt").read(); s = r["score"]; w = re.findall(r'"w":(\d+),"h":(\d+)', l)
print("pass", p, "score", "%.3f +- %.3f" % (s["mean"], s["delta"]) if s and s["mean"] else "INVALID", "in", sys.argv[2], "s, window at start", w, "errors", l.count(" error "))
P
	quit
done; echo SPD-DONE
