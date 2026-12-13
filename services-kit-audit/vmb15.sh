#!/bin/bash
# B15: sktest fileurl on percent-encoded file: URLs, main vs the fix.
# Usage: vmb15.sh 108|109
cd /c/Users/Alan/AppData/Local/Temp/claude/s/798660485887/scratchpad
R=ckres/final
case $1 in
	108) h=192.168.250.133; archs="x86_64" ;;
	109) h=192.168.250.136; archs="gcc2 x86" ;;
esac
E=". /boot/system/boot/SetupEnvironment; export LIBRARY_PATH=\$LIBRARY_PATH:/boot/system/lib; cd ~/ska"
v() { ./vm.sh $h "$E; $1"; }
./vm.sh $h "rm -rf ~/ska/fx-b15; mkdir -p ~/ska/fx-b15"
./vm.sh $h "cat > ~/ska/fx-b15/FileRequest.cpp" < fixdirs/b15/FileRequest.cpp
v "rm -rf /tmp/b15; mkdir -p '/tmp/b15/sub dir'; echo hello > '/tmp/b15/My File.txt'; echo plus > '/tmp/b15/a+b.txt'; echo pct > '/tmp/b15/50%.txt'; echo plain > /tmp/b15/plain.txt; echo x > /tmp/b15/x; echo in > '/tmp/b15/sub dir/in.txt'; ls -la /tmp/b15"
urls="file:///tmp/b15/plain.txt file:///tmp/b15/My%20File.txt file:///tmp/b15/a+b.txt file:///tmp/b15/50%25.txt file:///tmp/b15/sub%20dir/ file:///tmp/b15/x%00.txt file:///tmp/b15/missing%20file.txt"
for a in $archs; do
	case $a in x86) r="setarch x86" ;; *) r="" ;; esac
	v "bash build.sh $a" > $R/build-b15-$a-stock.txt 2>&1
	v "FIX=~/ska/fx-b15 bash build.sh $a" > $R/build-b15-$a-fix.txt 2>&1
	for o in out-$a out-$a-fx-b15; do
		echo "### $a $o: sktest fileurl"
		for u in $urls; do v "$r timeout -s KILL 30 ~/ska/$o/sktest fileurl '$u'"; done
	done
done > $R/b15-$1.txt 2>&1
echo done
