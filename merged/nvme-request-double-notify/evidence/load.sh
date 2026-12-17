# load.sh <minutes>: the load of 2026-12-17 05:46, again and again: big files, then many small files copied and deleted, with pauses
W=/boot/home/nvload; mkdir -p $W; cd $W || exit 1; end=$(($(date +%s)+$1*60)); n=0
while [ $(date +%s) -lt $end ]; do n=$((n+1)); rm -rf s a b c big p1 p2 p3 p4
dd if=/dev/zero of=big bs=1M count=2048 2>/dev/null; sync; for i in 1 2 3 4; do dd if=/dev/zero of=p$i bs=1M count=512 2>/dev/null & done; wait; sync
mkdir s; head -c 40000000 /dev/urandom > r; split -a 4 -b 8192 r s/x; sync; cp -r s a; cp -r s b; cp -r s c; sync; rm -rf a b c; sync
for i in 1 2 3 4 5 6 7 8 9 10; do sleep 1; echo $i > small$i; sync; cat s/xaa$(printf "\\$(printf %o $((96+i)))")a > /dev/null; done
echo "$(date +%T) round $n done"; done; rm -rf $W; echo LOADEND
