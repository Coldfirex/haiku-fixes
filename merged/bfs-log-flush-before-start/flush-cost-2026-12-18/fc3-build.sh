#!/bin/bash
# fc3-build.sh: on VBox (x86_64, 3092), build three renamed BFS add-ons for the PR 2 v3 flush-cost bench:
#   fcstock = main 535b0729ea (= build 3092), fcboth2 = + #1563 + flush v2 (d71b4f4b27), fcboth3 = + #1563 + flush v3 (7953d9aef8)
# in my own clone ~/fc3/src (objects shared with ~/Desktop/sources/haiku, which is not changed).
D=<scratchpad>/fc3; H=$D/../headless
S=<scratchpad2>
for v in fcstock fcboth2 fcboth3; do
	SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0 ssh -o LogLevel=ERROR -p 2222 user@<lan-prefix>.121 "mkdir -p ~/fc3; cat > ~/fc3/$v.tgz; md5sum < ~/fc3/$v.tgz | cut -c1-32" < $D/$v.tgz | grep -qx "$(md5sum < $D/$v.tgz | cut -c1-32)" || { echo "UPLOAD $v FAILED"; exit 3; }
done
echo uploaded
timeout 7200 sh $H/vbox.sh '
export LIBRARY_PATH=$LIBRARY_PATH:/boot/system/lib
W=~/fc3; T=~/Desktop/sources/haiku
cd $W || exit 1
if [ ! -d src/.git ]; then git clone -q --shared --no-checkout $T src || { echo CLONE FAILED; exit 2; }; fi
cd src && git checkout -q -f --detach 535b0729ea || { echo CHECKOUT FAILED; exit 2; }
[ "$(git rev-parse --short=10 HEAD)" = 535b0729ea ] && [ -z "$(git status --porcelain -uno)" ] || { echo WRONG SOURCE; exit 2; }
cp $T/build/jam/UserBuildConfig build/jam/UserBuildConfig
mkdir -p generated/build
if [ ! -f generated/build/BuildConfig ]; then
  sed "s#/boot/home/Desktop/sources/haiku#/boot/home/fc3/src#g" $T/generated/build/BuildConfig > generated/build/BuildConfig
  cp $T/generated/Jamfile generated/Jamfile
  ln -s $T/generated/build_packages generated/build_packages
  ln -s $T/generated/download generated/download
fi
echo "old paths left: $(grep -c Desktop/sources generated/build/BuildConfig)"
. /boot/system/boot/SetupEnvironment
BD=src/add-ons/kernel/file_systems/bfs; K=$BD/kernel_interface.cpp
for V in fcstock fcboth2 fcboth3; do
	cd $W/src && git checkout -q -f -- $BD || exit 1
	rm -rf $BD; mkdir $BD; tar xzmf $W/$V.tgz -C $BD || exit 1
	echo "$V: flush calls $(grep -c B_FLUSH_DRIVE_CACHE $BD/Journal.cpp)"
	sed -i -e "s|\"file_systems/bfs\" BFS_ENDIAN_SUFFIX|\"file_systems/$V\" BFS_ENDIAN_SUFFIX|" -e "s|^\t\"bfs\" BFS_ENDIAN_SUFFIX,|\t\"$V\" BFS_ENDIAN_SUFFIX,|" -e "s|strlcpy(info->fsh_name, \"bfs\"|strlcpy(info->fsh_name, \"$V\"|" $K
	sed -i "/^bfs_identify_partition(/,/^}/ s|return 0.85f;|return -1;|" $K
	[ "$(grep -c "\"$V\"\|file_systems/$V" $K)" = 3 ] || { echo "$V: RENAME FAILED"; exit 1; }
	sed -n "/^bfs_identify_partition(/,/^}/p" $K | grep -q "0\.8" && { echo "$V: still claims disks"; exit 1; }
	cd $W/src/generated; O=$(find objects -type d -path "*add-ons/kernel/file_systems/bfs" 2>/dev/null); [ -n "$O" ] && rm -rf $O
	jam -q -j2 bfs > $W/jam-$V.log 2>&1 || { echo "$V: BUILD FAILED"; grep -A4 "error:" $W/jam-$V.log | head -20; tail -5 $W/jam-$V.log; exit 1; }
	F=$(find objects -path "*x86_64*file_systems/bfs/bfs" -type f); [ "$(echo "$F" | wc -l)" = 1 ] || { echo "$V: $F"; exit 1; }
	cp $F $W/$V; echo "manifest $(md5sum < $W/$V | cut -c1-32)  /boot/home/config/non-packaged/add-ons/kernel/file_systems/$V"
done
cd $W/src && git checkout -q -f -- . ; echo BUILD-DONE'
