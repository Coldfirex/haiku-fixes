# tt298.sh <stressor> (VM 108 stock): which stress-ng stressor leaves the scratch volume busy? Fresh BFS on the 4 GiB
# scratch, stress-ng --<stressor> 2 for 120 s, then unmount; if busy: fdinfo -d, teams, wait 30 s, try again.
S1=$1; B=$(dirname $0); O=$B/res298-$S1; rm -rf $O; mkdir -p $O; exec > $O/out.txt 2>&1; M=/mnt/st298
SD=; for d in $(find /dev/disk -name raw); do df | grep -q " $d" && continue; s=$(dd if=$d bs=1M skip=4095 count=1 2>/dev/null | wc -c | tr -d ' '); t=$(dd if=$d bs=1M skip=4096 count=1 2>/dev/null | wc -c | tr -d ' '); [ "$s" = 1048576 ] && [ "$t" = 0 ] && { SD=$d; break; }; done
[ -n "$SD" ] || { echo "NO SCRATCH"; echo TT298END; exit 1; }
mkdir -p $M; mkfs -t bfs -q $SD st > /dev/null 2>&1; mount -t bfs $SD $M || { echo NOMOUNT; echo TT298END; exit 1; }
mkdir -p $M/s; (cd $M/s; stress-ng --$S1 2 -t 120s --temp-path $M/s > $O/sng.txt 2>&1); echo "stress-ng exit $?: $(grep -ai 'passed\|failed:' $O/sng.txt | tr '\n' ' ' | cut -c1-200)"
rm -rf $M/s; sync
for a in 1 2; do unmount $M 2>$O/um.txt && { echo "unmount $a: ok"; break; }; echo "unmount $a: $(cat $O/um.txt)"; echo "  fdinfo -D: $(fdinfo -D $SD 2>&1 | tr '\n' ' ' | cut -c1-300)"; echo "  stress procs: $(ps | grep -c '[s]tress-ng')"; sleep 30; done
mount | grep -q " $M" && { echo "STILL MOUNTED"; echo "  fdinfo -d: $(fdinfo -d $SD 2>&1 | head -20 | tr '\n' '|' | cut -c1-600)"; }
echo TT298END
