# kl2.sh (rmattr exits 0 even when it fails: removals are checked with listattr)
# kl2.sh <raw device> [soak seconds] (laptop USB disk): attributes whose value is too short for their index (int32, int64, float,
# double index; values of 1-7 bytes). Fresh BFS. Checks: such attributes can be added, overwritten (short <-> long) and removed, both
# as small data in the inode and as attribute files; a long value is found by a query, a short one is not, and a removed or overwritten
# value is gone from the index. Then a random soak with a query check after every step, remount, checkfs -c (full output).
D=$1; SOAK=${2:-300}; M=/klt; bad=0; no() { echo "BAD  $1"; bad=$((bad+1)); }
df /boot | grep -q usb && { echo "BOOT ON USB, REFUSED"; exit 1; }
for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q usb/0/0 && unmount "$m"; done
case $(df /boot | grep -o '/dev/disk[^ ]*') in ${D%raw}*) echo "that is the boot disk"; exit 1;; esac
md5sum /boot/system/kernel_x86_64 /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8
unmount $M 2> /dev/null; mkdir -p $M; mkfs -t bfs -q -o "block_size 2048" $D klt > /dev/null 2>&1 || { echo "mkfs failed"; exit 1; }
mount -t bfs $D $M || { echo NOMOUNT; exit 1; }; cd $M; mkdir t
# index name, mkindex type, addattr type for a long (valid) value, the long value, its query
for x in "i32 int int32 5" "i64 llong int64 7" "fl float float 1.5" "db double double 2.5"; do set -- $x; mkindex -t $2 $1 || no "mkindex $1"; done
inq() { query -a "$1==$2" 2> /dev/null | grep -c "/t/$3\$"; }   # how often file $3 is found with index $1 == $2
fill() { for a in $(seq 1 30); do addattr -t string pad$a "$(head -c 100 /dev/zero | tr "\\0" p)" t/$1 || no "pad $a on $1"; done; } # 30 x 100 bytes: more than a 2048-byte inode holds, so later attributes go into files
for where in inode file; do
	for x in "i32 int32 5" "i64 int64 7" "fl float 1.5" "db double 2.5"; do set -- $x; f=$where-$1; touch t/$f; [ $where = file ] && fill $f
		addattr -t string $1 "a" t/$f || no "$f: short value not added"
		[ "$(catattr -r $1 t/$f 2> /dev/null | tr -d '\0')" = a ] || no "$f: short value not read back"
		addattr -t $2 $1 $3 t/$f || no "$f: long value not written over the short one"; [ "$(inq $1 $3 $f)" = 1 ] || no "$f: long value not in the index"
		addattr -t string $1 "b" t/$f || no "$f: short value not written over the long one"; [ "$(inq $1 $3 $f)" = 0 ] || no "$f: old long value still in the index"
		rmattr $1 t/$f 2>&1 | sed "s/^/     /"; listattr t/$f | grep -q "\"$1\"" && no "$f: short attribute could not be removed" || echo "ok   $f: short value added, overwritten both ways, removed"
		addattr -t $2 $1 $3 t/$f; rmattr $1 t/$f; listattr t/$f | grep -q "\"$1\"" && no "$f: long value not removed"; [ "$(inq $1 $3 $f)" = 0 ] || no "$f: removed long value still in the index"
		addattr -t string $1 "c" t/$f   # left for checkfs and the remount
	done
done
cd /; unmount $M && mount -t bfs $D $M || { no "remount"; exit 1; }; cd $M
for f in $(cd t && ls); do for i in i32 i64 fl db; do listattr t/$f | grep -q "\"$i\"" || continue; rmattr $i t/$f; listattr t/$f | grep -q "\"$i\"" && no "$f: $i not removed after remount"; done; done
# soak: random files and values, short or long, written and removed; after every step the index must hold exactly the long values
for n in $(seq 0 9); do touch t/s$n; fill s$n; done   # s0-s9: their i32 goes into an attribute file
end=$(( $(date +%s) + SOAK )); steps=0; RANDOM=11; declare -A last
while [ $(date +%s) -lt $end ] && [ $bad -le 20 ]; do f=s$((RANDOM % 20)); touch t/$f; v=$((RANDOM % 100000 + 1)); old=${last[$f]}
	case $((RANDOM % 3)) in
	0) addattr -t string i32 "$(head -c $((RANDOM % 3 + 1)) /dev/zero | tr "\\0" x)" t/$f || no "soak $steps: short add $f"; unset "last[$f]";;
	1) addattr -t int32 i32 $v t/$f || no "soak $steps: long add $f"; last[$f]=$v;;
	2) rmattr i32 t/$f 2> /dev/null; listattr t/$f | grep -q '"i32"' && no "soak $steps: $f: i32 not removed"; unset "last[$f]";;
	esac
	[ -n "$old" ] && [ "$old" != "${last[$f]}" ] && [ "$(inq i32 $old $f)" != 0 ] && no "soak $steps: $f: old value $old still in the index"
	[ -n "${last[$f]}" ] && [ "$(inq i32 ${last[$f]} $f)" != 1 ] && no "soak $steps: $f: value ${last[$f]} not in the index once"
	[ $(query -a "i32>0" 2> /dev/null | grep -c "/t/$f\$") -le 1 ] || no "soak $steps: $f in the index more than once"
	steps=$((steps+1))
done; echo "soak: $steps steps in $SOAK s"
sync; cd /; unmount $M && mount -t bfs $D $M && checkfs -c $M > /var/shared_memory/kl.txt 2>&1; echo "checkfs exit $?"
tr '\r' '\n' < /var/shared_memory/kl.txt | grep -v '^ *$\|nodes processed'; unmount $M; rmdir $M; echo "ALL-END bad $bad"
