#!/bin/bash
# sig.sh: does a signal end the fill of a large BFS attribute, and what is left of the attribute? Log: ~/at/sig.log
W=~/at; D=$W/d; mkdir -p $D; exec > $W/sig.log 2>&1
echo "kernel $(cat /boot/system/kernel_x86* | md5sum | cut -c1-8) bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
one() { echo "== $1"; sync; shift; $W/attrsig $D "$@"; }
one "whole fill, no signal" 4000 0 0 0 0
for r in 1 2 3; do one "Ctrl-C after 0.7 s, run $r" 4000 0 2 700 0; done
for r in 1 2; do one "Ctrl-C after 0.2 s, run $r" 4000 0 2 200 0; done
for r in 1 2 3; do one "Ctrl-C after 0.7 s, attribute had 100000 bytes, run $r" 4000 0 2 700 100000; done
one "Ctrl-C after 0.7 s, caught 500 us timer" 4000 1 2 700 0
one "SIGTERM after 0.7 s" 4000 0 15 700 0
for r in 1 2; do one "kill -9 after 0.7 s, run $r" 4000 0 9 700 0; done
one "whole fill, caught 500 us timer, attribute had 100000 bytes" 4000 1 0 0 100000
rm -rf $D; sync; checkfs -c /boot > $W/ck.txt 2>&1; c=$?; tr '\r' '\n' < $W/ck.txt | grep -vE '^ *$|nodes processed'; echo "checkfs exit $c"
echo AT-END
