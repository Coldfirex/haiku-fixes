#!/bin/bash
# mpcrash.sh <runs> <build>...: per build and file, play, switch to video track 1 and back, quit; count the
# debug_server "entered the debugger" lines that each run adds to /var/log/syslog (crashes during quit included).
RUNS=$1; shift
for b in "$@"; do for f in smallimg bigimg green2 twovideo; do
	crashes=0; what=""
	for r in $(seq $RUNS); do
		before=$(grep -a -c "entered the debugger" /var/log/syslog)
		bash ~/mpshot.sh $b $f.mkv 10001 10000 > /dev/null 2>&1
		sleep 2
		n=$(( $(grep -a -c "entered the debugger" /var/log/syslog) - before ))
		if [ $n -gt 0 ]; then crashes=$((crashes+1)); what="$what [$(grep -a "entered the debugger" /var/log/syslog | tail -1 | sed 's/.*debugger: //' | cut -c1-40)]"; fi
	done
	echo "$b $f: crashed in $crashes of $RUNS runs$what"
done; done
