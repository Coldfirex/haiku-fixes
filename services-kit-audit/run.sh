#!/bin/bash
# Run every sktest test for one build: run.sh <arch>   (gcc2, x86, x86_64)
arch=$1
B=~/ska/out-$arch${2:+-$2}/sktest
# run.sh <arch> [fix name]: the build made with FIX=~/ska/<fix name>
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
for x in urlenc longproto authat b64 cookies cookieleak cookieassign cookieemptypath status12; do t $x; done
g longproto
g status12
g cookies
for x in loop401 referer credredirect credsame authscope chunktrunc chunkok securecookie devnull upload uploadlistener uploadbig uploadbiglistener notfound; do t $x; done
# B14: file: URLs (each its own process: an abort ends only that run)
mkdir -p /tmp/sktest-dir && echo a > /tmp/sktest-dir/a && echo b > /tmp/sktest-dir/b
mkfifo /tmp/sktest-fifo 2>/dev/null
echo hello > /tmp/sktest-file
for u in file:///dev/null file:///dev/zero file:///tmp/sktest-fifo file:///tmp/sktest-dir file:///tmp/sktest-file file:///tmp/sktest-missing; do t fileurl $u; done
