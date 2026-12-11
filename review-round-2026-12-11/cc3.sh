#!/bin/bash
# cc3.sh <worktree> <appdir> <file>...: compile the files -c on x86_64 (VM 108) and x86_gcc2 (VM 109, gcc2 + x86),
# with -I for every directory under <appdir> and the private headers of the shared build trees.
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
W=$1; A=$2; shift 2; FILES="$*"
export SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
T=/c/Users/Alan/AppData/Local/Temp/claude/s/924468967290/scratchpad/cc3.tgz
(cd $W && tar czf $T $A) || exit 1
REMOTE='rm -rf ~/cc3 && mkdir -p ~/cc3 && cd ~/cc3 && tar xzf ~/cc3.tgz && rm ~/cc3.tgz
	I=$(find APPDIR -type d | sed "s/^/-I/" | tr "\n" " ")
	for p in app interface kernel media net shared storage support textencoding tracker locale system; do I="$I -IPRIV/$p"; done; I="$I -IPRIV/../os/add-ons/network_settings"
	ra() { if [ "$1" = gcc2 ]; then shift; "$@"; elif [ "$1" = x86 ]; then shift; setarch x86 "$@"; else shift; "$@"; fi; }
	for a in ARCHES; do for f in FILES; do ra $a g++ -c -Wall -Wno-multichar -Wno-unused $I -o /tmp/cc3.o $f > /tmp/cc3.err 2>&1; r=$?
		echo "$a $(basename $f): $( [ $r = 0 ] && echo ok || echo FAILED)"; grep -i "error\|warning" /tmp/cc3.err | grep -v "multi-char" | head -6; done; done'
for side in 108 109; do
	if [ $side = 108 ]; then H=192.168.250.133; PRIV=/boot/home/t15585/allsrc/headers/private; ARCHES=x86_64
	else H=192.168.250.136; PRIV=/boot/home/nltest32/build32/common/headers/private; ARCHES="gcc2 x86"; fi
	scp -q $T user@$H:cc3.tgz </dev/null || { echo "copy to $side failed"; continue; }
	R=${REMOTE//APPDIR/$A}; R=${R//PRIV/$PRIV}; R=${R//ARCHES/$ARCHES}; R=${R//FILES/$FILES}
	timeout 900 ssh -o LogLevel=ERROR user@$H "$R" </dev/null 2>&1 | grep -v "WARN\|vulner\|upgraded"
done
