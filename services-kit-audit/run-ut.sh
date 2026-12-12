#!/bin/bash
# Run the libnetservices2 unit tests built by build-ut.sh.
# Usage: run-ut.sh x86|x86_64 <tree> [UnitTester arguments]
arch=$1; tree=$2; shift 2
case $arch in x86) run="setarch x86" ;; *) run="" ;; esac
out=~/ska/ut-$arch-$tree
cd $out || exit 1
echo "### $arch $tree: UnitTester ${*:-NetServices2Kit}"
LIBRARY_PATH=$out:$LIBRARY_PATH $run timeout -s KILL 600 ./UnitTester \
	${*:-NetServices2Kit}
echo "(exit $?)"
