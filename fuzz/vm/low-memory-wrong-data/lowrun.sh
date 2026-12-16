# lowrun.sh <label> <secs>: reads and writes while memory is really short (hogs.c), two independent tests, on the running system of VM 109
P=<scratchpad>; cd $P; export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
V="timeout 3400 ssh -o LogLevel=ERROR -o ConnectTimeout=30 -o ServerAliveInterval=30 -o ServerAliveCountMax=20 user@<vm>"
for f in low.c rwcount.c hogs.c; do tr -d '\r' < $f | $V "mkdir -p ~/fcb; cat > ~/fcb/$f" || { echo "NO ACCESS"; exit 1; }; done
$V "bash -s $1 $2" <<'REMOTE'
cd ~/fcb; echo "== $1 kernel $(md5sum /boot/system/kernel_x86 | cut -c1-8)"
for t in low rwcount hogs; do rm -f $t; setarch x86 gcc -O2 -o $t $t.c > cc.$t 2>&1 || setarch x86 gcc -O2 -o $t $t.c -lpthread > cc.$t 2>&1; [ -x $t ] || { echo "NOT BUILT $t"; tail -5 cc.$t; exit 1; }; done
SECS=$2; for c in "low 150" "low 40" "rwcount 150" "rwcount 40" "low 40"; do t=${c% *}; l=${c#* }; S=$SECS
a=$(grep -c "low resource pages" /var/log/syslog); mkdir -p d; echo "-- $t, $l MiB left free, $S s"; ./hogs $l $((S + 20)) > hogs.out & h=$!; sleep 8
timeout $((S + 300)) ./$t ~/fcb/d $S 1 2>&1 | tail -16; wait $h; cat hogs.out | tr '\n' ';'; echo " low-pages lines $(($(grep -c "low resource pages" /var/log/syslog) - a))"; rm -rf d; sleep 5; done
REMOTE
echo "LOWRUN-DONE $1"
