#!/bin/bash
cd ~/nltest || exit 1
H=~/t15585/allsrc
g++ -O0 -g -Wno-multichar -o nltest2 nltest2.cpp -lbnetapi -lnetwork -lbe 2>&1 | grep -v warning | head
run() { echo "### $*"; timeout -s KILL 30 "$@"; echo "(exit $?)"; }
run ./nltest2 netbuf-bytes
run ./nltest2 unflatten32
run ./nltest2 v6
run ./nltest2 stale
run ./nltest linkparse 116
run ./nltest linkparse 117
for s in 16384 32768 49152 65536; do run ./nltest sockmsg $s; done
echo "### sockmsg 1048576 with SIGPIPE shown"
timeout -s KILL 30 ./nltest sockmsg 1048576; r=$?; echo "(exit $r = signal $((r-128)); kill -l: $(kill -l $((r-128))))"
