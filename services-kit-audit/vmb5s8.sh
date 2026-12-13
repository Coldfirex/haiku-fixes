#!/bin/bash
# B5 (BUrl IDNA) and S8 (cookie IP domains). Usage: vmb5s8.sh 108|109
cd /c/Users/Alan/AppData/Local/Temp/claude/s/798660485887/scratchpad
S=hf/services-kit-audit; R=ckres/final
case $1 in
	108) h=192.168.250.133; ckarchs="x86_64"; idarchs="x86_64"
		pks="icu/icu74_devel-x86_64.hpkg:icu-x86_64" ;;
	109) h=192.168.250.136; ckarchs="gcc2 x86"; idarchs="gcc2 x86"
		pks="icu/icu74_x86_devel-x86_gcc2.hpkg:icu-x86 icu/icu_devel-57-x86_gcc2.hpkg:icu-gcc2" ;;
esac
E=". /boot/system/boot/SetupEnvironment; export LIBRARY_PATH=\$LIBRARY_PATH:/boot/system/lib; cd ~/ska"
v() { ./vm.sh $h "$E; $1"; }
# files
for f in idnatest.cpp build-idna.sh build-ck.sh run-ck.sh; do
	tr -d '\r' < $S/$f | ./vm.sh $h "cat > ~/ska/$f"
done
for p in $pks; do
	pk=${p%%:*}; icudir=${p#*:}
	./vm.sh $h "cat > ~/ska/icu.hpkg" < $pk
	v "rm -rf ~/ska/$icudir; mkdir -p ~/ska/$icudir && package extract -C ~/ska/$icudir ~/ska/icu.hpkg && find ~/ska/$icudir -name uidna.h"
done > $R/b5-$1-icu.txt 2>&1
for d in b5 s8; do
	./vm.sh $h "rm -rf ~/ska/fx-$d; mkdir -p ~/ska/fx-$d"
	for f in fixdirs/$d/*; do ./vm.sh $h "cat > ~/ska/fx-$d/$(basename $f)" < $f; done
done
./vm.sh $h "rm -rf ~/ska/cktest-s8; mkdir -p ~/ska/cktest-s8"
for f in cktest-s8/*; do ./vm.sh $h "cat > ~/ska/cktest-s8/$(basename $f)" < $f; done
# B5: idnatest, main's Url.cpp (fx-ustock) vs the fix
for a in $idarchs; do
	v "bash build-idna.sh $a ~/ska/fx-ustock/Url.cpp stock"
	v "bash build-idna.sh $a ~/ska/fx-b5/Url.cpp b5"
done > $R/b5-$1-idna.txt 2>&1
# S8: CookieTest with IpAddressDomainTest, main's library vs the fix
for a in $ckarchs; do
	v "CT=~/ska/cktest-s8 bash build-ck.sh $a stock-s8test" > $R/ckbuild3-$a-stock-s8test.txt 2>&1
	v "bash run-ck.sh $a stock-s8test" > $R/ck3-$a-stock-s8test.txt 2>&1
	v "CT=~/ska/cktest-s8 bash build-ck.sh $a s8 fx-s8" > $R/ckbuild3-$a-s8.txt 2>&1
	v "bash run-ck.sh $a s8" > $R/ck3-$a-s8.txt 2>&1
done
echo done
