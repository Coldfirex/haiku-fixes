cd ~/b64/t; M=/mnt/sf$$; I=sf$$.img; mkdir -p $M; dd if=/dev/zero of=$I bs=1M count=32 2>/dev/null; mkfs -t bfs -q $I sf > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1; mount -t bfs $I $M
g++ -I$HOME/b64/src/src/add-ons/kernel/file_systems/bfs -o sf ~/b64/b67/startfail.cpp || { echo "NO BUILD"; echo SFEND; exit 1; }; echo a > $M/a
./sf $M; checkfs -c $M > sf.out 2>&1; echo "checkfs -c afterwards: rc $?, $(grep -a "nodes checked\|rror\|ailed\|usy" sf.out | tr -s "\t " " " | tr "\n" " ")"; unmount $M; echo SFEND
