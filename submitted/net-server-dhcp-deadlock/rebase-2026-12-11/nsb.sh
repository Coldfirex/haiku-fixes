#!/bin/bash
# Build net_server for main and the rebased 1130. Compile commands come from allsrc's own jam dry run
# (same flags; main only adds source files), run in a temporary worktree; nothing is written to allsrc.
export LIBRARY_PATH=$LIBRARY_PATH:/boot/system/lib
T=~/t15585/allsrc; R=~/nl2/t1130
cd $T || exit 1
jam -q -n -dx -a net_server 2>/dev/null > $R/dry.txt
tmpl=$(grep -E '^\S*gcc -c "src/servers/net/NetServer.cpp"' $R/dry.txt | head -1)
n=$(grep -nE ' -o "?[^ ]*/servers/net/net_server"? ' $R/dry.txt | head -1 | cut -d: -f1)
link=$(tail -n +$n $R/dry.txt | sed '/^$/q' | tr "\n" " ")
xres=$(grep -E "tools/xres -o \"[^ ]*servers/net/net_server\"" $R/dry.txt | head -1)
[ -n "$tmpl" ] && [ -n "$link" ] || { echo "no template/link line"; grep -n "net_server" $R/dry.txt | cut -c1-200 | head; exit 1; }
for v in main fix strict; do
	W=~/nl2/ns-$v; O=$R/obj-$v
	[ -d $W ] && git worktree remove --force $W
	git worktree add -q --detach $W HEAD || exit 1
	(cd $W && git apply --whitespace=nowarn $R/${v/strict/fix}.patch) || { echo "$v APPLY FAILED"; exit 1; }
	[ $v = strict ] && sed -i "s/return looper == this || (looper != NULL/return (looper != NULL/" $W/src/servers/net/NetServer.cpp && echo "strict: $(grep -c "return (looper != NULL" $W/src/servers/net/NetServer.cpp) line restored to the original check"
	ln -s $T/generated $W/generated
	rm -rf $O; mkdir -p $O
	cd $W; n=0; objs=""
	for f in $(grep -oE "^\s+[A-Za-z0-9_]+\.cpp" src/servers/net/Jamfile | tr -d "\t " | sed "s#^#src/servers/net/#"); do
		b=$(basename $f .cpp)
		cmd=$(echo "$tmpl" | sed -E "s#\"src/servers/net/NetServer.cpp\"#\"$f\"#; s#-o \"?[^ \"]+\.o\"?#-o $O/$b.o#")
		eval "$cmd" > $O/$b.log 2>&1 || { echo "$v FAILED $f"; grep -v "In file\|from " $O/$b.log | head -6; }
		objs="$objs $O/$b.o"; n=$((n+1))
	done
	echo "$v: compiled $n files, warnings $(cat $O/*.log | grep -c warning:)"
	ld=$(echo "$link" | tr -d "\\\\" | sed -E "s#\"?[^ \"]*generated/objects/haiku/x86_64/release/servers/net/[A-Za-z0-9_]+\.o\"?##g; s#-o \"?[^ \"]*servers/net/net_server\"?#-o $O/net_server $objs#")
	eval "$ld" > $O/link.log 2>&1 && echo "$v: linked, $(stat -c %s $O/net_server) bytes, $(md5sum < $O/net_server | cut -c1-8)" \
		|| { echo "$v LINK FAILED"; head -8 $O/link.log; }
	if [ -f $O/net_server ]; then x=$(echo "$xres" | sed -E "s#-o \"[^\"]*servers/net/net_server\"#-o $O/net_server#"); (cd $T && LIBRARY_PATH="$LIBRARY_PATH:$T/generated/objects/haiku_host/lib" eval "$x") > $O/xres.log 2>&1 && echo "$v: resources added, $(md5sum < $O/net_server | cut -c1-8)" || { echo "$v XRES FAILED"; head -3 $O/xres.log; }; fi
	cd $T; rm -f $W/generated; git worktree remove --force $W
done
git worktree list | cat
