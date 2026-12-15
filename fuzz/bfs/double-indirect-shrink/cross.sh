# cross.sh <file> <block start> <block size>: the last ops before the final time the file grew past that block's start
awk -v f="f$1" -v b="$2" -v bs="$3" '$1==f { l[n++]=$0; if ($5<=b && $7>b) c=n-1 } END { for (i=c-5;i<=c+1;i++) if (i>=0&&i<n) { split(l[i],a," "); printf "  %s%s   (old size %% bs = %d, new = %d)\n", (i==c?"* ":"  "), l[i], a[5]%bs, a[7]%bs } }' ~/tk/ops.txt
