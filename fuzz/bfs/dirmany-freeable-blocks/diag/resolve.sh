# resolve.sh <diag lines file>: replaces caller addresses with bfs symbol+offset (nm of bfs.diag2; base from "diag_record at").
awk -v nmf="$(dirname $0)/bfs.diag2.nm" '
function hex(s,  i,c,v){ s=tolower(s); sub(/^0x/,"",s); if (length(s) > 8) s=substr(s, length(s)-7); v=0; for(i=1;i<=length(s);i++){c=index("0123456789abcdef",substr(s,i,1))-1; v=v*16+c}; return v }
BEGIN { n=0; while ((getline l < nmf) > 0) { split(l,a," "); if (a[2] ~ /^[tTwW]$/) { addr[n]=hex(a[1]); name[n]=substr(l, index(l,a[3])); n++ } } }
/diag_record at/ { match($0,/at 0x[0-9a-f]+/); base=hex(substr($0,RSTART+3,RLENGTH-3)) - hex("e620"); print; next }
/callers/ { out=$0; sub(/callers.*/,"",out); m=split(substr($0,index($0,"callers")+8),c," "); s="";
  for(i=1;i<=m;i++){ v=hex(c[i])-base; best=-1; for(j=0;j<n;j++) if(addr[j]<=v) best=j; else break;
    if(best>=0 && v-addr[best] < 65536) { nm=name[best]; sub(/\(.*/,"",nm); s=s sprintf(" %s+%#x", nm, v-addr[best]) } else s=s " " c[i] }
  print out "callers" s; next }
{ print }' "$1"
