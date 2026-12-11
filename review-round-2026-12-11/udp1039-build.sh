#!/bin/bash
# Runs on VM 109: build the x86_gcc2 udp module for 1039-<v>.diff with the compile and link commands jam -n printed
# (udp-dry.txt), skipping the host-tool steps (settype/mimeset/setversion), whose tools no longer link in this clone.
v=$1; cd /boot/home/Desktop/sources/haiku || exit 1
git apply ~/abt/1039-$v.diff || { echo "apply failed"; exit 1; }
cd generated
C=$(sed -n '/^gcc-x86 -c "..\/src\/add-ons\/kernel\/network\/protocols\/udp\/udp.cpp"/,/^$/p' ~/abt/udp-dry.txt | sed "s/[[:space:]]*\\\\[[:space:]]*$//" | tr "\n" " ")
L=$(awk '/^Link objects\/haiku\/x86_gcc2\/release\/add-ons\/kernel\/network\/protocols\/udp\/udp *$/ {f=1; next} f && /^$/ {if (s) exit; next} f {s=1; print}' ~/abt/udp-dry.txt | sed "s/[[:space:]]*\\\\[[:space:]]*$//" | tr "\n" " ")
O=objects/haiku/x86_gcc2/release/add-ons/kernel/network/protocols/udp/udp
rm -f $O.o $O
eval "$C" > ~/abt/udp-$v-build.log 2>&1 && eval "$L" >> ~/abt/udp-$v-build.log 2>&1
r=$?; echo "compile+link exit $r"; grep -i "error\|warning" ~/abt/udp-$v-build.log | head -5
[ $r = 0 ] && cp $O ~/abt/udp-$v && md5sum ~/abt/udp-$v | cut -c1-8
cd .. && git checkout -q -- src/add-ons/kernel/network/protocols/udp/udp.cpp; echo "restored: $(git status --short --untracked-files=no | wc -l) changes"
