# on VM 108: build the BFS variants fcstock fcraces fcflush fcboth fcfull, each under its own name
. /boot/system/boot/SetupEnvironment; export LIBRARY_PATH=$LIBRARY_PATH:/boot/system/lib
W=~/fc; S=~/k1448/src; D=$S/src/add-ons/kernel/file_systems/bfs; K=$D/kernel_interface.cpp
cd $S && git checkout -q -f . && git checkout -q c95e3026c6 || { echo "NO SOURCE"; exit 1; }
[ -z "$(git status --porcelain -uno)" ] || { echo "SOURCE NOT CLEAN"; exit 1; }
for V in fcstock fcraces fcflush fcboth fcfull; do
	rm -rf $D; mkdir $D; tar xzmf $W/$V.tgz -C $D || exit 1
	sed -i -e "s|\"file_systems/bfs\" BFS_ENDIAN_SUFFIX|\"file_systems/$V\" BFS_ENDIAN_SUFFIX|" -e "s|^\t\"bfs\" BFS_ENDIAN_SUFFIX,|\t\"$V\" BFS_ENDIAN_SUFFIX,|" -e "s|strlcpy(info->fsh_name, \"bfs\"|strlcpy(info->fsh_name, \"$V\"|" $K
	sed -i '/^bfs_identify_partition(/,/^}/ s|return 0.85f;|return -1;|' $K
	[ "$(grep -c "\"$V\"\|file_systems/$V" $K)" = 3 ] || { echo "$V: RENAME FAILED"; exit 1; }
	sed -n '/^bfs_identify_partition(/,/^}/p' $K | grep -q '0\.8' && { echo "$V: still claims disks"; exit 1; }
	cd $S/generated; O=$(find objects -type d -path "*add-ons/kernel/file_systems/bfs"); rm -rf $O
	jam -q -j2 bfs > $W/jam-$V.log 2>&1 || { echo "$V: BUILD FAILED"; grep -A4 "error:" $W/jam-$V.log | head -20; exit 1; }
	F=$(find objects -path "*file_systems/bfs/bfs" -type f); [ "$(echo "$F" | wc -l)" = 1 ] || { echo "$V: $F"; exit 1; }
	cp $F $W/$V; echo "manifest $(md5sum < $W/$V | cut -c1-32)  /boot/home/config/non-packaged/add-ons/kernel/file_systems/$V"
done
cd $S && git checkout -q -f . ; echo BUILD-DONE
