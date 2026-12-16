# idxtest.sh <make|rebuild>: volume with 3000 files, many of equal size and some of equal name; the index damage is done in between
cd ~/b64/t; M=/mnt/ix; I=ix.img; mkdir -p $M; um() { for u in 1 2 3 4 5 6; do unmount $M 2>/dev/null && return; sleep 2; done; echo "STILL BUSY"; exit 1; }
q() { echo "$1: size==77: $(query -v $M 'size==77' | wc -l), name==same: $(query -v $M 'name==same' | wc -l), name==f1*: $(query -v $M 'name==f1*' | wc -l)"; }
cr() { e=0; for i in $(seq 1 300); do (echo "$2$i" > $M/$2$i) 2>/dev/null || e=$((e+1)); done; (: > $M/${2}empty) 2>/dev/null; echo "$1: creating 300 files, $e failed"; }
sums() { (cd $M; find . -type f -path './d*' | sort | xargs cat | md5sum | cut -c1-12); }
if [ $1 = make ]; then dd if=/dev/zero of=$I bs=1M count=128 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I ix > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1; mount -t bfs $I $M
	mkdir $M/d; for i in $(seq 1 1000); do head -c 77 /dev/urandom > $M/d/f$i; done; for i in $(seq 1 200); do mkdir $M/d/s$i; echo "s $i" > $M/d/s$i/same; done; for i in $(seq 1 800); do : > $M/d/e$i; done; sync; q fresh; echo "sums $(sums)"; um; echo MADE; exit; fi
mount -t bfs $I $M; echo "sums $(sums)"; cr damaged a; ../idxfix $M; ../idxfix --rebuild $M; echo "rc $?"; q rebuilt; cr rebuilt b; echo "sums $(sums)"; um; mount -t bfs $I $M; ../idxfix --rebuild $M; q remounted; rm -rf $M/d/s* $M/a* $M/b*; q "after deleting"; checkfs -c $M 2>&1 | grep -a "not alloc\|already\|freed\|invalid" | tr '\n\t' '  '; echo; um; tail -n 400 /var/log/syslog | grep -a -c "Invalid array size"; echo IDXEND
