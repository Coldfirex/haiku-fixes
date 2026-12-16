# ckrev.sh <check|fix> <rounds>: perf-scaling's recipe: revio + filerace on a 4 GB volume, then rm -rf and checkfs right behind it
cd ~/nfix/t; OPT=; [ "$1" = check ] && OPT=-c; DEV=/dev/disk/scsi/0/0/0/raw; M=/mnt/cr; df | grep -q scsi/0/0/0 && { echo REFUSED; exit 1; }
mkfs -t bfs -q -o "block_size 2048" $DEV cr > /dev/null 2>&1; mkdir -p $M; mount -t bfs $DEV $M; mkdir $M/keep; f() { grep -a 'not allocated\|already set\|could be freed\|could not\|has ' $1 | tr -d '\t' | head -6 | tr '\n' ' '; }
for r in $(seq 1 $2); do mkdir $M/t; timeout 100 stress-ng --revio 1 --filerace 2 -t 45s --temp-path $M/t > cr.out 2>&1; rc=$?; mkdir $M/t/at; for a in $(seq 1 60); do echo a > $M/t/at/a$a; addattr -t string big "$(head -c 3000 /dev/zero | tr "\\0" z)" $M/t/at/a$a; done
	(for k in 1 2 3 4 5 6 7 8 9 10; do yes "r$r k$k" | head -c 3000000 > $M/keep/r$r.k$k; done) & rm -rf $M/t & for c in 1 2 3; do checkfs $OPT $M > ck.out 2>&1; echo "round $r (load rc $rc) check $c: $(f ck.out)"; done; wait; done
sync; sleep 5; checkfs -c $M > ck.out 2>&1; echo "FINAL: $(f ck.out)"; unmount $M || { sleep 5; unmount $M; }; mount -t bfs $DEV $M; bad=0; t=0
for r in $(seq 1 $2); do for k in 1 2 3 4 5 6 7 8 9 10; do t=$((t+1)); yes "r$r k$k" | head -c 3000000 | cmp -s - $M/keep/r$r.k$k || { bad=$((bad+1)); ls -l $M/keep/r$r.k$k; }; done; done; echo "files $t, wrong $bad"; unmount $M; echo CKDELEND
