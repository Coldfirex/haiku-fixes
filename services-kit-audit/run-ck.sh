#!/bin/bash
# Run the CookieTest add-on built by build-ck.sh.
# Usage: run-ck.sh gcc2|x86|x86_64 <name>
# Run after SetupEnvironment (LIBRARY_PATH must hold the system paths).
arch=$1; name=$2
case $arch in x86) run="setarch x86" ;; *) run="" ;; esac
out=~/ska/ck-$arch-$name
cd $out || exit 1
echo "### $arch $name: UnitTester ServicesKitCookies"
LIBRARY_PATH=$out:$LIBRARY_PATH $run timeout -s KILL 120 ./UnitTester \
	ServicesKitCookies
echo "(exit $?)"
