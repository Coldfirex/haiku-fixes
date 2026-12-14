#!/bin/bash
# build6.sh <vmid>: build registrar, launch_daemon and libbe.so with all three
# fixes on VM 108 (x86_64) or 109 (x86_gcc2 + <x86>libbe) into ~/hl6, pack a
# test haiku package with the registrar and launch_daemon, build apptest.
# The patch is in ~/Desktop/sources/haiku only for the jam run.
ID=$1
C=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/combo
H=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/headless
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
IP=$(grep -o 'user@[0-9.]*' $H/vm$ID.sh | cut -d@ -f2)
case $ID in
108) PA=x86_64; TARGETS="registrar launch_daemon libbe.so"; ARCHS="x86_64";;
109) PA=x86_gcc2; TARGETS="registrar launch_daemon libbe.so '<x86>libbe.so'"; ARCHS="x86_gcc2 x86";;
*) exit 1;; esac
up() { SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0 timeout 30 ssh -o LogLevel=ERROR user@$IP "mkdir -p ~/hl6; cat > ~/hl6/$1" < $C/$1; }
for f in all.diff apptest.cpp apptest.rdef tests.sh; do up $f; done
timeout 3600 sh $H/vm$ID.sh "
cd ~/Desktop/sources/haiku || exit 1
git log -1 --format='tree %h %cd'
test -z \"\$(git status --porcelain src/kits/app src/servers/registrar src/servers/launch)\" || { echo 'dirs not clean, stop'; exit 1; }
patch -p1 < ~/hl6/all.diff || { git checkout -- src/kits/app src/servers/registrar src/servers/launch; exit 1; }
cd generated
. /boot/system/boot/SetupEnvironment
find objects -name Application.o -delete; find objects -name ShutdownProcess.o -delete; find objects -path '*launch*' -name Job.o -delete
for try in 1 2 3; do
	jam -q -j2 $TARGETS > ~/hl6/jam.log 2>&1; jrc=\$?; [ \$jrc = 0 ] && break; echo jam try \$try failed; tail -3 ~/hl6/jam.log
done
echo jam rc=\$jrc; tail -2 ~/hl6/jam.log
echo warnings in patched files: \$(grep 'Application.cpp\|ShutdownProcess.cpp\|Job.cpp' ~/hl6/jam.log | grep -ci 'warning\|error')
(cd .. && git checkout -- src/kits/app src/servers/registrar src/servers/launch && echo dirty after restore: \$(git status --porcelain src/kits/app src/servers/registrar src/servers/launch | wc -l))
[ \$jrc = 0 ] || exit 1
cp objects/haiku/$PA/release/servers/registrar/registrar objects/haiku/$PA/release/servers/launch/launch_daemon ~/hl6/ || exit 1
for a in $ARCHS; do
	mkdir -p ~/hl6/\$a; cp objects/haiku/\$a/release/kits/libbe.so ~/hl6/\$a/ || exit 1
	echo \$a libbe new strings: \$(strings ~/hl6/\$a/libbe.so | grep -c 'could not connect to the app_server')
done
cd ~/hl6
echo registrar GetData refs: \$(nm registrar | grep -c BLaunchRoster7GetData)
md5sum registrar launch_daemon /boot/system/servers/registrar /boot/system/servers/launch_daemon
P=\$(ls /system/packages/haiku-r1*-$PA.hpkg | head -1); echo pkg=\$P
rm -rf c && mkdir c && package extract -C c \$P || exit 1
cp registrar launch_daemon c/servers/
sed -i 's/^version\t\(.*\)-[0-9]*\$/version\t\1-131/' c/.PackageInfo; grep '^version' c/.PackageInfo
package create -C c haiku-hl6.hpkg >/dev/null; echo create=\$?
rm -rf c
rc -o apptest.rsrc apptest.rdef || exit 1
for a in $ARCHS; do
	case \$a in x86) cc='setarch x86 g++';; *) cc=g++;; esac
	\$cc -O1 -o apptest-\$a apptest.cpp -lbe && xres -o apptest-\$a apptest.rsrc && mimeset -f apptest-\$a && echo apptest-\$a built
done
sed -i 's/hlbe/hl6/g' tests.sh
ls -l ~/hl6
"
