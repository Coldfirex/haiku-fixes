# cold32b.sh <rounds>: as cold32.sh; objects of gcc 13 for x86: all large ones of earlier builds, and 100 made here with a 64 KiB data section each
D=/dev/disk/scsi/0/0/0/raw; M=/cold; N=${1:-20}; O=/boot/home/coldld; mkdir -p $M $O ~/b110/gen; md5sum /boot/system/kernel_x86; cd ~/b110/gen
um() { for t in 1 2 3 4 5 6; do unmount $M 2>/dev/null && return 0; sleep 2; done; echo "unmount failed"; return 1; }
[ -f g100.o ] || for i in $(seq 1 100); do { echo "const unsigned char d$i[65536]={"; head -c 65536 /dev/urandom | od -An -v -tu1 | sed 's/ \+/,/g;s/^,//;s/$/,/'; echo "}; int f$i(int x){return d$i[x&65535]+x;}"; } > g$i.c; setarch x86 gcc -O -c g$i.c -o g$i.o || exit 1; rm g$i.c; done
df | grep -q cold && um; mkfs -q -t bfs $D cold > /dev/null 2>&1; mount -t bfs $D $M > /dev/null || exit 1
n=0; for f in $(find ~/Desktop/sources/haiku/generated* ~/perf32/tree/generated* -path '*x86/*' -name '*.o' -size +60k | grep -v x86_gcc2/ | sort) g*.o; do n=$((n+1)); cp $f $M/$n.o; done; echo "objects: $n"; sync
for w in new old; do l="setarch x86 ld"; [ $w = old ] && l=ld; i=0; while [ $i -lt $N ]; do i=$((i+1)); um || break; mount -t bfs $D $M > /dev/null || break
 $l -r -z muldefs -o $O/cold.o $M/*.o > $O/cold.err 2>&1; a=$?; e=$(tail -1 $O/cold.err | cut -c1-90); $l -r -z muldefs -o $O/warm.o $M/*.o > $O/warm.err 2>&1; b=$?; cmp $O/cold.o $O/warm.o > /dev/null 2>&1; echo "$w $i: cold rc $a [$e] warm rc $b cmp $?"; done; done
for i in 1 2 3 4 5; do um; mount -t bfs $D $M > /dev/null; setarch x86 env LD_PRELOAD=$HOME/b110/fwshim.so ld -r -z muldefs -o $O/s.o $M/*.o > $O/s.err 2>&1; echo "shim $i rc $?"; grep 'SHIM' $O/s.err | head -2 | cut -c1-170; done; um; echo COLDEND
