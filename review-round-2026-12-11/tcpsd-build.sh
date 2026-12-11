#!/bin/bash
# Runs on VM 109: build the x86_gcc2 tcp module for tcp shutdown-<v>.diff with the compile and link commands jam -n printed
# (tcp-dry.txt), skipping the host-tool steps (settype/mimeset/setversion), whose tools no longer link in this clone.
v=$1; cd /boot/home/Desktop/sources/haiku || exit 1
git apply ~/abt/tcpsd.diff || { echo "apply failed"; exit 1; }
cd generated
cc() { sed -n '/^gcc-x86 -c "..\/src\/add-ons\/kernel\/network\/protocols\/tcp\/'$1'.cpp"/,/^$/p' ~/abt/tcp-dry.txt | sed "s/[[:space:]]*\\\\[[:space:]]*$//" | tr "\n" " "; }
C="$(cc TCPEndpoint) && $(cc tcp)"
L=$(awk '/^Link objects\/haiku\/x86_gcc2\/release\/add-ons\/kernel\/network\/protocols\/tcp\/tcp *$/ {f=1; next} f && /^$/ {if (s) exit; next} f {s=1; print}' ~/abt/tcp-dry.txt | sed "s/[[:space:]]*\\\\[[:space:]]*$//" | tr "\n" " ")
O=objects/haiku/x86_gcc2/release/add-ons/kernel/network/protocols/tcp/tcp
rm -f $O.o $(dirname $O)/TCPEndpoint.o $O
eval "$C" > ~/abt/tcp-$v-build.log 2>&1 && eval "$L" >> ~/abt/tcp-$v-build.log 2>&1
r=$?; echo "compile+link exit $r"; grep -i "error\|warning" ~/abt/tcp-$v-build.log | head -5
[ $r = 0 ] && cp $O ~/abt/tcp-$v && md5sum ~/abt/tcp-$v | cut -c1-8
cd .. && git checkout -q -- src/add-ons/kernel/network/protocols/tcp/TCPEndpoint.cpp; echo "restored: $(git status --short --untracked-files=no | wc -l) changes"
