#!/bin/bash
# exset.sh: Expander with a damaged and with a valid settings file, for
# builds in ~/extest/<variant>/Expander. Restores the user's settings.
A=~/extest; SF=~/config/settings/expander/settings
crashes() { grep -c "$1.*entered the debugger" /var/log/syslog; }
killapp() { for t in $(ps | awk -v n="$1" 'index($1, n) { for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) { print $i; break } }'); do kill -9 $t; done; sleep 1; }
mk() { python3 -c "
import struct,sys
n=int(sys.argv[2]); x,y=float(sys.argv[3]),float(sys.argv[4])
d=bytes([1,0,1,0x63,0])+struct.pack('<iqi',3,1,n)+b'A'*max(n,0)+bytes([1,0])+struct.pack('<ff',x,y)
open(sys.argv[1],'wb').write(d)" $SF "$@"; }
mkdir -p ~/config/settings/expander; [ -f $SF ] && cp $SF $A/settings.bak
for v in "$@"; do
	B=$A/$v/Expander; echo; echo "######## $v"; killapp Expander
	for t in "4000 50 50" "255 50 50" "256 50 50" "6 300 200" "0 300 200"; do
		set -- $t; mk $1 $2 $3; c0=$(crashes Expander)
		$B >/dev/null 2>&1 & sleep 4
		fr=$(timeout 5 hey Expander get Frame of Window 0 2>&1 | grep -o 'BRect([^)]*)' | head -1)
		echo "name length $1, position $2,$3: crashes $(( $(crashes Expander) - c0 )), window $fr"
		killapp Expander
	done
done
if [ -f $A/settings.bak ]; then cp $A/settings.bak $SF; echo "settings restored"; else rm -f $SF; echo "test settings removed"; fi
