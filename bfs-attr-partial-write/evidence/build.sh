export LIBRARY_PATH="%A/lib:/boot/system/lib"; . /boot/system/boot/SetupEnvironment 2>/dev/null
W=~/at; T=$W/tree; SRC=${SRC:-$HOME/Desktop/sources/haiku}; ARCH=${ARCH:-x86_64}; cd $W
for f in attrstress memhog attrfull attrgrow; do (gcc -D_DEFAULT_SOURCE -O2 -o $f $f.c || gcc-x86 -D_DEFAULT_SOURCE -O2 -o $f $f.c) > cc-$f.log 2>&1; [ -x $f ] || { cat cc-$f.log; echo "$f did not compile"; exit 1; }; done
g++ -O2 -Wall -o ptest ptest.cpp -lbe > cc-ptest.log 2>&1; cat cc-ptest.log | head; [ -x ptest ] || exit 1
if [ $ARCH = x86_64 ]; then git clone -q --shared --no-checkout $SRC $T; else T=~/perf32/tree; fi
cd $T && git fetch -q $W/bfsp.bundle "+refs/heads/*:refs/bfsp/*" || { echo "source failed"; exit 1; }
FS=$T/generated/objects/haiku/$ARCH/release/add-ons/kernel/file_systems/bfs; n=9810
for v in base:bfsa-stock:0:3 fix:bfsp-test:2:3 alone:bfsp-alone:2:0; do IFS=: read name br want lk <<< "$v"
 git checkout -q -f refs/bfsp/$br && git log --oneline -1 | cat; I=src/add-ons/kernel/file_systems/bfs/Inode.cpp
 [ "$(grep -c keptLength $I)" = $want ] && [ "$(grep -c lockedInTransaction $I)" = $lk ] || { echo "WRONG SOURCE $name"; exit 1; }
 if [ $ARCH = x86_64 ]; then sed -i -e "s/^\(\tHAIKU_CCFLAGS_.*\)-nostdinc ;/\1-nostdinc -std=gnu17 -fpermissive ;/" build/jam/ArchitectureRules; [ -d generated ] || { mkdir generated; (cd generated && ../configure > $W/configure.log 2>&1 < /dev/null) || { tail -5 $W/configure.log; exit 1; }; cp -a $SRC/generated/download generated/ 2>/dev/null; }; fi
 find $FS -name "*.o" -delete 2>/dev/null; rm -f $FS/bfs; (cd generated; jam -q -j2 bfs > $W/jam-$name.log 2>&1 < /dev/null; echo "jam $name $? $(date +%H:%M)"); [ -f $FS/bfs ] || { grep -aE 'error|failed' $W/jam-$name.log | head; exit 1; }
 grep -a "bfs/.*warning" $W/jam-$name.log | head -5
 n=$((n+1)); rm -rf "$W/c"; mkdir $W/c; package extract -C $W/c /system/packages/haiku-r1~beta6_hrev60072_4281-1-$ARCH.hpkg && chmod -R u+w $W/c && [ -f $W/c/add-ons/kernel/file_systems/bfs ] || { echo "WRONG PATHS"; exit 1; }
 sed -i "s/^\(version[[:space:]]*r1~beta6_hrev60072_4281\)-1[[:space:]]*\$/\1-$n/" $W/c/.PackageInfo; grep "^version" $W/c/.PackageInfo | grep -q -- "-$n" || { grep -n version $W/c/.PackageInfo; echo "VERSION NOT SET"; exit 1; }
 cp $FS/bfs $W/c/add-ons/kernel/file_systems/bfs; package create -C $W/c $W/haiku-$name.hpkg > /dev/null || exit 1; echo "BUILT-$name $(md5sum < $FS/bfs | cut -c1-8)"; done; rm -rf "$W/c"; sync; echo ALL-BUILT
