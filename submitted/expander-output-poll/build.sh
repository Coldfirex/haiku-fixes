#!/bin/bash
# build.sh <tree>: build Expander from ~/extest/<tree> with gcc2 (primary) and gcc 15 (setarch x86)
A=~/extest; T=$A/$1; D=$T/src/apps/expander
for arch in gcc2 x86; do
	case $arch in x86) run="setarch x86" ;; *) run="" ;; esac
	out=$A/$1-$arch; rm -rf $out; mkdir -p $out; fail=0
	for f in $D/*.cpp; do
		b=$(basename $f .cpp)
		x=""; [ $b = DirectoryFilePanel ] && x="-idirafter /boot/system/develop/headers/bsd -D_DEFAULT_SOURCE"
		$run g++ -c -O2 -Wall -Wno-multichar -I$T/headers/private/shared $x \
			$f -o $out/$b.o > $out/$b.err 2>&1 \
			|| { echo "$1 $arch: compile FAILED $b"; head -5 $out/$b.err; fail=1; }
		[ -s $out/$b.err ] && [ $b = ExpanderThread ] && { echo "$1 $arch ExpanderThread warnings:"; cat $out/$b.err; }
	done
	[ $fail = 0 ] || continue
	$run g++ -o $out/Expander $out/*.o -lbe -ltracker -llocalestub 2>&1 | head -10
	$run rc -o $out/Expander.rsrc $D/Expander.rdef 2>&1 | head -3 && $run xres -o $out/Expander $out/Expander.rsrc && mimeset -f $out/Expander
	ls -l $out/Expander | awk -v a="$1 $arch" '{print a, "built", $5}'
done
