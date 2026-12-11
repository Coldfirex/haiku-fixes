#!/bin/sh
# kut.sh <accel> [name-regex] : run kvm-unit-tests x86_64 (built elsewhere, in ~/nvmm/kut/x86)
# under qemu-system-x86_64 -accel <nvmm|tcg>. One line per test in ~/nvmm/results/kut-<accel>.txt,
# serial output per test in ~/nvmm/results/kut-<accel>/<name>.log.
A=$1; FILTER=${2:-.}
K=~/nvmm/kut; R=~/nvmm/results/kut-$A; OUT=~/nvmm/results/kut-$A.txt
mkdir -p $R; : > $OUT
# flatten unittests.cfg: name|file|smp|qemu_params|test_args|accel|timeout|arch|check
awk '
function flush() { if (n != "") print n "|" f "|" s "|" q "|" t "|" a "|" to "|" ar "|" c }
/^\[/ { flush(); n = substr($0, 2, length($0) - 2); f = s = q = t = a = to = ar = c = ""; next }
/^[a-z_]+ *=/ { k = $0; sub(/ *=.*/, "", k); v = $0; sub(/^[a-z_]+ *= */, "", v)
	if (k == "file") f = v; else if (k == "smp") s = v; else if (k == "qemu_params") q = v
	else if (k == "test_args") t = v; else if (k == "accel") a = v; else if (k == "timeout") to = v
	else if (k == "arch") ar = v; else if (k == "check") c = v }
END { flush() }' $K/x86/unittests.cfg | grep -E "^($FILTER)" > $R/list.txt
while IFS='|' read -r name file smp qp targs accel to arch check; do
	if [ "$arch" = i386 ]; then echo "$name SKIP (i386)" >> $OUT; continue; fi
	if [ -n "$accel" ] && [ "$accel" != "$A" ]; then echo "$name SKIP (accel=$accel only)" >> $OUT; continue; fi
	if [ -n "$check" ]; then echo "$name SKIP (host check: $check)" >> $OUT; continue; fi
	smp=${smp:-1}; case $smp in *'$'*) smp=$(nproc);; esac
	to=${to:-90}; to=${to%s}
	targs=$(echo "$targs" | sed "s/^'//; s/'\$//")
	log=$R/$name.log; rm -f $log $log.err
	start=$(date +%s)
	if [ -n "$targs" ]; then
		eval qemu-system-x86_64 -nodefaults -accel $A -device pc-testdev -device isa-debug-exit,iobase=0xf4,iosize=0x4 -vnc none -serial file:$log -device pci-testdev -kernel $K/x86/$file -smp $smp $qp -append "\"$targs\"" > $log.err 2>&1 < /dev/null &
	else
		eval qemu-system-x86_64 -nodefaults -accel $A -device pc-testdev -device isa-debug-exit,iobase=0xf4,iosize=0x4 -vnc none -serial file:$log -device pci-testdev -kernel $K/x86/$file -smp $smp $qp > $log.err 2>&1 < /dev/null &
	fi
	pid=$!
	while kill -0 $pid 2>/dev/null && [ $(( $(date +%s) - start )) -lt $to ]; do sleep 1; done
	if kill -0 $pid 2>/dev/null; then
		kill -9 $pid; wait $pid 2>/dev/null
		res="TIMEOUT (${to} s)"
	else
		wait $pid; rc=$?
		sum=$(tr -d '\r' < $log | grep -E '^SUMMARY:' | tail -1)
		last=$(cat $log.err $log 2>/dev/null | tr -d "\r" | grep -v "^$" | tail -1 | cut -c1-120)
		if [ -z "$sum" ] && grep -q "^qemu-system-x86_64: " $log.err 2>/dev/null && ! grep -q "Abort" $log.err; then
			res="NOTRUN: $(grep "^qemu-system-x86_64: " $log.err | head -1 | cut -c1-120)"
		elif grep -q "Abort" $log.err 2>/dev/null; then
			res="QEMU-ABORT: $(grep -v "^NetBSD\|^Abort" $log.err | tr -d "\r" | head -1 | cut -c1-120)"
		elif [ $rc -eq 1 ] && echo "$sum" | grep -q "skipped" && ! echo "$sum" | grep -qE "[0-9]+ unexpected|[0-9]+ failed"; then
			res="PASS: $sum"
		elif [ $rc -eq 1 ]; then
			res="PASS: ${sum:-$last}"
		elif [ $rc -eq 155 ] || [ $rc -eq 77 ]; then
			res="SKIP: ${sum:-$last}"
		else
			res="FAIL rc=$rc: ${sum:-$last}"
		fi
	fi
	echo "$name $res ($(( $(date +%s) - start )) s)" >> $OUT
done < $R/list.txt
echo "DONE: $(grep -c " PASS" $OUT) pass, $(grep -c " FAIL" $OUT) fail, $(grep -c " SKIP" $OUT) skip, $(grep -c " QEMU-ABORT" $OUT) qemu-abort, $(grep -c " NOTRUN" $OUT) notrun, $(grep -c " TIMEOUT" $OUT) timeout" >> $OUT
