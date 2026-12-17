# burst.sh <minutes>: big files, small files, then pauses of growing length between short bursts
W=/boot/home/nvload; rm -rf $W; mkdir -p $W; cd $W || exit 1; end=$(($(date +%s)+$1*60)); n=0
while [ $(date +%s) -lt $end ]; do n=$((n+1)); rm -rf s a b c big p1 p2 p3 p4
dd if=/dev/zero of=big bs=1M count=4096 2>/dev/null; dd if=/dev/zero of=big bs=1M count=2048 conv=notrunc 2>/dev/null; for i in 1 2 3 4; do dd if=/dev/zero of=p$i bs=1M count=512 2>/dev/null & done; wait
mkdir s; head -c 40000000 /dev/urandom > r; split -a 4 -b 8192 r s/x; cp -r s a; cp -r s b; cp -r s c; echo "$(date +%T) round $n copied"
for p in 1 2 4 8 12 16; do sleep $p; cp -r s t$p; rm -rf t$p; find /boot/system/data /boot/home/config -type f 2>/dev/null | head -400 | xargs cat > /dev/null 2>&1; done
echo "$(date +%T) round $n done"; done; rm -rf $W; echo LOADEND
