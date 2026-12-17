# coldld.sh <rounds>: link many objects with "ld -r", input files not in the file cache (volume unmounted and mounted again before each link)
D=/dev/disk/scsi/0/0/0/raw; M=/cold; N=${1:-20}; O=/boot/home/coldld
ls -la $D || exit 1; md5sum /boot/system/kernel_x86_64; uname -v; ld --version | head -1
mkdir -p $M $O; unmount $M 2>/dev/null
mkfs -q -t bfs $D cold || exit 1
mount -t bfs $D $M || exit 1
n=0; for f in $(find /boot/home/*/src/generated/objects -name '*.o' -size +60k 2>/dev/null | grep -v kernel_core | head -150); do n=$((n+1)); cp $f $M/$n.o; done; echo "objects: $n"; df $M | tail -1
sync; i=0
while [ $i -lt $N ]; do i=$((i+1)); unmount $M || { echo "unmount failed"; break; }; mount -t bfs $D $M || break
  ld -r -z muldefs -o $O/cold.o $M/*.o > $O/cold.err 2>&1; a=$?; e=$(grep -i 'space\|failed\|address' $O/cold.err | head -1)
  ld -r -z muldefs -o $O/warm.o $M/*.o > $O/warm.err 2>&1; b=$?; w=$(grep -i 'space\|failed\|address' $O/warm.err | head -1)
  cmp $O/cold.o $O/warm.o > /dev/null 2>&1; c=$?
  echo "round $i: cold rc $a [$e] warm rc $b [$w] cmp $c"; done
df /boot $M | cat
# one traced cold link, to see the real error of the write
unmount $M; mount -t bfs $D $M; strace -o $O/tr ld -r -z muldefs -o $O/t.o $M/*.o > $O/t.err 2>&1; echo "traced rc $?"; grep -i '_kern_write' $O/tr | grep -v '= 0x[0-9a-f]* ([0-9]*)' | head -5 | cut -c1-200; grep -ic '_kern_write' $O/tr
unmount $M; echo COLDEND
