#!/bin/bash
# fullbench.sh: full RenkuOS build benchmark on the laptop in ~/t15585/benchsrc (own worktree and generated/).
export LIBRARY_PATH=%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib
O=~/fbench; mkdir -p $O; W=~/t15585/benchsrc; N=~/t15585/nvsrc
log() { echo "$(date '+%H:%M:%S') $*"; }
cd $N || exit 1
if [ ! -d $W ]; then
	git fetch -q origin main || { log "fetch failed"; exit 1; }
	git worktree add -q --detach $W origin/main || exit 1
fi
cd $W; log "tree $(git log -1 --format='%h %ad' --date=short)"
sed -i "/rule EnableWerror/,/^\t}/ s/if \$(HAIKU_CC_IS_CLANG_\$(architecture)) != 1 {/if 0 = 1 { # local: no -Werror with the system gcc 15/" build/jam/ArchitectureRules
cp $N/build/jam/UserBuildConfig build/jam/UserBuildConfig
git diff --stat | tail -1
mkdir -p generated && cd generated && ../configure > $O/configure.log 2>&1; log "configure rc $?"
mkdir -p download && cp -n $N/generated/download/* download/ 2>/dev/null
( while true; do echo "== $(date +%H:%M:%S)"; top -n 1 2>/dev/null | head -22; sleep 5; done ) > $O/top.txt 2>&1 & TP=$!
phase() { tag=$1; shift; log "start $tag"; s=$(date +%s)
	{ time "$@" > $O/jam-$tag.log 2>&1; } 2> $O/time-$tag.txt; rc=$?
	log "end $tag: $(( $(date +%s)-s )) s, $(tr '\n' ' ' < $O/time-$tag.txt) tail: $(grep -E 'updated|failed' $O/jam-$tag.log | tail -2 | tr '\n' ' ')"; }
phase hpkg profile -S -k -o $O/prof-hpkg.txt jam -q -j8 haiku.hpkg
phase image jam -q -j8 @nightly-raw
kill $TP
log "done; generated $(du -sh $W/generated | cut -f1)"
