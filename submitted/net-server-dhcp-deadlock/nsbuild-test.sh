#!/bin/sh
# nsbuild-test.sh: build the test-only net_server variants from allsrc into ~/ptest; restore the tree.
export LIBRARY_PATH=%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib
cd ~/t15585/allsrc || exit 1
N=src/servers/net; O=generated/objects/haiku/x86_64/release/servers/net/net_server; P=~/ptest
[ -z "$(git status -s $N)" ] || { echo "net dir dirty, stop"; exit 1; }
trap 'cd ~/t15585/allsrc; git checkout -- $N; sleep 2; touch $N/*; echo "tree: $(git status -s $N | wc -l) changed in servers/net"' EXIT
b() { name=$1; shift; git checkout -- $N
	for d in "$@"; do case $d in -*) git apply -R $P/${d#-}.diff;; *) git apply $P/$d.diff;; esac || { echo "$name: apply $d failed"; exit 1; }; done
	sleep 2; touch $N/*; jam -q net_server > /tmp/nsb-$name.log 2>&1; echo "$name jam rc $?"; cp $O $P/net_server_$name; }
b failmain test-fail
b failfix fix test-log test-fail
b dropfix fix test-log test-pause
b dropnocheck fix -fix-netserver test-pause
md5sum $P/net_server_failmain $P/net_server_failfix $P/net_server_dropfix $P/net_server_dropnocheck
