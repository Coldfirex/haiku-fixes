#!/bin/bash
# exfix.sh: Expander .gz/.bz2 rule tests for builds in ~/extest/<variant>/Expander.
A=~/extest; X=$A/ex
killapp() { for t in $(ps | awk -v n="$1" 'index($1, n) { for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) { print $i; break } }'); do kill -9 $t; done; sleep 1; }
run() { $B "$@" >/dev/null 2>&1 & sleep 3; timeout 5 hey Expander 'mEXP' of Window 0 >/dev/null; sleep 4; killapp Expander; }
for v in "$@"; do
	B=$A/$v/Expander; echo; echo "######## $v"; killapp Expander
	rm -rf $X; mkdir -p $X/dest "$X/gz test" "$X/sp dest"; cd $X; echo hello > plain
	echo "== file name with \$(...) (.gz), destination dest"
	gzip -c plain > 'x$(touch PWNED).gz'; run "$X/x\$(touch PWNED).gz" $X/dest
	echo "PWNED created: $([ -e $X/PWNED ] || [ -e $X/dest/PWNED ] && echo YES || echo no); dest: $(ls $X/dest | tr '\n' ' ')"
	rm -f $X/dest/* $X/PWNED
	echo "== .gz and .bz2 into dest"
	gzip -c plain > a.gz; bzip2 -c plain > b.bz2; run $X/a.gz $X/dest; run $X/b.bz2 $X/dest
	echo "dest: $(ls $X/dest | tr '\n' ' ')  source dir: $(ls $X | tr '\n' ' ')"
	echo "dest/a: '$(cat $X/dest/a 2>/dev/null)' dest/b: '$(cat $X/dest/b 2>/dev/null)'"
	echo "== spaces in source and destination"
	gzip -c plain > "$X/gz test/my file.gz"; run "$X/gz test/my file.gz" "$X/sp dest"
	echo "sp dest: $(ls "$X/sp dest" | tr '\n' ' ')"
	echo "== .tar.gz still works"
	mkdir -p t; echo x > t/in; tar -czf t.tar.gz t; rm -rf t; run $X/t.tar.gz $X/dest; echo "dest: $(ls $X/dest | tr '\n' ' ')"
done
echo "== done"
