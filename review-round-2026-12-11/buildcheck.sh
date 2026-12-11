#!/bin/bash
# buildcheck.sh <label> <worktree> <base> <jam targets...>
# Build check of a PR branch on both architectures without installing anything:
#   x86_64:    laptop clone ~/t15585/ut/src (left at a44e58706a)
#   x86_gcc2:  VM 109 clone ~/Desktop/sources/haiku (left at a44e58706a)
# Applies `git diff <base> HEAD` of <worktree> on <base>, builds the targets with jam, reports errors and the
# warnings in the changed files, restores the clone. Output: <label>-buildcheck.txt next to this script.
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
L=$1; W=$2; BASE=$3; shift 3; TARGETS="$*"; D=$(dirname $0); OUT=$D/$L-buildcheck.txt
export SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
git -C $W diff $BASE HEAD | tr -d '\r' > /tmp/$L.diff
FILES=$(git -C $W diff --name-only $BASE HEAD | tr '\n' ' ')
echo "$(date '+%F %T') $L: $(git -C $W rev-parse --short=10 HEAD) on $BASE, targets: $TARGETS" > $OUT
echo "changed: $FILES" >> $OUT
REMOTE='export LIBRARY_PATH=%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib
	cd CLONE || exit 1; ORIG=$(git rev-parse HEAD)
	trap "cd CLONE && git checkout -q -- . && git clean -qfd src headers && git checkout -q --detach $ORIG && echo restored: \$(git status --short --untracked-files=no | wc -l) changes, HEAD \$(git rev-parse --short=10 HEAD)" EXIT
	git cat-file -e BASE 2>/dev/null || git fetch -q origin main
	git checkout -q --detach BASE || exit 1
	git apply /boot/home/LABEL.diff && echo "applied at $(git rev-parse --short=10 HEAD)" || exit 1
	for t in TARGETS; do (cd generated; timeout 5400 jam "$t" > /boot/home/LABEL-jam.log 2>&1); r=$?
		echo "build $t: exit $r"; grep "^\.\.\.failed" /boot/home/LABEL-jam.log | grep -v "^\.\.\.failed updating" | sed "s/^/  /" | head -8; for f in FILES; do b=$(basename $f); b=${b%.*}; grep "^\.\.\.failed.*/$b\.o " /boot/home/LABEL-jam.log && echo "  ^^^ OUR FILE FAILED: $f"; grep -A3 "$(basename $f):[0-9]*:[0-9]*: error" /boot/home/LABEL-jam.log | head -8; done
		for f in FILES; do grep "$(basename $f):[0-9]*:[0-9]*: warning" /boot/home/LABEL-jam.log; done | sort -u | head; done'
for side in ${SIDES:-laptop vm109}; do
	if [ $side = laptop ]; then H=192.168.250.130; C=/boot/home/t15585/ut/src; PRE=". /boot/system/boot/SetupEnvironment;"; ARCH=x86_64
	else H=192.168.250.136; C=/boot/home/Desktop/sources/haiku; PRE=""; ARCH=x86_gcc2; fi
	echo "==== $ARCH ($side)" >> $OUT
	timeout 60 scp -q -o LogLevel=ERROR /tmp/$L.diff user@$H:$L.diff </dev/null || { echo "copy failed" >> $OUT; continue; }
	R=${REMOTE//CLONE/$C}; R=${R//BASE/$BASE}; R=${R//LABEL/$L}; R=${R//TARGETS/$TARGETS}; R=${R//FILES/$FILES}
	timeout 6000 ssh -o LogLevel=ERROR -o ServerAliveInterval=30 user@$H "$PRE $R; rm -f /boot/home/$L.diff" </dev/null >> $OUT 2>&1
done
echo "$(date '+%T') done" >> $OUT
