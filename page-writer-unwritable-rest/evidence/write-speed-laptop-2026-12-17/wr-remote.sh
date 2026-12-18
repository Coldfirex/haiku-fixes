# wr-remote.sh <label> <passes>: write speed on /boot (NVMe, BFS); every figure includes the sync
D=~/wrtest; L=$1; rm -rf $D; mkdir $D; cd $D
now() { date +%s%N; }; err() { cat /var/log/syslog.old /var/log/syslog 2>/dev/null | grep -vE "DIAG (health|attach)" | grep -cE "timed out waiting for interrupt|Initialization timed out|nvme.*(fail|error)|DIAG before reset"; }
e0=$(err); echo "== $L kernel $(md5sum < /boot/system/kernel_x86_64 | cut -c1-8) $(date +%T)"
t() { local n=$1 mib=$2 a b; shift 2; sync; sleep 3; a=$(now); "$@" > out.txt 2>&1 || { echo "$n FAILED"; tail -2 out.txt; }; sync; b=$(now); echo "$L $n $(awk -v m=$mib -v d=$((b-a)) 'BEGIN{printf "%.2f s %.1f MiB/s", d/1e9, m*1e9/d}')"; [ "$(err)" -le "$e0" ] || { echo "DRIVE TROUBLE, stopping"; exit 1; }; }
par() { for k in 1 2 3 4; do dd if=/dev/zero of=p$k bs=1M count=512 & done; wait; }
small() { mkdir s; for k in 1 2 3 4; do (mkdir s/$k; split -b 8k -a 4 src s/$k/f) & done; wait; }
tree() { for k in 1 2 3; do cp -r s t$k || return 1; done; }
over() { dd if=/dev/zero of=big bs=1M conv=notrunc count=2048; }
head -c 40m /dev/urandom > src
for i in $(seq 1 $2); do rm -rf big p? s t? io*; t seq 4096 dd if=/dev/zero of=big bs=1M count=4096; for r in 1 2 3; do t overwrite 2048 over; done; t parallel4 2048 par; t smallfiles 160 small; t copytree 480 tree; t rm 0 rm -rf s t1 t2 t3
for r in 1 2 3 4 5; do rm -f io1; t random4k 256 iozone -i 0 -i 2 -s 128m -r 4k -f io1 -w; done; done
cd; rm -rf $D; sync; echo "== end $L errors new: $(n=$(($(err)-e0)); [ $n -lt 0 ] && n=0; echo $n)"
