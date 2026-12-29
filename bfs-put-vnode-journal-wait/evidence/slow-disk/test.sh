#!/bin/bash
# test.sh ROUNDS: a file is written while the disk is fast (200 MB/s for 1 s) and closed before the disk drops to 5 MB/s, like a USB stick whose cache is full:
# the quota of modified pages goes by the speed measured last, so much more than 3 s of data waits. Then nearly all memory is taken for 200 s.
# Round 0 has no memory load: it looks for a file size that leaves at least 25 s of writing after the close.
L=~/jdl.log; D=/boot/home/jdld; exec > $L 2>&1; cd ~/nf
# warm: after a slow round the page writer still expects 5 MB/s and would allow only 15 MB of unwritten data. A small file, written by the page writer (not by sync) while the disk is fast again, lets it measure the fast speed.
warm() { sleep 75; ./wrq $D/warm 50 7 w > /dev/null; sleep 2; }
fr() { sysinfo 2>/dev/null | grep -aoE "[0-9]+ bytes free" | head -1 | awk '{print int($1/1048576)}'; }
log() { cat /var/log/syslog.old /var/log/syslog 2>/dev/null; }
cnt() { log | grep -aEc "$1"; }
echo "kernel $(md5sum < /boot/system/kernel_x86* | cut -c1-8)"; rm -rf $D; mkdir -p $D
t0=$SECONDS; ./wrq $D/big 800 1 w > /dev/null || exit; sync; echo "file prepared and synced in $((SECONDS-t0)) s"
MB=0; for m in 600 500 400 300 250; do warm; w=$(./wrq $D/big $m $m w); a=$SECONDS; sync; s=$((SECONDS-a)); echo "round 0: $m MB written and closed in $w ms, sync without memory load took $s s"; [ $s -ge 25 ] && [ "$w" -lt 5000 ] && { MB=$m; break; }; done
[ $MB = 0 ] && { echo "NOT REACHED: too little was left to write"; echo JDL-END; exit; }
for r in $(seq 1 $1); do warm
	o=$(cnt "oom_killer: [0-9]* KiB left"); n0=$(cnt "lrtest:"); w=$(./wrq $D/big $MB 100$r w); t1=$SECONDS; f=$(fr); echo "round $r: $MB MB written and closed in $w ms, $f MB free"; [ "$w" -lt 5000 ] && echo "round $r: file still in memory after the close" || echo "round $r: CASE NOT REACHED (the write waited for the disk)"
	stress-ng --vm 4 --vm-bytes $((f-40))m --vm-keep --vm-method write64 -t 200 > $D/st.out 2>&1 & v=$!
	m=99999; w=0; n=0; while kill -0 $v 2>/dev/null; do a=$SECONDS; f=$(fr); /bin/true; ls -l /boot/home > /dev/null; mkdir $D/x$n 2>/dev/null; rmdir $D/x$n 2>/dev/null; a=$((SECONDS-a)); n=$((n+1)); [ $a -gt $w ] && w=$a; [ -n "$f" ] && [ "$f" -lt $m ] && m=$f; sleep 1; done; wait $v
	t2=$SECONDS; echo "round $r: memory taken for $((t2-t1)) s, lowest free MB $m, OOM kills $(( $(cnt "oom_killer: [0-9]* KiB left") - o )), longest wait of other commands $w s ($n tries)"
	P=$(log | grep -a "lrtest: writing back node" | awk "{ for (i=1;i<NF;i++) if (\$i==\"with\" && \$(i+1)+0>100000) c++ } END { print c+0 }"); [ "$P" -gt "${P0:-0}" ] && echo "round $r: CASE REACHED, the VFS wrote the large file back ($((P-${P0:-0})) times)" || echo "round $r: CASE NOT REACHED"; P0=$P; sync; echo "round $r: synced after $((SECONDS-t2)) s more"; log | grep -a "lrtest:" | tail -n +$((n0+1)) | sed "s/^/round $r: /" | cut -c1-200 | awk '/written back after/ { x=$0; sub(/.*after /, "", x); if (x+0 < 1000) { q++; next } } { if (c++ < 60) print } END { print "(" q+0 " write-backs under 1 s not shown)" }'
	./wrq $D/big $MB 100$r c > /dev/null && echo "PASS round $r contents" || echo "FAIL round $r contents"; done
echo "failed I/O: $(cnt "could not (read block|write back|write log)|failed to lock memory")"; rm -rf $D; sync; echo JDL-END
