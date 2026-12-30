#!/bin/bash
# attr.sh: does a signal end the fill of a large BFS attribute? Signal after 0.1 s; the whole fill is timed first.
W=~/at; D=$W/d; mkdir -p $D; exec > $W/attr.log 2>&1
echo "kernel $(md5sum < /boot/system/kernel_x86_64 | cut -c1-8)"
one() { echo "== $1"; sync; shift; $W/truncsig "$@"; }
export SIGDELAY=${SIGDELAY:-100}
one "whole fill, no signal" $D 4000 0 0 attr
for r in 1 2 3; do one "large attribute, Ctrl-C, run $r" $D 4000 0 2 attr; done
one "large attribute, SIGTERM" $D 4000 0 15 attr
one "large attribute, kill -9" $D 4000 0 9 attr
one "large attribute, whole fill with a caught 500 us timer" $D 4000 1 0 attr
rm -rf $D; sync; checkfs -c /boot > $W/ck.txt 2>&1; c=$?; tr '\r' '\n' < $W/ck.txt | grep -vE '^ *$|nodes processed'; echo "checkfs exit $c"
echo AT-END
