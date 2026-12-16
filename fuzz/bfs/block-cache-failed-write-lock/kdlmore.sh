# kdlmore.sh: in the kernel debugger: stack of the hanging unmount, its condition variable, and all block caches
kd() { kread 66060288 1500000 | sed 's/\x1b\[[0-9;]*m//g' | tr -d '\r'; }
more_kdl() {
	w=$(kd | grep -a "waiting  .* unmount" | tail -1); t=$(echo "$w" | awk '{print $2}'); a=$(echo "$w" | sed -n 's/.*cvar:[a-z ]*\(0x[0-9a-f]*\).*/\1/p'); say "unmount: thread $t, $a"
	[ -n "$t" ] && line "bt $t"; [ -n "$a" ] && line "cvar $a"; line "block_caches"; sleep 2
	for c in $(kd | awk '/Block caches:/{n="";p=1;next} p&&/^ *0xffffffff[0-9a-f]+ *$/{n=n" "$1;next} {p=0} END{print n}'); do line "block_cache $c"; done; sleep 2; }
