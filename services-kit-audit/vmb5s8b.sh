#!/bin/bash
# Re-run after fixing build-idna.sh (ICUWrapper.h path) and the S8 header
# (HashString.h). Usage: vmb5s8b.sh 108|109
cd /c/Users/Alan/AppData/Local/Temp/claude/s/798660485887/scratchpad
S=hf/services-kit-audit; R=ckres/final
case $1 in
	108) h=192.168.250.133; archs="x86_64" ;;
	109) h=192.168.250.136; archs="gcc2 x86" ;;
esac
E=". /boot/system/boot/SetupEnvironment; export LIBRARY_PATH=\$LIBRARY_PATH:/boot/system/lib; cd ~/ska"
v() { ./vm.sh $h "$E; $1"; }
tr -d '\r' < $S/build-idna.sh | ./vm.sh $h "cat > ~/ska/build-idna.sh"
./vm.sh $h "cat > ~/ska/fx-s8/NetworkCookieJarPrivate.h" < fixdirs/s8/NetworkCookieJarPrivate.h
for a in $archs; do
	v "bash build-idna.sh $a ~/ska/fx-ustock/Url.cpp stock"
	v "bash build-idna.sh $a ~/ska/fx-b5/Url.cpp b5"
done > $R/b5-$1-idna.txt 2>&1
for a in $archs; do
	v "CT=~/ska/cktest-s8 bash build-ck.sh $a s8 fx-s8" > $R/ckbuild3-$a-s8.txt 2>&1
	v "bash run-ck.sh $a s8" > $R/ck3-$a-s8.txt 2>&1
done
echo done
