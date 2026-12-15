#!/bin/bash
# r13.sh <arch>: build both trees, run the redirect tests then the other ones
cd ~/prw; arch=$1
case $arch in x86) run="setarch x86" ;; *) run="" ;; esac
uname -a
for t in main s13; do bash b13.sh $t $arch || exit 1; done
for x in authredirect fieldredirect authsame redirloop redironce redirftp semleak semleak semleak b64auth emptyvalue early103 movefield chunkcl; do
	for t in main s13; do
		echo "### $arch $t: nstest $x"
		$run timeout -s KILL 60 out-$arch-$t/nstest $x 2>&1 | head -60
		echo "(exit ${PIPESTATUS[0]})"
	done
done
