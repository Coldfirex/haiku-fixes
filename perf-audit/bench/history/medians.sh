#!/bin/bash
# medians.sh <dir with LABEL-N.txt files> <label> : prints "metric median min max n" per metric,
# over every pass of that label. Non-numeric (meta.*) lines are skipped.
D=$1; L=$2
cat $D/$L-[0-9]*.txt 2>/dev/null | awk '$1 !~ /^meta\./ && $2 ~ /^[0-9.eE+-]+$/ {print $1, $2}' | sort -k1,1 -k2,2g |
awk '{v[$1]=v[$1] " " $2; n[$1]++}
END {for (m in v) {split(substr(v[m],2), a, " "); c=n[m];
	med = (c%2) ? a[(c+1)/2] : (a[c/2]+a[c/2+1])/2;
	printf "%s %s %s %s %d\n", m, med, a[1], a[c], c}}' | sort
