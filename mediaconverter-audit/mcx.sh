#!/bin/bash
/boot/system/apps/MediaConverter > /dev/null 2>&1 &
sleep 3; cd ~/mct/run/defaults; ~/mct/mcrefs v100.mkv; sleep 1
G="of View 0 of View 2 of View 1 of Window 0"
T="of View 0 of View 6 $G"
hey -o MediaConverter set Selection 0 of View MediaFileListView of Window 0 to true; sleep 1
n=$(hey -o MediaConverter count Text $T); echo "len $n"
hey -o MediaConverter get Text [0 to $n] $T
hey -o MediaConverter set Text [0 to $n] $T
echo "len now $(hey -o MediaConverter count Text $T)"
hey -o MediaConverter set Text [0 to 4] $T to '"2000"'
n=$(hey -o MediaConverter count Text $T); echo "len $n: $(hey -o MediaConverter get Text [0 to $n] $T)"
hey -o MediaConverter quit
