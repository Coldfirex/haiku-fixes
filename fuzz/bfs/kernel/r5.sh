# r5.sh <108|109>: after round 4 is done there, build bfs-all17 and run round 5
ID=$1; S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad
if [ $ID = 108 ]; then VM="sh $S/vm8.sh"; B=build.sh; else VM="sh $S/v109.sh"; B=build109.sh; fi
cd $S/bfsk
until grep -q "=== done" r4-$ID/log 2>/dev/null; do sleep 30; done
echo "$(date +%H:%M:%S) round 4 done on $ID"
cp bfs-fixed17.tar bfs-fixed-$ID.tar
for f in bfs-main.tar kt.sh kmkfs.sh $B; do timeout 60 $VM "mkdir -p ~/bfsk; cat > ~/bfsk/$f" < $f; done
timeout 60 $VM 'cat > ~/bfsk/bfs-fixed.tar' < bfs-fixed-$ID.tar
for t in crash2.tgz c11.tgz c12.tgz rr.tgz; do timeout 120 $VM 'mkdir -p ~/bfsk/img && cd ~/bfsk/img && tar xzf -' < $t; done
timeout 2400 $VM "sh ~/bfsk/$B" 2>&1 | grep -v "post-quantum\|store now\|pq.html" | tail -4
bash kr5.sh $ID > kr5-$ID.out 2>&1
echo "$(date +%H:%M:%S) round 5 done on $ID"
