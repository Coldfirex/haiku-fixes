# prepimg.sh: the disk contents for badsector.sh, made in a file: 200 MB BFS, 2 KiB blocks, 120 MB file, a directory of 20000 names
I=~/bsimg; M=/mnt/bsprep; rm -f $I; mkdir -p $M; dd if=/dev/zero of=$I bs=1M count=200 2> /dev/null; mkfs -t bfs -q -o "block_size 2048" $I bs > /dev/null 2>&1 && mount -t bfs $I $M || { echo "prep failed"; exit 1; }
head -c 120000000 /dev/zero > $M/fill; mkdir $M/d; (cd $M/d && seq -f 'a-name-of-some-length-%06g' 1 20000 | xargs touch); sync; unmount $M && diskimage unregister $I > /dev/null && rmdir $M && echo "PREPARED $(md5sum < $I | cut -c1-8)"
