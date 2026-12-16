# imgtest.sh <dir on a BFS volume> <cycles>: BFS volumes in a directly mounted, heavily fragmented image file.
D=$1; N=$2; W=~/nfix/t; mkdir -p $W $D/f; cd $W || exit 1; M=/mnt/inner; M2=/mnt/inner2; mkdir -p $M $M2
say() { echo "$(date +%T) $*"; }
ck() { checkfs -c $1 2>&1 | grep -a "not allocated\|already set\|could be freed\|rror" | tr -s '\t ' ' ' | tr '\n' ','; }
um() { for u in 1 2 3 4 5 6 7 8 9 10; do unmount $1 2>/dev/null && return 0; sleep 2; done; say "UNMOUNT FAILED $1"; return 1; }
say "kernel $(md5sum /boot/system/kernel_* | cut -c1-8) stack $(md5sum /boot/system/add-ons/kernel/network/stack | cut -c1-8)"
echo $$ > imgtest.pid; [ -x frag ] || gcc -O2 -o frag frag.c; [ -x shrinkstress ] || gcc -O2 -o shrinkstress shrinkstress.c
t0=$(date +%s); timeout 900 ./frag $D/f 16384 > frag.out 2>&1 || { say "IMAGE FAILED: $(tail -n 1 frag.out)"; exit 1; }; tail -n 1 frag.out; I=$D/f/target; say "image $I $(wc -c < $I) bytes, made in $(($(date +%s)-t0))s"
bad=0
for BS in 4096 1024 2048; do
	mkfs -t bfs -q -o "block_size $BS" $I inner > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1; true && mount -t bfs $I $M || { say "MOUNT FAILED"; exit 1; }
	c=1; while [ $c -le $N ]; do
		t0=$(date +%s)
		for w in 1 2 3 4; do (f=0; while [ $f -lt 400 ]; do dd if=/dev/zero of=$M/w$w.$f bs=$((1500 + w * 977 + c * 131)) count=$((40 + (f * 37 + w) % 200)) 2> /dev/null || break; f=$((f+1)); done) & done; wait
		sync; a=$(ck $M); um $M || exit 1; mount -t bfs $I $M || { say "REMOUNT FAILED"; exit 1; }
		b=$(ck $M); rm -rf $M/w* $M/d; mkdir $M/d
		s=$(./shrinkstress run $M/d 6 $((BS+c)) 4000 2>&1); um $M; mount -t bfs $I $M || exit 1
		v=$(./shrinkstress verify $M/d 6 2>&1); e=$(ck $M); rm -rf $M/d
		r=ok; echo "$v" | grep -q " 0 bad" || r=WRONG; for x in "$a" "$b" "$e"; do case "$x" in *" 0 blocks not allocated"*" 0 blocks already set"*" 0 blocks could be freed"*) ;; *) r=WRONG;; esac; done
		[ $r = ok ] || bad=$((bad+1))
		say "bs $BS cycle $c: $r $(($(date +%s)-t0))s | $v | $a | $e"; c=$((c+1))
	done
	# image in image
	mkdir $M/n; ./frag $M/n 3000 > /dev/null 2>&1; J=$M/n/target; mkfs -t bfs -q -o "block_size 2048" $J in2 > /dev/null 2>&1; diskimage unregister $J > /dev/null 2>&1; true && mount -t bfs $J $M2 && mkdir $M2/d && {
		s=$(./shrinkstress run $M2/d 4 $BS 3000 2>&1); um $M2; mount -t bfs $J $M2; v=$(./shrinkstress verify $M2/d 4 2>&1); k=$(ck $M2); um $M2; echo "$v" | grep -q " 0 bad" || bad=$((bad+1)); say "bs $BS image in image: $v | $k"; } || say "IMAGE IN IMAGE NOT RUN"
	um $M || exit 1
done
say "IMGEND bad $bad"
