# b103.sh: bfs with one PR at a time, on main c95e3026c6: does each build alone, without warnings?
export LIBRARY_PATH=/boot/system/non-packaged/develop/lib:/boot/system/develop/lib:/boot/system/lib
cd ~/b64/src || exit 1; B=src/add-ons/kernel/file_systems/bfs; D=generated/objects/haiku/x86_64/release/add-ons/kernel/file_systems/bfs
for p in 1495 1496 1502 1504 1506 1511 1512; do rm -rf $B; tar xf ~/b64/b85v/base.tar; git apply ~/b64/b103/$p.diff || { echo "$p APPLYFAILED"; continue; }
find $B headers/private/util/Stack.h headers/private/fs_shell/Stack.h -type f -exec touch {} +; rm -rf $D; sleep 1; (cd generated; jam -q -j3 bfs > ~/b64/b103/$p.log 2>&1); echo "$p rc $? warnings in bfs: $(grep "warning" ~/b64/b103/$p.log | grep -c "bfs/") $(ls -la $D/bfs | awk '{print $5}') $(md5sum $D/bfs | cut -c1-8)"; done; echo B103END
