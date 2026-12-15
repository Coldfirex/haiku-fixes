# submit.sh: open the approved BFS PRs (order.txt) on RenkuOS/Source, 4 minutes apart; each only after its own build is fine
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad; S0=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad; cd $S/sub; R=RenkuOS/Source; touch prs.txt
num() { awk -v b=$1 '$1==b{print $2}' prs.txt; }
for b in $(cat order.txt); do
[ -n "$(num $b)" ] && continue
r=; for i in $(seq 1 120); do sh $S0/pve/v101.sh 'cat ~/bfsfuzz/each/result' > result.txt 2>/dev/null; r=$(grep "^$b rc" result.txt); [ -n "$r" ] && break; sleep 20; done
w=$(grep '^0main ' result.txt | sed 's/.*warnings \([0-9]*\).*/\1/')
echo "$r" | grep -q "rc 0 " && [ "$(echo "$r" | sed 's/.*warnings \([0-9]*\).*/\1/')" -le "$w" ] && [ "$(echo "$r" | sed 's/.*compiled \([0-9]*\).*/\1/')" -ge 14 ] || { echo "STOP $b: build: $r (main: $w warnings)"; exit 1; }
git -C $S/own-cyc fetch -q origin main && git -C $S/own-cyc merge-tree --write-tree origin/main pr/$b > /dev/null || { echo "STOP $b: conflict with main"; exit 1; }
f=$S0/hf/fuzz/bfs/prs/$b/PR.md; t=$(head -1 $f | tr -d '\r' | sed 's/^Title: //'); tail -n +3 $f | tr -d '\r' > body.md
case $b in
bfs-file-map-unaligned) sed -i 's/written for #TODO (double indirect range)/written for "bfs: keep the blocks of files in the double indirect range" (PR follows)/; s/ (#TODO)\././' body.md;;
bfs-double-indirect-port) sed -i "s/#TODO/#$(num bfs-file-map-unaligned)/" body.md;;
bfs-visitor-dir-cycle) sed -i "s/#TODO/#$(num bfs-visitor-vnode-refs)/" body.md;;
bfs-visitor-vnode-refs) ;;
esac
grep -q "TODO\|@gmail" body.md && { echo "STOP $b: body not clean"; exit 1; }
[ "$(git -C $S/own-cyc log -1 --format=%s pr/$b)" = "$t" ] || { echo "STOP $b: title"; exit 1; }
git -C $S/own-cyc push -q fork pr/$b:refs/heads/$b 2> push.err || { echo "STOP $b: push: $(tail -2 push.err)"; exit 1; }
u=$(gh pr create -R $R --base main --head Coldfirex:$b --title "$t" --body-file body.md 2> pr.err | grep -o 'https://github.com/[^ ]*pull/[0-9]*' | head -1); n=${u##*/}
[ -n "$n" ] || { echo "STOP $b: $(head -3 pr.err)"; exit 1; }
echo "$b $n" >> prs.txt; echo "$(date +%T) #$n $t"
if [ $b = bfs-double-indirect-port ]; then x=$(num bfs-file-map-unaligned); gh api repos/$R/pulls/$x --jq .body | tr -d '\r' | sed "s/(PR follows)/(#$n)/" > bx.md; gh api -X PATCH repos/$R/pulls/$x -F body=@bx.md --jq '"updated #\(.number)"' 2>/dev/null; fi
[ $b = bfs-visitor-dir-cycle ] || sleep 240
done; echo SUBMIT-DONE
