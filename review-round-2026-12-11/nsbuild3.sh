#!/bin/sh
# nsbuild3.sh: build net_server_resold / net_server_resfix (each + test-pause) from allsrc into ~/ptest; restore.
export LIBRARY_PATH=%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib
cd ~/t15585/allsrc || exit 1
N=src/servers/net; O=generated/objects/haiku/x86_64/release/servers/net/net_server; P=~/ptest
[ -z "$(git status -s $N)" ] || { echo "net dir dirty, stop"; exit 1; }
trap 'cd ~/t15585/allsrc; git checkout -- $N; sleep 2; touch $N/*; echo "tree: $(git status -s $N | wc -l) changed in servers/net"' EXIT
for v in resold resfix; do git checkout -- $N
	git apply ~/nd/$v.diff && git apply ~/nd/test-pause.diff || { echo "$v: apply failed"; exit 1; }
	sleep 2; touch $N/*; jam -q net_server > /tmp/nsb-$v.log 2>&1; echo "$v jam rc $?"; grep -a "error:\|warning:" /tmp/nsb-$v.log | head -3; cp $O $P/net_server_$v
done
md5sum $P/net_server_resold $P/net_server_resfix
