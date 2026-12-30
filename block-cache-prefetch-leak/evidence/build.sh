export LIBRARY_PATH="%A/lib:/boot/system/lib"; . /boot/system/boot/SetupEnvironment 2>/dev/null
W=~/at; T=$W/tree; SRC=$HOME/Desktop/sources/haiku; ARCH=${ARCH:-x86_64}; case $ARCH in x86_64) K=kernel_x86_64;; *) K=kernel_x86;; esac; cd $W
(gcc -D_DEFAULT_SOURCE -O2 -o memhog memhog.c || gcc-x86 -D_DEFAULT_SOURCE -O2 -o memhog memhog.c) > cc.log 2>&1; [ -x memhog ] || { cat cc.log; exit 1; }
if [ $ARCH = x86_64 ]; then git clone -q --shared --no-checkout $SRC $T; else T=~/perf32/tree; fi
cd $T && git fetch -q $W/bpl.bundle "+refs/heads/*:refs/bpl/*" || { echo "source failed"; exit 1; }
A=$T/generated/objects/haiku/$ARCH/release/system/kernel; n=9820
for v in base:1 fix:2; do name=${v%:*}; want=${v#*:}
 git checkout -q -f refs/bpl/bpl-$name && git log --oneline -1 | cat; f=src/system/kernel/cache/block_cache.cpp
 [ "$(grep -c 'delete this;' $f)" = $want ] && [ "$(grep -c 'TEST ONLY' $f)" = 2 ] || { echo "WRONG SOURCE $name"; exit 1; }
 if [ $ARCH = x86_64 ]; then sed -i -e "s/^\(\tHAIKU_CCFLAGS_.*\)-nostdinc ;/\1-nostdinc -std=gnu17 -fpermissive ;/" build/jam/ArchitectureRules; [ -d generated ] || { mkdir generated; (cd generated && ../configure > $W/configure.log 2>&1 < /dev/null) || { tail -5 $W/configure.log; exit 1; }; cp -a $SRC/generated/download generated/ 2>/dev/null; }; fi
 find $A/cache $A/fs -name "*.o" -delete 2>/dev/null; find $A -name $K -type f -delete 2>/dev/null
 (cd generated; jam -q -j2 $K > $W/jam-$name.log 2>&1 < /dev/null; echo "jam $name $? $(date +%H:%M)"); B=$(find $A -name $K -type f); [ "$(echo $B | wc -w)" = 1 ] || { grep -aE 'error|failed' $W/jam-$name.log | head; exit 1; }
 [ "$(grep -ac 'PFTEST calls' $B)" -ge 1 ] || { echo "no test code in the kernel"; exit 1; }; grep -a "block_cache.*warning" $W/jam-$name.log | head -5
 n=$((n+1)); rm -rf "$W/c"; mkdir $W/c; package extract -C $W/c /system/packages/haiku-r1~beta6_hrev60072_4281-1-$ARCH.hpkg && chmod -R u+w $W/c && [ -f $W/c/$K ] || { echo "WRONG PATHS"; exit 1; }
 sed -i "s/^\(version[[:space:]]*r1~beta6_hrev60072_4281\)-1[[:space:]]*\$/\1-$n/" $W/c/.PackageInfo; grep "^version" $W/c/.PackageInfo | grep -q -- "-$n" || { echo "VERSION NOT SET"; exit 1; }
 cp $B $W/c/$K; package create -C $W/c $W/haiku-$name.hpkg > /dev/null || exit 1; echo "BUILT-$name $(md5sum < $B | cut -c1-8)"; done; rm -rf "$W/c"; sync; echo ALL-BUILT
