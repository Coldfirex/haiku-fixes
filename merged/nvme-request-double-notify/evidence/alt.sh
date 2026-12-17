# alt.sh <blocks> <restarts per block>: ASPM off and on in turn, same package apart from the driver; stops at the first failure
L() { timeout ${T:-20} sh ../../lap.sh "$1" 2>/dev/null; }
for b in $(seq 1 $1); do if [ $((b % 2)) = 1 ]; then k=aoff; m=28fbd767; else k=aon; m=23a5a2b9; fi
 T=150 L "pkgman install -y ~/nvp/haiku-$k.hpkg 2>&1 | tail -1; ls /boot/system/packages | grep '^haiku-r1'; sync; sync"; sh nv/wrloop.sh $k$b- $2 $m > nv/alt-part.txt 2>&1; cat nv/alt-part.txt; grep -q 'SEEN\|TROUBLE\|NO \|WRONG\|DOES NOT' nv/alt-part.txt && break; done; echo "$(date +%T) ALTEND"
