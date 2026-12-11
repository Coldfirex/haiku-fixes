#!/bin/sh
# ut.sh <tree> <arch>: build UnitTester + libmediaplayertest.so with (stock) only the new tests, (fix) the PR;
# run the FileReadWrite suite for each; restore the tree.
export LIBRARY_PATH="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
cd ~/t15585/$1 || exit 1
N="src/apps/mediaplayer src/tests/apps/mediaplayer"
[ -z "$(git status --short $N)" ] || { echo "dirty, stop"; exit 1; }
trap 'cd ~/t15585/'$1'; git checkout -q -- $N; git clean -fdq $N; sleep 2; find $N -type f -exec touch {} +; echo "tree dirty: $(git status --short $N | wc -l)"' EXIT
for v in stock fix; do
	git checkout -q -- $N
	if [ $v = stock ]; then git apply ~/ut/testonly.diff; else git apply ~/ut/fix.diff; fi || exit 1
	sleep 2; find $N -type f -exec touch {} +
	jam -q UnitTester libmediaplayertest.so > /tmp/ut-$v.log 2>&1; echo "$v jam rc $?"
	grep -a "error:" /tmp/ut-$v.log | head -3
	U=$(find generated -name UnitTester -type f -perm -u+x -newer /tmp/ut-$v.log 2>/dev/null | head -1); [ -n "$U" ] || U=$(find generated -name UnitTester -type f -perm -u+x | head -1)
	L=$(find generated -name libmediaplayertest.so -type f | head -1)
	echo "UnitTester=$U lib=$L"
	D=$(dirname $U); mkdir -p $D/lib; cp $L $D/lib/ 2>/dev/null
	(cd $D && ./UnitTester -list 2>&1 | grep -i -m3 "mediaplayer\|FileReadWrite"; T=$(./UnitTester -list 2>&1 | grep -o -m1 "[0-9]*FileReadWriteTest"); ./UnitTester $T 2>&1 | tail -25)
done
