#!/bin/bash
# mcro.sh <binary> <tag>: add 3 files from read-only /boot/system/data/sounds; count alert windows.
B=$1; T=$2; H() { timeout 6 hey -o MediaConverter "$@" 2>/dev/null; }
for p in $(ps | grep -E "^/boot/home/mct/bin/[M]ediaConverter" | awk '{print $(NF-3)}'); do kill -9 $p; done; sleep 1
cp "$B" ~/mct/bin/MediaConverter; ~/mct/bin/MediaConverter > /dev/null 2>&1 & sleep 3
cd "/boot/system/data/sounds/Burg's Sparkly Tones" && ls | head -3 | tr '\n' '\0' | xargs -0 ~/mct/mcrefs
sleep 3; n=$(H count Window); echo "$T read-only add: windows=$n (1 = main window only), alert titles: $(for ((i=1;i<n;i++)); do H get Title of Window $i; done | tr '\n' ' ')"
echo "  output folder: $(H get Text of View 4 of View 0 of View 2 of View 1 of Window 0)  items: $(H count Item of View MediaFileListView of Window 0)"
for p in $(ps | grep -E "^/boot/home/mct/bin/[M]ediaConverter" | awk '{print $(NF-3)}'); do kill -9 $p; done
