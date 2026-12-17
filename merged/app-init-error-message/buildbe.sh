#!/bin/bash
# buildbe.sh <vmid>: build libbe.so with the BApplication fix on VM 108
# (x86_64) or 109 (x86_gcc2 primary + x86 secondary) into ~/hlbe, plus
# apptest for each architecture. The patch is in ~/Desktop/sources/haiku
# only for the jam run.
ID=$1
A=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/appinit
H=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/headless
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
IP=$(grep -o 'user@[0-9.]*' $H/vm$ID.sh | cut -d@ -f2)
case $ID in 108) TARGETS="libbe.so"; ARCHS="x86_64";; 109) TARGETS="libbe.so '<x86>libbe.so'"; ARCHS="x86_gcc2 x86";; *) exit 1;; esac
up() { SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0 timeout 30 ssh -o LogLevel=ERROR user@$IP "mkdir -p ~/hlbe; cat > ~/hlbe/$1" < $A/$1; }
for f in fix.diff apptest.cpp apptest.rdef; do up $f; done
timeout 3600 sh $H/vm$ID.sh "
cd ~/Desktop/sources/haiku || exit 1
git log -1 --format='tree %h %cd'
test -z \"\$(git status --porcelain src/kits/app)\" || { echo 'app dir not clean, stop'; exit 1; }
patch -p1 < ~/hlbe/fix.diff || exit 1
cd generated
. /boot/system/boot/SetupEnvironment
find objects -name Application.o -delete
for try in 1 2 3; do
	jam -q -j2 $TARGETS > ~/hlbe/jam.log 2>&1; jrc=\$?; [ \$jrc = 0 ] && break; echo jam try \$try failed; tail -3 ~/hlbe/jam.log
done
echo jam rc=\$jrc; tail -2 ~/hlbe/jam.log
grep 'Application.cpp' ~/hlbe/jam.log | grep -ci 'warning\|error'
(cd .. && git checkout -- src/kits/app/Application.cpp && git status --porcelain src/kits/app | wc -l)
for a in $ARCHS; do
	mkdir -p ~/hlbe/\$a
	cp objects/haiku/\$a/release/kits/libbe.so ~/hlbe/\$a/ || exit 1
	ls -l ~/hlbe/\$a
	strings ~/hlbe/\$a/libbe.so | grep -c 'could not connect to the app_server'
done
cd ~/hlbe && rc -o apptest.rsrc apptest.rdef || exit 1
for a in $ARCHS; do
	case \$a in x86) cc='setarch x86 g++';; *) cc=g++;; esac
	\$cc -O1 -o apptest-\$a apptest.cpp -lbe && xres -o apptest-\$a apptest.rsrc && mimeset -f apptest-\$a && echo \"apptest-\$a built\"
done
ls -l ~/hlbe
"
