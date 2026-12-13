cd ~/arch32
g++ -O1 -g -o archtest archtest.cpp -lbe && setarch x86 g++ -O1 -g -o archtest-x86 archtest.cpp -lbe || exit 1
for v in stock fix; do for a in gcc2 x86; do
	P=./archtest; DIR=$HOME/fuzz32/stock/$a; SYS=/boot/system/lib
	[ $v = fix ] && DIR=$HOME/arch32/fix/$a
	[ $a = x86 ] && { P=./archtest-x86; SYS=/boot/system/lib/x86; }
	echo "== $v $a"
	for t in 0 1 2 3 4 5 6 7; do
		N=$(wc -l < /var/log/syslog)
		out=$(LIBRARY_PATH=$DIR:$SYS timeout -s KILL 15 $P $t 2>&1 | grep "PASS\|FAIL")
		sleep 1
		dbg=$(tail -n +$((N+1)) /var/log/syslog | grep "entered the debugger" | sed "s/.*entered the debugger: //" | head -1)
		echo "$t: ${out:-no result} ${dbg:+[debugger: $dbg]}"
		for k in $(ps | grep "^\./archtest" | awk '{print $(NF-3)}'); do kill -9 $k; done
	done
done; done
