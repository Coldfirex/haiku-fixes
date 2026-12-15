#!/bin/bash
# renkubench.sh: one pass of the RenkuOS benchmark suite on the machine it runs on.
# Usage: renkubench.sh <label> [peer-ip]
# Prints "metric value" lines to ~/bench/results/<label>-<n>.txt, one file per pass.
# Tools and versions are fixed for the whole series: change one and the series restarts.
# Needs ~/bench/bin (stream, lat_*, lua-5.4.7.tar.gz) from setup, plus p7zip, iperf,
# netperf, iozone and stress-ng 0.21.04 from the package repos.
LABEL=$1; PEER=$2
B=~/bench; mkdir -p $B/results $B/work
N=1; while [ -e $B/results/$LABEL-$N.txt ]; do N=$((N+1)); done
OUT=$B/results/$LABEL-$N.txt
put() { echo "$1 $2" >> $OUT; }
put meta.uname "$(uname -v | tr ' ' _)"
put meta.kernel "$(md5sum /boot/system/kernel_x86_64 | cut -c1-8)"
put meta.date "$(date -u +%Y-%m-%dT%H:%M:%SZ)"

# CPU: 7-Zip rating (MIPS, total of compress and decompress, all threads).
put cpu.7zip "$(7z b 2>/dev/null | awk '/^Tot:/ {print $4}')"
# CPU, real work: compile Lua 5.4.7 with gcc -O2 (make -j8) 5 times from clean, seconds in all.
rm -rf $B/work/lua && mkdir -p $B/work/lua && tar xzf $B/bin/lua-5.4.7.tar.gz -C $B/work/lua
cd $B/work/lua/lua-5.4.7/src
S=$(date +%s%N); for i in 1 2 3 4 5; do make clean > /dev/null 2>&1; make -j8 CC=gcc MYCFLAGS=-O2 SYSCFLAGS="-DLUA_USE_POSIX" SYSLIBS= a lua > /dev/null 2>&1; done; E=$(date +%s%N)
put cpu.compile_s "$(echo "scale=2; ($E-$S)/1000000000" | bc)"
cd ~; rm -rf $B/work/lua

# Memory: STREAM triad, MB/s, one thread.
put mem.stream_triad "$($B/bin/stream | awk '/^Triad:/ {print $2}')"
# OS: lmbench, microseconds.
put os.syscall_us "$($B/bin/lat_syscall -N 5 null 2>&1 | awk '{print $(NF-1)}')"
put os.ctx_us "$($B/bin/lat_ctx -N 5 -s 0 2 2>&1 | awk 'NF==2 && $1==2 {print $2}')"
put os.fork_us "$($B/bin/lat_proc -N 5 fork 2>&1 | awk '{print $(NF-1)}')"
cp $B/bin/hello /tmp/hello
put os.exec_us "$($B/bin/lat_proc -N 5 exec 2>&1 | awk '{print $(NF-1)}')"
put os.pipe_us "$($B/bin/lat_pipe -N 5 2>&1 | awk '{print $(NF-1)}')"
# OS under load: stress-ng 0.21.04 bogo ops/s (real time), 10 s each, 8 instances.
for s in switch sem pipe mutex malloc mmap fault; do
	rm -rf $B/work/sng && mkdir -p $B/work/sng
	v=$(stress-ng --$s 8 -t 10 --temp-path $B/work/sng --metrics-brief 2>&1 | awk -v s=$s '$0 ~ "metrc:.* "s" " {print $9}')
	put os.sng_$s "$v"
done
rm -rf $B/work/sng

# Disk: iozone, 1 GiB file, 1 MiB records, fsync included (-e), on /boot/home. Write and rewrite KB/s.
# (Reads are left out: a 1 GiB file stays in the 32 GB cache, so iozone would measure memory.)
cd $B/work && rm -f iozone.tmp; sync; sleep 20	# the NVMe drive drifts between fast and slow modes; a pause after sync steadies it
iozone -i 0 -s 1g -r 1m -e -f $B/work/iozone.tmp > $B/work/iozone.out 2>&1
put disk.write_kbs "$(awk '$1==1048576 && $2==1024 {print $3}' $B/work/iozone.out)"
put disk.rewrite_kbs "$(awk '$1==1048576 && $2==1024 {print $4}' $B/work/iozone.out)"
rm -f $B/work/iozone.tmp; cd ~
# Disk, metadata: create, stat and delete 20,000 empty files, seconds.
rm -rf $B/work/files && mkdir -p $B/work/files && sync
S=$(date +%s%N); (cd $B/work/files && for i in $(seq 1 20000); do : > f$i; done && ls -l > /dev/null) && rm -rf $B/work/files; sync; E=$(date +%s%N)
put disk.files20k_s "$(echo "scale=2; ($E-$S)/1000000000" | bc)"
rm -rf $B/work/files

# Haiku-native: HaikuBench 1.3.0 (atomozero/HaikuBench ac3be21466) System Bench, 20 tests
# (CPU, memory, cache, kernel primitives, messaging), trimmed means, plus its overall score.
# Driven by hey; its 2D, OpenGL and Vulkan suites are not run (no scripting for 2D alone;
# GL and Vulkan measure the graphics driver more than RenkuOS).
HB=$B/src/HaikuBench-ac3be21466c26c69ccc104c782ba4de49a26ee29/HaikuBench
rm -f ~/Desktop/HaikuBench_*.json ~/Desktop/HaikuBench_*.md
HAIKUBENCH_NOSPLASH=1 $HB > /dev/null 2>&1 & sleep 5
hey HaikuBench do SystemBench of Window 0 > /dev/null 2>&1
for i in $(seq 1 90); do hey HaikuBench get Results of Window 0 2>&1 | grep -q "\"system_valid\":true" && break; sleep 10; done
(timeout 30 hey HaikuBench "expr" of Window 0 > /dev/null 2>&1 &) ; sleep 5
timeout 10 hey HaikuBench quit Window 1 > /dev/null 2>&1; sleep 2
J=$(ls -t ~/Desktop/HaikuBench_*.json 2>/dev/null | head -1)
if [ -n "$J" ]; then
	tr -d "\n " < $J | grep -oE "\"[a-z0-9_]+\":\{\"mean\":[^}]*\}" | sed -E "s/^\"([a-z0-9_]+)\".*\"trimmed_mean\":([0-9.e+-]+).*/hb.\1 \2/" >> $OUT
	put hb.overall "$(tr -d "\n " < $J | grep -oE "\"overall\":[0-9.]+" | head -1 | cut -d: -f2)"
	mv $J $B/results/$LABEL-$N-haikubench.json; rm -f ~/Desktop/HaikuBench_*.md
fi
timeout 10 hey HaikuBench quit > /dev/null 2>&1; sleep 2

# Network: loopback TCP (iperf3 3.22, 10 s, 512 KiB window), receiver Mbit/s; netperf 2.7 TCP_RR, transactions/s.
stopall() { for p in $(ps | grep "$1" | grep -v grep | awk "{print \$(NF-3)}"); do kill $p 2>/dev/null; done; }
iperf3 -s -D > /dev/null 2>&1; sleep 2
put net.lo_mbit "$(iperf3 -c 127.0.0.1 -t 10 -w 512K -f m 2>&1 | awk "/receiver/ {print \$7}")"
stopall iperf3
netserver > /dev/null 2>&1; sleep 1
put net.lo_rr "$(netperf -H 127.0.0.1 -t TCP_RR -l 10 -P 0 2>&1 | awk "NF>=6 {v=\$6} END {print v}")"
if [ -n "$PEER" ]; then
	put net.lan_mbit "$(iperf3 -c $PEER -t 10 -f m 2>&1 | awk "/receiver/ {print \$7}")"
	put net.lan_rr "$(netperf -H $PEER -t TCP_RR -l 10 -P 0 2>&1 | awk "NF>=6 {v=\$6} END {print v}")"
fi
stopall netserver
echo "done $OUT"
