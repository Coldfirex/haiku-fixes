#!/bin/bash
# #1372 review: in-tree FileTest with EncodedPathTest, main vs the fix.
# Usage: vmft.sh 108|109
cd /c/Users/Alan/AppData/Local/Temp/claude/s/798660485887/scratchpad
S=hf/services-kit-audit; R=ckres/ft; mkdir -p $R
W=file-url-percent-decode; T=src/tests/kits/net/service
case $1 in
	108) h=192.168.250.133; archs="x86_64" ;;
	109) h=192.168.250.136; archs="gcc2 x86" ;;
esac
E=". /boot/system/boot/SetupEnvironment; export LIBRARY_PATH=\$LIBRARY_PATH:/boot/system/lib; cd ~/ska"
v() { ./vm.sh $h "$E; $1"; }
put() { tr -d '\r' < $1 | ./vm.sh $h "cat > $2"; }
for f in build-ft.sh run-ft.sh ftaddon.cpp; do put $S/$f "~/ska/$f"; done
./vm.sh $h "rm -rf ~/ska/fttest ~/ska/fx-b15; mkdir -p ~/ska/fttest ~/ska/fx-b15"
for f in FileTest.cpp FileTest.h TestServer.h; do put $W/$T/$f "~/ska/fttest/$f"; done
put $W/src/kits/network/libnetservices/FileRequest.cpp "~/ska/fx-b15/FileRequest.cpp"
for a in $archs; do
	v "bash build-ft.sh $a main" > $R/build-$a-main.txt 2>&1
	v "bash build-ft.sh $a fix fx-b15" > $R/build-$a-fix.txt 2>&1
	for n in main fix; do v "bash run-ft.sh $a $n" > $R/ft-$a-$n.txt 2>&1; done
done
echo ALLDONE $1
