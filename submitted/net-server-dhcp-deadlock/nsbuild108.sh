#!/bin/sh
# nsbuild108.sh: build net_server from allsrc as is (main) and with dhcpfix.diff; restore the tree.
export LIBRARY_PATH=%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib
cd ~/t15585/allsrc || exit 1
N=src/servers/net
O=generated/objects/haiku/x86_64/release/servers/net/net_server
[ -z "$(git status -s $N)" ] || { echo "net dir dirty, stop"; exit 1; }
trap 'cd ~/t15585/allsrc; git checkout -- $N; sleep 2; touch $N/*; echo "tree: $(git status -s $N | wc -l) changed in servers/net"' EXIT
jam -q net_server > /tmp/nsb-main.log 2>&1; echo "main jam rc $?"; cp $O ~/ptest/net_server_main
git apply ~/ptest/dhcpfix.diff || exit 1
sleep 2; touch $N/*
jam -q net_server > /tmp/nsb-fix.log 2>&1; echo "fix jam rc $?"; cp $O ~/ptest/net_server_fix
grep -iE "warning|error" /tmp/nsb-fix.log | head
md5sum ~/ptest/net_server_main ~/ptest/net_server_fix
