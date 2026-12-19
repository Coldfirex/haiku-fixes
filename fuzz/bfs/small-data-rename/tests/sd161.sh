# sd161.sh (laptop USB disk variant of sd159.sh) <raw device> [soak seconds]: renames of files with many small attributes to names that do not fit into the inode. Fresh BFS
# (2048-byte blocks). Every rename goes to a NEW name (renaming over an existing file is #1572's case). After each step: content and
# every attribute value checked. Then remount, check again, a rename soak with random attribute sets, checkfs -c (full output).
D=$1; SOAK=${2:-300}; M=/sdmv; bad=0; no() { echo "BAD  $1"; bad=$((bad+1)); }
df /boot | grep -q usb && { echo "BOOT ON USB, REFUSED"; exit 1; }; for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q usb/0/0 && unmount "$m"; done
case $(df /boot | grep -o '/dev/disk[^ ]*') in ${D%raw}*) echo "that is the boot disk"; exit 1;; esac
unmount $M 2> /dev/null; mkdir -p $M; mkfs -t bfs -q -o "block_size 2048" $D sdmv > /dev/null 2>&1 || { echo "mkfs failed"; exit 1; }; mount -t bfs $D $M || { echo NOMOUNT; exit 1; }
md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8; cd $M; mkdir t
L=$(head -c 200 /dev/zero | tr '\0' n)
val() { printf "v%s-%0${2}d" $1 0 | tr 0 "$(echo $1 | cut -c1 | tr 0-9 a-j)"; }
make() { echo "content $1" > t/$1; for a in $(seq 1 $2); do addattr -t string a$a "$(val $a $3)" t/$1 || no "addattr $a on $1"; done; }
check() { local k; [ "$(cat "t/$1")" = "content $2" ] || { no "content of $2 under ${1:0:12}..."; return; }; k=$(listattr "t/$1" | grep -cE '"?a[0-9]+"?'); [ $k = $3 ] || no "$2: $k of $3 attributes"
	for a in $(seq 1 $3); do [ "$(catattr -r a$a "t/$1" 2> /dev/null | tr -d "\0")" = "$(val $a $4)" ] || { no "$2: attribute a$a wrong"; break; }; done; }
# case name: count size (100 x 20 = no single attribute is big enough for a 200 byte name; 30 x 40 smaller ones; mixed)
for c in "f1 20 100" "f2 40 30" "f3 12 120" "f4 60 10"; do set -- $c; make $1 $2 $3; check $1 $1 $2 $3
	mv t/$1 "t/$L$1" 2>&1 | sed 's/nnn*/nnn/g'; r=${PIPESTATUS[0]}; if [ -e "t/$L$1" ]; then echo "ok   $1 ($2 x $3 bytes) renamed to the long name"; check "$L$1" $1 $2 $3; else no "$1 ($2 x $3 bytes): rename to the long name failed"; [ -e t/$1 ] && check $1 $1 $2 $3 || no "$1 is gone"; fi; done
sync; cd /; unmount $M && mount -t bfs $D $M || { no remount; echo "ALL-END bad $bad"; exit 1; }; cd $M; echo "remounted"
for c in "f1 20 100" "f2 40 30" "f3 12 120" "f4 60 10"; do set -- $c; [ -e "t/$L$1" ] || continue; check "$L$1" $1 $2 $3; mv "t/$L$1" t/$1.back && check $1.back $1 $2 $3 && echo "ok   $1 renamed back after remount"; done
# soak: files with random attribute sets, renamed between short and long names (always new names), checked after every rename
end=$(( $(date +%s) + SOAK )); n=0; last=$(date +%s); RANDOM=7; while [ $(date +%s) -lt $end ]; do i=$((n % 50)); c=$((RANDOM % 50 + 1)); s=$((RANDOM % 120 + 1))
	rm -f t/s$i* "t/$L"s$i*; make s$i $c $s; mv t/s$i "t/${L:0:$((RANDOM % 200 + 40))}s$i.$n" 2>/dev/null; f=$(cd t && ls | grep "s$i\.$n\$"); [ -n "$f" ] && check "$f" s$i $c $s || no "soak $n: s$i ($c x $s) not renamed"
	[ -n "$f" ] && mv "t/$f" t/s$i.b && check s$i.b s$i $c $s; n=$((n+1)); now=$(date +%s); echo "rename $n: s$i $c x $s bytes, $((now - last)) s"; last=$now; [ $bad -gt 20 ] && break; done; echo "soak: $n renames in $SOAK s"
cd /; unmount $M && mount -t bfs $D $M && checkfs -c $M > /var/shared_memory/sd.txt 2>&1; echo "checkfs exit $?"; tr '\r' '\n' < /var/shared_memory/sd.txt | grep -v '^ *$\|nodes processed'
n=1; while ! unmount $M 2> /dev/null; do n=$((n+1)); [ $n -gt 60 ] && { no "unmount busy"; break; }; sleep 0.5; done; rmdir $M; echo "ALL-END bad $bad"
