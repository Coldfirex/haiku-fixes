#!/bin/bash
# build7.sh <vmid>: build the registrar with #1362 + the stale GUI context fix
# (both.diff) into ~/sdfix, pack a test haiku package with it, build bt.
# The patch is in ~/Desktop/sources/haiku only for the jam run.
ID=$1
D=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/sdhang
H=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/headless
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
IP=$(grep -o 'user@[0-9.]*' $H/vm$ID.sh | cut -d@ -f2)
case $ID in 108) PA=x86_64;; 109) PA=x86_gcc2;; *) exit 1;; esac
up() { SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0 timeout 30 ssh -o LogLevel=ERROR user@$IP "mkdir -p ~/$2; cat > ~/$2/$1" < $D/$1; }
up both.diff sdfix; up bt.cpp sdbt
timeout 3600 sh $H/vm$ID.sh "
export LIBRARY_PATH=\$LIBRARY_PATH:/boot/system/lib
cd ~/Desktop/sources/haiku || exit 1
git log -1 --format='tree %h %cd'
test -z \"\$(git status --porcelain src/servers/registrar)\" || { echo 'dir not clean, stop'; exit 1; }
patch -p1 < ~/sdfix/both.diff || { git checkout -- src/servers/registrar; exit 1; }
cd generated
. /boot/system/boot/SetupEnvironment
find objects -name ShutdownProcess.o -delete
for try in 1 2 3; do
	jam -q -j2 registrar > ~/sdfix/jam.log 2>&1; jrc=\$?; [ \$jrc = 0 ] && break; echo jam try \$try failed; tail -3 ~/sdfix/jam.log
done
echo jam rc=\$jrc; tail -2 ~/sdfix/jam.log
echo warnings in patched file: \$(grep 'ShutdownProcess.cpp' ~/sdfix/jam.log | grep -ci 'warning\|error')
(cd .. && git checkout -- src/servers/registrar && echo dirty after restore: \$(git status --porcelain | wc -l))
[ \$jrc = 0 ] || exit 1
cp objects/haiku/$PA/release/servers/registrar/registrar ~/sdfix/ || exit 1
cd ~/sdfix
echo registrar GetData refs: \$(nm registrar | grep -c 'GetData.*BLaunchRoster\|BLaunchRoster.*GetData')
md5sum registrar /boot/system/servers/registrar
P=\$(ls /system/packages/haiku-r1*-$PA.hpkg | head -1); echo pkg=\$P
rm -rf c && mkdir c && package extract -C c \$P || exit 1
cp registrar c/servers/
sed -i 's/^version\t\(.*\)-[0-9]*\$/version\t\1-131/' c/.PackageInfo; grep '^version' c/.PackageInfo
package create -C c haiku-sdfix.hpkg >/dev/null; echo create=\$?
rm -rf c
cd ~/sdbt && g++ -O1 -o bt bt.cpp -I\$HOME/Desktop/sources/haiku/headers/private/debug -ldebug && echo bt built
ls -l ~/sdfix ~/sdbt
"
