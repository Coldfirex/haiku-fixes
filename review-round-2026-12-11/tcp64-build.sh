#!/bin/bash
# Runs on VM 108: build the x86_64 tcp module with the fix into ~/tcp64, using the compile and link
# commands jam -n prints for the shared tree ~/t15585/allsrc, with sources and outputs redirected to
# ~/tcp64 so the shared tree is only read.
A=~/t15585/allsrc; T=~/tcp64; R=src/add-ons/kernel/network/protocols/tcp
OBJ=objects/haiku/x86_64/release/add-ons/kernel/network/protocols/tcp
rm -rf $T; mkdir -p $T/src $T/obj
cp -r $A/$R/. $T/src/ && cd $T/src && patch -p7 -s < ~/tcpsd.diff || { echo "patch failed"; exit 1; }
cd $A/generated || exit 1
jam -n -a tcp > $T/dry.txt 2>&1 || { echo "jam -n failed"; tail -3 $T/dry.txt; exit 1; }
cc() { sed -n '/^[^ ]*gcc[^ ]* -c "..\/src\/add-ons\/kernel\/network\/protocols\/tcp\/'$1'.cpp"/,/^$/p' $T/dry.txt \
	| sed "s/[[:space:]]*\\\\[[:space:]]*$//" | tr "\n" " " \
	| sed "s#\"../$R/$1.cpp\"#\"$T/src/$1.cpp\"#; s#\"$OBJ/$1.o\"#\"$T/obj/$1.o\"#; s#-I\"../$R\"#-I\"$T/src\"#g"; }
L=$(awk '/^Link objects\/haiku\/x86_64\/release\/add-ons\/kernel\/network\/protocols\/tcp\/tcp *$/ {f=1; next} f && /^$/ {if (s) exit; next} f {s=1; print}' $T/dry.txt \
	| sed "s/[[:space:]]*\\\\[[:space:]]*$//" | tr "\n" " " \
	| sed "s#\"$OBJ/tcp\"#\"$T/tcp\"#g; s#$OBJ/TCPEndpoint\.o#$T/obj/TCPEndpoint.o#; s#$OBJ/tcp\.o#$T/obj/tcp.o#")
for f in TCPEndpoint tcp; do
	C=$(cc $f); [ -n "$C" ] || { echo "no compile command for $f"; exit 1; }
	echo "$C" | grep -q "$T/obj/$f.o" || { echo "output not redirected for $f"; exit 1; }
	eval "$C" >> $T/build.log 2>&1 || { echo "compile $f failed"; grep -i error $T/build.log | head -5; exit 1; }
done
echo "$L" | grep -q "$T/tcp" || { echo "link output not redirected"; exit 1; }
eval "$L" >> $T/build.log 2>&1 || { echo "link failed"; grep -i error $T/build.log | head -5; exit 1; }
md5sum $T/tcp | cut -c1-8; cd $A && echo "shared tree changes: $(git status --short --untracked-files=no | wc -l)"
