# longmv.sh <device>: no forced failure, disk almost empty: a file with many small attributes is renamed to a longer name that exists already.
# The name does not fit into the inode and BFS finds no single attribute big enough to move out, so the rename fails after the target was removed.
D=$1; M=/longmv; bad=0; no() { echo "BAD  $1"; bad=$((bad+1)); }
case $(df /boot | grep -o '/dev/disk[^ ]*') in $D|${D%raw}*) echo "that is the boot disk"; exit 1;; esac
L=$(head -c 200 /dev/zero | tr '\0' n); X=$(head -c 100 /dev/zero | tr '\0' x); mkdir -p $M; mkfs -t bfs -q -o "block_size 2048" $D longmv > /dev/null 2>&1 || { echo "mkfs failed"; exit 1; }; mount -t bfs $D $M || exit 1; cd $M; mkdir t
for i in 1 2 3; do echo "source $i" > t/s$i; echo "target $i" > t/$L$i; for a in $(seq 1 20); do addattr -t string a$a "$X" t/s$i; done; done; sync; echo "free: $(df $M | grep 'Free Blocks')"
for i in 1 2 3; do echo "mv $i"; sync; mv -f t/s$i t/$L$i 2>&1 | sed 's/nnn*/nnn/g'; [ "$(cat t/s$i)" = "source $i" ] && [ "$(cat t/$L$i)" = "target $i" ] && [ $(listattr t/s$i | grep -cE ' "?a[0-9]+"?') = 20 ] && echo "ok   rename failed, both files are there" || no "after the failed rename $i"
	for a in $(seq 1 20); do rmattr a$a t/s$i > /dev/null; done; mv -f t/s$i t/$L$i && [ "$(cat t/$L$i)" = "source $i" ] && [ ! -e t/s$i ] && echo "ok   renamed without the attributes" || no "second rename $i"; done; [ $(ls t | wc -l) = 3 ] || no "$(ls t | wc -l) files left"
cd /; unmount $M && mount -t bfs $D $M && checkfs -c $M > /var/shared_memory/fm.txt 2>&1; echo "checkfs exit $?"; tr '\r' '\n' < /var/shared_memory/fm.txt | grep -vE '^ *$|nodes processed'; rm -rf $M/t; unmount $M && rmdir $M; echo "ALL-END bad $bad"
