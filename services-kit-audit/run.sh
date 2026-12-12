#!/bin/bash
# Run every sktest test for one build: run.sh <arch>   (gcc2, x86, x86_64)
arch=$1
B=~/ska/out-$arch/sktest
case $arch in x86) run="setarch x86" ;; *) run="" ;; esac
t() {
	echo "### $arch: sktest $*"
	$run timeout -s KILL 40 $B "$@"
	echo "(exit $?)"
}
g() {
	echo "### $arch guarded heap: sktest $*"
	$run env LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g timeout -s KILL 40 $B "$@"
	echo "(exit $?)"
}
for x in urlenc longproto authat b64 cookies cookieleak status12; do t $x; done
g longproto
g status12
for x in loop401 referer credredirect chunktrunc securecookie devnull upload uploadlistener; do t $x; done
